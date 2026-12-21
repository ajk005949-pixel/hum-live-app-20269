#!/usr/bin/env python3
"""Generate HUM LIVE's transparent pink-heart Android launcher icons."""
from pathlib import Path
import math
from PIL import Image, ImageDraw, ImageFont

ROOT = Path("android/app/src/main/res")
S = 1024
image = Image.new("RGBA", (S, S), (0, 0, 0, 0))
mask = Image.new("L", (S, S), 0)
md = ImageDraw.Draw(mask)

def bezier(p0, p1, p2, p3, steps=80):
    points = []
    for i in range(steps + 1):
        t = i / steps
        u = 1 - t
        x = u**3*p0[0] + 3*u*u*t*p1[0] + 3*u*t*t*p2[0] + t**3*p3[0]
        y = u**3*p0[1] + 3*u*u*t*p1[1] + 3*u*t*t*p2[1] + t**3*p3[1]
        points.append((round(x), round(y)))
    return points

# Smooth heart silhouette, kept inside a transparent canvas.
path = []
segments = [
    ((512, 880), (400, 800), (100, 570), (100, 350)),
    ((100, 350), (100, 170), (310, 105), (512, 300)),
    ((512, 300), (714, 105), (924, 170), (924, 350)),
    ((924, 350), (924, 570), (624, 800), (512, 880)),
]
for seg in segments:
    pts = bezier(*seg)
    path.extend(pts if not path else pts[1:])
md.polygon(path, fill=255)

# Pink gradient clipped to the heart.
grad = Image.new("RGBA", (S, S), (0, 0, 0, 0))
pix = grad.load()
for y in range(S):
    for x in range(S):
        if mask.getpixel((x, y)):
            t = min(1.0, max(0.0, (x + y * 0.22) / (S * 1.22)))
            pix[x, y] = (255, int(76 + 24*t), int(165 + 48*t), 255)
image.alpha_composite(grad)
draw = ImageDraw.Draw(image)
draw.line(path + [path[0]], fill=(244, 0, 112, 255), width=24, joint="curve")

font_path = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
font_hum = ImageFont.truetype(font_path, 174)
font_live = ImageFont.truetype(font_path, 150)
def centered_text(text, y, font):
    box = draw.textbbox((0, 0), text, font=font, stroke_width=0)
    x = (S - (box[2] - box[0])) // 2
    draw.text((x, y), text, font=font, fill=(255, 255, 255, 255))

centered_text("HUM", 330, font_hum)
centered_text("LIVE", 515, font_live)

# Simple white video-camera mark with a pink play triangle.
draw.rounded_rectangle((370, 710, 650, 865), radius=42, fill=(255,255,255,255))
draw.polygon([(650, 752), (770, 690), (770, 885), (650, 823)], fill=(255,255,255,255))
draw.polygon([(475, 750), (475, 825), (545, 788)], fill=(255, 0, 126, 255))

# Legacy launcher icons for every Android density.
for density, size in {"mdpi":48, "hdpi":72, "xhdpi":96, "xxhdpi":144, "xxxhdpi":192}.items():
    folder = ROOT / f"mipmap-{density}"
    folder.mkdir(parents=True, exist_ok=True)
    image.resize((size, size), Image.Resampling.LANCZOS).save(folder / "ic_launcher.png", optimize=True)

# Adaptive icon foreground and transparent background: no square artwork.
adaptive = ROOT / "mipmap-anydpi-v26"
adaptive.mkdir(parents=True, exist_ok=True)
image.resize((432, 432), Image.Resampling.LANCZOS).save(ROOT / "mipmap-xxxhdpi" / "ic_launcher_foreground.png", optimize=True)
(adaptive / "ic_launcher.xml").write_text("""<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@android:color/transparent" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
</adaptive-icon>
""")
print("Generated transparent HUM LIVE heart launcher icons for all Android densities.")
