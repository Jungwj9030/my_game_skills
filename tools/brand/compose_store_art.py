"""Grades the in-game key shot and cuts every store / library image.

Usage: python3 compose.py KEY.png LOGO.png OUTDIR
"""
import sys, os
import numpy as np
from PIL import Image, ImageFilter, ImageEnhance

KEY, LOGO, OUT, TALL = sys.argv[1:5]
os.makedirs(OUT, exist_ok=True)


def grade(img: Image.Image) -> Image.Image:
    a = np.asarray(img.convert("RGB"), np.float32) / 255
    lum = a @ np.array([0.299, 0.587, 0.114], np.float32)
    # lift the mids a little, keep the blacks
    a = np.clip(a * 1.18, 0, 1) ** 0.92
    # split tone: cold shadows, warm (flashlight) highlights
    sh = (1 - lum)[..., None] ** 2
    hi = lum[..., None] ** 1.5
    a = a + sh * np.array([-0.012, 0.004, 0.03]) + hi * np.array([0.05, 0.025, -0.03])
    # vignette
    h, w = lum.shape
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    d = ((xx / w - 0.55) ** 2 * 1.2 + (yy / h - 0.55) ** 2 * 1.6) ** 0.5
    a *= np.clip(1.15 - d * 0.95, 0.35, 1.0)[..., None]
    out = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8))
    return ImageEnhance.Contrast(out).enhance(1.08)


def grain(img: Image.Image, amt=6) -> Image.Image:
    a = np.asarray(img, np.float32)
    n = np.random.default_rng(3).normal(0, amt, a.shape[:2])[..., None]
    return Image.fromarray(np.clip(a + n, 0, 255).astype(np.uint8))


def fit_crop(img, w, h, cx=0.5, cy=0.5):
    """Scale to cover w×h, then crop around (cx, cy) as fractions."""
    s = max(w / img.width, h / img.height)
    im = img.resize((round(img.width * s), round(img.height * s)), Image.LANCZOS)
    x = int(np.clip(im.width * cx - w / 2, 0, im.width - w))
    y = int(np.clip(im.height * cy - h / 2, 0, im.height - h))
    return im.crop((x, y, x + w, y + h))


def darken_band(img, side="top", frac=0.45, strength=0.75):
    a = np.asarray(img, np.float32)
    h, w = a.shape[:2]
    if side in ("top", "bottom"):
        t = np.linspace(0, 1, h, dtype=np.float32)
        if side == "bottom":
            t = t[::-1]
        m = np.clip(1 - t / frac, 0, 1) ** 1.5 * strength
        a *= (1 - m)[:, None, None]
    else:
        t = np.linspace(0, 1, w, dtype=np.float32)
        if side == "right":
            t = t[::-1]
        m = np.clip(1 - t / frac, 0, 1) ** 1.5 * strength
        a *= (1 - m)[None, :, None]
    return Image.fromarray(a.astype(np.uint8))


def put_logo(img, logo, width_frac, cx, cy):
    lw = int(img.width * width_frac)
    lg = logo.resize((lw, round(logo.height * lw / logo.width)), Image.LANCZOS)
    x = int(img.width * cx - lg.width / 2)
    y = int(img.height * cy - lg.height / 2)
    base = img.convert("RGBA")
    base.alpha_composite(lg, (max(0, x), max(0, y)))
    return base.convert("RGB")


key = grade(Image.open(KEY))
tall = grade(Image.open(TALL))
tall.save(f"{OUT}/keyart_tall_clean_1500x1800.png")
logo = Image.open(LOGO).convert("RGBA")
key.save(f"{OUT}/keyart_clean_2560x1440.png")

# key art with logo (wide, for posts / press)
k = put_logo(darken_band(key, "top", 0.5, 0.7), logo, 0.42, 0.5, 0.2)
grain(k).save(f"{OUT}/keyart_2560x1440.png")
grain(k.resize((1920, 1080), Image.LANCZOS), 4).save(f"{OUT}/keyart_1920x1080.png")

specs = [
    # name, w, h, crop cx, cy, logo width frac, logo cx, cy, dark side
    ("steam_header_capsule_920x430", 920, 430, 0.5, 0.42, 0.5, 0.5, 0.25, "top"),
    ("steam_main_capsule_1232x706", 1232, 706, 0.5, 0.45, 0.46, 0.5, 0.22, "top"),
    ("steam_vertical_capsule_748x896", 748, 896, 0.5, 0.6, 0.86, 0.5, 0.15, "top"),
    ("steam_small_capsule_462x174", 462, 174, 0.55, 0.45, 0.86, 0.5, 0.52, None),
    ("steam_library_capsule_600x900", 600, 900, 0.5, 0.5, 0.88, 0.5, 0.13, "top"),
]
for name, w, h, cx, cy, lf, lx, ly, dark in specs:
    src = tall if h > w else key
    im = fit_crop(src, w, h, cx, cy)
    if dark:
        im = darken_band(im, dark, 0.55, 0.72)
    else:
        im = Image.fromarray((np.asarray(im, np.float32) * 0.42).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.2))
    im = put_logo(im, logo, lf, lx, ly)
    grain(im, 4).save(f"{OUT}/{name}.png")

# library hero: no logo, no text (Steam draws the logo on top)
hero = fit_crop(key, 3840, 1240, 0.5, 0.5)
grain(hero, 4).save(f"{OUT}/steam_library_hero_3840x1240.png")

# library logo: transparent, logo only
canvas = Image.new("RGBA", (1280, 720), (0, 0, 0, 0))
lw = 1180
lg = logo.resize((lw, round(logo.height * lw / logo.width)), Image.LANCZOS)
canvas.alpha_composite(lg, ((1280 - lw) // 2, (720 - lg.height) // 2))
canvas.save(f"{OUT}/steam_library_logo_1280x720.png")
print("done")
