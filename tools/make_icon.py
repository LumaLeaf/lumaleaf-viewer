"""Render the Viewer SVG masters and build Windows ICOs, README marks and previews.

Developer utility only (not used by the app build). Requires Python with Pillow
and either ImageMagick 7 with RSVG support (magick on PATH, MAGICK, or a standard
Program Files installation) or a Chromium-based browser (Chrome or Edge, or
LUMALEAF_ICON_BROWSER) for SVG rasterization. Windows fonts provide the
document lettermark.

The app icon is the viewer's own designed identity: the LumaLeaf folded leaf
holding a sunlit landscape on a deep-teal rounded tile. The document icons are
folded paper sheets with a format lettermark. PNG/APNG use aurora teal,
JPG/TIFF sun gold, QWIR/WEBP cobalt and QWB/GIF nebula violet. The
generic IMG sheet stays embedded as the legacy/fallback document icon.

Pass `--documents-only` to refresh the document icons without touching the app
icon outputs.
"""

from __future__ import annotations

import glob
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
RESOURCES = ROOT / "windows" / "runner" / "resources"
BRAND = ROOT / "docs" / "brand"
APP_SVG = BRAND / "viewer-icon.svg"
APP_MASTER = BRAND / "viewer-icon-1024.png"
APP_ICO = RESOURCES / "app_icon.ico"
MARK = ROOT / "assets" / "viewer.png"
APP_PREVIEW = BRAND / "viewer-icon-sizes.png"

# The generic IMG icon keeps its original names as the legacy/fallback resource.
DOCUMENTS = (
    ("image", "viewer-document-1024.png", "image-document-sizes.png"),
    ("png", "viewer-document-png-1024.png", "image-document-png-sizes.png"),
    ("jpg", "viewer-document-jpg-1024.png", "image-document-jpg-sizes.png"),
    ("qwir", "viewer-document-qwir-1024.png", "image-document-qwir-sizes.png"),
    ("qwb", "viewer-document-qwb-1024.png", "image-document-qwb-sizes.png"),
    ("tiff", "viewer-document-tiff-1024.png", "image-document-tiff-sizes.png"),
    ("bmp", "viewer-document-bmp-1024.png", "image-document-bmp-sizes.png"),
    ("webp", "viewer-document-webp-1024.png", "image-document-webp-sizes.png"),
    ("gif", "viewer-document-gif-1024.png", "image-document-gif-sizes.png"),
    ("apng", "viewer-document-apng-1024.png", "image-document-apng-sizes.png"),
)

SIZES = [16, 20, 24, 32, 40, 48, 64, 96, 128, 256]
BROWSER_CANDIDATES = (
    r"Google\Chrome\Application\chrome.exe",
    r"Microsoft\Edge\Application\msedge.exe",
)


def find_magick() -> str | None:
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
    return None


def find_browser() -> str | None:
    candidates: list[str] = []
    if os.environ.get("LUMALEAF_ICON_BROWSER"):
        candidates.append(os.environ["LUMALEAF_ICON_BROWSER"])
    for name in ("chrome", "chrome.exe", "msedge", "msedge.exe"):
        found = shutil.which(name)
        if found:
            candidates.append(found)
    for base in (
        os.environ.get("ProgramFiles"),
        os.environ.get("ProgramFiles(x86)"),
        os.environ.get("LocalAppData"),
    ):
        if base:
            candidates.extend(str(Path(base) / tail) for tail in BROWSER_CANDIDATES)
    for candidate in candidates:
        if candidate and Path(candidate).is_file():
            return candidate
    return None


def render_with_magick(magick: str, source: Path, target: Path, pixels: int) -> None:
    target.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(
        [magick, "-background", "none", str(source), "-resize", f"{pixels}x{pixels}", str(target)],
        check=True,
    )


def render_with_browser(browser: str, source: Path, target: Path, pixels: int) -> None:
    """Rasterize one square SVG through the headless browser at exact size."""
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="lumaleaf-icon-") as scratch:
        scratch_path = Path(scratch)
        svg = source.read_text(encoding="utf-8")
        html = (
            '<!doctype html><html><head><meta charset="utf-8"><style>'
            "html,body{margin:0;padding:0;background:transparent;overflow:hidden}"
            f"svg{{display:block;width:{pixels}px;height:{pixels}px}}"
            "</style></head><body>" + svg + "</body></html>"
        )
        page = scratch_path / "render.html"
        page.write_text(html, encoding="utf-8")
        shot = scratch_path / "render.png"
        result = subprocess.run(
            [
                browser,
                "--headless=new",
                "--disable-gpu",
                "--hide-scrollbars",
                "--no-first-run",
                "--no-default-browser-check",
                "--disable-extensions",
                f"--user-data-dir={scratch_path / 'profile'}",
                f"--window-size={pixels},{pixels}",
                "--force-device-scale-factor=1",
                "--default-background-color=00000000",
                f"--screenshot={shot}",
                page.as_uri(),
            ],
            capture_output=True,
            text=True,
            timeout=180,
        )
        if not shot.is_file():
            raise SystemExit(
                f"Browser rasterization failed for {source.name}: {result.stderr[-2000:]}"
            )
        with Image.open(shot) as rendered:
            if rendered.size != (pixels, pixels):
                raise SystemExit(
                    f"Browser rendered {source.name} at {rendered.size}, expected {pixels}x{pixels}"
                )
            if rendered.mode != "RGBA":
                raise SystemExit(f"Browser rendered {source.name} without an alpha channel.")
        shutil.copyfile(shot, target)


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
    browser = None if magick else find_browser()
    if magick:
        def render(source: Path, target: Path, pixels: int) -> None:
            render_with_magick(magick, source, target, pixels)
    elif browser:
        def render(source: Path, target: Path, pixels: int) -> None:
            render_with_browser(browser, source, target, pixels)
    else:
        raise SystemExit(
            "Rendering the SVG masters needs ImageMagick 7 with RSVG support or a "
            "Chromium-based browser (Chrome/Edge)."
        )

    written: list[Path] = []

    def render_master(source: Path, master_path: Path) -> Image.Image:
        render(source, master_path, 1024)
        image = Image.open(master_path).convert("RGBA")
        if image.size != (1024, 1024):
            raise SystemExit(f"Rendered icon masters must be 1024 x 1024: {master_path.name}")
        written.append(master_path)
        return image

    if "--documents-only" not in sys.argv[1:]:
        app = render_master(APP_SVG, APP_MASTER)
        write_ico(app, APP_ICO)
        written.append(APP_ICO)
        MARK.parent.mkdir(parents=True, exist_ok=True)
        app.resize((256, 256), Image.Resampling.LANCZOS).save(MARK, optimize=True)
        written.append(MARK)
        write_contact_sheet(app, APP_PREVIEW)
        written.append(APP_PREVIEW)

    for key, master_name, preview_name in DOCUMENTS:
        svg_path = RESOURCES / f"image_document{'' if key == 'image' else '_' + key}.svg"
        ico_path = RESOURCES / f"image_document{'' if key == 'image' else '_' + key}.ico"
        if not svg_path.is_file():
            raise SystemExit(f"Missing icon master: {svg_path}")
        master = render_master(svg_path, BRAND / master_name)
        write_ico(master, ico_path)
        written.append(ico_path)
        write_contact_sheet(master, BRAND / preview_name)
        written.append(BRAND / preview_name)

    for path in written:
        print(f"Wrote {path.relative_to(ROOT)} ({path.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
