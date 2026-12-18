from PIL import Image
import os
a = Image.open(r"C:/Users/Zain/AppData/Local/Temp/_audio4.png").convert("RGB")
band = a.crop((0, 520, 1080, 1040))
p = "docs/assets/img/screen-audio.webp"
band.save(p, "WEBP", quality=88, method=6)
print(band.size, os.path.getsize(p)//1024, "KB")
