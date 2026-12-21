"""Copy approved cut-outs into the app: WebP (max 512 px) + library.json + ATTRIBUTION.md.
Usage: python bundle.py catalog.json approved.json app_dir repo_root
approved.json: {"<entry id>": {"dir": ..., "file": ..., "title": ..., "author": ..., "license": ..., "page": ..., "note": optional}}"""
import json, os, sys
from PIL import Image

catalog = {e["id"]: e for e in json.load(open(sys.argv[1]))}
approved = json.load(open(sys.argv[2]))
app_dir, repo = sys.argv[3], sys.argv[4]
lib_dir = os.path.join(app_dir, "GearLibrary")
os.makedirs(lib_dir, exist_ok=True)
for f in os.listdir(lib_dir):
    os.remove(os.path.join(lib_dir, f))
out, credits = [], []
for eid, a in sorted(approved.items()):
    e = catalog[eid]
    im = Image.open(os.path.join(a["dir"], a["file"])).convert("RGBA")
    bb = im.getchannel("A").point(lambda v: 255 if v > 20 else 0).getbbox()
    if bb:
        im = im.crop(bb)
    im.thumbnail((512, 512), Image.LANCZOS)
    name = "gear-" + eid
    im.save(os.path.join(lib_dir, name + ".webp"), "WEBP", quality=86, method=6)
    title = a["title"].replace("File:", "")
    out.append({"id": eid, "kind": e["kind"], "brand": e["brand"], "display": e["display"], "keys": e["keys"],
                "file": name, "title": title, "author": a.get("author") or None, "license": a["license"], "page": a.get("page")})
    note = a.get("note", "background removed")
    credits.append(f'- {e["brand"]} {e["display"]} ({e["kind"]}): [{title}]({a.get("page")}), '
                   f'{a.get("author") or "unknown author"}, {a["license"]}; {note}.')
json.dump(out, open(os.path.join(lib_dir, "library.json"), "w"), ensure_ascii=False, separators=(",", ":"))
with open(os.path.join(repo, "ATTRIBUTION.md"), "w") as f:
    f.write("# Gear image credits\n\nGear photos bundled in the app come from Wikimedia Commons under the licences listed. "
            "Backgrounds were removed and images cropped and resized; each edited image keeps the licence of its source.\n\n")
    f.write("\n".join(credits) + "\n")
size = sum(os.path.getsize(os.path.join(lib_dir, x)) for x in os.listdir(lib_dir))
print(len(out), "images,", round(size / 1e6, 2), "MB")
