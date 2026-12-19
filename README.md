# SiUntung — Aplikasi Penjualan dan Keuangan UMKM

Aplikasi Android Flutter untuk pengelolaan penjualan, stok, kas, dan laporan UMKM.

## Fitur
- Login berbasis peran (kasir, pemilik, admin).
- Dashboard omzet, transaksi, pengeluaran, saldo kas, dan peringatan stok.
- Kasir, keranjang belanja, serta metode Tunai, QRIS, dan Transfer.
- Produk dengan harga modal/jual dan pencatatan stok masuk.
- Produk dengan stok 0 otomatis disembunyikan dari daftar kasir. Data produk tetap ada di menu Produk & Stok sehingga pemilik dapat memasukkan stok secara manual untuk mengaktifkannya kembali.
- Bukti transaksi yang tersimpan di riwayat penjualan.
- Cetak struk melalui dialog printer Android dan bagikan/simpan bukti dalam PDF.
- QRIS merchant: pemilik/admin dapat memasang gambar QRIS resmi dari galeri HP; kasir menampilkannya ketika pembayaran dipilih.
- Pencatatan pengeluaran dan ringkasan laporan.
- Database SQLite lokal; fungsi utama dapat digunakan offline.

## Akun demo
| Peran | Username | Password |
|---|---|---|
| Kasir | kasir01 | 123456 |
| Pemilik | pemilik01 | 123456 |
| Admin | admin | admin123 |

Ganti kredensial demo sebelum penggunaan nyata. Versi ini menyimpan password demo lokal dan belum dimaksudkan untuk deployment produksi multi-pengguna.

## Cara memasang QRIS merchant
1. Login menggunakan akun pemilik atau admin.
2. Buka Kasir dan mulai transaksi.
3. Pilih metode pembayaran QRIS.
4. Tekan Pasang gambar QRIS / Ganti gambar QRIS.
5. Pilih gambar QRIS resmi usaha dari galeri.
6. Pastikan kode QR terbaca dan kasir memeriksa pembayaran pada aplikasi merchant sebelum mengonfirmasi transaksi.

Aplikasi belum terhubung ke payment gateway atau bank. Konfirmasi pembayaran QRIS dilakukan manual oleh kasir setelah melihat dana masuk. Jangan menggunakan gambar QR contoh atau QR milik pihak lain.

## Bukti transaksi dan cetak struk
Setelah transaksi berhasil, layar bukti transaksi akan terbuka. Tekan Cetak Struk untuk memilih printer yang tersedia, atau Bagikan/Simpan Bukti PDF untuk menyimpan atau membagikan dokumen. Riwayat transaksi juga dapat dibuka dari menu Laporan.

## Build APK
Workflow GitHub Actions `.github/workflows/build-apk.yml` berjalan otomatis pada push ke `main` atau secara manual melalui Actions > Build SiUntung APK > Run workflow. APK release akan tersedia sebagai artifact `SiUntung-APK` setelah workflow berhasil.

## Catatan
- Stok 0 bukan tanggal kedaluwarsa produk. Versi ini mengimplementasikan status stok habis (out of stock), bukan pelacakan tanggal expired/ED.
- Sinkronisasi cloud, integrasi QRIS dinamis/payment gateway, ekspor Excel, dan backup/restore masih menjadi pengembangan lanjutan.
