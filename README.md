# SnapCraft

Screenshot dan rekam layar untuk macOS 15+, Apple silicon.

    ./build.sh
    open ~/Applications/SnapCraft.app

Butuh Xcode 16 atau lebih baru dan sertifikat Apple Development (gratis, lewat
Xcode > Settings > Accounts). Status fitur ada di `docs/PLAN.md`.

## Izin

Screen Recording: System Settings > Privacy & Security > Screen & System Audio
Recording. Buka ulang SnapCraft setelah izin diberikan. Izin Accessibility
tidak diperlukan.

## Hotkey

| Tombol | Fungsi |
|---|---|
| ⇧⌘3 | Layar penuh (layar tempat kursor berada) |
| ⇧⌘4 | Area; Spasi untuk pindah ke window |
| ⇧⌘5 | Toolbar capture dan rekam; Tab ganti mode, S scroll, T teks, R rekam |
| ⇧⌘6 | Ambil teks (OCR) dari area ke clipboard, tanpa internet |
| ⇧⌘7 | Scrolling capture: pilih area, scroll ke bawah, tekan lagi untuk selesai |
| ⇧⌘5 saat merekam | Hentikan rekaman (jeda ada di kontrol notch) |
| Esc | Batal |

Semuanya bisa diubah di Settings. Matikan dulu pintasan bawaan di System
Settings > Keyboard > Keyboard Shortcuts > Screenshots.

Hasil disimpan di `~/Pictures/SnapCraft/`, dengan tanggal dan jam di nama file.
Rekaman (MP4 tanpa suara) disimpan di `~/Movies/SnapCraft/`.
Scrolling capture disimpan di `~/Pictures/SnapCraft/Scroll/`.
Folder dan format nama bisa diubah di Settings > Penyimpanan.

## Scrolling capture

Pilih hanya bagian yang bergerak, tanpa sidebar, lalu scroll ke bawah. Jika notch
menampilkan "Terlalu cepat", scroll balik sedikit sampai peringatannya hilang.

## Panel hasil

Klik thumbnail untuk preview, seret untuk menyalin ke app lain. Tahan Option
saat menekan Simpan untuk memilih folder lain. **Edit** membuka editor, **Teks** menyalin tulisan di dalam gambar. Dari menu, **Buka Panel Hasil**
mengaktifkan keyboard: ←/→ pilih, Return salin, ⌘S simpan, ⌘E edit, ⌘T teks, ⌫ hapus, ⌥⌫ bersihkan semua, Esc tutup.

## Editor

| Tombol | Alat | Tombol | Alat |
|---|---|---|---|
| V | Pilih | H | Stabilo |
| A | Panah | N | Nomor |
| L | Garis | B | Blur |
| R | Kotak | X | Tutup (blok solid) |
| O | Elips | C | Potong |
| T | Teks | | |

Shift saat menyeret: persegi atau sudut 45 derajat. ⌘Z dan ⇧⌘Z untuk urungkan
dan ulangi, ⌘C salin, ⌘S simpan sebagai hasil baru. Untuk data rahasia pakai
**Tutup**, karena blur masih menyisakan bentuk kasar.

OCR memakai PP-OCRv6 dari RapidOCR (Apache 2.0) dan ONNX Runtime (MIT), semuanya
di `Resources/OCR` beserta lisensinya.

Ikon app dibuat oleh `swift scripts/make-icon.swift` ke `Resources/AppIcon.icns`.
