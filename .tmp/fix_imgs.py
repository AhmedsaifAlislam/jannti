from PIL import Image
import os

def save(im, name, size=None, q=82):
    if size: im = im.resize(size, Image.LANCZOS)
    p = os.path.join("docs/assets/img", name)
    im.save(p, "WEBP", quality=q, method=6)
    print(name, im.size, os.path.getsize(p)//1024, "KB")

# ---- audio: crop the content band (0..1050 of 1920) and drop the empty bottom
a = Image.open("C:/Users/Zain/AppData/Local/Temp/_audio4.png").convert("RGB")
print("audio src", a.size)
band = a.crop((0, 24, 1080, 1072))          # 1080 x 1048
save(band, "screen-audio.webp", (760, 737), 84)

# ---- tier comparison: same camera, no app chrome (UI bars sit below y=780)
pairs = [
    ("docs/evolution/2026-11-12-trees-and-tiers/02-tree-tier-1.jpg", "tier-seedlings.webp"),
    ("docs/evolution/2026-11-12-trees-and-tiers/04-tree-tier-5.jpg", "tier-grown.webp"),
]
for src, name in pairs:
    im = Image.open(src).convert("RGB")
    print(name, "src", im.size)
    # 120..880 x 300..775  -> 760x475 (16:10), no top/bottom bars
    crop = im.crop((120, 300, 880, 775))
    save(crop, name, None, 84)
