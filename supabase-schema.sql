create extension if not exists pgcrypto;

create table if not exists public.shops (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null unique references auth.users(id) on delete cascade,
  name text not null check (char_length(name) between 1 and 70),
  business_type text not null default 'Dimsum & Bakso',
  logo_path text,
  created_at timestamptz not null default now()
);

alter table public.shops add column if not exists logo_path text;
alter table public.shops drop constraint if exists shops_business_type_check;
alter table public.shops add constraint shops_business_type_check
  check (char_length(business_type) between 1 and 70);

create table if not exists public.products (
  shop_id uuid not null references public.shops(id) on delete cascade,
  id text not null,
  name text not null check (char_length(name) between 1 and 70),
  category text not null
    check (category in ('Dimsum', 'Bakso', 'Paket Hemat', 'Minuman', 'Teh Original', 'Teh Rasa', 'Topping/Ekstra')),
  price bigint not null check (price > 0),
  created_at timestamptz not null default now(),
  primary key (shop_id, id)
);

alter table public.products drop constraint if exists products_category_check;
update public.products set category = 'Teh Original' where category = 'Es Teh';
alter table public.products add constraint products_category_check
  check (category in ('Dimsum', 'Bakso', 'Paket Hemat', 'Minuman', 'Teh Original', 'Teh Rasa', 'Topping/Ekstra'));

create table if not exists public.sales (
  shop_id uuid not null references public.shops(id) on delete cascade,
  id text not null,
  created_at timestamptz not null default now(),
  items jsonb not null check (jsonb_typeof(items) = 'array'),
  total bigint not null check (total > 0),
  payment text not null check (payment in ('Tunai', 'QRIS', 'Transfer')),
  order_type text not null check (order_type in ('Dine-in', 'Takeaway')),
  note text,
  received bigint,
  change_amount bigint not null default 0 check (change_amount >= 0),
  transaction_date date not null,
  daily_number integer not null check (daily_number > 0),
  primary key (shop_id, id)
);

alter table public.sales add column if not exists transaction_date date;
alter table public.sales add column if not exists daily_number integer;

with ranked_sales as (
  select
    shop_id,
    id,
    (created_at at time zone 'Asia/Jakarta')::date as sale_date,
    row_number() over (
      partition by shop_id, (created_at at time zone 'Asia/Jakarta')::date
      order by created_at, id
    )::integer as sale_number
  from public.sales
  where transaction_date is null or daily_number is null
)
update public.sales as target
set transaction_date = ranked_sales.sale_date,
    daily_number = ranked_sales.sale_number
from ranked_sales
where target.shop_id = ranked_sales.shop_id
  and target.id = ranked_sales.id;

alter table public.sales alter column transaction_date set not null;
alter table public.sales alter column daily_number set not null;

create unique index if not exists sales_shop_date_daily_number_uidx
  on public.sales (shop_id, transaction_date, daily_number);

create or replace function public.create_sale(
  p_id text,
  p_shop_id uuid,
  p_items jsonb,
  p_total bigint,
  p_payment text,
  p_order_type text,
  p_note text,
  p_received bigint,
  p_change_amount bigint
)
returns table (created_at timestamptz, transaction_date date, daily_number integer)
language plpgsql
set search_path = public, pg_temp
as $$
declare
  sale_time timestamptz := now();
  sale_date date := (sale_time at time zone 'Asia/Jakarta')::date;
  next_number integer;
begin
  if not exists (
    select 1
    from public.shops
    where shops.id = p_shop_id
      and shops.owner_id = (select auth.uid())
  ) then
    raise exception 'Akun tidak memiliki akses ke usaha ini.';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(p_shop_id::text || ':' || sale_date::text, 0));

  select coalesce(max(sales.daily_number), 0) + 1
    into next_number
    from public.sales
    where sales.shop_id = p_shop_id
      and sales.transaction_date = sale_date;

  insert into public.sales (
    shop_id, id, created_at, items, total, payment, order_type, note,
    received, change_amount, transaction_date, daily_number
  ) values (
    p_shop_id, p_id, sale_time, p_items, p_total, p_payment, p_order_type, p_note,
    p_received, p_change_amount, sale_date, next_number
  );

  return query select sale_time, sale_date, next_number;
end;
$$;

revoke all on function public.create_sale(text, uuid, jsonb, bigint, text, text, text, bigint, bigint) from public;
grant execute on function public.create_sale(text, uuid, jsonb, bigint, text, text, text, bigint, bigint) to authenticated;

create table if not exists public.expenses (
  shop_id uuid not null references public.shops(id) on delete cascade,
  id text not null,
  expense_date date not null,
  name text not null check (char_length(name) between 1 and 100),
  category text not null check (category in ('Bahan Baku', 'Kemasan', 'Operasional')),
  amount bigint not null check (amount > 0),
  created_at timestamptz not null default now(),
  primary key (shop_id, id)
);

create index if not exists sales_shop_created_at_idx
  on public.sales (shop_id, created_at desc);
create index if not exists expenses_shop_expense_date_idx
  on public.expenses (shop_id, expense_date desc);
create index if not exists products_shop_name_idx
  on public.products (shop_id, name);

do $$
declare
  table_name text;
begin
  if not exists (
    select 1 from pg_publication where pubname = 'supabase_realtime'
  ) then
    raise notice 'Publication supabase_realtime was not found; enable Realtime for shops, products, sales, and expenses in Supabase.';
    return;
  end if;

  foreach table_name in array array['shops', 'products', 'sales', 'expenses'] loop
    if not exists (
      select 1
      from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = table_name
    ) then
      execute format('alter publication supabase_realtime add table public.%I', table_name);
    end if;
  end loop;
end
$$;

alter table public.shops enable row level security;
alter table public.products enable row level security;
alter table public.sales enable row level security;
alter table public.expenses enable row level security;

drop policy if exists "Owners can read their shop" on public.shops;
create policy "Owners can read their shop"
  on public.shops for select to authenticated
  using (owner_id = (select auth.uid()));

drop policy if exists "Users can create their own shop" on public.shops;
create policy "Users can create their own shop"
  on public.shops for insert to authenticated
  with check (owner_id = (select auth.uid()));

drop policy if exists "Owners can update their shop" on public.shops;
create policy "Owners can update their shop"
  on public.shops for update to authenticated
  using (owner_id = (select auth.uid()))
  with check (owner_id = (select auth.uid()));

drop policy if exists "Owners can delete their shop" on public.shops;
create policy "Owners can delete their shop"
  on public.shops for delete to authenticated
  using (owner_id = (select auth.uid()));

drop policy if exists "Shop owners manage products" on public.products;
create policy "Shop owners manage products"
  on public.products for all to authenticated
  using (
    exists (
      select 1 from public.shops
      where shops.id = products.shop_id
        and shops.owner_id = (select auth.uid())
    )
  )
  with check (
    exists (
      select 1 from public.shops
      where shops.id = products.shop_id
        and shops.owner_id = (select auth.uid())
    )
  );

drop policy if exists "Shop owners manage sales" on public.sales;
create policy "Shop owners manage sales"
  on public.sales for all to authenticated
  using (
    exists (
      select 1 from public.shops
      where shops.id = sales.shop_id
        and shops.owner_id = (select auth.uid())
    )
  )
  with check (
    exists (
      select 1 from public.shops
      where shops.id = sales.shop_id
        and shops.owner_id = (select auth.uid())
    )
  );

drop policy if exists "Shop owners manage expenses" on public.expenses;
create policy "Shop owners manage expenses"
  on public.expenses for all to authenticated
  using (
    exists (
      select 1 from public.shops
      where shops.id = expenses.shop_id
        and shops.owner_id = (select auth.uid())
    )
  )
  with check (
    exists (
      select 1 from public.shops
      where shops.id = expenses.shop_id
        and shops.owner_id = (select auth.uid())
    )
  );

grant select, insert, update, delete on public.shops to authenticated;
grant select, insert, update, delete on public.products to authenticated;
grant select, insert, update, delete on public.sales to authenticated;
grant select, insert, update, delete on public.expenses to authenticated;

insert into storage.buckets (id, name, public)
values ('shop-logos', 'shop-logos', true)
on conflict (id) do update set public = excluded.public;

drop policy if exists "Shop owners read logo files" on storage.objects;
create policy "Shop owners read logo files"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'shop-logos'
    and exists (
      select 1 from public.shops
      where shops.id::text = (storage.foldername(name))[1]
        and shops.owner_id = (select auth.uid())
    )
  );

drop policy if exists "Shop owners upload logo files" on storage.objects;
create policy "Shop owners upload logo files"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'shop-logos'
    and exists (
      select 1 from public.shops
      where shops.id::text = (storage.foldername(name))[1]
        and shops.owner_id = (select auth.uid())
    )
  );

drop policy if exists "Shop owners update logo files" on storage.objects;
create policy "Shop owners update logo files"
  on storage.objects for update to authenticated
  using (
    bucket_id = 'shop-logos'
    and exists (
      select 1 from public.shops
      where shops.id::text = (storage.foldername(name))[1]
        and shops.owner_id = (select auth.uid())
    )
  )
  with check (
    bucket_id = 'shop-logos'
    and exists (
      select 1 from public.shops
      where shops.id::text = (storage.foldername(name))[1]
        and shops.owner_id = (select auth.uid())
    )
  );
