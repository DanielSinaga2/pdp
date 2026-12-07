# Backend riwayat PadiSehat

FastAPI + PostgreSQL + SQLAlchemy. Backend hanya menyimpan hasil, bukan menjalankan CNN, CF atau Sugeno. Flutter tetap memakai LiteRT dan Drift SQLite saat offline. Foto tetap di penyimpanan lokal; server ini tidak menerima foto. Tidak ada login akun pada versi ini: setiap perangkat memperoleh token berbeda melalui admin server. Token disimpan sebagai hash di database.

## Jalankan (Docker Compose)

Dari root repository:

```sh
cd backend
cp .env.example .env
python -c "import secrets; print(secrets.token_hex(32))"
# Isi POSTGRES_PASSWORD pada .env dengan hasil perintah (jangan commit .env).
docker compose up -d --build
docker compose exec api python -m app.provision
```

Simpan token yang dicetak secara aman; ulangi provisioning untuk perangkat baru. Jangan gunakan satu token bersama semua pengguna, dan jangan memasukkan token ke source code. Data PostgreSQL tersimpan di named volume. Jangan memakai `docker compose down -v` jika ingin mempertahankan data.

Swagger: http://localhost:8000/docs. Pilih Authorize dan isi token. Health: http://localhost:8000/health. API hanya di-bind ke loopback host untuk pengembangan. Emulator Android biasanya memakai http://10.0.2.2:8000; konfigurasi izin HTTP hanya untuk debug bila diperlukan. Untuk perangkat fisik/produksi gunakan reverse proxy HTTPS yang dapat dijangkau, jangan membuka PostgreSQL ke internet. Terapkan batas ukuran request, rate limit, backup, dan kebijakan retensi. Token per perangkat bukan sistem akun; pemulihan token hilang memerlukan prosedur admin.

## Kontrak REST

Semua endpoint history memerlukan `Authorization: Bearer <token>`. ID scan adalah UUID yang dibuat sekali oleh klien dan disimpan persisten. Data dari perangkat lain tidak dapat dibaca atau dihapus.

| Method | Endpoint | Fungsi |
|---|---|---|
| GET | /health | Cek koneksi API/database |
| PUT | /v1/history/{scan_id} | Simpan/perbarui snapshot (idempotent dengan UUID sama) |
| GET | /v1/history | Daftar terbaru, filter label_code/is_simulated, limit/offset |
| GET | /v1/history/{scan_id} | Detail |
| DELETE | /v1/history/{scan_id} | Hapus milik perangkat (204 walau sudah tidak ada) |

Contoh (bash):

```sh
read -rs TOKEN
ID=$(python -c 'import uuid; print(uuid.uuid4())')
curl -X PUT "http://localhost:8000/v1/history/$ID" \
  -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" \
  -d '{"label_code":"blast","confidence":0.81,"scanned_at":"2026-12-07T10:00:00+07:00","is_simulated":false}'
curl "http://localhost:8000/v1/history?label_code=blast&is_simulated=false" \
  -H "Authorization: Bearer $TOKEN"
```

Payload awal mengikuti HistoryEntry di lib/features/history/domain/history_repository.dart: label_code = label.code; confidence 0..1; scanned_at ISO 8601 dengan zona waktu (gunakan toUtc().toIso8601String()); is_simulated tetap disimpan agar simulasi dapat difilter. Label yang didukung: bacterial_leaf_blight, blast, brown_spot, tungro, healthy. Bukan diagnosis agronomis terverifikasi.

Jika halaman analisis pakar sudah selesai, kirim PUT dengan UUID yang sama, seluruh field dasar, dan objek analysis opsional: severity_percent, hst, humidity_percent, temperature_c, rainfall_7d_mm, cf_score, cf_candidate, diagnosis_certain, urea_factor, kcl_factor, chemical_score, recommendations. Nilai belum dihitung tetap null; confidence CNN dan CF terpisah. PUT mengganti snapshot lengkap, sehingga payload harus mempertahankan data yang ingin disimpan. Server tidak menghitung ulang atau memvalidasi kebenaran agronomis.

## Integrasi Flutter (tahap berikutnya, belum diaktifkan otomatis)

1. Pertahankan DriftHistoryRepository dan penyimpanan foto lokal. Pengguna memilih mengaktifkan sinkronisasi dan memasukkan token per perangkat melalui penyimpanan aman (mis. secure storage, bukan SharedPreferences plaintext).
2. Migrasi database lokal dengan UUID persisten untuk tiap riwayat dan outbox perubahan (upsert/delete). Jangan memakai id integer lokal sebagai id global.
3. Saat scan sukses, simpan ke SQLite dan antrekan upload dalam satu transaksi; jalankan sync terpisah dengan timeout/backoff. Jangan blokir hasil CNN saat server gagal.
4. Kirim PUT ke API menggunakan UUID yang sama untuk retry. Serialisasikan antrean per UUID agar penghapusan tidak diikuti retry PUT lama. Simpan hasil CF/Sugeno saat pengguna menyelesaikan analisis; tidak perlu mengirim foto.
5. Sinkronisasi hapus melalui DELETE; hapus item antrean hanya setelah respons sukses. GET dapat digunakan untuk halaman riwayat server, tetapi daftar lokal tetap tersedia offline. Offset pagination cocok untuk daftar kecil; hasil dapat bergeser jika data berubah saat paging.
6. Terapkan pilihan nonaktifkan sinkronisasi dan penghapusan data server. Backend ini tidak otomatis mengunggah data dari aplikasi yang sekarang.

## Tes pengembangan

```sh
python -m venv .venv
source .venv/bin/activate
pip install -r requirements-dev.txt
pytest -q
```

Tes menggunakan SQLite sementara dan mencakup CRUD, retry, isolasi token, validasi, filter dan pagination. Uji PostgreSQL dan Flutter di perangkat masih diperlukan sebelum produksi. Skema awal dibuat otomatis dengan create_all; gunakan migrasi Alembic untuk perubahan skema berikutnya. Untuk deployment publik, tambahkan manajemen akun/token (termasuk revoke/rotasi), kontrol kuota, observabilitas dan TLS. Tidak ada endpoint registrasi anonim.
