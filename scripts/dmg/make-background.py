# Fond de la fenêtre de l'installeur (660 × 460 points, 1x et 2x). Nécessite Pillow.
# Usage : python3 scripts/dmg/make-background.py scripts/dmg
import sys
from PIL import Image, ImageDraw, ImageFont

OUT = sys.argv[1]
SUP = "/System/Library/Fonts/Supplemental/"
PAPER, LEATHER, INK, SOFT, RED = (251, 247, 236), (91, 58, 34), (43, 38, 33), (110, 98, 84), (201, 71, 60)

def draw(scale):
    W, H = 660 * scale, 460 * scale
    s = lambda v: int(v * scale)
    im = Image.new("RGB", (W, H), PAPER)
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, W, s(64)], fill=LEATHER)
    d.line([s(28), s(64), s(28), H], fill=RED, width=max(1, s(1)))
    title = ImageFont.truetype(SUP + "Georgia Bold.ttf", s(24))
    sub = ImageFont.truetype(SUP + "Arial.ttf", s(13))
    small = ImageFont.truetype(SUP + "Arial Italic.ttf", s(11.5))
    d.text((s(44), s(17)), "Mac Money 2026", font=title, fill="white")
    d.text((W - s(24), s(26)), "Installation", font=sub, fill=(234, 219, 198), anchor="ra")
    # Flèche de l'app vers Applications
    y = s(160)
    d.line([s(250), y, s(398), y], fill=LEATHER, width=s(5))
    d.polygon([(s(412), y), (s(394), y - s(12)), (s(394), y + s(12))], fill=LEATHER)
    d.text((W // 2, s(254)), "Glissez Mac Money dans le dossier Applications", font=sub, fill=INK, anchor="ma")
    d.line([s(60), s(284), W - s(60), s(284)], fill=(217, 203, 176), width=max(1, s(1)))
    d.text((W // 2, s(434)), "À lire : premier lancement et notice d'utilisation", font=small, fill=SOFT, anchor="ma")
    return im

draw(1).save(f"{OUT}/background.png")
draw(2).save(f"{OUT}/background@2x.png")
