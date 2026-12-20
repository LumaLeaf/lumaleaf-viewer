"""Render the Viewer SVG masters and build Windows ICOs, README marks and previews.

Developer utility only (not used by the app build). Requires Python with Pillow,
ImageMagick 7 with RSVG support (magick on PATH, MAGICK, or a standard Program
Files installation), and Windows fonts for the document lettermark.

The app icon is the viewer's own designed identity: the LumaLeaf folded leaf
holding a sunlit landscape on a deep-teal rounded tile. The document icon is a
folded paper sheet with the same leaf picture and an aurora-teal IMG label for
the PNG/JPEG/QWIR/QWB Open with registration.
"""

from __future__ import annotations

import glob
import os
import shutil
import subprocess
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
APP_SVG = ROOT / "docs" / "brand" / "viewer-icon.svg"
DOC_SVG = ROOT / "windows" / "runner" / "resources" / "image_document.svg"
APP_MASTER = ROOT / "docs" / "brand" / "viewer-icon-1024.png"
DOC_MASTER = ROOT / "docs" / "brand" / "viewer-document-1024.png"
APP_ICO = ROOT / "windows" / "runner" / "resources" / "app_icon.ico"
DOC_ICO = ROOT / "windows" / "runner" / "resources" / "image_document.ico"
MARK = ROOT / "assets" / "viewer.png"
APP_PREVIEW = ROOT / "docs" / "brand" / "viewer-icon-sizes.png"
DOC_PREVIEW = ROOT / "docs" / "brand" / "image-document-sizes.png"

SIZES = [16, 20, 24, 32, 40, 48, 64, 96, 128, 256]


def find_magick() -> str:
    candidates: list[str] = []
    if os.environ.get("MAGICK"):
        candidates.append(os.environ["MAGICK"])
    found = shutil.which("magick") or shutil.which("magick.exe")
    if found:
        candidates.append(found)
    for base in (os.environ.get("ProgramFiles"), os.environ.get("ProgramFiles(x86)")):
        if base:
            candidates.extend(sorted(glob.glob(str(Path(base) / "ImageMagick*" / "magick.exe")), reverse=True))
    for candidate in candidates:
        if candidate and Path(candidate).is_file():
            return candidate
    raise SystemExit("ImageMagick 7 (magick) with RSVG support is required to render the SVG icon masters.")


def render_svg(magick: str, source: Path, target: Path, pixels: int) -> None:
    target.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(
        [magick, "-background", "none", str(source), "-resize", f"{pixels}x{pixels}", str(target)],
        check=True,
    )


def write_ico(master: Image.Image, target: Path) -> None:
    target.parent.mkdir(parents=True, exist_ok=True)
    # Pillow downsamples from the square master for every ICO frame.
    master.save(target, format="ICO", sizes=[(s, s) for s in SIZES])


def write_contact_sheet(master: Image.Image, target: Path) -> None:
    cell = 272
    sheet = Image.new("RGB", (cell * len(SIZES) + 24, cell * 2 + 20), (32, 33, 37))
    for row, background in enumerate(((32, 33, 37), (246, 246, 247))):
        for index, size in enumerate(SIZES):
            y = 16 + row * (cell + 10)
            sheet.paste(Image.new("RGB", (cell, cell), background), (12 + index * cell, y))
            icon = master.resize((size, size), Image.Resampling.LANCZOS)
            left = 12 + index * cell + (cell - size) // 2
            top = y + (cell - size) // 2
            sheet.paste(icon, (left, top), icon)
    target.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(target, optimize=True)


def main() -> None:
    magick = find_magick()
    render_svg(magick, APP_SVG, APP_MASTER, 1024)
    render_svg(magick, DOC_SVG, DOC_MASTER, 1024)

    app = Image.open(APP_MASTER).convert("RGBA")
    doc = Image.open(DOC_MASTER).convert("RGBA")
    if app.size != (1024, 1024) or doc.size != (1024, 1024):
        raise SystemExit("Rendered icon masters must be 1024 x 1024.")

    write_ico(app, APP_ICO)
    write_ico(doc, DOC_ICO)

    MARK.parent.mkdir(parents=True, exist_ok=True)
    app.resize((256, 256), Image.Resampling.LANCZOS).save(MARK, optimize=True)
    write_contact_sheet(app, APP_PREVIEW)
    write_contact_sheet(doc, DOC_PREVIEW)

    for path in (APP_MASTER, DOC_MASTER, APP_ICO, DOC_ICO, MARK, APP_PREVIEW, DOC_PREVIEW):
        print(f"Wrote {path.relative_to(ROOT)} ({path.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
