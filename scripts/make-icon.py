#!/usr/bin/env python3
"""images/icon_source.png（正方形・角丸なし）から Resources/AppIcon.icns を作る。

macOS のアイコン規格に合わせ、1024px のキャンバスに 824px の角丸四角形として配置し、薄い影を付ける。
使い方: python3 scripts/make-icon.py
"""
import subprocess
import tempfile
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "images/icon_source.png"
OUT = ROOT / "Resources/AppIcon.icns"
PREVIEW = ROOT / "images/icon.png"

CANVAS, BODY, RADIUS = 1024, 824, 185   # Apple の macOS アイコンテンプレートの寸法


def make_master() -> Image.Image:
    art = Image.open(SOURCE).convert("RGBA").resize((BODY, BODY), Image.LANCZOS)
    mask = Image.new("L", (BODY, BODY), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, BODY - 1, BODY - 1), RADIUS, fill=255)
    art.putalpha(ImageChops.multiply(art.getchannel("A"), mask))

    offset = (CANVAS - BODY) // 2
    shadow = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    shadow_mask = Image.new("L", (CANVAS, CANVAS), 0)
    ImageDraw.Draw(shadow_mask).rounded_rectangle(
        (offset, offset + 12, offset + BODY, offset + BODY + 12), RADIUS, fill=90)
    shadow.putalpha(shadow_mask.filter(ImageFilter.GaussianBlur(14)))

    master = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    master.alpha_composite(shadow)
    master.alpha_composite(art, (offset, offset))
    return master


def main() -> None:
    master = make_master()
    master.save(PREVIEW)
    with tempfile.TemporaryDirectory() as tmp:
        iconset = Path(tmp) / "AppIcon.iconset"
        iconset.mkdir()
        for size in (16, 32, 128, 256, 512):
            master.resize((size, size), Image.LANCZOS).save(iconset / f"icon_{size}x{size}.png")
            master.resize((size * 2, size * 2), Image.LANCZOS).save(iconset / f"icon_{size}x{size}@2x.png")
        subprocess.run(["iconutil", "-c", "icns", str(iconset), "-o", str(OUT)], check=True)
    print(f"wrote {OUT} and {PREVIEW}")


if __name__ == "__main__":
    main()
