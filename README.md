<div align="center">

<img src="docs/assets/logo.png" width="128" alt="SnapCraft logo">

# SnapCraft

**Screenshots, screen recording, OCR, and scrolling capture, right from your Mac's notch.**

![macOS 15+](https://img.shields.io/badge/macOS-15%2B-0B1628?logo=apple)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
![Apple silicon](https://img.shields.io/badge/Apple%20silicon-arm64-FFB224)
![Offline](https://img.shields.io/badge/offline-100%25-2F5D62)
[![MIT License](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

[Features](#features) · [Installation](#installation) · [Shortcuts](#shortcuts) · [Editor](#editor) · [Development](#development)

<img src="docs/assets/editor.png" width="760" alt="SnapCraft editor showing an arrow, numbered steps, blur, and a solid redaction block">

</div>

SnapCraft replaces the built-in macOS screenshot and screen recording tools.
Every capture lands in a panel attached to the notch, ready to copy, edit, or
drag into another app. There are no accounts, no analytics, and no network access.

## Features

- **Screenshots:** capture an area, a window, or the full screen, with Retina support.
- **Notch panel:** captures stay available even if the app quits or crashes. On
  displays without a notch, the panel becomes a capsule below the menu bar.
- **Editor:** arrows, text, numbered steps, highlighter, crop, blur, and solid
  blocks for sensitive data.
- **Screen recording:** silent MP4 at 30 or 60 fps, with pause and resume from the notch.
- **OCR:** select an area and its text goes straight to the clipboard, fully offline.
- **Scrolling capture:** long pages are stitched into a single image automatically.
- **Two languages:** English and Indonesian. Follows the system by default; change it
  in Settings > General.
- **Safe files:** existing files are never overwritten.

<div align="center">
<img src="docs/assets/panel.png" width="460" alt="Capture panel with thumbnails and buttons to copy, save, edit, extract text, and delete">
<br><br>
<img src="docs/assets/toolbar.png" width="520" alt="Capture toolbar: Area, Window, Full screen, Scroll, Text, Record">
</div>

## Installation

You need an Apple silicon Mac running macOS 15 or later, Xcode 16 or later, and an
Apple Development certificate (free, via Xcode > Settings > Accounts).

```bash
./build.sh
open ~/Applications/SnapCraft.app
```

Once the app is open:

1. Grant access in **System Settings > Privacy & Security > Screen & System Audio
   Recording**, then reopen SnapCraft. Accessibility access is not required.
2. Turn off the built-in shortcuts in **System Settings > Keyboard > Keyboard
   Shortcuts > Screenshots** so they don't conflict.

## Shortcuts

| Keys | Action |
|---|---|
| ⇧⌘3 | Capture the full screen (the display under the pointer) |
| ⇧⌘4 | Capture an area; press Space to switch to window mode |
| ⇧⌘5 | Open the capture toolbar; Tab changes mode, S scroll, T text, R record |
| ⇧⌘6 | Copy text (OCR) from an area to the clipboard |
| ⇧⌘7 | Scrolling capture: select an area, scroll down, press again to finish |
| ⇧⌘5 while recording | Stop recording (pause is in the notch controls) |
| Esc | Cancel the selection |

All global shortcuts can be changed in Settings.

## Where captures are saved

| Type | Default folder |
|---|---|
| Screenshots | `~/Pictures/SnapCraft/` |
| Scrolling captures | `~/Pictures/SnapCraft/Scroll/` |
| Recordings | `~/Movies/SnapCraft/` |

File names contain the date and time. You can change the folders and the naming
format in Settings > Storage.

## Scrolling capture

Select only the part that moves, without any sidebar, then scroll down. If the
notch warns that you are scrolling too fast, scroll back a little
until the warning disappears.

## Capture panel

Click a thumbnail to preview it, or drag it into another app. Hold Option while
clicking Save to choose a different folder. **Edit** opens the editor,
and **Text** copies the text found in the image.

To use the panel from the keyboard, choose **Open Capture Panel** from the menu bar:

| Key | Action | Key | Action |
|---|---|---|---|
| ←/→ | Select a capture | ⌘T | Copy text |
| Return | Copy image | ⌫ | Delete |
| ⌘S | Save | ⌥⌫ | Clear all |
| ⌘E | Edit | Esc | Close |

## Editor

| Key | Tool | Key | Tool |
|---|---|---|---|
| V | Select | H | Highlighter |
| A | Arrow | N | Numbered step |
| L | Line | B | Blur |
| R | Rectangle | X | Redact (solid block) |
| O | Ellipse | C | Crop |
| T | Text | | |

Hold Shift while dragging for squares or 45-degree angles. Use ⌘Z and ⇧⌘Z to undo
and redo, ⌘C to copy, and ⌘S to save as a new capture. For sensitive data, use
**Redact**, because blur still leaves rough shapes visible.

## Development

| Command | Purpose |
|---|---|
| `./build.sh` | Test, build, and install to `~/Applications` |
| `swift test` | Run the tests only |
| `./scripts/bump-version.sh patch` | Bump the version in `VERSION` (`patch`, `minor`, or `major`) |
| `./scripts/make-dmg.sh` | Build a shareable DMG in `dist/` |
| `swift scripts/make-icon.swift` | Regenerate `Resources/AppIcon.icns` |

- `Sources/SnapCore`: UI-free logic, covered by unit tests.
- `Sources/SnapCraft`: the app (SwiftUI and AppKit).
- `Sources/COnnx`: bridge to ONNX Runtime.
- [docs/SPEC.md](docs/SPEC.md): requirements. [docs/PLAN.md](docs/PLAN.md): status and
  technical decisions. Both are in Indonesian.

## License and credits

SnapCraft is released under the [MIT License](LICENSE).

OCR uses PP-OCRv6 from RapidOCR (Apache 2.0) and ONNX Runtime (MIT). Their licenses
are in [Resources/OCR/Licenses](Resources/OCR/Licenses).
