"""Copy approved cut-outs into the app: WebP (max 512 px) + library.json + ATTRIBUTION.md.
Usage: python bundle.py catalog.json candidates_dir approved.json app_dir repo_root
approved.json: {"<entry id>": "<candidate file name>", ...}"""
import json, os, sys
from PIL import Image

catalog = {e["id"]: e for e in json.load(open(sys.argv[1]))}
cand_dir = sys.argv[2]
approved = json.load(open(sys.argv[3]))
app_dir = sys.argv[4]
repo = sys.argv[5]
cands = json.load(open(os.path.join(cand_dir, "candidates.json")))
lib_dir = os.path.join(app_dir, "GearLibrary")
os.makedirs(lib_dir, exist_ok=True)
for f in os.listdir(lib_dir):
    if f.endswith(".webp"):
        os.remove(os.path.join(lib_dir, f))
out, credits = [], []
for eid, fname in sorted(approved.items()):
    e = catalog[eid]
    c = next(c for c in cands[eid] if c["file"] == fname)
    im = Image.open(os.path.join(cand_dir, fname)).convert("RGBA")
    im.thumbnail((512, 512))
    name = "gear-" + eid
    im.save(os.path.join(lib_dir, name + ".webp"), "WEBP", quality=88, method=6)
    out.append({"id": eid, "kind": e["kind"], "brand": e["brand"], "display": e["display"], "keys": e["keys"],
                "file": name, "title": c["title"].replace("File:", ""), "author": c["author"], "license": c["license"],
                "page": c["page"]})
    credits.append(f'- **{e["brand"]} {e["display"]}** ({e["kind"]}): [{c["title"].replace("File:", "")}]({c["page"]}), '
                   f'{c["author"] or "unknown author"}, {c["license"]}. Background removed.')
json.dump(out, open(os.path.join(lib_dir, "library.json"), "w"), ensure_ascii=False, indent=0)
with open(os.path.join(repo, "ATTRIBUTION.md"), "w") as f:
    f.write("# Gear image credits\n\nGear photos are from Wikimedia Commons under the licences listed. "
            "Backgrounds were removed and images resized; the edited images keep the same licence.\n\n")
    f.write("\n".join(credits) + "\n")
size = sum(os.path.getsize(os.path.join(lib_dir, x)) for x in os.listdir(lib_dir))
print(len(out), "images,", round(size / 1e6, 1), "MB")
