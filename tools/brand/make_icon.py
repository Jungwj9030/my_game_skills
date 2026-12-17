"""App icon: the first letter of the logo on a dark tile with the red arrow."""
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
FONT, OUT = sys.argv[1], sys.argv[2]
S = 1024
img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
d = ImageDraw.Draw(img)
d.rounded_rectangle((24, 24, S - 24, S - 24), radius=180, fill=(22, 23, 27, 255))
# red arrow pointing down-right (south)
arrow = Image.new("L", (S, S), 0)
ad = ImageDraw.Draw(arrow)
ad.polygon([(150, 600), (690, 740), (700, 640), (900, 800), (650, 930), (665, 840), (130, 700)], fill=255)
arrow = arrow.filter(ImageFilter.GaussianBlur(3))
img.paste(Image.new("RGBA", (S, S), (168, 22, 24, 255)), (0, 0), arrow)
f = ImageFont.truetype(FONT, 640)
t = Image.new("L", (S, S), 0)
td = ImageDraw.Draw(t)
bb = td.textbbox((0, 0), "남", font=f)
td.text(((S - (bb[2] - bb[0])) // 2 - bb[0], 120 - bb[1]), "남", font=f, fill=255)
sh = t.filter(ImageFilter.MaxFilter(21)).filter(ImageFilter.GaussianBlur(10))
img.paste(Image.new("RGBA", (S, S), (6, 6, 8, 255)), (0, 0), sh.point(lambda v: int(v * 0.8)))
img.paste(Image.new("RGBA", (S, S), (236, 231, 219, 255)), (0, 0), t)
mask = Image.new("L", (S, S), 0)
ImageDraw.Draw(mask).rounded_rectangle((24, 24, S - 24, S - 24), radius=180, fill=255)
img.putalpha(Image.fromarray(np.minimum(np.asarray(img.getchannel("A")), np.asarray(mask))))
img.resize((256, 256), Image.LANCZOS).save(OUT)
