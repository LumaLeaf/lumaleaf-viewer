<p align="center"><img src="assets/viewer.png" width="72" height="72" alt="LumaLeaf Viewer"></p>

<h1 align="center">LumaLeaf Viewer</h1>
<p align="center"><em>Minimal by design. Fast by nature.</em></p>
<p align="center">A calm local image viewer and light editor for Windows, built with Flutter and the Quirewise Image SDK.</p>
<p align="center"><a href="https://github.com/LumaLeaf/lumaleaf-viewer/actions/workflows/ci.yml"><img src="https://github.com/LumaLeaf/lumaleaf-viewer/actions/workflows/ci.yml/badge.svg?branch=main" alt="CI status"></a></p>
<p align="center"><a href="README.zh-CN.md">简体中文</a> · <a href="docs/DESIGN.md">Design</a> · <a href="DEVELOPMENT.md">Build</a> · <a href="PRIVACY.md">Privacy</a></p>

## Download LumaLeaf Viewer 0.1.5

**[Windows x64 installer](https://github.com/LumaLeaf/lumaleaf-viewer/releases/download/v0.1.5/LumaLeaf-Viewer-v0.1.5-windows-x64-setup.exe)** · [Portable ZIP](https://github.com/LumaLeaf/lumaleaf-viewer/releases/download/v0.1.5/LumaLeaf-Viewer-v0.1.5-windows-x64-portable.zip) · [Release notes and checksums](https://github.com/LumaLeaf/lumaleaf-viewer/releases/tag/v0.1.5)

The installer runs without administrator rights. It offers Start menu access, an optional desktop shortcut and optional **Open with** entries. For portable use, extract the entire ZIP to a new folder and run `lumaleaf_viewer.exe`. The interface is in Simplified Chinese. The binaries are unsigned and Windows may display a warning. Updates are manual.

![LumaLeaf Viewer showing the strelitzia demo image in a single unobstructed canvas](docs/images/viewer-light.png)

LumaLeaf Viewer is part of the open-source LumaLeaf family. It follows the visual system and quiet desktop shell of [LumaLeaf Reader](https://github.com/LumaLeaf/lumaleaf-reader), while doing one job for images: show them clearly, apply precise whole-canvas edits only when asked, and keep the original file untouched.

## New in 0.1.5

- Use **Edit → 精细旋转** to straighten an 8-bit image against a grid. Non-right angles resample onto an expanded canvas with transparent corners. Supported 16-bit still PNGs keep their original sample precision through quarter turns, cropping, undo and PNG export. Previews use 8-bit channels.
- Under **More → PNG 元数据**, review PNG information and save a copy without EXIF, text and time chunks. Pixel-only copies also remove colour profiles, which can change appearance. Edited PNGs can retain resolution, matching colour information and optionally text and time. Viewer does not apply ICC conversion.
- Export the current animation frame or TIFF page as PNG. Convert supported animations to APNG or combine equal-size stills, preview the result and set timing and play count. These exports use 8-bit RGBA. APNG is limited to 512 frames and 96 MiB of uncompressed frame data.
- The browsing worker uses owned rasters from Quirewise Image SDK 0.5.0 and releases them after copying pixels into the display message.

## One canvas, nothing else between you and the picture

The redesigned Viewer has **no home page, recent-file list, tabs, or permanent sidebar**. Opening a file goes straight to its decoded picture. The top bar keeps the file name, open, temporary view rotation, edit entry, and the overflow menu; the compact footer carries the image facts and zoom controls. The footer can stay pinned or reveal itself near the bottom edge. A thumbnail strip is lazy and appears only when you ask for it.

- **Arrive fast, then look around.** A single local image begins decoding immediately. Only after its first frame is committed does Viewer ask the local directory for neighbours, so a slow or unavailable folder never delays the picture. Names sort naturally and case-insensitively. Explicitly selected files keep exactly that selection and order.
- **A view scale that means the same thing on every monitor.** Fit uses the available window without blowing up small images. Actual 100% maps one source pixel to one **physical** display pixel, including at Windows scaling factors. Zoom runs from 2% to 3200%; the wheel zooms around the pointer. When enlarged, drag with the left mouse button; `Space` + drag or the middle button are always-available alternatives. Double-click toggles fit and 100% around the pointer.
- **Navigate without stealing the canvas.** Left/right edge chevrons appear on hover, fade while the pointer rests, and can be clicked across the whole edge strip. The mouse back/forward side buttons work too. Arrow keys and `Home`/`End` work while the canvas has focus. A drag that starts in an edge strip pans or is ignored at fit; it never flips the image. Broken intermediate files are skipped with a notice; a failed final target keeps the old picture and reports what could not be opened.
- **Calm chrome.** `L` switches light/dark appearance; `A` chooses a pinned or auto-hiding footer; `B` cycles a transparent image's checker/white/black backdrop. `R` rotates the view 90° clockwise for inspection only and never writes the file. `F11` enters the Viewer's in-app focus mode (not an OS-exclusive fullscreen mode). `Esc` unwinds one layer at a time: overlays first, then focus/edit, then returns a zoomed viewing canvas to fit. `F1` opens the shortcut sheet.
- **Edit only on purpose.** `E` or the top-bar “编辑” button enters edit mode; ordinary browsing never opens a native edit project. A second toolbar appears only there and exposes the operations the SDK really performs: quarter turns and fine rotation, crop by the rectangle or its eight handles, rational nearest-neighbour resize, grayscale on the chosen instance, duplicating an instance to the right with a shared resource, undo, and an original-image comparison. `C` enters crop, `Enter` applies it, and `Esc` cancels crop before leaving the mode. `Ctrl+Z` undoes.
- **Save a copy, deliberately.** `Ctrl+S` exports PNG (any alpha), JPEG (only when every pixel is opaque), or a self-contained QWIR/QWB project. JPEG is disabled in the dialog for a transparent canvas. Viewer refuses the path of the opened source file, writes a temporary sibling and renames it, and leaves the original untouched. A successful copy returns to the original picture; leaving or closing with unsaved edits asks first, and cancelling keeps the session. A failed save keeps the edits so you can try another path.
- **Stay local by construction.** No account, analytics, telemetry, crash upload, remote images, update checks, or network requests. There is no browsing history or recent-file database. The only preference file records appearance, footer mode and transparent-backdrop choice. Directory expansion, thumbnails and neighbour prefetch are bounded local reads governed by a conservative policy; they are described in [Privacy](PRIVACY.md).

Press `F1` for the in-app shortcut sheet. Single-key shortcuts do not fire while typing in a text field or while a menu, dialog or slider is handling input; the slider's arrow keys fine-tune zoom.

### Shortcuts

| Action | Shortcut |
|---|---|
| Open images | `Ctrl+O` |
| Close the current browsing group | `Ctrl+W` |
| Previous / next, first / last | `←` / `→`, `Home` / `End` |
| Fit / actual physical pixels | `Ctrl+0` / `Ctrl+1` |
| Zoom in / out | `Ctrl++` / `Ctrl+-` (numpad variants too) |
| Zoom around pointer / pan when enlarged | Wheel; left drag; `Space` + drag or middle drag |
| Toggle fit / 100% around pointer | Double-click |
| Edge navigation / mouse side buttons | Hover an edge, then click its strip; back/forward |
| Thumbnail strip | `T` or the footer count when a sequence exists |
| Temporary view-only 90° rotation | `R` |
| Pinned / auto-hide footer | `A` |
| Light / dark appearance | `L` |
| Transparent backdrop checker / white / black | `B` |
| Focus mode / shortcut help | `F11` / `F1` |
| Unwind one layer / fit the viewing canvas | `Esc` |
| Enter edit, crop, apply crop, cancel crop | `E`, `C`, `Enter`, `Esc` |
| Undo in edit mode | `Ctrl+Z` |
| Save a copy… | `Ctrl+S` in edit mode |

![LumaLeaf Viewer dark appearance showing the same demo image](docs/images/viewer-dark.png)

Transparent artwork uses a checker backdrop only inside its own rectangle, and editing is a separate mode with its own toolbar. Neither backdrop nor edits are written to the opened file.

![Transparent alpha-bloom demo shown over a local checkerboard backdrop](docs/images/viewer-transparent.png)

![Edit mode after a real 90-degree rotation, with an unexported-edit warning and a save-copy action](docs/images/viewer-edit.png)

## Current boundaries

Viewer uses [Quirewise Image SDK 0.5.0](https://github.com/Quirewise/quirewise-image-sdk/releases/tag/v0.5.0) (ABI 1).

| Area | In 0.1.5 | Not provided |
|---|---|---|
| Open | PNG, JPEG, BMP, APNG, GIF, lossless animated WebP, TIFF/BigTIFF, QWIR and QWB, detected by content | HEIC, AVIF, RAW, ICC conversion and some codec variants |
| Browse | One active picture, a same-directory raster sequence on safe local fixed drives, an on-demand thumbnail strip, optional one-ahead/one-behind prefetch in a separate worker | Recursive galleries, libraries/catalogues, cloud or UNC auto-expansion, browsing QWIR/QWB neighbours, tabs, a home page, persistent recents |
| View | Fit, DPI-correct physical 100%, 2%–3200% zoom, pointer anchoring, pan, temporary 90° view rotation, light/dark, transparent backdrops, in-app focus | Arbitrary-angle view rotation, editing EXIF orientation automatically, OS-exclusive fullscreen, a persistent saved zoom per file on disk |
| Edit | Whole-canvas crop, quarter turns and fine rotation, rational nearest-neighbour scaling, grayscale and duplicate on one chosen instance, undo | Flip/mirror, per-instance transforms, smooth interpolation, blending, redo, cancelling a native call already in flight |
| JPEG | Import; deterministic opaque-only export at the engine's built-in quality | Quality controls, chroma options, metadata or EXIF preservation, exporting transparency to JPEG |
| Metadata | PNG metadata cleanup and selective retention, diagnostics for provenance, lossy origin, dropped metadata, raw EXIF orientation and opacity; properties explains an ignored EXIF direction | Applying EXIF orientation, editing individual EXIF/ICC/XMP fields, or colour-managing profiles |
| Project | Self-contained QWIR text and QWB binary save/reopen; instance menu when a project has layers; copy shares the selected resource | Cloud projects, collaboration, version history, redo branches |
| Limits | 128 MiB per input. Editing supports up to 8,192 px per side, 16,777,216 pixels and 32 undo states. Larger images can open read-only when the decoder and budget allow. | Unbounded full-frame decoding, 32-bit hosts, signed binaries, automatic updates |

When you switch files or move the viewport, Viewer requests cancellation of obsolete browse jobs and discards late results. WebP cancellation happens between frames. Some images need full decoding and may exceed the memory budget. If a detail request fails, the overview remains visible.

See the [design notes](docs/DESIGN.md) for the visual and interaction model. The light, dark and transparent previews use the public artwork in [docs/samples](docs/samples); the edit preview uses a synthetic demo image. None comes from user files.

## Build from source

Requirements: Windows x64, Flutter 3.41.8 stable with Dart 3.11.5, and Visual Studio 2022 with the Desktop development with C++ workload. The verified SDK DLL is already bundled at `third_party/quirewise/quirewise_image_sdk.dll`; its checksum and upstream revisions are recorded in [third_party/quirewise/UPSTREAM.md](third_party/quirewise/UPSTREAM.md).

```powershell
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build windows --release
```

The Release application is `build\windows\x64\runner\Release\lumaleaf_viewer.exe`. Keep the `data` folder and the other DLLs beside it. The runner copies `quirewise_image_sdk.dll` into `data\`; see [DEVELOPMENT.md](DEVELOPMENT.md) for the architecture, tests, and rebuilding the native engine.

## Built with Quirewise Image SDK

Viewer uses the Dart FFI binding `quirewise_image` from the [Quirewise Image SDK](https://github.com/Quirewise/quirewise-image-sdk) and follows the patterns shown in its [Dart examples](https://github.com/Quirewise/quirewise-image-sdk/tree/main/examples/dart):

- pass the native library path explicitly; the binding validates identity, ABI, and layout and has no search fallback;
- detect raster formats and QWIR/QWB projects by content and use read-only views and thumbnails for raster files.
- keep the opened snapshot immutable for original-image comparison;
- close snapshots, projects, and the runtime in order, and turn native failures into structured diagnostics;
- place duplicates to the right of the current canvas (the same rule as `qwi_editor.dart`).

Because `examples/dart` is a command-line program, Viewer adds worker isolates, latest-wins request handling, bounded caches, atomic frame swaps, a high-DPI canvas controller, on-demand edit sessions, export protection, and Windows shell integration. No upstream example is presented as an installer or a GUI.

The interface reuses [LumaLeaf Design](https://github.com/LumaLeaf/lumaleaf-design) tokens, the folded-leaf mark, primitives, and shell geometry. Viewer adds its own aurora-teal identity so Reader and Viewer remain distinct in the taskbar and in documentation.

## Privacy, license, and credits

Viewer reads local files, writes only the export path you choose, and makes no network requests. Preferences are a single local `preferences.json`; an older `state.json` is read once as a dark-mode fallback when no preferences exist, then left byte-for-byte alone. Read [PRIVACY.md](PRIVACY.md) for the exact data stored on disk.

Source code is [Apache-2.0](LICENSE). The SDK and native components in this source tree use Apache-2.0 and retain their earlier MIT grants. Their notices and full license texts are in [third_party/quirewise](third_party/quirewise) and are copied into `data\licenses\quirewise\` by the build. Flutter's build also writes the notices for Dart packages to `data\flutter_assets\NOTICES.Z`.

[简体中文](README.zh-CN.md) · [Design](docs/DESIGN.md) · [Build](DEVELOPMENT.md) · [Privacy](PRIVACY.md) · [LumaLeaf on GitHub](https://github.com/LumaLeaf)
