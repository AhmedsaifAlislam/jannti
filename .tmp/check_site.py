import re, os, sys
root = "docs"
pages = ["index.html", "journey.html", "privacy.html", "404.html"]
missing = []
anchors = {}
for p in pages:
    path = os.path.join(root, p)
    html = open(path, encoding="utf-8").read()
    anchors[p] = set(re.findall(r'id="([^"]+)"', html))
    for m in re.finditer(r'(?:src|href)="([^"]+)"', html):
        u = m.group(1)
        if u.startswith(("http://", "https://", "#", "mailto:", "data:")):
            continue
        f = u.split("#")[0].split("?")[0]
        if not f:
            continue
        target = os.path.join(root, f)
        if not os.path.exists(target):
            missing.append((p, u))
print("missing local refs:", len(missing))
for p, u in missing:
    print("  ", p, "->", u)

# anchor targets across pages
for p in pages:
    html = open(os.path.join(root, p), encoding="utf-8").read()
    for m in re.finditer(r'href="([^"#]*)#([^"]+)"', html):
        tgt, frag = m.group(1), m.group(2)
        if tgt.startswith("http"):
            continue
        tgt = tgt or p
        if tgt not in anchors:
            print("unknown page for anchor:", p, "->", tgt)
        elif frag not in anchors[tgt]:
            print("broken anchor:", p, "->", tgt + "#" + frag)

# duplicate ids
for p in pages:
    html = open(os.path.join(root, p), encoding="utf-8").read()
    ids = re.findall(r'id="([^"]+)"', html)
    dup = {i for i in ids if ids.count(i) > 1}
    if dup:
        print("duplicate ids in", p, dup)
print("done")
