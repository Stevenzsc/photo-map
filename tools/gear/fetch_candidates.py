"""Download candidate gear photos from Wikimedia Commons (free licences only),
remove the background with rembg, and write review sheets.
Usage: python fetch_candidates.py catalog.json outdir [group]"""
import io, json, os, re, sys, time, urllib.parse, urllib.request
from PIL import Image, ImageDraw, ImageFont

UA = "PhotoMapGearLibrary/1.0 (personal photo album app; image curation script)"
API = "https://commons.wikimedia.org/w/api.php"
BAD = ["sample", "taken", "shotwith", "photoby", "box", "manual", "logo", "diagram", "sensor", "screenshot",
       "teardown", "disassembl", "inside", "pcb", "board", "chip", "mount", "cutaway", "x-ray", "xray"]

def squash(s):
    return re.sub(r"[^0-9a-z]", "", s.lower().replace("α", "alpha"))

def get(url, tries=8):
    import urllib.error
    for i in range(tries):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA})
            with urllib.request.urlopen(req, timeout=40) as r:
                data = r.read()
            if b"cirrussearch-too-busy" in data[:400]:
                raise RuntimeError("search busy")
            return data
        except urllib.error.HTTPError as e:
            if i == tries - 1:
                raise
            wait = int(e.headers.get("Retry-After") or 0) if e.code == 429 else 0
            time.sleep(max(wait, 3 + 4 * i))
        except Exception:
            if i == tries - 1:
                raise
            time.sleep(3 + 4 * i)

def api(params):
    params = dict(params, format="json", formatversion="2")
    return json.loads(get(API + "?" + urllib.parse.urlencode(params)))

def strip_html(s):
    return re.sub(r"\s+", " ", re.sub(r"<[^>]+>", "", s or "")).strip()

def tokens(q):
    stop = {"mm", "f", "lens", "camera", "digital", "back", "rear", "generation", "the"}
    return [t for t in re.split(r"[^0-9a-z]+", q.lower().replace("α", "alpha ")) if t and t not in stop]

def title_ok(title, entry, query):
    t = squash(title.replace("File:", ""))
    if any(b in t for b in BAD):
        return False
    brand = entry["brand"].lower().replace(" ", "")
    if entry["brand"] != "Apple" and brand not in t and not (entry["brand"] == "Panasonic" and ("lumix" in t or "leica" in t)):
        return False
    for tok in tokens(query.replace(entry["brand"], "")):
        if tok not in t:
            return False
    return True

def lenient_ok(title, e):
    t = squash(title.replace("File:", ""))
    if any(b in t for b in BAD):
        return False
    if e["brand"] != "Apple" and not any(w in t for w in e.get("brand_words", [])):
        return False
    for a in e.get("alts", []):
        start = 0
        while True:
            i = t.find(a, start)
            if i < 0:
                break
            start = i + 1
            if a[0].isdigit() and i > 0 and t[i - 1].isdigit():
                continue
            nxt = t[i + len(a):i + len(a) + 6]
            if (nxt[:1].isdigit() and e["kind"] != "lens") or any(nxt.startswith(b) for b in e.get("bad_next", [])):
                continue
            if not e.get("roman") and not e.get("need_after") and (nxt.startswith("ii") or nxt.startswith("mk2") or nxt.startswith("markii")):
                continue
            if e.get("need_after") and e["need_after"] not in t[i + len(a):]:
                continue
            return True
    return False

def search(entry, retry=False):
    seen, found = set(), []
    for q in (entry.get("retry_queries", []) if retry else entry["queries"]):
        r = api({"action": "query", "generator": "search", "gsrsearch": q + " filetype:bitmap", "gsrnamespace": "6",
                 "gsrlimit": "20", "prop": "imageinfo", "iiprop": "url|mime|size|extmetadata", "iiurlwidth": "1400",
                 "iiextmetadatafilter": "LicenseShortName|Artist|UsageTerms"})
        pages = sorted(r.get("query", {}).get("pages", []), key=lambda p: p.get("index", 99))
        for p in pages:
            title = p["title"]
            ok = lenient_ok(title, entry) if retry else title_ok(title, entry, q)
            if title in seen or not ok:
                continue
            info = (p.get("imageinfo") or [{}])[0]
            if info.get("mime") not in ("image/jpeg", "image/png"):
                continue
            meta = info.get("extmetadata", {})
            lic = strip_html(meta.get("LicenseShortName", {}).get("value"))
            if not lic or "fair use" in lic.lower() or "non-free" in lic.lower():
                continue
            seen.add(title)
            found.append({"title": title, "thumb": info.get("thumburl") or info.get("url"),
                          "page": info.get("descriptionurl"), "license": lic,
                          "author": strip_html(meta.get("Artist", {}).get("value"))[:120],
                          "width": info.get("width"), "height": info.get("height")})
        if len(found) >= 4:
            break
    # Shorter titles (closer to the model name) first
    found.sort(key=lambda c: len(squash(c["title"])))
    return found[:3]

def cutout(img, session):
    from rembg import remove
    out = remove(img, session=session, post_process_mask=True)
    bbox = out.getchannel("A").point(lambda a: 255 if a > 24 else 0).getbbox()
    if not bbox:
        return None
    pad = 8
    bbox = (max(0, bbox[0] - pad), max(0, bbox[1] - pad), min(out.width, bbox[2] + pad), min(out.height, bbox[3] + pad))
    return out.crop(bbox)

def camera_closeup(cut):
    """For phone backs: the camera module sits in the top-left corner."""
    w, h = cut.size
    side = int(min(w, h) * (0.62 if w < h else 0.5))
    return cut.crop((0, 0, side, side))

def main():
    catalog = json.load(open(sys.argv[1]))
    outdir = sys.argv[2]
    group = sys.argv[3] if len(sys.argv) > 3 else ""
    retry = os.environ.get("RETRY_IDS", "")
    retry_ids = set(retry.split(",")) if retry else set()
    os.makedirs(outdir, exist_ok=True)
    from rembg import new_session
    session = new_session(os.environ.get("REMBG_MODEL", "isnet-general-use"))
    results = {}
    resfile = os.path.join(outdir, "candidates.json")
    if os.path.exists(resfile):
        results = json.load(open(resfile))
    for e in catalog:
        if retry_ids and e["id"] not in retry_ids:
            continue
        if (group and e.get("group") != group and not retry_ids) or e["id"] in results:
            continue
        cands = []
        try:
            for i, c in enumerate(search(e, retry=bool(retry_ids))):
                raw = Image.open(io.BytesIO(get(c["thumb"]))).convert("RGB")
                raw.thumbnail((1400, 1400))
                cut = cutout(raw, session)
                if cut is None:
                    continue
                if e["kind"] == "phonelens" and "camera" not in c["title"].lower():
                    cut = camera_closeup(cut)
                name = f'{e["id"]}--{i}.png'
                cut.save(os.path.join(outdir, name))
                cands.append(dict(c, file=name))
        except Exception as ex:
            print("error", e["id"], ex, file=sys.stderr)
        results[e["id"]] = cands
        print(e["id"], len(cands), flush=True)
        json.dump(results, open(resfile, "w"), ensure_ascii=False, indent=1)
        time.sleep(1.0)

if __name__ == "__main__":
    main()
