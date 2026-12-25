<div align="center">

<img src="docs/assets/logo.png" width="128" alt="Logo SnapCraft">

# SnapCraft

**Screenshot, rekam layar, OCR, dan scrolling capture dari notch Mac Anda.**

![macOS 15+](https://img.shields.io/badge/macOS-15%2B-0B1628?logo=apple)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
![Apple silicon](https://img.shields.io/badge/Apple%20silicon-arm64-FFB224)
![Offline](https://img.shields.io/badge/offline-100%25-2F5D62)
[![Lisensi MIT](https://img.shields.io/badge/lisensi-MIT-blue)](LICENSE)

[Fitur](#fitur) · [Instalasi](#instalasi) · [Hotkey](#hotkey) · [Editor](#editor) · [Pengembangan](#pengembangan)

<img src="docs/assets/editor.png" width="760" alt="Editor SnapCraft dengan panah, nomor langkah, blur, dan blok penutup">

</div>

SnapCraft menggantikan screenshot dan rekam layar bawaan macOS. Semua hasil
berkumpul di panel yang menempel di notch, siap disalin, diedit, atau diseret ke
app lain. App ini tidak memakai akun, analytics, atau akses jaringan.

## Fitur

- **Screenshot:** area, window, atau layar penuh, dengan dukungan Retina.
- **Panel di notch:** hasil tetap ada walau app ditutup atau crash. Di layar tanpa
  notch, panel menjadi kapsul di bawah menu bar.
- **Editor:** panah, teks, nomor langkah, stabilo, crop, blur, dan blok penutup
  untuk data rahasia.
- **Rekam layar:** MP4 30 atau 60 fps tanpa suara, bisa dijeda dari notch.
- **OCR:** pilih area dan teksnya langsung masuk clipboard, tanpa internet.
- **Scrolling capture:** halaman panjang disambung otomatis menjadi satu gambar.
- **File aman:** file yang sudah ada tidak pernah ditimpa.

<div align="center">
<img src="docs/assets/panel.png" width="460" alt="Panel hasil dengan thumbnail dan tombol Salin, Simpan, Edit, Teks, dan Hapus">
<br><br>
<img src="docs/assets/toolbar.png" width="520" alt="Toolbar capture: Area, Window, Layar penuh, Scroll, Teks, Rekam">
</div>

## Instalasi

Butuh Mac Apple silicon dengan macOS 15+, Xcode 16 atau lebih baru, dan sertifikat
Apple Development (gratis, lewat Xcode > Settings > Accounts).

```bash
./build.sh
open ~/Applications/SnapCraft.app
```

Setelah app terbuka:

1. Beri izin di **System Settings > Privacy & Security > Screen & System Audio
   Recording**, lalu buka ulang SnapCraft. Izin Accessibility tidak diperlukan.
2. Matikan pintasan bawaan di **System Settings > Keyboard > Keyboard Shortcuts >
   Screenshots** supaya tidak bentrok.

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

Semuanya bisa diubah di Settings.

## Lokasi hasil

| Jenis | Folder default |
|---|---|
| Screenshot | `~/Pictures/SnapCraft/` |
| Scrolling capture | `~/Pictures/SnapCraft/Scroll/` |
| Rekaman | `~/Movies/SnapCraft/` |

Nama file berisi tanggal dan jam. Folder dan format nama bisa diubah di
Settings > Penyimpanan.

## Scrolling capture

Pilih hanya bagian yang bergerak, tanpa sidebar, lalu scroll ke bawah. Jika notch
menampilkan "Terlalu cepat", scroll balik sedikit sampai peringatannya hilang.

## Panel hasil

Klik thumbnail untuk preview, seret untuk menyalin ke app lain. Tahan Option
saat menekan Simpan untuk memilih folder lain. **Edit** membuka editor,
**Teks** menyalin tulisan di dalam gambar.

Pilih **Buka Panel Hasil** dari menu untuk memakai keyboard:

| Tombol | Fungsi | Tombol | Fungsi |
|---|---|---|---|
| ←/→ | Pilih hasil | ⌘T | Salin teks |
| Return | Salin gambar | ⌫ | Hapus |
| ⌘S | Simpan | ⌥⌫ | Bersihkan semua |
| ⌘E | Edit | Esc | Tutup |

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

## Pengembangan

| Perintah | Fungsi |
|---|---|
| `./build.sh` | Test, build, dan pasang ke `~/Applications` |
| `swift test` | Test saja |
| `swift scripts/make-icon.swift` | Buat ulang `Resources/AppIcon.icns` |

- `Sources/SnapCore`: logika tanpa UI, dengan unit test.
- `Sources/SnapCraft`: app (SwiftUI dan AppKit).
- `Sources/COnnx`: penghubung ke ONNX Runtime.
- [docs/SPEC.md](docs/SPEC.md): kebutuhan. [docs/PLAN.md](docs/PLAN.md): status dan keputusan teknis.

## Lisensi dan kredit

SnapCraft memakai [lisensi MIT](LICENSE).

OCR memakai PP-OCRv6 dari RapidOCR (Apache 2.0) dan ONNX Runtime (MIT). Lisensinya
ada di [Resources/OCR/Licenses](Resources/OCR/Licenses).
