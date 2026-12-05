create extension if not exists pgcrypto;

create table if not exists public.shops (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null unique references auth.users(id) on delete cascade,
  name text not null check (char_length(name) between 1 and 70),
  business_type text not null default 'Dimsum & Bakso',
  created_at timestamptz not null default now()
);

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
  primary key (shop_id, id)
);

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
    raise notice 'Publication supabase_realtime was not found; enable Realtime for products, sales, and expenses in Supabase.';
    return;
  end if;

  foreach table_name in array array['products', 'sales', 'expenses'] loop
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
