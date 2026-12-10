from PIL import Image
import os
OUT = "docs/assets/img"

def save(im, name, size=None, q=84):
    if size: im = im.resize(size, Image.LANCZOS)
    p = os.path.join(OUT, name)
    im.save(p, "WEBP", quality=q, method=6)
    print(name, im.size, os.path.getsize(p)//1024, "KB")

# tiers: exact 16:10, no app chrome (bar starts ~y=735)
for src, name in [
    ("docs/evolution/2026-11-12-trees-and-tiers/02-tree-tier-1.jpg", "tier-seedlings.webp"),
    ("docs/evolution/2026-11-12-trees-and-tiers/04-tree-tier-5.jpg", "tier-grown.webp"),
]:
    im = Image.open(src).convert("RGB")
    save(im.crop((120, 255, 880, 730)), name, None, 86)

# audio: mixer block only (tabs + 4 layers), no cream player
a = Image.open("C:/Users/Zain/AppData/Local/Temp/_audio4.png").convert("RGB")
full = a.crop((0, 0, 1080, 1080))
save(full, "screen-audio-full.webp", (820, 820), 84)
mix = a.crop((0, 500, 1080, 1080))
save(mix, "screen-audio.webp", (820, 441), 86)
