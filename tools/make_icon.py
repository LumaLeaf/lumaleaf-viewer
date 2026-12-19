"""Build the Viewer multi-size ICO and README mark from the 1024 px master.

Pillow is used as a build-time raster utility only. Run after regenerating
docs/brand/viewer-icon-1024.png with tools/icon/render_icon_test.dart.
"""

from __future__ import annotations

from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
MASTER = ROOT / "docs" / "brand" / "viewer-icon-1024.png"
ICO = ROOT / "windows" / "runner" / "resources" / "app_icon.ico"
MARK = ROOT / "assets" / "viewer.png"
PREVIEW = ROOT / "docs" / "brand" / "viewer-icon-sizes.png"

SIZES = [16, 20, 24, 32, 40, 48, 64, 96, 128, 256]


def main() -> None:
    master = Image.open(MASTER).convert("RGBA")
    ICO.parent.mkdir(parents=True, exist_ok=True)
    # Pillow downsamples from the master for each ICO frame.
    master.save(ICO, format="ICO", sizes=[(s, s) for s in SIZES])
    MARK.parent.mkdir(parents=True, exist_ok=True)
    master.resize((256, 256), Image.Resampling.LANCZOS).save(MARK, optimize=True)

    # Contact sheet on both graphite and paper tones for recognisability checks.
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
    PREVIEW.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(PREVIEW, optimize=True)
    print(f"Wrote {ICO.relative_to(ROOT)}, {MARK.relative_to(ROOT)} and size preview")


if __name__ == "__main__":
    main()
