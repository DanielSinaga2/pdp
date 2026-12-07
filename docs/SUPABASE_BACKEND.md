# Backend Supabase — PadiSehat (tanpa halaman login)

Aplikasi langsung membuka onboarding/beranda seperti mode lokal. Tidak ada halaman login, registrasi, ataupun logout. Supabase digunakan hanya untuk riwayat hasil CNN dan foto. Sesi anonim dibuat otomatis saat penyimpanan prediksi valid pertama kali; sesi sebelumnya digunakan kembali bila masih tersedia. Tidak perlu email atau password.

## Setup satu kali
1. Buat project Supabase khusus PadiSehat di https://supabase.com/dashboard (disarankan agar kebijakan aplikasi lain tidak terpengaruh).
2. Buka SQL Editor, jalankan seluruh isi `supabase/migrations/20261207000100_scan_history.sql` sekali jika belum pernah dipasang. Jika sudah dipasang, **jangan jalankan ulang**. Setelah tabel tersedia, jalankan juga `supabase/migrations/20261207000200_adjust_confidence_floor.sql` untuk mengizinkan ambang uji 50–100%. Migration kedua aman dijalankan ulang dan tidak menghapus data.
3. Buka Authentication > Sign In / Providers (atau pengaturan Auth), aktifkan **Allow anonymous sign-ins** dan pastikan pendaftaran pengguna baru diizinkan. Simpan perubahan. Tidak perlu Add user atau mengaktifkan login email khusus PadiSehat. Pada project yang juga dipakai aplikasi lain, audit semua policy untuk role authenticated terlebih dahulu; anonymous users juga memakai role tersebut. Jangan menonaktifkan CAPTCHA pada project bersama tanpa memeriksa dampaknya. Integrasi ini belum menyediakan CAPTCHA; untuk produksi, tambahkan CAPTCHA/Turnstile dan pembatasan penyalahgunaan sesuai dokumentasi.
4. Ambil Project URL dan publishable key dari Connect / Settings > API Keys. Jangan gunakan secret key atau service_role.
5. Dari root Flutter:

    flutter pub get
    flutter run --dart-define=SUPABASE_URL=https://PROJECT_REF.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_CONTOH

Tanpa kedua dart-define, flutter run tetap memakai Drift/SQLite. Jangan mengisi hanya salah satu. Mode lokal dan cloud terpisah; tidak ada migrasi atau sinkronisasi otomatis. Inferensi tetap on-device. Jika internet atau anonymous sign-in gagal, halaman hasil tetap tampil dengan peringatan gagal menyimpan riwayat. Cloud membutuhkan internet untuk operasi riwayat.

## Schema dan API
Tabel scan_history: id bigint, user_id uuid (auth.uid), label_code, confidence 0.50–1, scanned_at UTC, created_at, photo_path, is_simulated (false).
Bucket scan-photos privat: user UUID/32 hex.png, maksimal 15 MiB, MIME image/png.
Data API melalui SDK: insert, select, filter label, delete. Foto diakses melalui Storage API dengan JWT sesi, bukan public URL. Grant dan RLS menolak role anon (tanpa sesi) serta akses lintas identitas. Jangan tambahkan policy publik lain pada tabel/bucket. Foto dikonversi ke PNG tanpa EXIF. Beri tahu pengguna bahwa foto hasil analisis yang diterima di mode cloud diunggah.

## Pengujian manual (belum dijalankan pada project cloud)
- Buka aplikasi pada instalasi baru: tidak ada halaman login; riwayat awal kosong.
- Analisis daun padi dengan confidence >= ambang efektif. Periksa baris scan_history di Table Editor, foto di Storage, dan identitas anonim pada Authentication > Users.
- Tutup/buka aplikasi tanpa menghapus data aplikasi: riwayat tetap terlihat jika sesi masih tersedia.
- Filter riwayat, buka foto, hapus dan periksa baris/foto terhapus.
- Gunakan emulator/instalasi B yang berbeda: riwayat A tidak terlihat. Uji GET/DELETE dengan JWT B terhadap ID/path A; data A tidak boleh terbaca/dihapus.
- Tanpa JWT, uji REST select/insert/delete dan unduhan Storage: harus ditolak.
- Dengan ambang 60%, prediksi nyata 65% diterima; 55% ditolak dengan pesan confidence dan ambang. Dengan ambang 75%, 65% ditolak. Pengaturan lama di bawah 50% efektif menjadi 50%.
- Prediksi nyata 28.4%: tidak masuk halaman diagnosis atau riwayat. Simulasi tidak boleh disimpan ke cloud.
- Matikan internet atau nonaktifkan anonymous sign-ins untuk instalasi baru: inferensi tetap lokal, operasi cloud gagal dengan pesan riwayat gagal disimpan; tidak ada antrean offline.
- Jalankan flutter pub get, flutter analyze dan flutter test.

## Batasan
Sesi anonim bergantung pada data aplikasi. Jika data aplikasi dihapus, aplikasi diinstal ulang, sesi hilang, atau berganti perangkat, riwayat lama tidak otomatis dapat diakses kembali melalui aplikasi; data tetap tersimpan di Supabase. Sesi email lama yang masih tersimpan dipakai kembali tanpa meminta login, agar riwayat lama tidak hilang. Administrator masih dapat melihat riwayat dari dashboard.
Ambang default 75%, dapat diatur 50–100% di Pengaturan. Nilai 50% hanya batas eksperimen, bukan bukti foto benar-benar daun padi; ambang perlu dievaluasi dengan data validasi dan foto non-padi. Skor di bawah ambang efektif tidak disimpan. Model validator OOD belum dilatih; hasil salah dengan confidence tinggi masih mungkin. SDK menerima prediksi dari client, bukan inferensi yang diverifikasi server. CF, Sugeno dan input keparahan belum disimpan karena kontrak HistoryRepository menyimpan hasil CNN sebelum input lanjutan. Storage dan Postgres tidak berada dalam satu transaksi; kegagalan jaringan dapat meninggalkan objek yatim. Administrator perlu membersihkan objek yatim melalui Storage API setelah memastikan tidak ada referensi. Hapus foto milik identitas sebelum menghapus identitas. Jangan membersihkan user anonim aktif secara otomatis. Tidak ada deployment Supabase atau pengujian perangkat otomatis di commit ini.

Dokumentasi resmi: https://supabase.com/docs/guides/auth/auth-anonymous dan https://supabase.com/docs/reference/dart/auth-signinanonymously.
