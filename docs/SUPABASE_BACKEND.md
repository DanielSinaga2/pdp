# Backend Supabase — PadiSehat

## Setup satu kali
1. Buat project baru di https://supabase.com/dashboard.
2. Buka SQL Editor, jalankan seluruh isi supabase/migrations/20261207000100_scan_history.sql sekali pada project baru. Jangan jalankan ulang pada schema yang sudah terpasang.
3. Pastikan Authentication > Providers > Email aktif. Buat pengguna uji melalui Authentication > Users > Add user (email + password; konfirmasi email sesuai pengaturan). Aplikasi menyediakan login email/password, bukan pendaftaran mandiri.
4. Ambil Project URL dan **publishable key** dari Connect / Settings > API Keys. Jangan gunakan secret key atau service_role. RLS adalah batas keamanan, bukan kerahasiaan publishable key.
5. Dari root Flutter:

    flutter pub get
    flutter run --dart-define=SUPABASE_URL=https://PROJECT_REF.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_CONTOH

Tanpa kedua dart-define, flutter run tetap memakai Drift/SQLite. Jangan mengisi hanya salah satu. Mode lokal dan cloud terpisah; tidak ada migrasi atau sinkronisasi otomatis. Inferensi tetap on-device. Cloud membutuhkan internet untuk login dan operasi riwayat. Keluar akun melalui Pengaturan. Foto cloud bersifat privat dan dikonversi ke PNG tanpa EXIF; pengguna perlu mengetahui bahwa foto yang diterima di mode cloud diunggah.

## Schema dan API
Tabel scan_history: id bigint, user_id uuid (auth.uid), label_code, confidence 0.75–1, scanned_at UTC, created_at, photo_path, is_simulated (false).
Bucket scan-photos privat: user UUID/32 hex.png, maksimal 15 MiB, MIME image/png.
Data API melalui SDK: insert, select, filter label, delete. Tidak ada update pada versi ini. Foto diakses melalui Storage API dengan JWT pengguna, bukan public URL. Grant dan RLS menolak anon serta akses lintas akun. Jangan tambahkan policy publik lain pada tabel/bucket.

## Pengujian manual (belum dijalankan pada project cloud)
- Login akun A, analisis daun padi dengan confidence >= ambang efektif, lihat baris di Table Editor dan foto di Storage.
- Filter riwayat, buka foto, hapus dan periksa baris/foto terhapus.
- Login akun B, pastikan riwayat A tidak terlihat. Uji juga GET/DELETE langsung dengan JWT B terhadap ID dan path milik A: tidak ada data A yang boleh terbaca atau dihapus.
- Tanpa JWT, uji REST select/insert/delete dan unduhan Storage: harus ditolak.
- Prediksi nyata 28.4%: tidak masuk halaman diagnosis atau riwayat. Simulasi tidak boleh disimpan ke cloud.
- Matikan internet: inferensi tetap lokal, operasi cloud gagal dengan pesan riwayat gagal disimpan; tidak ada antrean offline. Jalankan tanpa dart-define untuk uji mode lokal.
- Uji ulang flutter analyze dan flutter test. Jalankan flutter pub get untuk memperbarui pubspec.lock.

## Batasan
Confidence >=75% adalah aturan awal, bukan bukti foto benar-benar daun padi. Model validator OOD belum dilatih; hasil salah dengan confidence tinggi masih mungkin. SDK menerima prediksi dari client, bukan inferensi yang diverifikasi server. CF, Sugeno dan input keparahan belum disimpan karena kontrak HistoryRepository menyimpan hasil CNN sebelum input lanjutan. Storage dan Postgres tidak berada dalam satu transaksi; kegagalan jaringan atau penghapusan akun dapat meninggalkan objek yatim. Administrator perlu membersihkan objek yatim lewat Storage API setelah memastikan tidak ada referensi. Hapus foto milik akun sebelum menghapus akun. Tidak ada deployment Supabase atau pengujian perangkat otomatis di commit ini.
