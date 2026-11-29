"""Flattens the App Store screenshots to RGB.

App Store Connect rejects screenshots with an alpha channel, and Flutter's
golden files are RGBA. Run after the capture test (needs Pillow):

    python3 tool/screenshots/flatten_alpha.py
"""

import pathlib

from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parents[2] / "store" / "screenshots" / "apple"

for path in sorted(ROOT.rglob("*.png")):
    with Image.open(path) as image:
        if image.mode == "RGB":
            continue
        rgb = Image.new("RGB", image.size, (0, 0, 0))
        rgb.paste(image, mask=image.convert("RGBA").getchannel("A"))
    rgb.save(path, optimize=True)
    print(f"flattened {path.relative_to(ROOT)}")
