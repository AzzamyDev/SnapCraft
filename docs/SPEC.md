Buat aplikasi macOS native bernama "SnapCraft" (nama sementara): pengganti
screenshot dan rekam layar bawaan macOS, untuk pemakaian pribadi. Desain dan
nama harus orisinal, jangan meniru app lain.

## STACK (WAJIB)
- Swift 6 + SwiftUI, AppKit untuk overlay, panel, dan menu bar.
- JANGAN pakai Rust, egui, Electron, Tauri, atau web view.
- Swift Package (Package.swift, bisa dibuka di Xcode), minimum macOS 15,
  Apple silicon. Bundle .app dibuat oleh build.sh.
- Hanya framework Apple: ScreenCaptureKit, Vision, Core Image, AVFoundation.
- Tanpa server, akun, analytics, atau akses jaringan. Tanpa App Sandbox.

## FITUR MVP

1. Menu bar app
   - Tanpa ikon Dock. Menu berisi semua mode capture, buka folder, Settings, dan Quit.
   - Opsi buka otomatis saat login.
   - Bahasa tampilan: ikuti sistem (default), Indonesia, atau Inggris.

2. Pengganti screenshot bawaan macOS
   - Default hotkey, semuanya bisa diubah di Settings:
     ⇧⌘3 layar penuh
     ⇧⌘4 area; tekan Space untuk pindah ke mode window
     ⇧⌘5 toolbar capture dan rekam
     ⇧⌘6 ambil teks (OCR)
     ⇧⌘7 scrolling capture
   - App tidak boleh mengubah pintasan sistem diam-diam. Saat pertama dibuka,
     pandu user mematikannya di System Settings > Keyboard >
     Keyboard Shortcuts > Screenshots, dan sediakan tombol ke sana.

3. Screenshot
   - Mode: area, window, layar penuh. Dukung multi-monitor dan Retina.
   - Overlay seleksi menampilkan ukuran piksel; Esc untuk batal.
   - Toolbar bawah: Area, Window, Layar penuh, Scroll, Teks, Rekam.
   - Output PNG.
   - Ada suara saat gambar berhasil diambil.

4. Panel hasil di notch
   - Semua hasil (screenshot, scroll, rekaman) muncul di sini, bukan di
     pojok layar.
   - Menempel di notch. Di layar tanpa notch jadi kapsul di tengah atas,
     tepat di bawah menu bar.
   - Tiga status: tersembunyi (kosong), ringkas (thumbnail + jumlah), dan
     terbuka (maksimal 3 thumbnail terlihat, sisanya bisa digeser).
   - Setelah capture panel langsung terbuka. Sediakan opsi "ringkas dulu,
     terbuka saat kursor diarahkan ke notch".
   - Menetap sampai dihapus. Opsi lain: 1 jam atau 10 detik.
   - Batas waktu hanya menutup tampilan. Hasil yang belum disimpan tidak
     boleh ikut hilang.
   - Tetap ada saat pindah app, Space, atau fullscreen, dan pulih setelah
     app dibuka ulang.
   - Tombol ✕ di samping Ciutkan menutup panel tanpa menghapus isinya; panel
     muncul lagi saat ada hasil baru atau lewat menu Buka Panel Hasil.
   - Aksi: Salin, Simpan, Edit, Teks (OCR), Hapus. Untuk rekaman, ganti Edit
     dan Teks dengan Putar. Thumbnail bisa di-drag ke app lain.
   - Bersihkan mengosongkan panel sekaligus: file tersimpan tetap ada, yang
     belum disimpan masuk Trash.
   - Klik thumbnail (atau Spasi) menampilkan preview besar; klik lagi, Esc,
     atau klik di luar menutupnya.
   - Pakai NSPanel non-activating, jangan merebut fokus app yang aktif.
   - Deteksi notch lewat safeAreaInsets dan auxiliaryTopLeftArea /
     auxiliaryTopRightArea di NSScreen, jangan hardcode ukuran.
   - Tidak ada konten penting di belakang area fisik notch.

5. Editor anotasi
   - Pilih, panah, garis, kotak, elips, teks, stabilo, nomor langkah, crop.
   - Blur dan blok solid untuk data sensitif.
   - Objek bisa dipilih, digeser, diubah warna dan tebalnya; undo/redo lengkap.
   - Hasil ekspor harus flatten: data yang disensor tidak boleh tersisa di
     file, metadata, atau thumbnail.

6. Rekam layar
   - Mode: area, window, layar penuh. Output MP4, 30/60 fps, kursor on/off.
   - Kontrol mulai, stop, dan durasi di menu bar.
   - Kontrol di notch selama merekam (kapsul di layar tanpa notch): durasi, Jeda/Lanjut, Berhenti.
   - Tanpa audio dan webcam di versi ini.

7. OCR
   - Pakai PP-OCRv6 (RapidOCR) lewat ONNX Runtime, offline. Pilih area, teks langsung masuk clipboard.
   - Prioritaskan Indonesia dan Inggris. Vision mode cepat jadi cadangan.

8. Scrolling capture
   - User memilih area lalu scroll manual; app menggabungkan frame otomatis.
   - Tangani header sticky, frame duplikat, dan scroll terlalu cepat.
   - Jika gagal menyambung, beri peringatan dan simpan bagian yang berhasil.

9. Manajemen folder simpan
   - Folder terpisah, dibuat otomatis jika belum ada. Default:
     Screenshot        ~/Pictures/SnapCraft
     Rekaman           ~/Movies/SnapCraft
     Scrolling capture ~/Pictures/SnapCraft/Scroll
   - Ganti folder lewat NSOpenPanel; tombol "Buka" menampilkan di Finder.
   - Simpan lokasi sebagai bookmark data supaya tetap dikenali walau folder
     dipindah atau diganti nama.
   - Simpan otomatis on/off, default on. Jika off, hasil menunggu di panel
     notch sampai user menekan Simpan.
   - Hasil yang belum disimpan ditaruh di Application Support, bukan folder
     temp, supaya aman saat app ditutup atau crash.
   - Tombol Simpan di panel: klik = folder default, tahan Option = pilih
     folder lain.
   - Subfolder: tidak ada (default), per bulan, per hari, atau per aplikasi.
     Tanggal cukup di nama file.
   - Nama file: tanggal dan jam (default), aplikasi dan tanggal, atau nomor
     urut. Tampilkan contoh hasil di Settings.
   - Jika nama sudah ada, tambahkan angka. Jangan pernah menimpa file.
   - Jika folder hilang, SSD dilepas, disk penuh, atau izin ditolak: simpan
     ke folder default dan beri tahu user. Jika itu juga gagal, tahan hasil
     di panel. Hasil capture tidak boleh hilang.
   - Pembersihan otomatis: tidak pernah (default), 30 hari, atau 90 hari.
     Hanya untuk file buatan app ini dan selalu ke Trash.
   - Tombol Hapus: jika file sudah tersimpan, tanya apakah hanya hilang dari
     panel atau file ikut dipindah ke Trash.

## ARAH VISUAL
- Panel notch hitam solid menyatu dengan notch, sudut bawah membulat.
  Ukuran acuan: terbuka 490 x 172 pt, ringkas 300 x 36 pt.
- Aksen #FFB224 untuk seleksi dan aksi utama. Teks di atas aksen #17191C.
- Tombol sekunder di panel gelap #26282C. Warna Settings: hijau tua #2F5D62.
- Settings mengikuti mode terang/gelap sistem.
- Font sistem (SF Pro) dan SF Symbols.
- Animasi buka/ciut sekitar 0,3 detik; hormati Reduce Motion.
- Semua tombol punya label VoiceOver dan bisa dipakai lewat keyboard.
- Jika ada gambar di folder ./mockup, jadikan acuan tata letak.

## ATURAN TEKNIS
- Screenshot: SCScreenshotManager. Rekaman: SCStream + SCRecordingOutput.
- Jangan pakai API lama CGWindowListCreateImage.
- UI milik app sendiri tidak boleh ikut tertangkap.
- Izin Screen Recording: cek status, lalu minta izin. Jika popup sistem tidak
  muncul, tampilkan panduan dan tombol ke System Settings.
- Pakai signing identity tetap (Apple Development), bukan ad-hoc, supaya izin
  tidak reset setiap build.
- Pisahkan modul: Capture, Recording, NotchPanel, Editor, Stitching, OCR,
  Storage, Settings.
- Logika inti tidak bergantung pada UI supaya bisa dites.
- Error ditampilkan jelas ke user, tidak boleh gagal diam-diam.

## CARA KERJA
Rencana ada di docs/PLAN.md. Kerjakan fase satu per satu:
  Fase 1: menu bar, izin, hotkey, panduan pintasan bawaan, screenshot
  Fase 2: folder simpan dan panel notch
  Fase 3: editor anotasi dan sensor
  Fase 4: rekam layar
  Fase 5: OCR
  Fase 6: scrolling capture
Tombol untuk fitur yang belum dibuat disembunyikan, jangan tampil mati.
Di akhir tiap fase: build dan test harus lolos lewat ./build.sh, lalu beri
daftar cek manual dan berhenti menunggu konfirmasi saya.
Jika ragu soal API, cek dokumentasi Apple terbaru, jangan menebak.

## SELESAI JIKA
- Build tanpa error dan semua test lolos.
- Ada unit test untuk: konversi koordinat multi-monitor, stitching, undo/redo,
  flatten sensor, penamaan file, nama bentrok, folder yang hilang, dan
  pemulihan isi panel setelah app dibuka ulang.
- Sudah dicek manual di layar dengan notch dan tanpa notch.
- README berisi cara build, izin yang diperlukan, dan daftar hotkey.

