"""Draws the game logo as a transparent PNG.

Usage: python3 make_logo.py OUT.png [TITLE] [SUBTITLE]
"""
import sys, math
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageChops

import os
HERE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "fonts") + "/"
OUT = sys.argv[1]
TITLE = sys.argv[2] if len(sys.argv) > 2 else "남쪽으로"
SUB = sys.argv[3] if len(sys.argv) > 3 else "SOUTHBOUND"
W, H = 2000, 900
rng = np.random.default_rng(7)


def noise(w, h, scale, octaves=4, seed=0):
    r = np.random.default_rng(seed)
    out = np.zeros((h, w), np.float32)
    amp, tot = 1.0, 0.0
    s = scale
    for _ in range(octaves):
        gw, gh = max(2, int(w / s) + 2), max(2, int(h / s) + 2)
        g = Image.fromarray((r.random((gh, gw)) * 255).astype(np.uint8))
        g = g.resize((w, h), Image.BICUBIC)
        out += np.asarray(g, np.float32) / 255 * amp
        tot += amp
        amp *= 0.5
        s /= 2.2
    return out / tot


def grunge(alpha, strength, seed):
    """Eats speckles and chips out of an alpha mask (worn road paint)."""
    a = np.asarray(alpha, np.float32) / 255
    n1 = noise(W, H, 60, 5, seed)
    n2 = rng.random((H, W)).astype(np.float32)
    hole = (n1 > 0.56 + (1 - strength) * 0.22).astype(np.float32) * (noise(W, H, 5, 2, seed + 5) > 0.5)
    fine = (n2 > 0.997).astype(np.float32)
    edge = np.asarray(Image.fromarray((a * 255).astype(np.uint8)).filter(ImageFilter.MinFilter(9)), np.float32) / 255
    rim = np.clip(a - edge, 0, 1)
    chip = rim * (noise(W, H, 40, 3, seed + 1) > 0.62)
    a = a * (1 - hole * 0.85) * (1 - fine) * (1 - chip)
    return Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8))


font = ImageFont.truetype(HERE + "BlackHanSans-Regular.ttf", 330)
sub_font = ImageFont.truetype("/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf", 62)

# --- title mask -----------------------------------------------------------
tm = Image.new("L", (W, H), 0)
d = ImageDraw.Draw(tm)
bb = d.textbbox((0, 0), TITLE, font=font)
tw, th = bb[2] - bb[0], bb[3] - bb[1]
tx, ty = (W - tw) // 2 - bb[0], 150 - bb[1]
d.text((tx, ty), TITLE, font=font, fill=255)
title_box = (tx + bb[0], ty + bb[1], tx + bb[2], ty + bb[3])

# --- red brush stroke behind (spray-painted road mark) --------------------
bm = Image.new("L", (W, H), 0)
bd = ImageDraw.Draw(bm)
x0, x1 = title_box[0] - 70, title_box[2] + 90
yc = title_box[3] - 40
pts_top, pts_bot = [], []
steps = 60
for i in range(steps + 1):
    t = i / steps
    x = x0 + (x1 - x0) * t
    y = yc - 40 + 70 * t + math.sin(t * 9) * 4
    half = 58 * (0.55 + 0.45 * math.sin(math.pi * min(1, t * 1.15))) + rng.normal(0, 4)
    pts_top.append((x, y - half))
    pts_bot.append((x, y + half + rng.normal(0, 3)))
bd.polygon(pts_top + pts_bot[::-1], fill=255)
# arrow head pointing down-right at the stroke's end: "go south"
ax, ay = x1 - 10, yc + 30
ang = math.atan2(70, x1 - x0)
def rot(px, py):
    c, s_ = math.cos(ang), math.sin(ang)
    return (ax + px * c - py * s_, ay + px * s_ + py * c)
bd.polygon([rot(-50, -125), rot(125, 0), rot(-50, 135)], fill=255)
# drips
for _ in range(9):
    dx = rng.uniform(x0 + 60, x1 - 120)
    t = (dx - x0) / (x1 - x0)
    dy = yc - 40 + 70 * t + 40
    ln = rng.uniform(30, 140)
    wd = rng.uniform(5, 11)
    bd.rounded_rectangle((dx, dy, dx + wd, dy + ln), radius=wd / 2, fill=255)
bm = bm.filter(ImageFilter.GaussianBlur(2.5))
# dry-brush streaks along the stroke
streak = noise(W, H, 6, 2, 11)
streak = np.asarray(Image.fromarray((streak * 255).astype(np.uint8)).resize((W // 12, H)).resize((W, H)), np.float32) / 255
ba = np.asarray(bm, np.float32) / 255 * np.clip(0.55 + streak * 0.7, 0, 1)
bm = grunge(Image.fromarray((ba * 255).astype(np.uint8)), 0.6, 21)

# --- subtitle ---------------------------------------------------------------
sm = Image.new("L", (W, H), 0)
sd = ImageDraw.Draw(sm)
spaced = "  ".join(SUB) if SUB.isascii() else SUB
sb = sd.textbbox((0, 0), spaced, font=sub_font)
sw = sb[2] - sb[0]
sy = title_box[3] + 120
sx = (W - sw) // 2 - sb[0]
sd.text((sx, sy), spaced, font=sub_font, fill=255)
ly = sy + (sb[1] + sb[3]) // 2
sd.rectangle((sx - 230, ly - 3, sx - 50, ly + 3), fill=255)
sd.rectangle((sx + sw + 50, ly - 3, sx + sw + 230, ly + 3), fill=255)

# --- compose ----------------------------------------------------------------
img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
red = Image.new("RGBA", (W, H), (168, 22, 24, 255))
img.paste(red, (0, 0), bm)

tg = grunge(tm, 0.35, 3)
# dark drop shadow so it reads on any picture
shadow = tm.filter(ImageFilter.MaxFilter(15)).filter(ImageFilter.GaussianBlur(10))
sh = Image.new("RGBA", (W, H), (8, 8, 10, 255))
sh.putalpha(shadow.point(lambda v: int(v * 0.75)))
img = Image.alpha_composite(img, Image.composite(sh, Image.new("RGBA", (W, H)), shadow))
bone = Image.new("RGBA", (W, H), (236, 231, 219, 255))
# a faint vertical tone so the letters aren't flat
grad = np.linspace(1.0, 0.86, H, dtype=np.float32)[:, None] * np.ones((1, W), np.float32)
bone_np = np.asarray(bone, np.float32)
bone_np[..., :3] *= grad[..., None]
bone = Image.fromarray(bone_np.astype(np.uint8), "RGBA")
img.paste(bone, (0, 0), tg)

ssh = sm.filter(ImageFilter.MaxFilter(7)).filter(ImageFilter.GaussianBlur(5))
s2 = Image.new("RGBA", (W, H), (8, 8, 10, 255))
s2.putalpha(ssh.point(lambda v: int(v * 0.7)))
img = Image.alpha_composite(img, s2)
img.paste(Image.new("RGBA", (W, H), (214, 208, 196, 255)), (0, 0), sm)

img = img.crop(img.getbbox())
img.save(OUT)
print(OUT, img.size)
