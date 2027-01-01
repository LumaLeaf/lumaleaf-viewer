# Privacy in LumaLeaf Viewer

English · [简体中文](PRIVACY.zh-CN.md) · [Viewer](README.md)

LumaLeaf Viewer 0.1.5 opens and edits images on your computer. It does not require an account and makes no network requests. LumaLeaf receives no images, thumbnails, file names, paths, usage events, or crash reports from the application. There is no telemetry, analytics SDK, advertising identifier, remote-image fetcher, update checker, or cloud service in the application.

## Files on your computer

- **Opened files are read-only.** They are read and decoded locally into memory. Viewer never opens the source path for writing. Rotating, cropping, scaling, grayscale, duplicating, undo and original comparison only change the current in-memory edit session. Temporary view rotation (`R`), zoom and pan never modify any file and are not persisted to disk.
- **Editor exports are a new copy.** Viewer writes only after you choose a format and save location. It refuses the path of the opened source file. If you choose another existing file, the standard Windows save dialog asks before replacing it. Viewer encodes first, creates the destination folder if needed, writes a sibling `…<pid>.lumaleaf.tmp` file, flushes it, then renames it to the target. On failure it removes the temporary file; the source and any edit still in memory are not discarded. A copy is not written back to the source.
- **Window title.** Windows shows the current file's name in the Viewer window title/taskbar through your normal Windows profile. Viewer does not send it anywhere. The 0.1.5 interface has no copy-to-clipboard, upload or sharing action.

## Installer, shortcuts and file associations

The v0.1.5 build supports two forms. The **portable ZIP** does not write registry associations or install shortcuts. The optional **per-user installer** installs files under `%LOCALAPPDATA%\Programs\LumaLeaf Viewer` (or a folder you choose) and never requests administrator rights.

- **Shortcuts and uninstaller.** The wizard's default Start menu shortcut and optional desktop shortcut point to the installed `lumaleaf_viewer.exe`. Inno Setup creates `unins000.exe` and the standard per-user uninstall information so Windows Settings → Installed apps can remove the program. Shortcuts and the uninstaller only reference the installed program files.
- **Optional Open with registration.** If the `openwith` task is selected (checked by default in the interactive installer), the installer writes these HKCU values so supported documents appear in Windows' Open with menu. It does not write file-extension default values, `Explorer\FileExts\…\UserChoice`, or another application's ProgID:

  | HKCU location | Values written by Viewer |
  |---|---|
  | `Software\Classes\LumaLeaf.Viewer.PNG` | Default `PNG image`; `DefaultIcon` = `"<install>\lumaleaf_viewer.exe",-103` (the aurora-teal PNG sheet); `shell\open\command` = `"<install>\lumaleaf_viewer.exe" "%1"` |
  | `Software\Classes\LumaLeaf.Viewer.JPEG` | Default `JPG image`; `DefaultIcon` = `"<install>\lumaleaf_viewer.exe",-104` (the sun-gold JPG sheet); same open command |
  | `Software\Classes\LumaLeaf.Viewer.QWIR` | Default `QWIR project`; `DefaultIcon` = `"<install>\lumaleaf_viewer.exe",-105` (the cobalt QWIR sheet); same open command |
  | `Software\Classes\LumaLeaf.Viewer.QWB` | Default `QWB project`; `DefaultIcon` = `"<install>\lumaleaf_viewer.exe",-106` (the nebula-violet QWB sheet); same open command |
  | `Software\Classes\LumaLeaf.Viewer.APNG` | `APNG image`, `DefaultIcon` `-107`, same open command |
  | `Software\Classes\LumaLeaf.Viewer.GIF` | `GIF image`, `DefaultIcon` `-108`, same open command |
  | `Software\Classes\LumaLeaf.Viewer.WEBP` | `WebP image`, `DefaultIcon` `-109`, same open command |
  | `Software\Classes\LumaLeaf.Viewer.TIFF` | `TIFF image`, `DefaultIcon` `-110`, same open command |
  | `Software\Classes\LumaLeaf.Viewer.BMP` | `BMP image`, `DefaultIcon` `-111`, same open command |
  | `Software\Classes\LumaLeaf.Viewer.Image` | Legacy ProgID retained for default choices made with v0.1.1 and earlier: default `Image document`; `DefaultIcon` = `"<install>\lumaleaf_viewer.exe",-102` (the generic IMG sheet); same open command |
  | `Software\Classes\.png\OpenWithProgids` | Empty-string value named `LumaLeaf.Viewer.PNG` |
  | `Software\Classes\.jpg\OpenWithProgids`, `.jpeg` | Empty-string value named `LumaLeaf.Viewer.JPEG` |
  | `Software\Classes\.qwir\OpenWithProgids` | Empty-string value named `LumaLeaf.Viewer.QWIR` |
  | `Software\Classes\.qwb\OpenWithProgids` | Empty-string value named `LumaLeaf.Viewer.QWB` |
  | `Software\Classes\.apng\OpenWithProgids` | Empty-string value named `LumaLeaf.Viewer.APNG` |
  | `Software\Classes\.gif\OpenWithProgids` | Empty-string value named `LumaLeaf.Viewer.GIF` |
  | `Software\Classes\.webp\OpenWithProgids` | Empty-string value named `LumaLeaf.Viewer.WEBP` |
  | `Software\Classes\.tif\OpenWithProgids` | Empty-string value named `LumaLeaf.Viewer.TIFF` |
  | `Software\Classes\.tiff\OpenWithProgids` | Empty-string value named `LumaLeaf.Viewer.TIFF` |
  | `Software\Classes\.bmp\OpenWithProgids` | Empty-string value named `LumaLeaf.Viewer.BMP` |
  | `Software\RegisteredApplications` | `LumaLeaf Viewer` = `Software\LumaLeaf\Viewer\Capabilities` |
  | `Software\LumaLeaf\Viewer\Capabilities` | `ApplicationName`, `ApplicationDescription`, `ApplicationIcon`, `InstallPath`, and `FileAssociations` mapping `.png` → `LumaLeaf.Viewer.PNG`, `.jpg` and `.jpeg` → `LumaLeaf.Viewer.JPEG`, `.apng` → `LumaLeaf.Viewer.APNG`, `.gif` → `LumaLeaf.Viewer.GIF`, `.webp` → `LumaLeaf.Viewer.WEBP`, `.tif` → `LumaLeaf.Viewer.TIFF`, `.tiff` → `LumaLeaf.Viewer.TIFF`, `.bmp` → `LumaLeaf.Viewer.BMP`, `.qwir` → `LumaLeaf.Viewer.QWIR`, `.qwb` → `LumaLeaf.Viewer.QWB` |

  Windows itself still decides which app opens a file and may prompt you. The installer never changes your default app. The finish page optionally opens `ms-settings:defaultapps` for you to choose manually; that link is unchecked and is never run by a silent install.

  Upgrading from v0.1.1 removes Viewer's own legacy `LumaLeaf.Viewer.Image` values from the five `OpenWithProgids` lists while this installation owns the registration. The legacy ProgID key and any Explorer default choice that points at it are left in place, so an existing default still opens files and keeps the generic IMG icon until you select Viewer again for that format in Windows.
- **Ownership-aware removal.** Re-running the installer without the `openwith` task withdraws Viewer's own registration. An uninstaller first compares the recorded `InstallPath` with its own directory and removes only Viewer's values if it still owns the registration; a newer copy installed elsewhere keeps its entries. Only Viewer's named values for its per-format ProgIDs and the legacy ProgID in each `OpenWithProgids` list are deleted, never the whole key, so third-party “Open with” entries survive. Uninstalling keeps your image files, preferences and existing Windows default choices. If Viewer is currently a default app, the interactive installer/uninstaller explains that Windows will stop using it until another app takes over and asks before continuing; silent installs follow their supplied `/MERGETASKS` choice without displaying prompts.
- **Signing.** The installer executable and installed Viewer executable are unsigned. Windows may show a publisher confirmation. A SHA-256 checksum verifies the downloaded file but is not a signature.

## Directory neighbours, thumbnails and prefetch

These features are local, bounded and deliberately conservative:

- **Same-directory sequence.** When you open one ordinary raster image, Viewer first decodes and commits that picture. Only afterwards does it consider listing the same directory, non-recursively, for PNG/JPEG/APNG/GIF/WebP/TIFF/BMP neighbours. Auto-expansion is limited to safe local fixed drives on Windows and to paths passing the local access policy. Paths that are UNC/network, not a drive-letter absolute local path, reparse points/links, offline or recall-on-open/recall-on-data-access placeholders, or whose names match known cloud-sync folders (for example OneDrive, Dropbox, Google Drive, iCloudDrive, Box Sync, PCloud, MEGA Sync or Creative Cloud Files) are not expanded. These are conservative heuristics; if a policy check fails or is unavailable, the feature declines to expand rather than trying to force a read. QWIR/QWB projects are never added as automatic neighbours. A current image the policy refuses still opens when you selected it explicitly.
- **File access.** Viewer can keep the current animation, multipage source or large image open for subsequent reads. Switching files or closing the group releases it. Page numbers, playback positions, viewports and SDK statistics are never written to disk.
- **Explicit selections.** Choosing several files keeps exactly those files and their order. It does not expand their directories. Dragging/opening a project likewise does not add raster neighbours.
- **Thumbnail strip.** The strip is lazy and hidden by default. Thumbnails are requested only for mounted tiles while the strip is open, through a separate local worker using the same Quirewise SDK. When the strip collapses or the group changes, Viewer stops that worker; in-memory thumbnails are bounded by a default 32 MiB and 128-entry LRU and are disposed on reset/close. Thumbnail bytes are memory only.
- **Neighbour prefetch.** An optional independent worker may prepare at most the immediately previous and next raster images in a safe sequence, after a 180 ms debounce and only when no newer request needs that worker. It uses the same access policy, never walks subdirectories, never goes to a network/cloud path, and its requested targets/results are discarded when you change group or close. Results stay in a memory-only LRU cache; nothing is saved as a thumbnail or index on disk.

Directory listing happens only for the picture's immediate local directory; Viewer does not scan drives, crawl a library, build a catalogue, watch folders in the background, or rebuild a history. If you explicitly select a file on an unsupported/remote location through the system open dialog, only that selected file is read normally; Viewer does not auto-list its neighbours.

## Local records

Viewer stores one preferences file for normal use:

`%APPDATA%\LumaLeaf\Viewer\preferences.json`

| Field | Why it is stored |
|---|---|
| `version` | Preferences format version (`1`). |
| `dark` | Remembers the light/dark appearance. Default is light. |
| `bottomBar` | Remembers `pinned` or `auto` footer behaviour. |
| `backdrop` | Remembers the transparent-image backdrop: `checker`, `white` or `black`. |

The file is written locally with a temporary sibling and rename, keeps only the latest queued save, and contains no file names, paths, browsing history, image dimensions, thumbnails or recent-file entries. It is readable by anyone who can access your Windows profile.

Installing through the setup EXE additionally writes the program files, shortcuts, uninstaller metadata and — only with the optional task above — the HKCU association values listed earlier. Those installer records remain until you uninstall or withdraw the task. Your preferences file and image files are not placed in the installation directory and are not removed by the uninstaller.

**Older `state.json`.** Earlier previews stored `recents` and `dark` in `%APPDATA%\LumaLeaf\Viewer\state.json`. If `preferences.json` does not exist yet, this version may read only the old `dark` value as a first-run fallback. It does **not** load, display, migrate, copy or rewrite the old recent list. An existing `state.json` is never modified or deleted by Viewer. After a new preferences file exists, the old file is no longer consulted. To remove old local records yourself, you may delete `state.json` while Viewer is closed; doing so never deletes any image or exported copy. Viewer's preferences are separate from LumaLeaf Reader's settings.

## Local optional diagnostics

For release verification only, if a developer explicitly sets the environment variable `LUMALEAF_VIEWER_PERF_LOG` to a writable file path before launching Viewer, the app may append local timing records (event name, elapsed milliseconds, process id, and for a frame event the file basename, pixel dimensions and byte count) to that file. The option is off unless set by the person launching the app. It has no UI, performs no upload, and is not enabled by a normal shortcut or installation.

## Network access and updates

The application does not use networking: it does not check for updates, load remote images, send telemetry, or contact GitHub. Building from source and running `flutter pub get` / `flutter build` require network access to fetch Dart packages and the pinned Git dependencies; that is a development action, not the built app. A future release that adds any online feature must document it here before shipping.

## Third-party components

Flutter, LumaLeaf Design and the plugins `window_manager`, `file_selector`, `desktop_drop`, with their local platform helpers and `ffi`, operate locally in this app. They do not add accounts or remote services in Viewer's configuration. The native file dialogs and Windows window handling are provided by the operating system. Quirewise Image SDK performs decoding, editing and encoding in memory; its loader only opens the explicit DLL path and never downloads a library. License and provenance details are in [third_party/quirewise](third_party/quirewise) and the built `data\licenses\quirewise\` folder. Flutter's package notices are in `data\flutter_assets\NOTICES.Z`.

## Changes

This statement applies to LumaLeaf Viewer 0.1.5. If a later change affects stored data, network behaviour, or sharing, this document and its Chinese counterpart must be updated in the same change.

## Image information and animation copies

Exports from More require a new filename. PNG cleanup can remove EXIF, text and time chunks. Unknown chunks and visible pixels may still contain personal information. The editor defaults to pixel-only PNG export. Keeping text and time may include personal information in the copy. Animation previews stay in memory.
