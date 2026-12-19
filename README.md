<p align="center"><img src="assets/viewer.png" width="72" height="72" alt="LumaLeaf Viewer"></p>

<h1 align="center">LumaLeaf Viewer</h1>
<p align="center"><em>Minimal by design. Fast by nature.</em></p>
<p align="center">A calm local image viewer and light editor for Windows, built with Flutter and the Quirewise Image SDK.</p>
<p align="center"><a href="README.zh-CN.md">简体中文</a> · <a href="docs/DESIGN.md">Design</a> · <a href="DEVELOPMENT.md">Build</a> · <a href="PRIVACY.md">Privacy</a></p>

![LumaLeaf Viewer showing the generated strelitzia.png demo artwork beside its editing sidebar](docs/images/viewer-editor.png)

## Preview 0.1.0

This repository is the source preview of LumaLeaf Viewer. The interface is in Simplified Chinese. No signed installer, portable ZIP, or automatic updater is published yet; build from source as described under [Build](#build-from-source). The Windows build is unsigned.

LumaLeaf Viewer is part of the open-source LumaLeaf family. It follows the visual system and quiet desktop shell of [LumaLeaf Reader](https://github.com/LumaLeaf/lumaleaf-reader), while doing one job for images: show them clearly, apply precise whole-canvas edits when asked, and keep the original file untouched.

## What works

- **Open locally.** Open static 8-bit PNG, 8-bit JPEG, and self-contained QWIR/QWB projects by file content rather than extension. Drag files onto the window, pick several at once, or continue from the local recent list. Each file gets its own tab.
- **Inspect closely.** Scroll to zoom around the pointer, hold `Space` and drag or use the middle mouse button to pan, `H` toggles the hand tool, `Ctrl+0` fits the window, and `Ctrl+1` shows actual pixels. `F11` gives the image the whole window, with a small floating readout; `Esc` returns.
- **Make exact edits.** Rotate left or right by 90°, crop by dragging the selection or its eight handles, resize with a rational nearest-neighbour scale, convert one selected instance to grayscale, and duplicate an instance to the right while sharing its pixel resource. Undo reverses each applied edit; `O` compares with the immutable original.
- **Export deliberately.** Save the current canvas as lossless PNG (any alpha), JPEG (only when every pixel is opaque), or a self-contained QWIR/QWB project. Save As writes a new path and refuses to overwrite the file you opened. JPEG export is disabled in the interface when the canvas contains transparency.
- **Stay local.** No account, no analytics, no network requests. Recent entries and the light/dark preference live in `%APPDATA%\LumaLeaf\Viewer\state.json`.

Press `F1` for the shortcut sheet. `Ctrl+O` opens, `Ctrl+S` exports, `Ctrl+W` closes a tab, `Ctrl+Shift+T` reopens the last closed file, `Ctrl+Z` undoes, and `Ctrl+Tab` / `Ctrl+Shift+Tab` cycle tabs. Closing a tab or the window with unsaved edits asks first and offers export.

The interface supports light and dark themes in the Viewer's aurora-teal accent. See the [design notes](docs/DESIGN.md) and the generated [home](docs/images/viewer-home.png), [crop](docs/images/viewer-crop.png), and [dark](docs/images/viewer-dark.png) previews.

## Current boundaries

Quirewise Image SDK ABI 1 / 0.2.0 defines the real capability boundary. LumaLeaf Viewer does not emulate features the engine lacks:

| Area | In 0.1.0 | Not provided |
|---|---|---|
| Open | Static 8-bit PNG colour types 0/2/3/4/6 with `tRNS`; 8-bit JPEG (baseline and progressive where the decoder accepts it); QWIR/QWB | Animated/multi-frame PNG, 16-bit PNG, GIF, WebP, HEIC, AVIF, TIFF, RAW, colour management |
| Edit | Whole-canvas crop, 90/180/270° rotation, rational nearest-neighbour scaling, grayscale and duplicate on one chosen instance, undo | Arbitrary-angle rotation, flip/mirror, per-instance transforms, smooth interpolation, blending, redo, cancelling an edit in flight |
| JPEG | Import; deterministic opaque-only export at the engine's built-in quality | Quality controls, chroma options, metadata or EXIF preservation, automatic EXIF orientation, exporting transparency to JPEG |
| Metadata | Diagnostics for provenance, lossy origin, dropped metadata, raw EXIF orientation, and opacity | Applying EXIF orientation, writing EXIF/ICC/XMP, or reading colour profiles |
| Project | Self-contained QWIR text and QWB binary save/reopen | Cloud projects, collaboration, version history, redo branches |
| Limits | Up to 8,192 px per side, 16,777,216 pixels, 128 MiB encoded bytes, 32 undo states (engine defaults) | Larger canvases, 32-bit hosts, background cancellation, installers, file associations, automatic updates |

Edits live only in the current tab until exported. Closing a tab discards that session after confirmation. Exporting never writes to the opened file. Size limits and rejected operations are reported in Chinese with the SDK's stable detail token available in the properties view.

## Build from source

Requirements: Windows x64, Flutter 3.41.8 stable with Dart 3.11, and Visual Studio 2022 with the Desktop development with C++ workload. The verified SDK DLL is already bundled at `third_party/quirewise/quirewise_image_sdk.dll`; its checksum and upstream revisions are recorded in [third_party/quirewise/UPSTREAM.md](third_party/quirewise/UPSTREAM.md).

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
- detect PNG, JPEG, and QWIR/QWB from bytes, not names;
- keep the opened snapshot immutable for original-image comparison;
- close snapshots, projects, and the runtime in order, and turn native failures into structured diagnostics;
- place duplicates to the right of the current canvas (the same rule as `qwi_editor.dart`).

Because `examples/dart` is a command-line program, Viewer adds a worker isolate per open project, atomic frame swaps in the interface, crop handles, editable session state, export protection, and Windows shell integration. No upstream example is presented as an installer or a GUI.

The interface reuses [LumaLeaf Design](https://github.com/LumaLeaf/lumaleaf-design) tokens, the folded-leaf mark, primitives, and shell geometry. Viewer adds its own aurora-teal identity so Reader and Viewer remain distinct in the taskbar and in documentation.

## Privacy, license, and credits

Viewer reads local files, writes only the export path you choose, and makes no network requests. Read [PRIVACY.md](PRIVACY.md) for the exact data stored on disk.

Source code is [Apache-2.0](LICENSE). The bundled Quirewise Image SDK and its native dependencies are MIT-licensed; notices and full license texts are in [third_party/quirewise](third_party/quirewise) and are copied into `data\licenses\quirewise\` by the build. Flutter's build also writes the notices for Dart packages to `data\flutter_assets\NOTICES.Z`.

[简体中文](README.zh-CN.md) · [Design](docs/DESIGN.md) · [Build](DEVELOPMENT.md) · [Privacy](PRIVACY.md) · [LumaLeaf on GitHub](https://github.com/LumaLeaf)
