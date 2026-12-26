# Building and extending LumaLeaf Viewer

English · [简体中文](DEVELOPMENT.zh-CN.md) · [Viewer](README.md)

This guide describes the single-canvas generation of LumaLeaf Viewer. The design rationale and user-facing boundaries are in [Design](docs/DESIGN.md) and [README](README.md).

## Quick start

Requirements: Windows x64, Flutter 3.41.8 stable (Dart 3.11.5), Visual Studio 2022 with the Desktop development with C++ workload, and the bundled SDK DLL at `third_party/quirewise/quirewise_image_sdk.dll`.

```powershell
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build windows --release
```

The output is `build\windows\x64\runner\Release\lumaleaf_viewer.exe`; ship/copy the whole Release directory (the `data` folder and every DLL beside the exe). The build does not download native code; the runner copies the bundled Quirewise DLL into `data\`. The Flutter commands need network access for their package resolution, while the built app does not use the network.

Pass one or several local paths to the executable to test direct open; no arguments opens the minimal empty canvas. User preferences come from the isolated Windows profile (`%APPDATA%\LumaLeaf\Viewer`), so launch smoke tests with a temporary `APPDATA` if you do not want to touch your own preferences.

## Repository map

| Path | Responsibility |
|---|---|
| `lib/main.dart` | Bootstrap binding; read initial preferences/CLI paths; start `IsolateBrowserEngine` before `runApp`; configure `window_manager` hidden title bar, 1280 × 820 initial / 900 × 600 minimum window and show/focus. |
| `lib/src/app.dart` | Root `StatefulWidget`; owns the preferences store snapshot, theme selection, and passes browser/edit/preview dependencies plus picker callbacks to `ViewerScreen`. |
| `lib/src/persistence.dart` | `ViewerPreferences`, `PreferencesStore`, `FilePreferencesStore`, `MemoryPreferencesStore`; serialized atomic save of the latest revision; legacy `state.json` dark-only first-run fallback. |
| `lib/src/browser/viewer_sequence.dart` | Immutable picture sequence: single path with optional directory scope, explicit selection with fixed order, project/fixed scope, current index preservation. |
| `lib/src/browser/directory_scope.dart` | Natural case-insensitive filename/path ordering; raster candidate extension checks; `DirectoryAccessPolicy` / `LocalOnlyDirectoryPolicy`; `LocalDirectoryNeighborSource` same-directory listing and prefetch eligibility. |
| `lib/src/browser/browser_session.dart` | Active picture + sequence + bounded decoded-image cache + optional prefetch coordinator; pending index, committed frame/index/metadata, latest request tokens, skip/retry notices, worker lifetime, resource disposal. |
| `lib/src/browser/image_cache.dart` | `BrowserImageRecord` (path, `ui.Image`, snapshot, byte estimate) and LRU over both byte budget and entry cap; RGBA-to-`ui.Image` decoder using `ImmutableBuffer` / `ImageDescriptor.raw`. |
| `lib/src/browser/thumbnail_controller.dart` | `ThumbnailProvider` adapter; lazy registration of mounted tiles; current-first microtask batching; 32 MiB / 128-entry default LRU; worker close vs reset/dispose. |
| `lib/src/engine/browser_engine.dart` | Worker protocol wire types (`BrowserFrameData`, frame decode helper), `BrowserEngine` and prefetch listener interface. |
| `lib/src/engine/browser_service.dart` / `browser_worker.dart` | Isolate client and native worker. One reusable runtime, project/snapshot closed after every decoded picture; latest-wins request handling; explicit path/SDK errors; close/kill timeouts. |
| `lib/src/engine/thumbnail_provider.dart` | Local thumbnail worker using the real SDK; bounded reduction to a requested max edge; returns compact RGBA/opacity metadata; explicit close. |
| `lib/src/engine/viewer_worker.dart` / `real_engine.dart` | The separate edit-session native worker and FFI backend (`IsolateViewerBackend`, `ViewerDocument` operations). Same real SDK, isolated from browsing. |
| `lib/src/state/canvas_controller.dart` | Physical-pixel zoom and viewport state: fit/no-upscale, DPR-aware actual 100%, logical view, normalized centre, pointer-anchored zoom, pan clamps, quarter turns, stored view, logarithmic slider mapping. |
| `lib/src/state/edit_session.dart` | On-demand `EditSession.pending`: native document lifetime, `ViewerDocument` operations, displayed `ui.Image`, original comparison cache, dirty depth, export safety (`exportTo`). |
| `lib/src/state/crop_geometry.dart` | Crop rectangle inset, handles/hit testing, clamping and viewport-to-source mapping used by the edit overlay. |
| `lib/src/ui/viewer_screen.dart` | Orchestration: browser session listener, keyboard/focus/Esc layers, pinned/auto/focus/strip layout, chrome callbacks, dialogs, toast, edit mode/guard/export flow, native window actions and window close. |
| `lib/src/ui/viewer_chrome.dart` | Top bar, bottom bar, edit toolbar, empty canvas, drop overlay, toast; the exported widgets and `ViewerChromeMode`. |
| `lib/src/ui/image_canvas.dart` | Pointer/gesture state machine (pan, wheel, double click, edge hot zones, crop handle drag), painter for backdrop/matte/checker/image/crop guides, clipped to the canvas; viewport/DPR post-frame sync. |
| `lib/src/ui/thumbnail_strip.dart` | Lazy horizontal strip widget; tile register/unregister; selected tile visibility; local checker for transparent thumbnails. |
| `lib/src/ui/dialogs.dart` | Export format dialog, scale input/validation, custom zoom, settings, properties, shortcut sheet, unsaved-edit guard; dialog shell and input decoration. |
| `lib/src/ui/viewer_theme.dart` / `viewer_widgets.dart` | Ink/aurora tokens, light/dark theme, focus/pressed primitives, dialog shell helpers. |
| `lib/src/perf_trace.dart` | Opt-in local release-verification timing log, off unless `LUMALEAF_VIEWER_PERF_LOG` is set. No telemetry. |
| `windows/installer/` | Inno Setup script `viewer.iss`, pinned compiler bootstrap `build.ps1`, static contract `verify_template.py`, isolated association test `test-association.ps1`, lifecycle test `test.ps1`, installed marker. |
| `windows/runner/resources/` / `docs/brand/` | Embedded app icon (`app_icon.ico`); the generic IMG fallback and four per-format document icons (`image_document*.ico`/`.svg`); vector app identity (`viewer-icon.svg`); rendered masters and light/dark size sheets. |
| `tools/make_icon.py` / `tools/package_windows.ps1` | Developer icon render/export utility (Pillow plus ImageMagick or a Chromium browser) and shared portable ZIP/installer/checksum packager. |
| `test/` | Real-SDK integration tests plus deterministic fake-worker widget/unit tests. See [Tests](#tests-and-what-they-prove). |

The old home page, tab controller, persistent editor sidebar and `chrome.dart` were removed with the redesign. There is no state or UI path for recent files or tab restoration in this generation. The old recents JSON is not migrated or shown.

## How a picture reaches the screen

1. `ViewerScreen` creates a `BrowserSession` with the injected `BrowserEngine`, neighbour source, optional prefetch factory, and image budgets. Initial paths are opened in `initState`; an empty launch shows only the empty canvas.
2. `BrowserSession.openPaths` calls `engine.decodeLatest` immediately. The returned frame contains metadata, diagnostics and RGBA bytes from the real worker; `decodeRgbaToImage` turns those bytes into a `ui.Image` through Flutter's raw-image descriptor. Only after the first frame is decoded, committed and attached to the canvas does the session start the optional local neighbour listing for a **single ordinary raster**. Explicit selections stay fixed; projects never auto-expand.
3. The screen's listener is the single place that consumes a committed frame: it restores the group's in-memory `StoredView`/temporary quarter turn or fits, calls `ImageCanvas`'s controller, and updates title/dimensions/index together. It never displays an intermediate frame or the count of an uncommitted target.
4. `ImageCanvas` reports its logical size and `MediaQuery.devicePixelRatio` to the controller after layout. The controller keeps zoom in physical display pixels per source pixel; its `imageRect` is snapped to physical pixels. The painter draws a neutral background, then a checker/matte only inside the transparent image rectangle, then the image with quarter-turn normalization and nearest/smooth sampling as appropriate. The painter is wrapped in `ClipRect` and the containing `Stack` has hard-edge clipping, so enlarged image output never draws over the top bar, footer or strip.
5. Navigation requests update a pending index and a token. `IsolateBrowserEngine.decodeLatest` completes an older pending client future with `null` and the worker's request mailbox keeps only the newest queued decode. Stale results are not committed; their projects/snapshots are closed in `finally`. A native decode already executing is allowed to finish, then its result may be discarded. The production browse worker never accepts prefetch jobs.
6. The optional prefetch worker (a separate `IsolateBrowserEngine` supplied by `BrowserSession.spawnPrefetchEngine`) receives at most immediate previous/next safe raster targets after 180 ms debounce. Returned RGBA is converted to a `ui.Image` on the main isolate and inserted into the same bounded LRU. Changing group/request generation sends empty targets and ignores late results. This is a perf trade-off, not a requirement for correctness; `prefetchEnabled` defaults to false unless a factory is supplied.
7. On disposal/close, pending tokens are invalidated, current and cached `ui.Image` objects are disposed, queued targets are cleared, and the engine close waits/kills the isolate with a timeout. `BrowserSession` never retains an open native project; the reusable runtime is only an optimization.

### Canvas geometry and interaction

`ZoomCanvasController` is UI-framework independent apart from `dart:ui` sizes. Fit never exceeds 100% and leaves no artificial padding. `zoom` is physical display-pixel scale; `logicalScale = zoom / dpr`; `actualSize` sets physical 1.0. `viewportToImage`/source coordinates are kept in normalized viewport-centre units so resizing and crossing DPR preserves the source point under the pointer when appropriate. Pan is constrained so the image can cover the viewport when it is enlarged. A fit canvas does not pan. `ImageCanvas` owns pointer tracking and maps crop deltas through `canvas.imageRect.size / sourceSize`, so the crop follows the displayed image, not a fixed logical percentage.

Keyboard handling lives in `ViewerScreen` with explicit precedence: text inputs ignore single-key shortcuts; a focused slider keeps arrows/Home/End for zoom and Esc releases it; menus/dialogs own input; then viewer shortcuts apply. `Esc` is layered: crop cancel → original comparison → strip/focus/edge hover → fit, then edit exit or the unsaved guard where applicable. Slider drags only snap to 100% when the gesture came from a pointer, not when keyboard arrows step the value.

### Viewing versus editing

Viewing workers only decode/render RGBA and metadata. Entering edit creates `EditSession.pending`, whose native backend opens a separate `ViewerDocument` on demand. The screen attaches the edit display `ui.Image` only after its first frame decodes; while loading, the previous viewer image stays visible with a small status hint. Every edit operation reads the current document/snapshot, invokes a real SDK operation, decodes the returned frame, and (only on success) replaces the displayed image and bumps the edit depth. Failures rethrow to the toolbar wrapper, which shows a toast and keeps the previous image.

`EditSession` owns undo/dirty depth and the original comparison cache. `toggleOriginal` decodes the immutable original once and shows it at original pixel size while retaining the edit document; leaving comparison or editing restores the edit frame. Project layer UI is built from actual snapshot instances in paint order; duplicate appends to the right with the SDK's shared resource semantics and grayscale targets the selected instance only. The old always-visible sidebar is intentionally gone.

`exportTo(format, target)` encodes first through the SDK. It rejects a target that `isSameFilePath` sees as the opened source, creates the parent directory if needed, and uses `File('${target.path}.$pid.lumaleaf.tmp')`, `writeAsBytes(..., flush: true)`, then `rename`. On success it records the saved depth and returns the normalized path; on failure it removes its own temporary file where possible, records the error and rethrows without discarding the in-memory document. The screen treats success as “copy saved”, shows the notice and returns to the viewer of the unmodified source; cancel/failure stays in edit. Closing/discarding a dirty session is guarded by the discard dialog; `close()`/`dispose()` release native documents and `ui.Image`s idempotently. Because native calls cannot be interrupted, busy controls wait rather than pretending cancellation.

### Native edit worker

The edit worker accepts operations against one document handle at a time: open/close, rotate, crop, scale, grayscale, duplicate, undo, original RGBA, encode and diagnostics. Errors are encoded with a stable kind/code/detail/operation/message and turned into `ViewerException`; FFI layout/ABI identity is checked by the upstream binding and the explicit library path is always used. `ViewerDocument` snapshots are immutable views from the SDK; the original is never mutated by viewing or saving a copy. `IsolateViewerBackend` exposes open and dispose; `BrowserEngine`/`ThumbnailProvider` have their own explicitly closed workers. Do not merge the browse and edit documents into one long-lived handle: lazy edit creation and safe lifetime isolation are deliberate.

## Local state

Only `%APPDATA%\LumaLeaf\Viewer\preferences.json` is written for normal preferences. `FilePreferencesStore` uses a serialized “latest revision wins” save queue and sibling temporary file rename. Fields are `version`, `dark`, `bottomBar` (`pinned`/`auto`) and `backdrop` (`checker`/`white`/`black`). No file paths, recent entries, dimensions or thumbnails are stored. The store exposes `loadSync`/read, `save` and memory injection for tests.

When the new preferences file is absent, the store may read **only** `dark` from a legacy `state.json` as a first-run fallback. It never writes, deletes or migrates that file, never reads its `recents` into UI state, and stops consulting it once a new preferences file exists. Missing or malformed preference data falls back to defaults (light, pinned, checker). `MemoryPreferencesStore` is used by widget tests. The preference file can be reset by closing Viewer and deleting it; legacy records can be removed by the user separately, without affecting images.

## Tests and what they prove

Run all tests with `flutter test`; they require no network access. Real-engine tests use the bundled DLL via `LUMALEAF_VIEWER_QWI_LIBRARY` or the default `third_party/quirewise/quirewise_image_sdk.dll` path. Fake workers only stand in at the isolate boundary in UI/unit tests; they produce real RGBA and Flutter decodes it into actual `ui.Image`s. There is no alternate production decoder.

| Test area/files | Coverage |
|---|---|
| `test/canvas_controller_test.dart` | Fit/no-upscale, physical zoom/DPR geometry, pointer-anchored zoom/clamps, pan bounds, quarter turns, stored view restore, logarithmic slider/snap behavior. |
| `test/hidpi_pixel_test.dart` | End-to-end RepaintBoundary pixel checks at DPR 1, 1.25, 1.5, 1.75 and 2: actual pixels map one-to-one to physical pixels; 90° temporary-turn pixel mapping at 1.5. |
| `test/persistence_test.dart` | Defaults, field round trip with no recents, serialized latest-wins saves, legacy `state.json` bytes untouched, corrupt fallback, memory store. |
| `test/canvas_interaction_test.dart` | Real pointer/wheel events: wheel anchor, left/Space/middle panning, double-click actual/fit; edge arrows depend on hover/timeout, click the full strip, do not misfire during drag; side buttons; **pixel regression that a zoomed image is clipped to canvas and top bar/footer remain chrome**. |
| `test/ui_shell_test.dart` / `ui_zoom_test.dart` | Single-canvas empty/viewing flow, directory resolution after first frame, explicit order, lazy thumbnail strip and selected-tile navigation, broken target retention/skip, auto-hide/focus/Esc layers, preferences/theme/backdrop, 900 × 600 layout, shortcut sheet, fit/actual/zoom presets/custom/custom validation, slider key focus. |
| `test/ui_edit_test.dart` / `widget_smoke_test.dart` | No edit project while viewing; explicit real-rotate/undo/compare/dirty guard; crop drag exact integer apply/cancel/Esc; scale dialog validation & rational application; project layer selection/duplicate sharing/grayscale; transparent JPEG disabled; save-copy cancel/conflict/success atomic path; failed edit open recovery; initial/empty/failed-file states at minimum width. |
| `test/browser_session_test.dart` / `thumbnail_controller_test.dart` | Immediate first frame, fixed selection, latest-wins, failed traversal, old-frame retention/retry, LRU hit avoids re-decode, release/dispose, separate prefetch engine, thumbnail batching/eviction/reload/worker close. |
| `test/directory_scope_test.dart` | Natural sort, raster candidate rules, cloud/UNC rejection heuristics/real temp directory listing, projects not expanded, sequence invariants. |
| `test/crop_geometry_test.dart` / `models_test.dart` | Crop handles/clamping/mapping; dimensions, zoom/byte formatting, path/snapshot/diagnostic wire maps, exception messages. |
| `test/real_engine_test.dart` | **Real DLL + worker:** ABI 1/version 0.2.0/SHA/19 capabilities; transparent PNG, grayscale rebinding, undo, JPEG opacity rejection, EXIF diagnostics never applied, rotate/scale/crop/undo, PNG/JPEG/QWIR/QWB round trips, duplicate/shared resource saving, unsupported animated/16-bit inputs, close semantics. |
| `test/real_browser_test.dart` | **Real browsing/thumbnail workers:** sample decode metadata, real temp directory natural sequence and on-demand neighbours, invalid target keeps old frame, QWIR explicit project, EXIF reported not applied, bounded thumbnail RGBA + decoded `ui.Image`, real edit rotation and source-byte preservation. |
| `test/support/` | Deterministic fake engine/document/neighbour/thumbnail provider and widget harness. Fakes are test-only; harness pumps real async slices with `tester.runAsync`, mounts a root RepaintBoundary for pixel assertions, and never writes user preferences. |

When adding a widget test that awaits real codec/file work, remember `testWidgets` runs in fake async: use `tester.runAsync` for `RepaintBoundary.toImage`/real IO, or synchronous temp cleanup patterns; use `createTempSync` where appropriate. Do not `await File.exists()` inside a fake-async test body just to assert output; use `existsSync`/`lengthSync` after real export has been drained. Persistent timers (toasts, edge-hide, prefetch debounce) must be cancelled by the widget/session lifecycle.

## Windows shell notes

- `main.dart` uses `window_manager` with `TitleBarStyle.hidden`; `ViewerTopBar` draws the app controls and calls native window actions. The title background handles drag, double-click maximise/restore and the pop-up system menu; buttons above it do not compete with those gestures. Thin in-client `_ResizeHandle` overlays invoke native edge resizing; the native frame also keeps standard Windows resizing available.
- `windows/runner/main.cpp` creates the native window titled “LumaLeaf Viewer” at 1280 × 820. The Flutter side configures the same initial size, a 900 × 600 minimum, centered placement, hidden title bar and chrome-matched background. `ViewerScreen` is a `WindowListener`; `setPreventClose(true)` routes the close request through the unsaved-edit guard, then releases the prevent flag before actually closing when allowed. Maximise/unmaximise/restore events update the window button glyph.
- F11 is **in-app focus mode** (the Flutter shell hides/overlays its own chrome); it does not toggle an OS-exclusive fullscreen window style. Auto-hide footer reveals as an overlay near the bottom edge or via keyboard traversal and does not resize the canvas.
- Main window uses the designed aurora-teal Viewer icon and product metadata from `windows/runner/Runner.rc`; `IDI_APP_ICON` is 101, `IDI_IMAGE_DOCUMENT` is the generic legacy IMG fallback 102, and `IDI_IMAGE_DOCUMENT_PNG`/`_JPG`/`_QWIR`/`_QWB` are 103–106 (the embedded per-format icons selected by each ProgID's `DefaultIcon`). Version values come from `pubspec.yaml` (`0.1.2`). The native engine is bundled by CMake/install steps; see the next section. Only Windows is configured; Dart state/canvas units are testable on other hosts but chrome, pickers, drop, installer and packaging are wired for Windows.

## Native engine and DLL

The bundled `third_party/quirewise/quirewise_image_sdk.dll` is a self-contained Windows x64 DLL (SHA-256 `899bc5a42026c41ad1cf22369bb615d515fc2967b11f1d8cb6c10b05199c986d`, imports `KERNEL32.dll` and `msvcrt.dll` only). `QuirewiseImageRuntime.load` checks its SHA-256 and shows it in the properties dialog; tests assert ABI 1, version 0.2.0 and 19 capabilities. The exact pinned upstream revisions, build toolchain, CMake options and caveats are in [third_party/quirewise/UPSTREAM.md](third_party/quirewise/UPSTREAM.md).

To rebuild from source on Windows with MinGW-w64, CMake, Ninja and Git on PATH:

```powershell
./tools/build_engine.ps1
```

The script fetches pinned Quirewise commits into a scratch directory under `%TEMP%`, builds the AV1/HEVC/HEIF provider packages, builds the shared SDK target with Image, Pixel, IR and codec sources as an in-tree superbuild, installs, and copies the DLL to `third_party\quirewise\`. `-WorkDir`, `-OutputDir`, `-Jobs` and `-Force` are available. It does not modify upstream source. The Release build uses the bundled DLL; it does not download or compile native code.

The upstream CLI and lessons can be run against the same DLL from a clone of `quirewise-image-sdk`:

```powershell
dart pub get
# in examples/dart, with the Viewer's bundled DLL path:
dart run bin/qwi_editor.dart --lib "C:\path\to\lumaleaf-viewer\third_party\quirewise\quirewise_image_sdk.dll" capabilities
dart run bin/qwi_editor.dart --lib "C:\path\to\lumaleaf-viewer\third_party\quirewise\quirewise_image_sdk.dll" demo
```

The SDK's `examples/dart` is a CLI, so it does not supply Viewer's worker lifetime, DPI geometry, lazy thumbnail/prefetch or edit-session UI; those are implemented in this repository and documented above.

## Release verification and optional timing trace

For local performance verification, set `LUMALEAF_VIEWER_PERF_LOG` to a writable file before launching the Release executable. `PerfTrace` appends one JSON object per lifecycle event (main enter, engine ready, screen init, first/next committed frame, first painted, edit open/ready/exit, group closed, navigation request). Frame records include the basename, dimensions, encoded byte count and whether it was the first frame; records are local only and are never uploaded. Leave the variable unset for normal runs. The optional local trace is described in [Privacy](PRIVACY.md).

For visual verification use the actual Release client at the sizing/scaling you care about and inspect the window content plus high-DPI pixel tests; old preview images from the home/tab/sidebar generation are not valid evidence for this layout. The README screenshots are reviewed demo captures using public sample artwork and should be updated deliberately with corresponding documentation changes, not generated by a test that writes into the repository. To regenerate public demo artwork helpers only, `tools/make_demo_images.py` (Pillow/NumPy) remains a developer utility; it does not prove UI behaviour or write user data. Only test fixtures under `test/fixtures` and `docs/samples` are referenced by tests.

## Packaging the Windows x64 release

`flutter build windows --release` produces the complete portable application in `build\windows\x64\runner\Release\`. From v0.1.1 the release publishes two assets built from that payload: a per-user installer and a portable ZIP whose top-level folder contains the Release payload unchanged (exe, `data\` with AOT `app.so`, Flutter assets, `NOTICE`, `LICENSE`, the Quirewise DLL and `data\licenses\quirewise\`, plus plugin/runtime DLLs beside the exe). `SHA256SUMS.txt` covers both downloads; checksums identify integrity, not code signing. The binaries are unsigned and there is no auto-updater. Portable users replace the extracted folder for a later version; installer users run the newer setup over the old version. User images and `%APPDATA%` preferences are outside both locations.

`tools/package_windows.ps1` implements that contract and is shared by local packaging, CI and the release-draft workflow. With v0.1.1 and later, pass the built installer as well so both files enter the archive set and `SHA256SUMS.txt`:

```powershell
flutter build windows --release
./windows/installer/build.ps1 -Version v0.1.2 -SourceDir 'build\windows\x64\runner\Release' -OutputDir 'dist'
./tools/package_windows.ps1 -PayloadDir 'build\windows\x64\runner\Release' -OutputDir 'dist' -InstallerPath 'dist\LumaLeaf-Viewer-v0.1.2-windows-x64-setup.exe'
```

It reads the version from `pubspec.yaml`, refuses a payload missing the exe, AOT `app.so`, Quirewise DLL, SDK license or Flutter notices, rejects `.pdb`, `.log`, `.zip`, local state, installed markers or `.agent` files, creates `dist\LumaLeaf-Viewer-v<version>-windows-x64-portable.zip`, checks the optional installer's filename and adds both SHA-256 lines to `dist\SHA256SUMS.txt`, and emits step outputs when `GITHUB_OUTPUT` is present.

### Per-user installer and image associations

`windows/installer/viewer.iss` follows Reader's installer model: Inno Setup 6.7.4 compiled by a pinned, checksum-verified compiler; `PrivilegesRequired=lowest`, x64-compatible, Windows 10+, default `%LOCALAPPDATA%\Programs\LumaLeaf Viewer`, English and Simplified Chinese messages, Start menu shortcut, optional desktop shortcut, and the `openwith` task selected by default. Build with:

```powershell
./windows/installer/build.ps1 -Version v0.1.2 -SourceDir 'build\windows\x64\runner\Release' -OutputDir 'dist'
```

The setup EXE, installed Viewer exe, uninstaller and program icon are unsigned; test installs use the same binary contract without changing real defaults. The installer verifies the Release exe's `ProductVersion` equals the requested numeric version before compiling. The compiled installer is `dist\LumaLeaf-Viewer-v<version>-windows-x64-setup.exe`; `-TestBuild -TestAppId ... -TestTag ...` builds a throwaway registry-root test installer without shortcuts/launch and with a custom AppId.

The optional `openwith` task registers one ProgID per format for the five extensions from `isSupportedOpenExtension` in `lib/src/browser/directory_scope.dart` (`.png`, `.jpg`, `.jpeg`, `.qwir`, `.qwb`): `.png` → `LumaLeaf.Viewer.PNG` (`-103`), `.jpg`/`.jpeg` → `LumaLeaf.Viewer.JPEG` (`-104`), `.qwir` → `LumaLeaf.Viewer.QWIR` (`-105`), `.qwb` → `LumaLeaf.Viewer.QWB` (`-106`). Each ProgID has a quoted `"%1"` open command, a friendly type name and its own embedded document icon; the same mapping is used in each extension's `HKCU\Software\Classes\<ext>\OpenWithProgids` and in `RegisteredApplications\LumaLeaf Viewer` → `Software\LumaLeaf\Viewer\Capabilities` `FileAssociations`. The legacy `LumaLeaf.Viewer.Image` ProgID stays registered with its `-102` generic IMG icon so a default choice made with v0.1.1 keeps working; when this installation owns the registration, upgrading removes the legacy value from the five `OpenWithProgids` lists and no longer offers it as a candidate. It never writes extension defaults, `Explorer\FileExts\…\UserChoice` or another app's ProgID. The finish-page `ms-settings:defaultapps` link stays unchecked, post-install only and skipped by silent installs. Uninstall or reinstalling without the task removes only Viewer's own registration while `Capabilities\InstallPath` still equals its own app directory; newer copies elsewhere and third-party Open with values survive. See [Privacy](PRIVACY.md) for the full registry table.

Verification before packaging:

```powershell
python windows/installer/verify_template.py
./windows/installer/test-association.ps1 -SourceDir 'build\windows\x64\runner\Release' -Version 0.1.2
./windows/installer/test.ps1 -OldSourceDir '<older release payload>' -NewSourceDir 'build\windows\x64\runner\Release'
```

`verify_template.py` checks the isolated/production registry roots, the exact per-format registry contract (friendly name, quoted command, distinct embedded icon resource, OpenWithProgids and FileAssociations mapping), that the legacy ProgID is retained but no longer offered, every ICO frame size and the approved accent gradients, the opt-in/silent finish link, ownership-aware cleanup and downgrade rejection. `test-association.ps1` installs isolated test builds under a throwaway `HKCU\Software\LumaLeaf\ViewerIsolatedTest` root and verifies takeover of a seeded v0.1.1 registration (legacy candidates removed, legacy ProgID and third-party values kept), fresh per-format registration, upgrade ownership handoff, old-copy uninstall, withdrawal, restore, fresh install and uninstall while preserving third-party values and real association state. `test.ps1` verifies install, silent upgrade (for example published v0.1.1 → v0.1.2), repair, refusal of downgrade (exit code 7) and uninstall preserving unrelated files. Nothing in these tests writes the real default-app choices or launches the installed app. `-TestBuild` logs stay under ignored `build/installer-qa/`.

### Viewer icon and document icon

The Viewer identity remains the designed aurora-teal rounded tile with the folded LumaLeaf leaf holding a sunlit landscape (`docs/brand/viewer-icon.svg`). The five document masters under `windows/runner/resources/` reuse that leaf on a white folded sheet: `image_document.svg`/`.ico` is the generic legacy IMG fallback (resource 102), and `image_document_png.svg`, `image_document_jpg.svg`, `image_document_qwir.svg`, `image_document_qwb.svg` are the per-format icons embedded as resources 103–106. They keep the common paper and leaf geometry but carry a format lettermark and accent band: PNG aurora teal `#0E9C84` → `#06685E` (fold tint `#B4F3E4`), JPG sun gold `#B26A10` → `#8A4E08` (tint `#FFE2A6`), QWIR cobalt `#2562DA` → `#1B47A8` (tint `#BFD9FF`), QWB nebula violet `#6A4FD0` → `#4E33A8` (tint `#D8CCFF`). The Windows installer uses `app_icon.ico` as its setup icon and the matching per-format `DefaultIcon` resource for each ProgID.

Regenerate the derived raster/ICO assets from the SVG masters (developer utility; needs Pillow and either ImageMagick 7 with RSVG or a local Chrome/Edge, plus Segoe UI for the document lettermarks):

```powershell
python tools/make_icon.py
python tools/make_icon.py --documents-only
```

It renders `docs/brand/viewer-icon-1024.png` and the document masters (`viewer-document-1024.png` for the generic fallback and `viewer-document-{png,jpg,qwir,qwb}-1024.png`), writes multi-size `app_icon.ico`/`image_document*.ico`, `assets/viewer.png` (README/app mark) and the dark/light contact sheets `viewer-icon-sizes.png`, `image-document-sizes.png` and `image-document-{png,jpg,qwir,qwb}-sizes.png`. `--documents-only` leaves the app icon outputs untouched. Check 16/20/24/32/40/48/64/96/128/256 px on both backgrounds. The old `tools/icon/render_icon_test.dart` leaf renderer was removed so it cannot overwrite the designed identity. App builds/CI do not need ImageMagick or a browser.

## GitHub Actions CI/CD

- **CI — `.github/workflows/ci.yml`.** Runs on pushes to `main`, pull requests targeting `main`, and manual dispatch. On `windows-latest` it checks out the repository without persisted credentials, runs the local `.github/actions/build-windows` composite action (pinned Flutter 3.41.8 stable, `pub get`, `analyze --no-fatal-infos`, all real-SDK/unit/widget tests, Release build, installer build, static template and isolated association checks, and the shared packaging script), then uploads the portable ZIP, installer and `SHA256SUMS.txt` as a 14-day workflow artifact. It has only `contents: read`, no repository secrets, no signing key and no publishing permission. The README CI badge points to this workflow. CI does not yet automate the older-version install/upgrade lifecycle test because that needs a downloaded prior payload; run `windows/installer/test.ps1` locally before release (and keep `test-association.ps1` in CI).
- **Release draft — `.github/workflows/release-draft.yml`.** Manually dispatched with an existing tag such as `v0.1.2`, for example `gh workflow run release-draft.yml --ref main -f tag=v0.1.2 -f dry_run=false`. `dry_run` defaults to `true`: it uses the workflow revision, verifies the tag exists remotely and equals the `pubspec.yaml` version, then runs the same build/test/package action without touching GitHub Releases. With `dry_run: false` it checks out the immutable tag, requires reviewed bilingual notes at `docs/releases/<tag>.md`, and uses the workflow's short-lived `GITHUB_TOKEN` only to create or refresh a **draft** release with the ZIP, setup EXE and checksum. It refuses to alter an already published release. The appended asset section lists each generated filename, byte size and SHA-256. A maintainer reviews both language sections, assets, signing status and checksum, then publishes the draft manually in GitHub Releases; this preserves the project's human approval gate and avoids replacing published files silently. To prepare a later release, bump `pubspec.yaml`, add or update `docs/releases/v<version>.md`, tag the tested commit, then dispatch the workflow.
- **Dependencies — `.github/dependabot.yml`.** Weekly GitHub Actions update PRs group action pin bumps. Third-party actions are pinned to full commit SHAs with version comments (`actions/checkout`, `subosito/flutter-action`, `actions/upload-artifact`); the first-party composite action and packaging script come from the checked-out commit. Dependabot PRs still pass through CI and review. It does not touch Dart git dependencies, whose exact revisions remain governed by `pubspec.yaml`/`pubspec.lock`.
- **Artifact and release notes archive.** `docs/releases/v0.1.0.md` archives the first release; `docs/releases/v0.1.1.md` covers the installer, associations and new icon identity; `docs/releases/v0.1.2.md` covers the four per-format document icons, the per-format ProgID registration and the v0.1.1 upgrade path. `docs/releases/README.md` states the bilingual notes contract. New release notes should describe changes, upgrade path, limitations and signing status without hardcoding digests; the workflow generates the exact ZIP/installer checksum section. GitHub-hosted runners build future assets, so verify the digests attached to that release rather than assuming they equal a local build.
- **Limits of the automation.** CI verifies build, tests and packaging; it does not code-sign binaries, publish releases, launch a native desktop interaction session, or replace manual Windows shell review. There are no signing certificates or secrets in this repository. A release draft created by the workflow remains unpublished until a maintainer approves it; no workflow is triggered by tag pushes alone.

## Related documents

[Design](docs/DESIGN.md) · [Privacy](PRIVACY.md) · [Provenance](third_party/quirewise/UPSTREAM.md) · [Upstream SDK](https://github.com/Quirewise/quirewise-image-sdk) · [Dart examples](https://github.com/Quirewise/quirewise-image-sdk/tree/main/examples/dart)
