from PIL import Image
import os
names = [f"stage-{i}.webp" for i in range(1, 9)]
thumbs = [Image.open(os.path.join("docs/assets/img", n)).convert("RGB") for n in names]
w, h = 320, 213
cols, rows = 4, 2
sheet = Image.new("RGB", (cols*w + (cols+1)*8, rows*h + (rows+1)*8), (10, 24, 19))
for i, im in enumerate(thumbs):
    im = im.resize((w, h), Image.LANCZOS)
    c, r = i % cols, i // cols
    sheet.paste(im, (8 + c*(w+8), 8 + r*(h+8)))
sheet.save("C:/Users/Zain/AppData/Local/Temp/_stages.png")
print(sheet.size)
