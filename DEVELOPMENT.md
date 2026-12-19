# Building and extending LumaLeaf Viewer

English · [简体中文](DEVELOPMENT.zh-CN.md) · [Viewer](README.md)

LumaLeaf Viewer is a Flutter Windows desktop application with a real C11 image engine. The interface runs on Flutter 3.41.8; image decoding, edits, and encoding run in per-document Dart isolates through the Quirewise Image SDK Dart FFI binding.

## Quick start

Requirements on Windows x64:

- Flutter 3.41.8 stable (Dart 3.11), with Windows desktop support enabled;
- Visual Studio 2022 with **Desktop development with C++** (the Flutter build uses the installed MSVC toolchain through CMake);
- no account, service, or network access at runtime.

```powershell
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build windows --release
```

The release folder is `build\windows\x64\runner\Release\`. Ship or run the whole folder: `lumaleaf_viewer.exe`, `flutter_windows.dll`, plugin DLLs, and `data\`. `data\quirewise_image_sdk.dll` is copied from `third_party\quirewise\` by a rule in `windows/CMakeLists.txt`; it is not optional. Run the release app with a sample file:

```powershell
.\build\windows\x64\runner\Release\lumaleaf_viewer.exe .\docs\samples\strelitzia.png
```

On a first run, Windows may show its standard unsigned application warning. No installer, file association, or auto-update mechanism is part of 0.1.0.

## Repository map

| Path | Responsibility |
|---|---|
| `lib/main.dart` | Windows window setup (hidden title bar, 1280 × 820, minimum 900 × 600), argument parsing, store and backend creation |
| `lib/src/app.dart` | `ViewerApp`, theme, injectable seams for tests |
| `lib/src/models.dart` | Immutable snapshot, frame, diagnostics, instance, format and path helpers |
| `lib/src/persistence.dart` | Recent entries and dark preference, in-memory and file stores |
| `lib/src/engine/viewer_engine.dart` | `ViewerBackend` / `ViewerDocument` interfaces used by the UI |
| `lib/src/engine/real_engine.dart` | Isolate worker client; explicit DLL path; transferable RGBA buffers |
| `lib/src/engine/viewer_worker.dart` | Isolate entry point; owns the real SDK runtime, project, immutable initial snapshot |
| `lib/src/state/viewer_tab.dart` | Per-tab UI state, `ui.Image` decoding, atomic swaps, undo depth, protected export |
| `lib/src/state/canvas_controller.dart` | Fit, pointer-anchored zoom, pan bounds, 2%–3200% range |
| `lib/src/state/crop_geometry.dart` | Crop rectangles, handles, hit testing, integer conversion |
| `lib/src/ui/viewer_screen.dart` | Shell state, tabs, shortcuts, dialogs, recents, window close protection |
| `lib/src/ui/home_view.dart` | Home history, search, drop card, error banner |
| `lib/src/ui/chrome.dart` | Title bar, tab strip, toolbar, status bar |
| `lib/src/ui/image_canvas.dart` | Checkerboard, image painting, pointer handling, crop overlay |
| `lib/src/ui/editor_sidebar.dart` | Layer list, edit actions, crop summary |
| `lib/src/ui/dialogs.dart` | Export, scale, shortcuts, settings, properties, dirty-close dialogs |
| `lib/src/ui/viewer_theme.dart` | Aurora-teal `InkColors` and Material theme |
| `third_party/quirewise/` | Verified DLL, upstream notice, license texts, provenance |
| `tools/` | Native engine rebuild, icon and demo-image generators, icon render test |
| `test/` | Unit, real-engine integration, widget flow, and screenshot tests |

## How an image reaches the screen

1. **Open request.** `ViewerScreen` creates a `ViewerTab.pending` and inserts a loading tab. The tab calls `IsolateViewerBackend.open(path)`.
2. **Worker isolate.** `IsolateViewerDocument` starts `viewerWorkerMain` with the path and an explicit library path. The worker calls `QuirewiseImageRuntime.load(libraryPath: ...)`; the binding validates the DLL identity, ABI 1, symbol set, and structure layout. There is no search path or fallback library.
3. **Content detection.** The worker reads the bytes (rejecting inputs over 128 MiB before decoding), checks PNG signature or JPEG SOI, then the `qwir` text prefix for QWIR; anything else is treated as QWB. Extension names are irrelevant.
4. **Immutable original.** `openBytes` / `openIr` creates an `ImageProject`; the worker captures `_initial = await project.snapshot()` and keeps it open. It renders the current snapshot and reads `diagnostics()` and `instanceDetails`.
5. **Transfer.** RGBA bytes and encoded outputs cross the isolate boundary as `TransferableTypedData`; metadata travels as plain maps. A response is matched to its request id and converted into a `ViewerException` with the SDK failure code, detail token, and native message.
6. **Atomic display swap.** The UI decodes RGBA with `ui.ImmutableBuffer.fromUint8List` + raw RGBA `ImageDescriptor`. The old `ui.Image` remains painted while the worker and decoder run; only after the new image exists does `ViewerTab` replace and dispose the old one.
7. **Viewport only.** Zoom, pan, fit, checkerboard and crop overlay are drawn by `ImageCanvas`; they never modify source bytes. The fitted form caps at 100% and leaves 28 px of padding. Zoom anchors on the pointer and clamps pan so at least 44 px of the image stays visible.

### Worker commands

Each open tab owns one worker isolate and one native context. Requests are processed in order; native calls are synchronous on the worker, so the UI isolate stays free to paint and animate. The code uses only the public value API exported by `quirewise_image`.

| Command | Native call | Returned to UI |
|---|---|---|
| `open` | `load`, `openBytes`/`openIr`, `snapshot`, `render`, `diagnostics` | initial frame, file size, engine version/ABI/SHA-256/capabilities |
| `duplicate` | reads current canvas width, `project.duplicate(selected.id, x: width, y: 0)` | new frame where the new instance shares the resource and is selected |
| `grayscale` | `project.apply(selected.id, ImageOperation.grayscale)` | new frame; only that binding changes |
| `crop` | `project.crop(x:y:width:height:)` | new frame or structured error |
| `rotate` | `project.rotate(quarterTurns: 1 or 3)` | new frame with swapped extents for quarter turns |
| `scale` | `project.scale(numerator: percent, denominator: 100)` | new frame; nearest-neighbour sampling |
| `undo` | `project.undo()` | restored frame; `undo.empty` is surfaced when history is exhausted |
| `original` | render of the immutable initial snapshot | RGBA of the image as opened |
| `encode` | `snapshot.encode(png/jpeg)` or `snapshot.saveIr(text/binary)` | encoded bytes |
| `close` | snapshot → project → runtime, then closes the worker port | worker exits; repeated closes are idempotent |

`ImageSdkException` is mapped to `ViewerException(kind: engine, code, detail, operation, message)`. File errors use `kind: file/write`. `friendlyMessage` in `lib/src/viewer_exception.dart` is the single place that turns stable tokens such as `encode.jpeg.alpha_not_opaque`, `png.animated`, `crop.out_of_bounds`, `undo.empty`, or `limit.*` into Chinese user guidance. The properties dialog still exposes the engine version, ABI, capability count, library path and hash.

## What Viewer takes from `examples/dart`

The upstream [Dart examples](https://github.com/Quirewise/quirewise-image-sdk/tree/main/examples/dart) are a pure-Dart CLI (`bin/qwi_editor.dart`) and six runnable lessons. They are not a Flutter package and are not published to pub.dev. Viewer therefore depends on the same `quirewise_image` package from the SDK checkout and carries over the patterns that matter:

| Upstream pattern | Where it appears in Viewer |
|---|---|
| `QuirewiseImageRuntime.load(libraryPath: '--lib')`, no fallback | `resolveNativeLibraryPath`, `viewerWorkerMain`; release path `<exe dir>/data/quirewise_image_sdk.dll` |
| `_openContent`: PNG signature, JPEG SOI, QWIR text prefix, otherwise IR binary | `_NativeWorker._openContent` |
| Capture immutable snapshot and keep it open while edits proceed | `_NativeWorker._open` and `original` command |
| `duplicate('first', x: raster.width, y: 0)` | `_NativeWorker._duplicate`, generalized to the selected instance |
| Fixed transform order and explicit enums | `ImageOperation.grayscale`, `ImageOutput.png/jpeg`, `IrEncoding.text/binary`; UI applies one operation per request |
| `try/finally` close of snapshot, project, runtime | every worker command and `_NativeWorker._close` |
| Diagnostics and deterministic opaque-only JPEG policy | `_frameOf`, export dialog, fake tests, real-engine tests |
| CLI input `--lib` / `QWI_LIBRARY` | Viewer uses the DLL beside the app; `LUMALEAF_VIEWER_QWI_LIBRARY` may point to an explicit development DLL |

Differences are intentional: Viewer runs each native project on its own isolate, keeps the initial snapshot for comparison, turns the frame into a Flutter `ui.Image`, maintains edit depth to protect unsaved work, and adds no CLI flags to the application.

## Export safety

`ViewerTab.exportTo` is the only write path:

1. The export dialog chooses a format and explains its loss and metadata behaviour. JPEG cannot be selected when `diagnostics.opaque` is false.
2. The Windows save dialog returns a path. Viewer appends the canonical extension when absent (`withExtension`).
3. `isSameFilePath` compares normalised, case-folded paths. The opened source path is refused before encoding.
4. `document.encode(format)` returns bytes only after the SDK succeeds. If it fails (`fidelityLoss`, limit, etc.), nothing is written.
5. Bytes are written to `<target>.<pid>.lumaleaf.tmp` in the target directory and renamed into place; temporary files are removed on failure.
6. `_savedDepth` is set to current `_editDepth`, clearing the “unsaved” state. The original file is never opened for writing.

A dirty tab closed by the user opens a cancel / discard / export dialog. A window close with dirty tabs is intercepted by `WindowListener.onWindowClose` and `windowManager.setPreventClose`; the user must export first or confirm discard.

## Local state

`FileViewerStore` writes `%APPDATA%\LumaLeaf\Viewer\state.json` (falling back to `LOCALAPPDATA` or the current directory only if `APPDATA` is missing). Writes are serialized and use a temp file. Missing or malformed state is treated as an empty default; a failed save does not block viewing.

```json
{
  "version": 1,
  "dark": false,
  "recents": [
    {
      "path": "C:\\Pictures\\strelitzia.png",
      "title": "strelitzia.png",
      "width": 1600,
      "height": 1000,
      "source": "png",
      "updatedAt": "2026-12-19T10:00:00.000Z"
    }
  ]
}
```

At most 40 recent entries are kept, newest first. Exporting or applying an edit updates dimensions/time for the source entry. Removing a recent or clearing the list changes only this file. `MemoryViewerStore` is used by widget tests and the screenshot generator.

## Native engine and DLL

The bundled `third_party/quirewise/quirewise_image_sdk.dll` is a self-contained Windows x64 DLL (SHA-256 `899bc5a42026c41ad1cf22369bb615d515fc2967b11f1d8cb6c10b05199c986d`, imports `KERNEL32.dll` and `msvcrt.dll` only). `QuirewiseImageRuntime.load` checks its SHA-256 and shows it in the settings/properties dialog; tests assert ABI 1, version 0.2.0 and 19 capabilities.

The exact pinned upstream revisions, build toolchain, CMake options and caveats are in [third_party/quirewise/UPSTREAM.md](third_party/quirewise/UPSTREAM.md). To rebuild from source on Windows with MinGW-w64, CMake, Ninja and Git on PATH:

```powershell
./tools/build_engine.ps1
```

The script fetches pinned Quirewise commits into a scratch directory under `%TEMP%`, builds the AV1/HEVC/HEIF provider packages, builds the shared SDK target with Image, Pixel, IR and codec sources as an in-tree superbuild, installs, and copies the DLL to `third_party\quirewise\`. `-WorkDir`, `-OutputDir`, `-Jobs` and `-Force` are available. It does not modify upstream source.

The release build uses the bundled DLL; it does not download or compile native code. The upstream CLI and lessons can be run against the same DLL:

```powershell
# from a clone of quirewise-image-sdk
dart pub get
# in examples/dart, using the path to Viewer's bundled DLL:
dart run bin/qwi_editor.dart --lib "C:\path\to\lumaleaf-viewer\third_party\quirewise\quirewise_image_sdk.dll" capabilities
dart run bin/qwi_editor.dart --lib "C:\path\to\lumaleaf-viewer\third_party\quirewise\quirewise_image_sdk.dll" demo
```

## Tests and what they prove

Run all tests with `flutter test`. They do not require network access. The real-engine tests load the bundled Windows DLL explicitly through `LUMALEAF_VIEWER_QWI_LIBRARY` or `third_party/quirewise/quirewise_image_sdk.dll`.

| File | Coverage |
|---|---|
| `test/models_test.dart` | Dimensions/zoom/byte formatting, path normalisation, round-half-up scaling, snapshot/diagnostic wire maps, exception mapping |
| `test/canvas_controller_test.dart` | Fit and no-upscale rules, pointer-anchored zoom, clamps, pan bounds, manual zoom across image changes |
| `test/crop_geometry_test.dart` | Initial inset, move/resize clamping, integer conversion, 8-handle hit testing at tolerance, viewport mapping |
| `test/canvas_interaction_test.dart` | Real pointer/wheel gestures: wheel zoom anchors on the pointer, Space-drag pans by the pointer delta, dragging a crop corner updates the integer crop preview |
| `test/persistence_test.dart` | Missing/malformed state, atomic serialized writes, invalid recent entries, memory store |
| `test/real_engine_test.dart` | **Real DLL and worker isolate:** ABI/version/SHA/capabilities; transparent PNG; grayscale rebinding; undo; JPEG opaque-only export rejection; JPEG EXIF diagnostics never applied; rotate/scale/crop/undo; opaque JPEG export and reopen; PNG round trip; QWIR sharing with duplicate/grayscale, QWIR/QWB save/reopen and PNG flattening; animated/16-bit rejections; idempotent close and closed-handle errors |
| `test/support/fakes.dart` | A deterministic engine double used only by widget tests and home screenshot |
| `test/widget_smoke_test.dart` | Home chrome, picker → editor chrome, failure leaves home usable |
| `test/viewer_flow_test.dart` | Rotate/undo/original/export PNG; scale dialog validation and application; crop Escape and apply; duplicate/grayscale selection; zoom shortcuts, F11 focus mode, shortcut dialog; settings and dark preference; tabs cycling, dirty close cancel/discard, Ctrl+Shift+T reopen, original file unchanged; recent search/open; export refusal of original path; disabled JPEG for transparent canvas; 900 × 600 layout |
| `test/screenshots_test.dart` | Runs the real engine on `docs/samples/strelitzia.png` and writes the four public previews under `docs/images/`; requires Windows fonts |

Some widget tests need real asynchronous engine work (`ImmutableBuffer.fromUint8List`, file IO). `test/support/widget_harness.dart` pumps real async slices with `tester.runAsync` between frames; keep that in mind when adding image or export tests. Test-only APIs are ordinary constructor parameters (`ViewerBackend`, `ViewerStore`, picker callbacks, `now`, `enableDrop`, `nativeWindow`).

To regenerate docs assets on Windows:

```powershell
python tools/make_demo_images.py             # Pillow + NumPy, dev-only helpers
flutter test tools/icon/render_icon_test.dart
python tools/make_icon.py                    # writes app_icon.ico, assets/viewer.png, contact sheet
flutter test test/screenshots_test.dart      # rewrites docs/images/*.png through the real SDK
```

## Windows shell notes

- `main.dart` uses `window_manager` with `TitleBarStyle.hidden`; the Flutter title bar draws its own controls and calls `windowManager.startDragging` on pointer-down in non-button areas.
- `windows/runner/main.cpp` creates the native window with title “LumaLeaf Viewer” and 1280 × 820 dimensions. The Flutter side sets the same default and a 900 × 600 minimum.
- `windows/runner/Runner.rc` uses the Viewer icon and the product metadata “LumaLeaf Viewer” / “LumaLeaf”; version values come from `pubspec.yaml`.
- `windowManager.setPreventClose` is enabled only while a tab is dirty. The close listener either lets a clean window close or opens the dirty-close flow.
- Only Windows is configured in 0.1.0. The Dart state and canvas are platform-neutral, but window chrome, picker interceptors and packaging are wired for Windows.

## Related documents

[Design](docs/DESIGN.md) · [Privacy](PRIVACY.md) · [Provenance](third_party/quirewise/UPSTREAM.md) · [Upstream SDK](https://github.com/Quirewise/quirewise-image-sdk) · [Dart examples](https://github.com/Quirewise/quirewise-image-sdk/tree/main/examples/dart)
