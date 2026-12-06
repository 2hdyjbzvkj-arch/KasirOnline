# KasirOnline — Kasir Kuliner

Aplikasi ini berjalan di browser dan menyimpan menu, transaksi, serta pengeluaran di Supabase. Pengguna mendaftar dengan email/password, memberi nama usaha, lalu menulis sendiri jenis usahanya (contoh: Bakso, Dimsum, atau usaha lain). Setiap akun memiliki usaha dan data yang terpisah; kebijakan Row Level Security (RLS) di database membatasi akses berdasarkan pemilik akun.

## 1. Siapkan Supabase

1. Buat project di [supabase.com](https://supabase.com/).
2. Buka **SQL Editor**, tempel seluruh isi `supabase-schema.sql`, lalu jalankan. Untuk project yang sudah pernah dipakai, jalankan SQL terbaru lagi sebagai migrasi: transaksi dan akun lama tetap disimpan, kategori `Es Teh` dipindahkan ke `Teh Original`, dan nomor transaksi harian ditambahkan pada transaksi lama.
3. Buka **Project Settings → API** dan salin **Project URL** serta **Publishable key** (atau `anon` key untuk project lama).
4. Di `index.html`, cari `SUPABASE_URL` dan `SUPABASE_ANON_KEY` di awal JavaScript. Ganti nilai placeholder dengan URL dan key tersebut.
   - URL dan publishable/anon key memang dipakai oleh aplikasi browser.
   - Jangan pernah memasukkan `service_role` / secret key di HTML, GitHub, atau browser.
5. Untuk produksi, aktifkan konfirmasi email di **Authentication → Providers → Email** bila diinginkan. Jika konfirmasi aktif, pengguna harus membuka email sebelum bisa masuk.

Data lokal dari versi sebelumnya tidak diimpor otomatis. Aplikasi versi ini membaca data usaha dari Supabase saja.

### Jika tidak bisa masuk

- Jika muncul pesan email/password tidak cocok, pastikan alamat yang dipakai sama dengan saat daftar dan konfirmasi email sudah dilakukan.
- Jika masuk berhasil tetapi muncul pesan tabel atau profil usaha tidak ditemukan, jalankan `supabase-schema.sql` pada project Supabase yang sama dengan URL/key di aplikasi.
- Jika muncul pesan API key atau koneksi, cocokkan Project URL dan publishable/anon key; jangan gunakan `service_role`.
- Satu akun Supabase dapat dipakai login di beberapa perangkat menggunakan email/password yang sama. Sesi login tersimpan terpisah di tiap browser/perangkat.
- Transaksi, perubahan menu, dan pengeluaran tersinkron langsung ke perangkat lain yang sedang login ke usaha/akun yang sama. Jalankan ulang `supabase-schema.sql` agar tabel masuk ke publikasi Realtime, lalu deploy versi `index.html` terbaru. Akun/usaha lain tidak menerima perubahan tersebut.
- Setiap usaha dapat mengunggah logo PNG/JPG/WebP maksimal 2 MB lewat tombol **Ubah Logo**. Logo disimpan di Supabase Storage pada folder usaha masing-masing; bucket logo bersifat publik agar bisa tampil pada struk, tetapi data transaksi tetap dibatasi RLS.
- Jika logo gagal dengan pesan RLS, pastikan SQL terbaru berhasil dijalankan pada project yang URL-nya dipakai aplikasi. Di **Storage → Policies**, pastikan ada kebijakan insert untuk `shop-logos`; di **Table Editor → shops → Policies**, pastikan pemilik dapat memperbarui profil usahanya. Versi aplikasi menampilkan tahap yang gagal (unggah file atau simpan profil) agar penyebabnya lebih mudah dilacak.
- Nomor transaksi dibuat otomatis oleh database dan berurutan per usaha, dimulai dari 1 lagi setiap hari menurut waktu WIB. Transaksi lama tetap ada dan mendapat nomor harian saat migrasi SQL dijalankan.
- Untuk mengganti password, masuk ke akun lalu pilih **Ganti Password**, atau tekan **Lupa password?** di halaman masuk. Tautan reset dikirim ke email pemilik akun. Di Supabase, pastikan alamat situs sudah diizinkan pada **Authentication → URL Configuration → Redirect URLs**.
- Agar tautan reset membuka aplikasi online, minta tautan reset dari domain publik yang sudah dihosting (contoh `https://nama-aplikasi.netlify.app`), bukan dari `localhost` atau file `file:///`. Atur **Site URL** ke domain publik itu dan tambahkan domain yang sama pada **Redirect URLs** di Supabase. Bila reset diminta saat membuka localhost, tautan memang kembali ke localhost.
- Jika satu password dibagikan ke beberapa orang, semuanya memakai identitas dan akses akun yang sama. Hanya orang yang mengakses email pemilik yang dapat menyelesaikan reset password.

## 2. Hubungkan GitHub agar perubahan ter-deploy otomatis

1. Buat repository baru di [GitHub](https://github.com/new), misalnya `kasir-pos`. Pilih **Public** jika kode boleh terlihat publik; data usaha tetap berada di Supabase dan dilindungi RLS.
2. Unggah hanya `index.html`, `supabase-schema.sql`, dan `README.md` melalui **Add file → Upload files**. Jangan unggah password atau `service_role` / secret key.
3. Di Netlify pilih **Add new site → Import an existing project → GitHub**, beri izin akses repository, lalu pilih `kasir-pos`.
4. Untuk aplikasi HTML statis, biarkan **Build command** kosong dan isi **Publish directory** dengan `.`. Pilih deploy.
5. Setelah deploy, setiap perubahan yang di-commit/push ke branch utama GitHub akan di-deploy ulang otomatis oleh Netlify.

URL Supabase dan publishable/anon key di sisi browser memang terlihat oleh pengunjung. Itu aman hanya jika skema RLS di atas sudah dijalankan; jangan pernah memasukkan `service_role` / secret key.

## 3. Hosting manual dengan Netlify Drop

1. Pastikan `index.html` sudah berisi URL dan publishable/anon key Supabase yang benar.
2. Buat folder baru di komputer, misalnya `kasir-pos-publish`, dan salin **hanya `index.html`** ke dalam folder itu.
3. Masuk ke [Netlify Drop](https://app.netlify.com/drop) dan seret folder `kasir-pos-publish` ke halaman tersebut. Netlify akan memberikan alamat HTTPS publik.
4. Di Supabase, buka **Authentication → URL Configuration**:
   - Set **Site URL** ke alamat Netlify.
   - Tambahkan alamat Netlify tersebut pada **Redirect URLs**.
5. Buka alamat situs dari laptop dan HP, daftar atau masuk dengan akun yang sama. Data tersimpan di database Supabase dan akan muncul di kedua perangkat.

File SQL dan panduan ini tidak perlu diunggah ke situs publik. Situs statis dan pustaka Tailwind/Supabase menggunakan CDN, sehingga browser perlu koneksi internet.

## Cetak struk menggunakan printer Bluetooth

1. Nyalakan printer, lalu pasangkan melalui pengaturan Bluetooth laptop atau HP.
2. Pada Android, instal atau aktifkan layanan cetak/aplikasi resmi yang mendukung model printer thermal Anda. Beberapa printer ESC/POS memerlukan aplikasi atau driver khusus.
3. Dari transaksi, tekan **Cetak struk** lalu pilih printer yang sudah dipasangkan di dialog cetak.
4. Pada Windows, pasangkan printer lewat **Settings → Bluetooth & devices → Printers & scanners**, kemudian pilih printer di dialog cetak browser.
5. Pada iPhone/iPad, pencetakan browser umumnya memerlukan AirPrint; printer thermal Bluetooth non-AirPrint mungkin perlu aplikasi resmi produsennya.

Halaman web menggunakan dialog cetak standar browser dan tidak mengirim ESC/POS langsung ke Bluetooth. Karena itu, dukungan bergantung pada sistem operasi, browser, dan model printer. Jika printer tidak muncul di daftar cetak, coba aplikasi/driver resmi produsennya.

## Isolasi akun

`supabase-schema.sql` mengaktifkan RLS pada seluruh tabel. Setiap akun mendapat ruang usaha terpisah. Jika jenis usaha yang ditulis mengandung “Bakso” atau “Dimsum”, menu awal akan disesuaikan; jenis usaha lain mendapat seluruh menu awal untuk diedit. Semua query aplikasi juga membawa ID usaha; RLS tetap menjadi pengaman utama di database.
