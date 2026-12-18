from PIL import Image
im = Image.open(r"C:/Users/Zain/AppData/Local/Temp/_audio4.png").convert("RGB")
w, h = im.size
px = im.load()
# find rows where gold (r>190,g>150,b<110) is common
def gold_run(y):
    c = 0
    for x in range(0, w, 4):
        r, g, b = px[x, y]
        if r > 190 and g > 150 and b < 120:
            c += 1
    return c
prev = 0
for y in range(400, 700):
    c = gold_run(y)
    if c > 40 and prev <= 40:
        print("gold start", y, c)
    if c <= 40 and prev > 40:
        print("gold end", y, prev)
    prev = c
