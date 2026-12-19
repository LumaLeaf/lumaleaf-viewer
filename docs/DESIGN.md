# LumaLeaf Viewer design

English · [简体中文](DESIGN.zh-CN.md)

LumaLeaf Viewer brings the quiet desktop shell of LumaLeaf Reader to local images. The design goal is not to add a second toolbar for every engine feature. It is to keep the picture at the centre, make the next useful action obvious, and tell the truth about what the image engine can and cannot do.

The previews below were rendered by the Flutter test harness using the generated, public demo artwork in [`samples/strelitzia.png`](samples/strelitzia.png).

| Home | Editing | Crop | Dark |
|---|---|---|---|
| ![Home with recent images and a drop target](images/viewer-home.png) | ![Editor with image canvas, toolbar and edit sidebar](images/viewer-editor.png) | ![Crop overlay with handles and a bottom action bar](images/viewer-crop.png) | ![Editor in the dark theme](images/viewer-dark.png) |

## 1. Design principles in the product

- **Content first.** The bitmap owns the largest region. Toolbars are one row high, secondary tools stay in a collapsible sidebar, and focus mode removes everything except the image and a small status capsule.
- **A predictable shell.** Viewer intentionally mirrors Reader's geometry: frameless title and tab strip, a single toolbar, a 248 px optional sidebar, an inline status bar, and a dark focus mode. Someone who knows Reader can guess where things are without learning a new layout.
- **Exact language.** Buttons name the real operation: “灰度所选图层” (grayscale the selected layer), “向右复制图层” (duplicate the layer to the right), “调整像素尺寸” (adjust pixel dimensions). The interface distinguishes lossless PNG, lossy JPEG, and self-contained projects before a save path is chosen.
- **The original is a promise.** Editing happens in the current session. The opened file is never a valid export destination. Closing with unexported edits asks before discarding them.
- **Quiet until needed.** Loading and editing leave the previous image in place while a new frame is decoded. Errors use one line of plain Chinese and keep the stable SDK token for diagnostics instead of showing a stack trace.

## 2. Visual identity and reused resources

Viewer depends directly on `lumaleaf_design` at a pinned revision. It reuses:

- `InkColors`, `InkPalette`, typography scale `T`, and layout metrics `M`;
- the folded-leaf `BrandMark` geometry and `DashedRectPainter`;
- `KeyCap`, `ToolTextButton`, `VDivider`, and `HDivider` for compact controls;
- Reader's shell measurements: 44 px title bar, 38 px sidebar header, 44 px toolbar, 26 px status bar, and a 248 px sidebar;
- Reader's icon grammar: thin outline glyphs, hover tint, teal-tinted active states, focus on content.

Viewer adds its own identity inside those shared rules. Product UI uses the **aurora** band of `InkPalette` with the graphite surfaces:

| Token | Light | Dark | Use |
|---|---|---|---|
| Accent | `#008364` | `#40DCB0` | Active tools, links, focus, selected rows |
| Solid | `#00745B` | `#00745B` | Primary buttons with white text, order badges |
| Accent soft | mix with surface | mix with surface | Active icon chips and selected rows |
| Mark and icon main | `#10A081` | `#10A081` | Folded-leaf face on product marks |
| Mark back face | `#00745B` | `#00745B` | Folded-leaf shadow face |
| Mark fold | `#8CECDD` | `#8CECDD` | Highlight face; dropped in ≤ 20 px UI marks |

The app icon uses the same three faces at `docs/brand/viewer-icon-1024.png`, with vector source `docs/brand/viewer-icon.svg` and a dark/light size check at `docs/brand/viewer-icon-sizes.png`. The icon is exported into `windows/runner/resources/app_icon.ico` at 16, 20, 24, 32, 40, 48, 64, 96, 128 and 256 px. Reader stays coral; Viewer is recognisable by colour even when the leaf silhouette is shared.

Typography is platform-native: Segoe UI for interface copy with Microsoft YaHei UI / Deng fallbacks for Simplified Chinese, and Consolas with tabular figures for dimensions, zoom, bytes, and instance coordinates. No font files are bundled.

## 3. Layout and hierarchy

### Home

| Region | Size / rule | Purpose |
|---|---|---|
| Title bar | 62 px | LumaLeaf mark, wordmark, `Viewer` pill, theme toggle, settings, window buttons |
| Main region | Two columns, 5:6 ratio, 54 px gap at wide sizes | Recents on the left; drop and open on the right |
| Drop card | Max 540 × 440 px, dashed outline, 12 px radius | One clear primary action: “选择图片…” |
| Footer | 11 px type | Local-only statement and three high-frequency shortcuts |

The left column is a real history, not a marketing panel. Entries carry a format tile, file name, pixel dimensions and relative age. Search appears only after `Ctrl+K` or the search button, keeping the default home calm. Removing a recent entry never deletes a file.

### Document window

```
┌ title 44 ─ home ─ tabs …………………………………… theme ─ □ × ┐
├ toolbar 44 ─ sidebar ─ zoom ─ fit/100% ─ pan ─ original ─ undo ─ rotate ─ crop … export ┤
│ sidebar 248 │ canvas (remaining width × height)                            │
│ edit / crop │ image with shadow, checkerboard, overlay, crop bar           │
└ status 26 ─ format · file · state ……………………………… dimensions · bytes ┘
```

- The toolbar is a single pass from view controls to edit controls to the primary export action. Destructive or infrequent item-level operations stay in the sidebar.
- The sidebar has two modes only: edit and crop. While cropping it replaces the edit actions, shows the output rectangle in pixels, and repeats cancel/apply for keyboard and pointer users.
- The status bar reports file state rather than duplicating controls: format badge, state sentence, pixel size, file size. “有未导出的更改” uses the accent, not only a coloured dot.
- Tab titles use an image or layers glyph for raster versus project documents. Unsaved changes add a small accent dot plus tooltip; the status bar spells it out.
- The window minimum is 900 × 600 logical pixels. At that size the sidebar scrolls and all toolbar actions remain reachable. Home adapts to a stacked layout below 860 px for embedded or unusually narrow surfaces.

## 4. Interaction model

### Viewing

- **Fit never upscales.** Fit mode fills the available canvas with 28 px breathing room and caps at 100%, so small icons stay pixel-sized. Actual size is 100% and centred.
- **Zoom follows the pointer.** Wheel zoom keeps the image point under the cursor fixed, then clamps pan. Zoom range is 2%–3200%. Toolbar steps are 1.25×; presets live in the zoom readout.
- **Pan never loses the picture.** Space-drag, middle-button drag, or the hand tool move the view. At least 44 px of image remains visible in the viewport. Double-click toggles between fitted and actual size.
- **Comparison is explicit.** “原图” or `O` swaps to the immutable snapshot captured at open; a small badge and the status sentence repeat the state. Another press, or any applied edit, returns to the current canvas.
- **Focus mode.** `F11` removes all chrome and places a 36 px floating capsule at the bottom with file name, dimensions, zoom and `Esc 退出`.

### Editing

- **Rotate** is a toolbar action. It is an actual engine edit and is immediately undoable; it is not a viewing shortcut.
- **Crop** is a modal state within the document. The selection starts at an 8% inset, can be moved from its interior, resized from edges or corners, and is snapped to whole pixels when applied. The scrim, rule-of-thirds lines, eight handles, sidebar summary and bottom bar describe one state.
- **Scale** opens a focused dialog with presets from 25% to 400% and a custom integer percentage from 1% to 1600%. It previews the exact output dimensions and refuses values that exceed 8,192 px per side or 16,777,216 pixels before calling the engine. Copy explains that scaling is nearest-neighbour and cannot add detail.
- **Grayscale** and **Duplicate** act on the selected instance only. The layer list is shown in reverse paint order and marks the selection. Duplicating places the clone at the right edge of the current canvas and keeps the shared resource; the new instance becomes selected.
- **Undo** reverses the last applied edit including bindings and transforms. There is no redo because ABI 1 has none.
- **Safety.** While any edit runs, the old image stays visible with a small progress pill, and conflicting controls are disabled. Crop is cancelled on `Esc`; switching tabs leaves crop state. The engine call itself is not cancellable in ABI 1.

### Export and closing

The export dialog is the place where format trade-offs are explained. PNG is selected by default. JPEG is visibly disabled when the canvas has any non-opaque pixel, with the reason in the option description. QWIR and QWB explain what a self-contained project preserves. Choosing a format opens the Windows save dialog with a suggested `name-viewer.ext` name. If the resulting path is the opened source, Viewer shows “为保护原件，请选择新的文件名或位置。” and does not encode or write. Successful export clears the unsaved marker because the current state now has a copy on disk.

Closing a dirty tab opens a three-choice dialog: cancel, discard, or export first. The export path cancels the close if the save dialog is cancelled or fails. Closing the window with dirty tabs uses a multi-tab version that asks the user to export before leaving or to discard and exit.

## 5. States and feedback

| State | Presentation | Recovery |
|---|---|---|
| Opening | Temporary tab with centred spinner, file name, and “正在读取并解码…” | Tab closes itself on failure; previous tab or home remains |
| Open failure | Home error banner inside the drop card and/or floating message | Dismiss banner; choose another file |
| Applying an edit | Old image plus top-right progress pill; edit controls disabled | Wait; the operation is atomic and either succeeds or leaves the previous state |
| Original comparison | Accent badge top-left, “原图” active, status sentence | Press original again, `O`, or apply an edit |
| Clean | “原件未改动” in the status bar; no tab dot | Export if work should be kept |
| Dirty | Accent dot in tab and list, “有未导出的更改” sentence | Export or discard with confirmation |
| Exported | “已导出 &lt;file&gt;” in status plus success message | Continue editing; the marker returns on the next edit |
| JPEG refused | Option disabled before saving; if the engine still returns `fidelityLoss`, the reason is shown and nothing is written | Choose PNG |
| Limits exceeded | Scale dialog previews the rejected size; engine limits remain the final authority | Choose a smaller ratio or crop first |

## 6. Truthful capability map

The interface exposes only ABI 1 / SDK 0.2.0 operations. Rotate, crop, scale, grayscale and duplicate map directly to native edits. Viewport zoom, pan, checkerboard, compare and focus mode are presentation concerns and never modify source pixels; export is the only write path. See the README table for the feature boundary and [DEVELOPMENT.md](../DEVELOPMENT.md) for the exact worker calls.

Deliberate omissions in 0.1.0: file associations, installer, updater, OCR, filters beyond grayscale, adjustment sliders, crop presets, folder browsing, cloud services, and any feature that would require decoding a format the SDK rejects. These are not shown as disabled teasers; the product stays honest and calm.

## 7. Accessibility and language

- Every icon-only control has a tooltip and semantic label. Text actions remain visible for fit, original, export, cancel/apply and sidebar tools.
- State is never conveyed by colour alone: labels, icons, a dot plus tooltip, and sentence text repeat it.
- Focus is returned to the viewer after dialogs close. Single-key shortcuts (`H`, `O`, `Space`) are ignored inside a text field.
- The interface language is Simplified Chinese. Public documentation is maintained in English and Simplified Chinese in the same change; keyboard names, product names and map tokens stay untranslated.

## 8. Acceptance scenes

1. From home, pick an image; the tab opens with fitted bounds, an edit sidebar and clean status.
2. Zoom around a detail and pan with Space; the pointer remains anchored and no edge is lost.
3. Rotate, compare with the original, undo, redo the rotation, then export PNG to a new path; the source bytes remain unchanged.
4. Enter crop, resize with a handle, cancel with `Esc`, re-enter and apply; dimensions and history update once.
5. Duplicate a QWIR instance, grayscale only one layer, export both project encodings, reopen and confirm shared resources and pixel equality.
6. Open a transparent PNG; JPEG is disabled in the export dialog, PNG succeeds.
7. Trigger `fidelityLoss` or a size-limit failure at the engine boundary; user sees a Chinese explanation and the prior state is still usable.
8. At 900 × 600 and in focus mode, every control remains reachable and no text or panel overflows.
