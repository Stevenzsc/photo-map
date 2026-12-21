"""Contact sheets for visual review: each candidate on a checkerboard so leftover background is easy to spot.
Usage: python sheets.py outdir catalog.json [per_sheet]"""
import json, os, sys
from PIL import Image, ImageDraw

def checker(w, h, s=12):
    im = Image.new("RGB", (w, h), (255, 255, 255))
    d = ImageDraw.Draw(im)
    for y in range(0, h, s):
        for x in range(0, w, s):
            if (x // s + y // s) % 2:
                d.rectangle([x, y, x + s - 1, y + s - 1], fill=(205, 205, 205))
    return im

outdir, catalog = sys.argv[1], json.load(open(sys.argv[2]))
per = int(sys.argv[3]) if len(sys.argv) > 3 else 12
names = {e["id"]: e["display"] for e in catalog}
p = os.path.join(outdir, "candidates.json")
res = json.load(open(p)) if os.path.exists(p) else {}
items = [(eid, c) for eid, cs in res.items() for c in cs]
cell, cols = 240, 5
os.makedirs(os.path.join(outdir, "sheets"), exist_ok=True)
for n in range(0, len(items), per):
    chunk = items[n:n + per]
    rows = (len(chunk) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * cell, rows * (cell + 34)), (40, 40, 40))
    d = ImageDraw.Draw(sheet)
    for k, (eid, c) in enumerate(chunk):
        x, y = (k % cols) * cell, (k // cols) * (cell + 34)
        bg = checker(cell - 8, cell - 8)
        im = Image.open(os.path.join(outdir, c["file"])).convert("RGBA")
        im.thumbnail((cell - 16, cell - 16))
        bg.paste(im, ((bg.width - im.width) // 2, (bg.height - im.height) // 2), im)
        sheet.paste(bg, (x + 4, y + 4))
        d.text((x + 6, y + cell - 2), f"#{n + k} {names.get(eid, eid)[:34]}", fill=(255, 255, 255))
        d.text((x + 6, y + cell + 14), c["file"].split("--")[-1].replace(".png", "") + " " + c["license"][:28], fill=(180, 180, 180))
    sheet.save(os.path.join(outdir, "sheets", f"sheet-{n // per:03d}.jpg"), quality=82)
print(len(items), "candidates")
