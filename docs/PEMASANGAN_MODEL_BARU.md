# Pemasangan model hasil pelatihan baru

Aplikasi saat ini menerima satu foto RGB 224 × 224, float32 dengan nilai 0–255. Gunakan model_image.keras dari arsip hasil_paddy (3).zip agar alur scan offline tetap kompatibel. Model fusion memerlukan umur dan varietas; model metadata tidak menerima foto.

Dari root repository, gunakan Python 3.11 atau 3.12 dalam virtual environment:
```sh
python -m pip install tensorflow numpy pillow
python tools/pasang_model_paddy.py "hasil_paddy (3).zip"
flutter pub get
flutter analyze
flutter test
flutter run
```

Letakkan ZIP di root repository atau gunakan path absolut. Installer mengonversi FP32, memeriksa input/output, urutan kelas, dan kesetaraan Keras/TFLite pada 10 input sintetis sebelum mengganti aset. Tidak melakukan pelatihan ulang. Uji pada foto nyata dengan tools/prediksi_referensi.py setelah mengekstrak model Keras dan pemetaan dari ZIP. Jangan commit ZIP atau dataset. Commit aset baru setelah verifikasi.

Status: kode installer tersedia, tetapi bobot baru belum diunggah dan konversi belum dijalankan di lingkungan ChatGPT. Aset lama tetap digunakan hingga installer berhasil.

Hasil evaluasi dari perbandingan_model.csv dalam ZIP: akurasi model citra 62,9%, fusion 70,9%, metadata 33,3%, RF klasik 80,8% (model RF tidak disertakan sebagai bobot siap pakai).
