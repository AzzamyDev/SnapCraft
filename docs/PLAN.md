# Rencana

## Struktur
- `Sources/SnapCore`: logika tanpa UI, bisa dites.
- `Sources/SnapCraft`: app (AppKit + SwiftUI).
- `Tests/SnapCoreTests`: unit test.
- `mockup/`: acuan tata letak.

## Status
| Bagian | Status |
|---|---|
| Geometri seleksi dan multi-monitor | Selesai, ada test |
| Nama file, subfolder, nama bentrok | Selesai, ada test |
| Simpan dengan folder cadangan | Selesai, ada test |
| Isi panel (tahan crash) dan pembersihan ke Trash | Selesai, ada test |
| Deteksi pintasan bawaan macOS | Selesai, ada test |
| Fase 0: kompilasi dan test | Selesai, tanpa perbaikan |
| Fase 1: menu bar, izin, hotkey, panduan, overlay, screenshot | Selesai, dikonfirmasi user |
| Fase 2: folder simpan dan panel notch | Selesai, dikonfirmasi user |
| Fase 3: editor anotasi dan sensor | Selesai, dikonfirmasi user |
| Fase 4: rekam layar | Selesai, dikonfirmasi user |
| Fase 5: OCR | Selesai, dikonfirmasi user |
| Penyambung scroll (`Stitcher`) | Selesai, ada test |
| Fase 6: scrolling capture | Selesai, dikonfirmasi user |
| Pilihan bahasa Indonesia dan Inggris | Selesai, dikonfirmasi user |

## Fase
0. Jalankan `./build.sh`, perbaiki error kompilasi, semua test lolos.
1. Izin, hotkey, panduan pintasan bawaan, overlay seleksi, screenshot.
2. Folder simpan (UI Settings) dan panel notch.
3. Editor anotasi dan sensor.
4. Rekam layar.
5. OCR.
6. Scrolling capture.

## Keputusan Fase 1
- ⇧⌘4 membuka seleksi tanpa toolbar; ⇧⌘5 dengan toolbar.
- ⇧⌘3 mengambil layar tempat kursor berada, bukan semua layar.
- Settings hanya menampilkan pintasan untuk fitur yang sudah ada. Aksi baru
  cukup ditambah di `HotKeyAction`.
- Tanpa subfolder tanggal secara default (permintaan user); mockup 6 masih
  menampilkan "Per bulan", abaikan bagian itu.
- Suara capture memakai file suara screenshot bawaan macOS (`ShutterSound`).

## Keputusan Fase 2
- Panel muncul di layar tempat capture dilakukan.
- Tombol Simpan berubah menjadi "Tersimpan" (klik = tampilkan di Finder).
  Option selalu memilih folder lain.
- Konfirmasi hapus ada di dalam panel, bukan alert, supaya fokus tidak direbut.
- Hasil yang belum disimpan masuk Trash saat dihapus, tidak langsung musnah.
- Batas waktu berhenti selama kursor di panel, dan hanya berlaku jika file
  di folder user benar-benar ada.
- Gambar tanpa catatan di `index.json` dipulihkan sebagai "Dipulihkan".
- Settings hanya menampilkan folder untuk fitur yang sudah ada.
- Animasi panel memakai `.animation(value:)`. `withAnimation` membuat transisi
  macet jika pilihan berubah di frame yang sama.

## Keputusan Fase 3
- Menyimpan dari editor selalu membuat hasil dan file baru, juga saat simpan
  otomatis mati. Versi asli tidak ditimpa; panel mengingatkan jika ada sensor.
- Preview dan ekspor memakai `EditorRenderer` yang sama. Ekspor adalah bitmap
  baru tanpa layer atau metadata asli.
- Blur = rata-rata blok minimal 20 pt, lalu diperhalus. Bentuk kasar masih
  tersisa, jadi untuk data rahasia UI menyarankan Tutup (blok solid).
- Anotasi tidak bisa diedit lagi setelah disimpan (sengaja, demi sensor).
- Warna custom memakai color picker sistem; satu kali geser = satu langkah undo.
- Panah lurus; mockup 4 menampilkan panah melengkung.

## Keputusan Fase 4
- Rekam adalah sakelar di toolbar ⇧⌘5: pilihan area, window, atau layar
  berikutnya direkam. Selama merekam, ⇧⌘5 atau klik durasi di menu bar = stop.
- Rekaman ditulis langsung ke `Application Support/SnapCraft/Panel`, jadi pulih
  setelah crash (diuji dengan SIGKILL). File yang tidak bisa diputar diganti
  nama menjadi `rusak-*.mp4`, tidak dihapus.
- Panjang minimal 1 detik; rekaman satu frame berdurasi 0 tidak bisa diputar.
- H.264, atau HEVC jika lebih besar dari 4096 x 2304. Lebar dan tinggi genap.
- Kontrol rekaman (durasi, Jeda/Lanjut, Berhenti) menempel di notch dan tidak
  ikut terekam. Panel hasil disembunyikan selama merekam. SCRecordingOutput tidak punya jeda: tiap jeda menutup satu file,
  lalu `VideoJoiner` menyambungnya tanpa encode ulang. Bagian asli dihapus hanya
  setelah hasil gabungan tercatat; jika gagal, bagiannya disimpan terpisah.
- Quit saat merekam menyelesaikan rekaman dan salinannya dulu.

## Keputusan Fase 5
- Teks adalah sakelar di toolbar (tombol T), sama seperti Rekam. ⇧⌘6 langsung
  memilih area. Tombol Teks di panel membaca screenshot yang sudah ada.
- Teks hanya masuk clipboard, tidak ke panel. Jika tidak ada teks, clipboard
  tidak diubah. Hasilnya diberitahukan di notch; panel hasil mengalah sebentar.
- Panel terbuka dilebarkan dari 440 ke 490 pt supaya tombol Teks muat.
- Mesin OCR: PP-OCRv6 small (det + rec, 31 MB) lewat ONNX Runtime 1.32 (48 MB),
  semuanya di `Resources/OCR`. Vision akurat dilepas: persiapan pertamanya 27
  detik, kadang gagal (E5RT kode 13) atau menggantung. GLM-OCR juga diuji:
  akurat, tetapi 12 detik per area dan 2,5 GB RAM.
- OCR berjalan di proses bantu (`SnapCraft --ocr`), karena ONNX Runtime menahan
  sampai 2 GB setelah dipakai. Batas waktunya 30 detik.
- `COnnx` memuat library dengan dlopen. Jika mesin ini gagal, OCR memakai Vision
  mode cepat, yang tidak butuh persiapan.
- Teks miring dan tegak tidak didukung; teks di layar hampir selalu datar.

## Keputusan Fase 6
- Default ditukar atas permintaan user: ⇧⌘6 = teks, ⇧⌘7 = scrolling capture.
- Scroll adalah sakelar di toolbar (tombol S). ⇧⌘7 lagi atau centang di notch =
  selesai. Selama scroll, pintasan capture lain ditolak dengan bunyi beep.
- Tiap baris diringkas menjadi 48 rata-rata abu-abu, lalu dicari pergeseran yang
  cocok. Baris polos tidak dihitung; 4% tepi kanan diabaikan karena scrollbar.
  Satu frame 2000 x 1800 px butuh sekitar 6 ms di build release.
- Baris dan kolom yang diam (header, footer, sidebar) tidak ikut dicocokkan.
  Header dan footer hanya muncul sekali; sidebar berulang di tiap sambungan.
- Hanya ke bawah. Scroll ke atas tidak menambah apa pun.
- Terlalu cepat: peringatan di notch, bisa dilanjutkan dengan scroll balik. Jika
  tidak, bagian yang tersambung tetap disimpan dengan pesan di panel.
- Batas 400 MB atau 60.000 baris, lalu selesai otomatis dengan pesan.
- Warna hasil Display P3. Gambar tinggi (rasio di atas 2,5) digeser di preview dan
  editor; OCR membacanya per ubin 2400 px.
- Beberapa proses yang memakai ScreenCaptureKit bersamaan saling memutus stream,
  jadi test yang memakai layar harus berurutan dan dalam build release.

## Keputusan bahasa
- Teks ditulis dalam bahasa Indonesia di kode dan dibungkus `L("…")`; teks itu juga
  kunci terjemahannya di `SnapCore/English.swift`. Test gagal jika ada `L("…")`
  yang belum diterjemahkan.
- Default mengikuti macOS: Indonesia jika bahasa utamanya Indonesia, selain itu Inggris.
- Label hasil disimpan dalam bahasa Indonesia dan diterjemahkan saat ditampilkan
  (`L(stored:)`), jadi hasil lama ikut berganti bahasa.
- Pesan error dan dialog milik macOS tetap mengikuti bahasa sistem.

## Catatan teknis
- Versi ada di file `VERSION`; nomor build = jumlah commit git. `build.sh` menulis
  keduanya ke Info.plist, dan nama DMG mengikuti versinya.
- Isi notch dan overlay seleksi ditaruh di Space sendiri (`NotchSpace`), karena
  `.canJoinAllSpaces` ikut terseret saat Space digeser. Levelnya 1, di bawah
  layar kunci. Fungsinya tidak didokumentasikan Apple; ada cadangannya.
- Koordinat: view overlay dibuat `isFlipped`, sehingga kotak seleksi lokal bisa
  langsung dipakai sebagai `SCStreamConfiguration.sourceRect`.
- Hotkey global: Carbon `RegisterEventHotKey`, tanpa izin Accessibility.
- Status pintasan bawaan: baca `AppleSymbolicHotKeys` dari domain
  `com.apple.symbolichotkeys`, lalu `SystemShortcuts.builtInStillEnabled`.
- Panel notch: override `constrainFrameRect`, karena macOS menggeser window
  yang menutupi menu bar.
- Urutan simpan: `ShotLibrary.add` dulu, baru `FileStore.save`, lalu `markSaved`.

## Risiko
- Izin Screen Recording: ada laporan popup tidak muncul di macOS 27.3 beta 2.
  Sediakan panduan manual.
- Scrolling capture: video besar di dalam halaman atau halaman yang polos sepanjang
  satu layar bisa memutus sambungan.
