"""Builds catalog.json: the gear models the bundled image library covers,
with the EXIF names each one matches and the search words used to find photos."""
import json, re, sys

def squash(s):
    return re.sub(r"[^0-9a-z]", "", s.lower().replace("α", "alpha"))

entries = []

def dedupe(xs):
    out = []
    for x in xs:
        if x not in out:
            out.append(x)
    return out

def cam(brand, display, exif, queries=None):
    exif = exif if isinstance(exif, list) else [exif]
    entries.append({
        "id": "cam-" + squash(brand + display),
        "kind": "camera", "brand": brand, "display": display,
        "keys": sorted({squash(e) for e in exif}),
        "queries": dedupe((queries or [f"{brand} {display}"]) + [x if x.lower().startswith(brand.lower().split()[0]) else f"{brand} {x}" for x in exif]),
    })

def lens(brand, display, exif, queries):
    exif = exif if isinstance(exif, list) else [exif]
    entries.append({
        "id": "lens-" + squash(display),
        "kind": "lens", "brand": brand, "display": display,
        "keys": sorted({squash(e) for e in exif}),
        "queries": queries,
    })

# ---------- Panasonic Micro Four Thirds bodies (all) ----------
pana_bodies = [
    ("Lumix G1", "DMC-G1"), ("Lumix GH1", "DMC-GH1"), ("Lumix GF1", "DMC-GF1"), ("Lumix G2", "DMC-G2"),
    ("Lumix G10", "DMC-G10"), ("Lumix GH2", "DMC-GH2"), ("Lumix GF2", "DMC-GF2"), ("Lumix G3", "DMC-G3"),
    ("Lumix GF3", "DMC-GF3"), ("Lumix GX1", "DMC-GX1"), ("Lumix GF5", "DMC-GF5"), ("Lumix G5", "DMC-G5"),
    ("Lumix GH3", "DMC-GH3"), ("Lumix GF6", "DMC-GF6"), ("Lumix G6", "DMC-G6"), ("Lumix GX7", "DMC-GX7"),
    ("Lumix GM1", ["DMC-GM1", "DMC-GM1S"]), ("Lumix GH4", ["DMC-GH4", "DMC-GH4R"]), ("Lumix GM5", "DMC-GM5"),
    ("Lumix GF7", "DMC-GF7"), ("Lumix G7", "DMC-G7"), ("Lumix GX8", "DMC-GX8"), ("Lumix GF8", "DMC-GF8"),
    ("Lumix GX85", ["DMC-GX85", "DMC-GX80", "DMC-GX7MK2"]), ("Lumix G85", ["DMC-G85", "DMC-G80", "DMC-G81"]),
    ("Lumix GX850", ["DC-GX850", "DC-GX800", "DC-GF9"]), ("Lumix GH5", "DC-GH5"), ("Lumix G9", "DC-G9"),
    ("Lumix GX9", ["DC-GX9", "DC-GX7MK3"]), ("Lumix GH5S", "DC-GH5S"), ("Lumix GF10", ["DC-GF10", "DC-GF90", "DC-GX880"]),
    ("Lumix G95", ["DC-G95", "DC-G90", "DC-G91", "DC-G99"]), ("Lumix G100", ["DC-G100", "DC-G110", "DC-G100D"]),
    ("Lumix BGH1", "DC-BGH1"), ("Lumix GH5 II", "DC-GH5M2"), ("Lumix GH6", "DC-GH6"), ("Lumix G9 II", "DC-G9M2"),
    ("Lumix GH7", "DC-GH7"), ("Lumix G97", ["DC-G97", "DC-G90D"]), ("Lumix G7 (DMC-G70)", ["DMC-G70"]),
]
for display, exif in pana_bodies:
    cam("Panasonic", display, exif, [f"Panasonic {display}", f"{display}"])

# ---------- Panasonic Micro Four Thirds lenses (all Lumix G / Leica DG) ----------
pl = [
    ("Lumix G Vario 14-45mm F3.5-5.6", "LUMIX G VARIO 14-45/F3.5-5.6"),
    ("Lumix G Vario 45-200mm F4-5.6", "LUMIX G VARIO 45-200/F4.0-5.6"),
    ("Lumix G Vario 45-200mm F4-5.6 II", "LUMIX G VARIO 45-200/F4.0-5.6II"),
    ("Lumix G Vario 7-14mm F4", "LUMIX G VARIO 7-14/F4.0"),
    ("Lumix G Vario HD 14-140mm F4-5.8", "LUMIX G VARIO 14-140/F4.0-5.8"),
    ("Lumix G Vario 14-140mm F3.5-5.6", "LUMIX G VARIO 14-140/F3.5-5.6"),
    ("Lumix G Vario 14-140mm F3.5-5.6 II", "LUMIX G VARIO 14-140/F3.5-5.6II"),
    ("Lumix G 20mm F1.7", "LUMIX G 20/F1.7"),
    ("Lumix G 20mm F1.7 II", "LUMIX G 20/F1.7II"),
    ("Leica DG Macro-Elmarit 45mm F2.8", "LEICA DG MACRO-ELMARIT 45/F2.8"),
    ("Lumix G 14mm F2.5", "LUMIX G 14/F2.5"),
    ("Lumix G 14mm F2.5 II", "LUMIX G 14/F2.5II"),
    ("Lumix G Vario 14-42mm F3.5-5.6", "LUMIX G VARIO 14-42/F3.5-5.6"),
    ("Lumix G Vario 14-42mm F3.5-5.6 II", "LUMIX G VARIO 14-42/F3.5-5.6II"),
    ("Lumix G X Vario PZ 14-42mm F3.5-5.6", "LUMIX G VARIO PZ 14-42/F3.5-5.6"),
    ("Lumix G Vario 100-300mm F4-5.6", "LUMIX G VARIO 100-300/F4.0-5.6"),
    ("Lumix G Vario 100-300mm F4-5.6 II", "LUMIX G VARIO 100-300/F4.0-5.6II"),
    ("Lumix G Fisheye 8mm F3.5", ["LUMIX G FISHEYE 8/F3.5", "LUMIX G 8/F3.5"]),
    ("Leica DG Summilux 25mm F1.4", "LEICA DG SUMMILUX 25/F1.4"),
    ("Leica DG Summilux 25mm F1.4 II", "LEICA DG SUMMILUX 25/F1.4II"),
    ("Lumix G X Vario 12-35mm F2.8", "LUMIX G VARIO 12-35/F2.8"),
    ("Lumix G X Vario 12-35mm F2.8 II", "LUMIX G VARIO 12-35/F2.8II"),
    ("Lumix G X Vario 35-100mm F2.8", "LUMIX G VARIO 35-100/F2.8"),
    ("Lumix G X Vario 35-100mm F2.8 II", "LUMIX G VARIO 35-100/F2.8II"),
    ("Lumix G Vario 35-100mm F4-5.6", "LUMIX G VARIO 35-100/F4.0-5.6"),
    ("Lumix G X Vario PZ 45-175mm F4-5.6", "LUMIX G VARIO PZ 45-175/F4.0-5.6"),
    ("Lumix G Vario 45-150mm F4-5.6", "LUMIX G VARIO 45-150/F4.0-5.6"),
    ("Lumix G Vario 12-32mm F3.5-5.6", "LUMIX G VARIO 12-32/F3.5-5.6"),
    ("Lumix G Vario 12-60mm F3.5-5.6", "LUMIX G VARIO 12-60/F3.5-5.6"),
    ("Lumix G 25mm F1.7", "LUMIX G 25/F1.7"),
    ("Lumix G 42.5mm F1.7", "LUMIX G 42.5/F1.7"),
    ("Lumix G Macro 30mm F2.8", "LUMIX G MACRO 30/F2.8"),
    ("Lumix G 9mm F1.7", "LUMIX G 9/F1.7"),
    ("Leica DG Summilux 15mm F1.7", "LEICA DG SUMMILUX 15/F1.7"),
    ("Leica DG Summilux 12mm F1.4", "LEICA DG SUMMILUX 12/F1.4"),
    ("Leica DG Summilux 9mm F1.7", "LEICA DG SUMMILUX 9/F1.7"),
    ("Leica DG Nocticron 42.5mm F1.2", "LEICA DG NOCTICRON 42.5/F1.2"),
    ("Leica DG Vario-Elmar 100-400mm F4-6.3", "LEICA DG 100-400/F4.0-6.3"),
    ("Leica DG Vario-Elmar 100-400mm F4-6.3 II", "LEICA DG 100-400/F4.0-6.3II"),
    ("Leica DG Vario-Elmarit 12-60mm F2.8-4", "LEICA DG 12-60/F2.8-4.0"),
    ("Leica DG Vario-Elmarit 8-18mm F2.8-4", "LEICA DG 8-18/F2.8-4.0"),
    ("Leica DG Vario-Elmarit 50-200mm F2.8-4", "LEICA DG 50-200/F2.8-4.0"),
    ("Leica DG Elmarit 200mm F2.8", "LEICA DG 200/F2.8"),
    ("Leica DG Vario-Summilux 10-25mm F1.7", "LEICA DG 10-25/F1.7"),
    ("Leica DG Vario-Summilux 25-50mm F1.7", "LEICA DG 25-50/F1.7"),
    ("Leica DG Vario-Elmarit 12-35mm F2.8", "LEICA DG VARIO-ELMARIT 12-35/F2.8"),
    ("Lumix G Leica DG Summilux 25mm (generic)", []),
]
for display, exif in pl:
    if not exif:
        continue
    focal = re.search(r"(\d+(?:\.\d+)?(?:-\d+)?)mm", display).group(1)
    base = display.replace("Lumix G ", "Lumix G ").replace(" II", "")
    lens("Panasonic", display, exif, [f"Panasonic {display}", f"Panasonic {base}", f"{base}"])

# ---------- iPhone (all), body and rear-camera close-up ----------
iphones = ["iPhone", "iPhone 3G", "iPhone 3GS", "iPhone 4", "iPhone 4S", "iPhone 5", "iPhone 5c", "iPhone 5s",
           "iPhone 6", "iPhone 6 Plus", "iPhone 6s", "iPhone 6s Plus", "iPhone SE", "iPhone 7", "iPhone 7 Plus",
           "iPhone 8", "iPhone 8 Plus", "iPhone X", "iPhone XR", "iPhone XS", "iPhone XS Max",
           "iPhone 11", "iPhone 11 Pro", "iPhone 11 Pro Max", "iPhone SE (2nd generation)",
           "iPhone 12 mini", "iPhone 12", "iPhone 12 Pro", "iPhone 12 Pro Max",
           "iPhone 13 mini", "iPhone 13", "iPhone 13 Pro", "iPhone 13 Pro Max", "iPhone SE (3rd generation)",
           "iPhone 14", "iPhone 14 Plus", "iPhone 14 Pro", "iPhone 14 Pro Max",
           "iPhone 15", "iPhone 15 Plus", "iPhone 15 Pro", "iPhone 15 Pro Max",
           "iPhone 16", "iPhone 16 Plus", "iPhone 16 Pro", "iPhone 16 Pro Max", "iPhone 16e",
           "iPhone 17", "iPhone Air", "iPhone 17 Pro", "iPhone 17 Pro Max"]
for model in iphones:
    exif = model.replace(" (2nd generation)", " (2nd generation)").replace(" (3rd generation)", " (3rd generation)")
    entries.append({"id": "cam-" + squash(model), "kind": "camera", "brand": "Apple", "display": model,
                    "keys": [squash(exif)], "queries": [f"{model} back", model]})
    entries.append({"id": "phonelens-" + squash(model), "kind": "phonelens", "brand": "Apple", "display": model,
                    "keys": [squash(exif)], "queries": [f"{model} camera", f"{model} rear camera", f"{model} back"]})

# ---------- Other brands: bodies from about the last ten years (2016-2026) ----------
others = {
    "Canon": [
        ("EOS-1D X Mark II", "Canon EOS-1D X Mark II"), ("EOS-1D X Mark III", "Canon EOS-1D X Mark III"),
        ("EOS R1", "Canon EOS R1"), ("EOS R3", "Canon EOS R3"), ("EOS R5", "Canon EOS R5"), ("EOS R5 Mark II", "Canon EOS R5m2"),
        ("EOS R6", "Canon EOS R6"), ("EOS R6 Mark II", "Canon EOS R6m2"), ("EOS R6 Mark III", "Canon EOS R6m3"),
        ("EOS R", "Canon EOS R"), ("EOS RP", "Canon EOS RP"), ("EOS R8", "Canon EOS R8"), ("EOS R7", "Canon EOS R7"),
        ("EOS R10", "Canon EOS R10"), ("EOS R50", "Canon EOS R50"), ("EOS R100", "Canon EOS R100"), ("EOS R50 V", "Canon EOS R50 V"),
        ("EOS 5D Mark IV", "Canon EOS 5D Mark IV"), ("EOS 6D Mark II", "Canon EOS 6D Mark II"), ("EOS 90D", "Canon EOS 90D"),
        ("EOS 80D", "Canon EOS 80D"), ("EOS 77D", ["Canon EOS 77D", "Canon EOS 9000D"]),
        ("EOS 800D", ["Canon EOS 800D", "Canon EOS Rebel T7i", "Canon EOS Kiss X9i"]),
        ("EOS 850D", ["Canon EOS 850D", "Canon EOS Rebel T8i", "Canon EOS Kiss X10i"]),
        ("EOS 250D", ["Canon EOS 250D", "Canon EOS Rebel SL3", "Canon EOS Kiss X10"]),
        ("EOS 2000D", ["Canon EOS 2000D", "Canon EOS Rebel T7", "Canon EOS Kiss X90"]),
        ("EOS M5", "Canon EOS M5"), ("EOS M6", "Canon EOS M6"), ("EOS M6 Mark II", "Canon EOS M6 Mark II"),
        ("EOS M50", ["Canon EOS M50", "Canon EOS Kiss M"]), ("EOS M50 Mark II", ["Canon EOS M50m2", "Canon EOS Kiss M2"]),
        ("EOS M200", "Canon EOS M200"), ("EOS M100", "Canon EOS M100"),
        ("PowerShot G7 X Mark II", "Canon PowerShot G7 X Mark II"), ("PowerShot G7 X Mark III", "Canon PowerShot G7 X Mark III"),
        ("PowerShot G5 X Mark II", "Canon PowerShot G5 X Mark II"), ("PowerShot G1 X Mark III", "Canon PowerShot G1 X Mark III"),
    ],
    "Nikon": [
        ("Z 9", "NIKON Z 9"), ("Z 8", "NIKON Z 8"), ("Z 7", "NIKON Z 7"), ("Z 7II", "NIKON Z 7_2"), ("Z 6", "NIKON Z 6"),
        ("Z 6II", "NIKON Z 6_2"), ("Z 6III", "NIKON Z 6_3"), ("Z 5", "NIKON Z 5"), ("Z5II", ["NIKON Z5_2", "NIKON Z 5_2"]),
        ("Z f", "NIKON Z f"), ("Z fc", "NIKON Z fc"), ("Z 50", "NIKON Z 50"), ("Z50II", ["NIKON Z50_2", "NIKON Z 50_2"]),
        ("Z 30", "NIKON Z 30"), ("D850", "NIKON D850"), ("D780", "NIKON D780"), ("D500", "NIKON D500"), ("D7500", "NIKON D7500"),
        ("D5600", "NIKON D5600"), ("D3500", "NIKON D3500"), ("D6", "NIKON D6"), ("D5", "NIKON D5"),
        ("Coolpix P1000", "COOLPIX P1000"), ("Coolpix P950", "COOLPIX P950"),
    ],
    "Sony": [
        ("Alpha 1", "ILCE-1"), ("Alpha 1 II", "ILCE-1M2"), ("Alpha 9", "ILCE-9"), ("Alpha 9 II", "ILCE-9M2"), ("Alpha 9 III", "ILCE-9M3"),
        ("Alpha 7 III", "ILCE-7M3"), ("Alpha 7 IV", "ILCE-7M4"), ("Alpha 7 V", "ILCE-7M5"), ("Alpha 7R III", ["ILCE-7RM3", "ILCE-7RM3A"]),
        ("Alpha 7R IV", ["ILCE-7RM4", "ILCE-7RM4A"]), ("Alpha 7R V", "ILCE-7RM5"), ("Alpha 7S III", "ILCE-7SM3"),
        ("Alpha 7C", "ILCE-7C"), ("Alpha 7C II", "ILCE-7CM2"), ("Alpha 7CR", "ILCE-7CR"),
        ("Alpha 6100", "ILCE-6100"), ("Alpha 6300", "ILCE-6300"), ("Alpha 6400", "ILCE-6400"), ("Alpha 6500", "ILCE-6500"),
        ("Alpha 6600", "ILCE-6600"), ("Alpha 6700", "ILCE-6700"), ("ZV-E10", "ZV-E10"), ("ZV-E10 II", "ZV-E10M2"), ("ZV-E1", "ZV-E1"),
        ("ZV-1", "ZV-1"), ("ZV-1 II", "ZV-1M2"), ("ZV-1F", "ZV-1F"),
        ("RX100 V", ["DSC-RX100M5", "DSC-RX100M5A"]), ("RX100 VI", "DSC-RX100M6"), ("RX100 VII", "DSC-RX100M7"),
        ("RX10 IV", "DSC-RX10M4"), ("RX1R III", "DSC-RX1RM3"),
    ],
    "Fujifilm": [
        ("X-T2", "X-T2"), ("X-T3", "X-T3"), ("X-T4", "X-T4"), ("X-T5", "X-T5"), ("X-T20", "X-T20"), ("X-T30", "X-T30"),
        ("X-T30 II", "X-T30 II"), ("X-T50", "X-T50"), ("X-T100", "X-T100"), ("X-T200", "X-T200"),
        ("X-H1", "X-H1"), ("X-H2", "X-H2"), ("X-H2S", "X-H2S"), ("X-Pro2", "X-Pro2"), ("X-Pro3", "X-Pro3"),
        ("X-E3", "X-E3"), ("X-E4", "X-E4"), ("X-E5", "X-E5"), ("X-S10", "X-S10"), ("X-S20", "X-S20"), ("X-M5", "X-M5"),
        ("X-A5", "X-A5"), ("X-A7", "X-A7"), ("X100F", "X100F"), ("X100V", "X100V"), ("X100VI", "X100VI"),
        ("GFX 50S", "GFX 50S"), ("GFX 50R", "GFX 50R"), ("GFX100", "GFX100"), ("GFX100S", "GFX100S"),
        ("GFX100 II", "GFX100 II"), ("GFX100S II", "GFX100S II"), ("GFX100RF", "GFX100RF"),
    ],
    "OM System": [
        ("OM-1", "OM-1"), ("OM-1 Mark II", "OM-1MarkII"), ("OM-3", "OM-3"), ("OM-5", "OM-5"),
    ],
    "Olympus": [
        ("OM-D E-M1 Mark II", "E-M1MarkII"), ("OM-D E-M1 Mark III", "E-M1MarkIII"), ("OM-D E-M1X", "E-M1X"),
        ("OM-D E-M5 Mark III", "E-M5MarkIII"), ("OM-D E-M10 Mark III", "E-M10MarkIII"), ("OM-D E-M10 Mark IV", "E-M10MarkIV"),
        ("PEN-F", "PEN-F"), ("PEN E-PL9", "E-PL9"), ("PEN E-PL10", "E-PL10"), ("PEN E-P7", "E-P7"),
        ("Tough TG-6", "TG-6"), ("Tough TG-7", "TG-7"),
    ],
    "Leica": [
        ("Q2", "LEICA Q2"), ("Q3", "LEICA Q3"), ("Q3 43", "LEICA Q3 43"), ("M10", "LEICA M10"), ("M10-R", "LEICA M10-R"),
        ("M10-P", "LEICA M10-P"), ("M11", "LEICA M11"), ("M11-P", "LEICA M11-P"), ("SL2", "LEICA SL2"), ("SL2-S", "LEICA SL2-S"),
        ("SL3", "LEICA SL3"), ("CL", "LEICA CL"), ("D-Lux 7", "LEICA D-LUX 7"), ("D-Lux 8", "LEICA D-LUX 8"),
    ],
    "Ricoh": [("GR III", "RICOH GR III"), ("GR IIIx", "RICOH GR IIIx"), ("GR IV", "RICOH GR IV")],
    "Pentax": [("K-1 Mark II", "PENTAX K-1 Mark II"), ("K-3 Mark III", "PENTAX K-3 Mark III"), ("KF", "PENTAX KF"), ("K-70", "PENTAX K-70")],
    "Sigma": [("fp", "fp"), ("fp L", "fp L"), ("BF", "BF")],
    "Hasselblad": [("X1D-50c", "X1D-50c"), ("X1D II 50C", "X1D II 50C"), ("X2D 100C", "X2D 100C"), ("907X 50C", "907X")],
    "DJI": [("Mavic 2 Pro", "L1D-20c"), ("Mavic 3", "L2D-20c"), ("Mavic Air 2", "FC3170"), ("Air 2S", "FC3411"),
            ("Mini 2", "FC7303"), ("Mini 3 Pro", "FC3582"), ("Mini 4 Pro", "FC8482"), ("Phantom 4 Pro", "FC6310")],
    "GoPro": [(f"HERO{n} Black", f"HERO{n} Black") for n in range(5, 14)],
}
for brand, models in others.items():
    for display, exif in models:
        cam(brand, display, exif, [f"{brand} {display}"])

def group(e):
    if e["kind"] == "phonelens": return "iphone-lens"
    if e["brand"] == "Apple": return "iphone"
    if e["brand"] == "Panasonic": return "panasonic-" + ("lens" if e["kind"] == "lens" else "body")
    if e["brand"] in ("Canon", "Nikon", "Sony", "Fujifilm"): return e["brand"].lower()
    return "other"
SERIES = {"lumix", "eos", "alpha", "powershot", "coolpix", "omd", "pen", "tough", "leica", "dg", "vario", "x", "g",
          "summilux", "elmarit", "elmar", "macro", "nocticron", "fisheye", "pz", "hd"}

def lens_alts(e):
    d = e["display"]
    m = re.search(r"(\d+(?:\.\d+)?)(?:-(\d+))?mm", d)
    focal = m.group(1).replace(".", "") + (m.group(2) or "")
    ap = re.search(r"F(\d+(?:\.\d+)?)", d).group(1).replace(".", "")
    return [focal + "mmf" + ap, focal + "f" + ap, focal + "mm"]

def cam_alts(e):
    words = [w for w in re.split(r"[^0-9a-z]+", e["display"].lower()) if w]
    alts = {squash(e["display"]), squash("".join(w for w in words if w not in SERIES))}
    for k in e["keys"]:
        alts.add(re.sub("^(dmc|dc)", "", k))
        alts.add(k)
    if e["brand"] == "Sony":
        alts |= {a.replace("alpha", "a") for a in list(alts)} | {a.replace("alpha", "") for a in list(alts) if a.startswith("alpha")}
    return sorted(a for a in alts if len(a) >= 2)

BRAND_WORDS = {"Panasonic": ["panasonic", "lumix", "leica"], "Apple": ["iphone"], "OM System": ["omsystem", "omd", "olympus", "om"],
               "Olympus": ["olympus", "omd"], "Fujifilm": ["fujifilm", "fuji", "fujinon"], "Hasselblad": ["hasselblad"],
               "GoPro": ["gopro", "hero"], "DJI": ["dji", "mavic", "phantom"], "Ricoh": ["ricoh", "gr"], "Pentax": ["pentax"]}

for e in entries:
    e["group"] = group(e)
    if e["kind"] == "lens":
        e["alts"] = lens_alts(e)
    elif e["kind"] == "camera" and e["brand"] != "Apple":
        e["alts"] = cam_alts(e)
    else:
        e["alts"] = [squash(e["display"])]
    e["brand_words"] = BRAND_WORDS.get(e["brand"], [squash(e["brand"])])
    e["roman"] = bool(re.search(r"(\bII+\b|\bIV\b|Mark|_\d|M\d$)", e["display"]))
# a bare focal length is only kept when no other lens shares it
from collections import Counter as _C
_focals = _C(a for e in entries if e["kind"] == "lens" for a in set(e["alts"]) if a.endswith("mm"))
for e in entries:
    if e["kind"] == "lens":
        e["alts"] = [a for a in e["alts"] if not (a.endswith("mm") and _focals[a] > 2)]
        if e["display"].endswith(" II"):
            e["need_after"] = "ii"
        m = re.search(r"(\d+(?:\.\d+)?(?:-\d+)?)mm", e["display"])
        fl = m.group(1)
        series = "Leica DG" if "Leica" in e["display"] else "Lumix G"
        e["retry_queries"] = [f"Panasonic {fl}mm", f"{series} {fl}mm", f"Panasonic {fl}mm lens"]
    elif e["kind"] == "camera":
        e["retry_queries"] = list(dict.fromkeys([e["display"], f"{e['brand']} {e['display']}"] + [f"{e['brand']} {k}" for k in e["alts"][:3]]))
    else:
        e["retry_queries"] = [f"{e['display']} camera", f"{e['display']} back", f"{e['display']} rear"]
# letters that, right after a model name, mean a different model (GH5 -> GH5S, 7 -> 7R ...)
allalts = [(e["id"], e["group"], a) for e in entries for a in e["alts"]]
for e in entries:
    nxt = set()
    for a in e["alts"]:
        for oid, og, b in allalts:
            if oid != e["id"] and og == e["group"] and b.startswith(a) and len(b) > len(a):
                nxt.add(b[len(a):len(a) + 2])
    e["bad_next"] = sorted(nxt)
ids = [e["id"] for e in entries]
dups = {i for i in ids if ids.count(i) > 1}
assert not dups, dups
json.dump(entries, open(sys.argv[1], "w"), ensure_ascii=False, indent=1)
from collections import Counter
print(len(entries), Counter(e["group"] for e in entries))
