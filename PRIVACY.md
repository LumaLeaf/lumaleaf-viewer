# Privacy in LumaLeaf Viewer

English · [简体中文](PRIVACY.zh-CN.md) · [Viewer](README.md)

LumaLeaf Viewer 0.1.0 opens and edits images on your computer. It does not require an account and makes no network requests. LumaLeaf receives no images, thumbnails, file names, paths, usage events, or crash reports from the application. There is no telemetry, analytics SDK, advertising identifier, remote-image fetcher, update checker, or cloud service in the application.

## Files on your computer

- **Opened files are read-only.** They are read and decoded locally into memory. Viewer never opens the source path for writing. Rotating, cropping, scaling, grayscale, duplicating, undo and original comparison only change the current in-memory edit session. Temporary view rotation (`R`), zoom and pan never modify any file and are not persisted to disk.
- **Exports are a new copy.** Viewer writes only after you choose a format and save location. It refuses the path of the opened source file. If you choose another existing file, the standard Windows save dialog asks before replacing it. Viewer encodes first, creates the destination folder if needed, writes a sibling `…<pid>.lumaleaf.tmp` file, flushes it, then renames it to the target. On failure it removes the temporary file; the source and any edit still in memory are not discarded. A copy is not written back to the source.
- **Window title.** Windows shows the current file's name in the Viewer window title/taskbar through your normal Windows profile. Viewer does not send it anywhere. The 0.1.0 interface has no copy-to-clipboard, upload or sharing action.

## Directory neighbours, thumbnails and prefetch

These features are local, bounded and deliberately conservative:

- **Same-directory sequence.** When you open one ordinary raster image, Viewer first decodes and commits that picture. Only afterwards does it consider listing the same directory, non-recursively, for PNG/JPEG neighbours. Auto-expansion is limited to safe local fixed drives on Windows and to paths passing the local access policy. Paths that are UNC/network, not a drive-letter absolute local path, reparse points/links, offline or recall-on-open/recall-on-data-access placeholders, or whose names match known cloud-sync folders (for example OneDrive, Dropbox, Google Drive, iCloudDrive, Box Sync, PCloud, MEGA Sync or Creative Cloud Files) are not expanded. These are conservative heuristics; if a policy check fails or is unavailable, the feature declines to expand rather than trying to force a read. QWIR/QWB projects are never added as automatic neighbours. A current image the policy refuses still opens when you selected it explicitly.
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

**Older `state.json`.** Earlier previews stored `recents` and `dark` in `%APPDATA%\LumaLeaf\Viewer\state.json`. If `preferences.json` does not exist yet, this version may read only the old `dark` value as a first-run fallback. It does **not** load, display, migrate, copy or rewrite the old recent list. An existing `state.json` is never modified or deleted by Viewer. After a new preferences file exists, the old file is no longer consulted. To remove old local records yourself, you may delete `state.json` while Viewer is closed; doing so never deletes any image or exported copy. Viewer's preferences are separate from LumaLeaf Reader's settings.

## Local optional diagnostics

For release verification only, if a developer explicitly sets the environment variable `LUMALEAF_VIEWER_PERF_LOG` to a writable file path before launching Viewer, the app may append local timing records (event name, elapsed milliseconds, process id, and for a frame event the file basename, pixel dimensions and byte count) to that file. The option is off unless set by the person launching the app. It has no UI, performs no upload, and is not enabled by a normal shortcut or installation.

## Network access and updates

The application does not use networking: it does not check for updates, load remote images, send telemetry, or contact GitHub. Building from source and running `flutter pub get` / `flutter build` require network access to fetch Dart packages and the pinned Git dependencies; that is a development action, not the built app. A future release that adds any online feature must document it here before shipping.

## Third-party components

Flutter, LumaLeaf Design and the plugins `window_manager`, `file_selector`, `desktop_drop`, with their local platform helpers and `ffi`, operate locally in this app. They do not add accounts or remote services in Viewer's configuration. The native file dialogs and Windows window handling are provided by the operating system. Quirewise Image SDK performs decoding, editing and encoding in memory; its loader only opens the explicit DLL path and never downloads a library. License and provenance details are in [third_party/quirewise](third_party/quirewise) and the built `data\licenses\quirewise\` folder. Flutter's package notices are in `data\flutter_assets\NOTICES.Z`.

## Changes

This statement applies to LumaLeaf Viewer 0.1.0 official release. If a later change affects stored data, network behaviour, or sharing, this document and its Chinese counterpart must be updated in the same change.
