from PIL import Image
import os
a = Image.open("C:/Users/Zain/AppData/Local/Temp/_audio4.png").convert("RGB")
mix = a.crop((0, 535, 1080, 985))
mix = mix.resize((820, 342), Image.LANCZOS)
p = "docs/assets/img/screen-audio.webp"
mix.save(p, "WEBP", quality=86, method=6)
print(p, mix.size, os.path.getsize(p)//1024, "KB")
os.remove("docs/assets/img/screen-audio-full.webp")
