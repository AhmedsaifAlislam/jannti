from PIL import Image
import os
OUT = "docs/assets/img"
def crop(src, dst, size=(720, 480), q=78):
    im = Image.open(src).convert("RGB")
    tw, th = size
    target = tw / th
    w, h = im.size
    if w / h > target:
        nw = int(h * target); left = (w - nw) // 2; im = im.crop((left, 0, left + nw, h))
    else:
        nh = int(w / target); top = (h - nh) // 2; im = im.crop((0, top, w, top + nh))
    im = im.resize(size, Image.LANCZOS)
    p = os.path.join(OUT, dst); im.save(p, "WEBP", quality=q, method=6)
    print(dst, os.path.getsize(p)//1024, "KB")

crop("docs/evolution/2026-11-12-trees-and-tiers/02-tree-tier-1.jpg", "stage-1.webp")
crop("docs/evolution/2026-11-12-13-plateau/08-final-in-scene.jpg", "stage-2.webp")
crop("docs/evolution/2026-11-13-floating-island/07-wide-default-angle.jpg", "stage-3.webp")
crop("docs/evolution/2026-11-16-nature-island/04-home-framing.png", "stage-4.webp")
crop("docs/evolution/2026-11-17-jannati-tab/03-garden-immersive.jpg", "stage-5.webp")
crop("docs/evolution/2026-11-18-palm-sway/01-closeup.jpg", "stage-6.webp")
crop("docs/evolution/2026-11-19-celestial-river/02-after-full.jpg", "stage-7.webp")
crop("docs/evolution/2026-11-20-paradise-loader/05-after-scene.jpg", "stage-8.webp")
crop("docs/evolution/2026-11-12-trees-and-tiers/03-tree-tier-4.jpg", "tier-4.webp", (560, 560), 82)
