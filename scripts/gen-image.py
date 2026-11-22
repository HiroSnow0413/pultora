#!/usr/bin/env python3
"""Gemini API（nano-banana）でビジュアル素材を生成して images/ に保存する。

使い方: python3 scripts/gen-image.py icon|banner|scene [...]
API キーは ~/.gemini_tmp_key から読む（リポジトリには置かない）。
"""
import base64
import json
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MODEL = "gemini-3-pro-image"
ORANGE = "#F08A3C"   # アプリの操作モード枠と同じオレンジ

JOBS = {
    "icon": ("icon_source.png", "1:1", f"""Generate an image: macOS app icon artwork for an app named Pultora. The app lets a teacher standing at a lectern see the student-facing classroom monitor behind them without turning around. Visual metaphor: a rear-view mirror.
Composition: square, FULL-BLEED artwork filling the entire square edge to edge. Do NOT draw rounded corners, no outer border, no margin, no drop shadow around the canvas.
Background: rich deep indigo-to-navy gradient with a soft glow in the center.
Center subject: a sleek wide rounded-rectangle rear-view mirror with a thin polished silver frame, slightly tilted, large and centered. Inside the mirror's reflection: a glowing classroom display screen in bright cool blue-white light showing abstract slide content (a title bar and a few simple bars and shapes, absolutely no readable text). A small vivid orange ({ORANGE}) mouse cursor arrow rests on the reflected screen.
Style: modern macOS app icon, soft 3D rendering, subtle lighting, gentle reflections, clean and minimal, bold silhouette that reads well at small sizes, high quality, highly detailed, professional. No text, no letters, no watermark."""),

    "banner": ("banner.png", "16:9", f"""Generate an image: a wide banner for a macOS app named Pultora, used as a GitHub README header and social preview.
Left side: a large clean wordmark 'Pultora' in a modern geometric sans-serif, white, bold. Directly below it, a smaller one-line Japanese tagline in white: 「振り返らずに、生徒の画面を。」
Right side: a stylized illustration seen from the teacher's side of a lectern: an open laptop whose screen shows a small floating preview window outlined in orange ({ORANGE}) containing a lecture slide; behind and above, slightly blurred, a large classroom monitor facing the students showing the same slide.
Palette: deep indigo-navy background, soft cool blue light from the screens, orange accents. Style: clean modern flat illustration with soft gradients, generous spacing, professional, high quality.
Render these texts exactly, character by character, do NOT invent, add, drop, or duplicate any character: 「Pultora」「振り返らずに、生徒の画面を。」. No other text anywhere (slides contain only abstract shapes).
All Japanese characters must be accurate, legible, and correctly formed. No garbled, invented, or duplicated characters."""),

    "scene": ("scene.png", "16:9", f"""Generate an image: an illustration of a classroom scene explaining how the app works.
Viewpoint: a SIDE VIEW (profile, like a cross-section) of a classroom, so the directions everyone faces are obvious.
Left side of the image: a large monitor mounted on the left wall, its screen facing RIGHT toward the students, showing a lecture slide (abstract shapes only).
Just in front of that monitor (to its right): a teacher standing at a lectern. The teacher FACES RIGHT, toward the students, with their BACK to the big monitor. The teacher cannot see the monitor behind them. The teacher looks down at a MacBook on the lectern; the laptop screen faces the teacher and shows a small floating preview window outlined in orange ({ORANGE}) that mirrors the big monitor behind them.
A subtle dotted orange line goes from the big monitor behind the teacher to the preview window on the laptop.
Right side of the image: several students sitting at desks, FACING LEFT toward the teacher and the big monitor, seen in profile.
Palette: soft off-white and light gray room, indigo-navy accents, cool blue screen light, orange highlights. Style: clean modern flat vector illustration, friendly, minimal detail, professional, high quality. No text, no letters, no logos, no watermark."""),
}


def generate(name: str, key: str) -> None:
    filename, aspect, prompt = JOBS[name]
    body = json.dumps({
        "contents": [{"parts": [{"text": prompt}]}],
        "generationConfig": {"responseModalities": ["IMAGE"], "imageConfig": {"aspectRatio": aspect, "imageSize": "2K"}},
    }).encode()
    req = urllib.request.Request(
        f"https://generativelanguage.googleapis.com/v1beta/models/{MODEL}:generateContent",
        data=body, headers={"Content-Type": "application/json", "x-goog-api-key": key})
    for wait in (10, 30, 60, None):   # 429 は指数バックオフ
        try:
            with urllib.request.urlopen(req, timeout=300) as res:
                data = json.load(res)
            break
        except urllib.error.HTTPError as e:
            if e.code != 429 or wait is None:
                sys.exit(f"{name}: HTTP {e.code} {e.read().decode()[:500]}")
            print(f"{name}: 429, {wait}s 待って再試行")
            time.sleep(wait)
    parts = data["candidates"][0]["content"]["parts"]
    image = next((p["inlineData"] for p in parts if "inlineData" in p), None)
    if not image:
        sys.exit(f"{name}: 画像が返りませんでした: {json.dumps(data)[:500]}")
    out = ROOT / "images" / filename
    raw = out.with_suffix("." + image["mimeType"].split("/")[-1])
    raw.write_bytes(base64.b64decode(image["data"]))
    if raw != out:   # JPEG などで返ったら PNG に揃える
        from PIL import Image
        Image.open(raw).save(out)
        raw.unlink()
    print(f"{name}: wrote {out}")


def main() -> None:
    key = (Path.home() / ".gemini_tmp_key").read_text().strip()
    for i, name in enumerate(sys.argv[1:] or JOBS):
        if i:
            time.sleep(4)   # 20 RPM 制限に余裕を持たせる
        generate(name, key)


if __name__ == "__main__":
    main()
