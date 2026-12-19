# Privacy in LumaLeaf Viewer

English · [简体中文](PRIVACY.zh-CN.md) · [Viewer](README.md)

LumaLeaf Viewer 0.1.0 opens and edits images on your computer. It does not require an account and makes no network requests. LumaLeaf receives no images, thumbnails, file names, paths, usage events, or crash reports from the application.

## Files on your computer

- **Opened files** are read into memory and decoded locally. Viewer never opens the source file for writing. Rotating, cropping, scaling, grayscale, duplicating and undo only change the current tab's in-memory session.
- **Exports** are written only after you choose a format and a save location in the Windows save dialog. The opened source path is refused. If you select another existing file, the standard Windows dialog asks before replacing it. Temporary export files live beside the target during the write and are removed if encoding or writing fails.
- **Window and clipboard.** The file name appears in the tab and title bar provided by your Windows profile. Viewer does not send it anywhere. The 0.1.0 interface has no copy-to-clipboard or sharing action.

## Local records

Viewer stores one JSON file:

`%APPDATA%\LumaLeaf\Viewer\state.json`

| Field | Why it is stored |
|---|---|
| `dark` | Remembers the light/dark choice. Default is light. |
| `recents[].path` | Lets a recent entry reopen the local file. |
| `recents[].title` | Shows the file name without opening the file. |
| `recents[].width`, `recents[].height` | Shows the last known pixel dimensions. |
| `recents[].source` | Shows the format badge (`png`, `jpeg`, `qwir`, `qwb`). |
| `recents[].updatedAt` | Sorts entries and shows relative age. |
| `version` | Format version for this state file (`1`). |

Up to 40 recent entries are kept. The file may include paths that reveal folder names, and it is readable by anyone who can access your Windows profile. Viewer does not scan folders or drives to rebuild the list.

To remove data:

- remove a single entry with its close button on home, or use the menu beside “最近查看” → “清除最近记录”;
- delete `%APPDATA%\LumaLeaf\Viewer\state.json` while Viewer is closed to reset recents and appearance together.

Clearing recents or state never deletes image files or exported copies. The file is not shared with LumaLeaf Reader; Reader's settings live elsewhere under `%APPDATA%\LumaLeaf`.

## Network access and updates

The application does not use networking: it does not check for updates, load remote images, send telemetry, or contact GitHub. Building from source and running `flutter pub get` / `flutter build` require network access to fetch Dart packages and the pinned Git dependencies; that is a development action, not the built app. A future release that adds any online feature must document it here before shipping.

## Third-party components

Flutter, LumaLeaf Design and the plugins `window_manager`, `file_selector` and `desktop_drop` operate locally in this app. They do not add accounts or remote services in Viewer's configuration. Quirewise Image SDK performs decoding, editing and encoding in memory; its loader only opens the explicit DLL path and never downloads a library. License and provenance details are in [third_party/quirewise](third_party/quirewise) and the built `data\licenses\quirewise\` folder. Flutter's package notices are in `data\flutter_assets\NOTICES.Z`.

## Changes

This statement applies to LumaLeaf Viewer 0.1.0 source preview. If a later change affects stored data, network behaviour, or sharing, this document and its Chinese counterpart must be updated in the same change.
