from PIL import Image
import os

SRC = "C:/Users/Zain/AppData/Local/Temp"
OUT = "docs/assets/img"
os.makedirs(OUT, exist_ok=True)

def save_webp(im, name, q=82):
    p = os.path.join(OUT, name)
    im.save(p, "WEBP", quality=q, method=6)
    print(f"{name}: {im.size} {os.path.getsize(p)//1024}KB")

# hero: dawn garden, full phone frame
hero = Image.open(os.path.join(SRC, "_garden-night-close.png")).convert("RGB")
save_webp(hero.resize((720, 1280), Image.LANCZOS), "hero-garden.webp", 84)

# app screens at half scale (displayed ~270px wide)
for src, name in [("_counter.png", "screen-counter.webp"), ("_audio2.png", "screen-audio.webp")]:
    im = Image.open(os.path.join(SRC, src)).convert("RGB")
    save_webp(im.resize((540, 960), Image.LANCZOS), name, 80)

# tier cards: square crops from evolution stills
def square_crop(path, box_center_y=0.55, size_ratio=0.82):
    im = Image.open(path).convert("RGB")
    w, h = im.size
    side = int(min(w, h) * size_ratio)
    left = (w - side) // 2
    top = int(h * box_center_y) - side // 2
    top = max(0, min(top, h - side))
    return im.crop((left, top, left + side, top + side)).resize((560, 560), Image.LANCZOS)

tiers = [
    ("docs/evolution/2026-11-12-trees-and-tiers/02-tree-tier-1.jpg", "tier-1.webp", 0.55),
    ("docs/evolution/2026-11-12-trees-and-tiers/04-tree-tier-5.jpg", "tier-5.webp", 0.55),
]
for path, name, cy in tiers:
    save_webp(square_crop(path, cy, 0.9), name, 82)

# journey wide shot (river)
river = Image.open("docs/evolution/2026-11-19-celestial-river/02-after-full.jpg").convert("RGB")
save_webp(river.resize((900, 1047), Image.LANCZOS), "journey-river.webp", 80)

# icons
icon = Image.open("assets/images/official_jannati_icon_1024.png").convert("RGBA")
for size in (512, 192, 180, 48, 32, 16):
    ic = icon.resize((size, size), Image.LANCZOS)
    ic.save(os.path.join(OUT, f"icon-{size}.png"))
    print(f"icon-{size}.png ok")

# og base: hero with gradient-free letterbox (text added later via HTML shot)
