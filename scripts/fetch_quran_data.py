import json
import os
import re
import time
import urllib.request

OUT_FILE = "assets/data/quran_data.json"
os.makedirs(os.path.dirname(OUT_FILE), exist_ok=True)

DIACRITICS_RE = re.compile(r"[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED\u0640]")

def normalize_ar(text):
    t = DIACRITICS_RE.sub("", text)
    t = t.replace("أ", "ا").replace("إ", "ا").replace("آ", "ا").replace("ٱ", "ا")
    t = t.replace("ى", "ي").replace("ة", "ه")
    return " ".join(t.split())

def fetch_json(url):
    req = urllib.request.Request(url, headers={"User-Agent": "MushafAlAbadBuilder/2.0"})
    for attempt in range(4):
        try:
            with urllib.request.urlopen(req, timeout=45) as resp:
                return json.loads(resp.read().decode("utf-8"))
        except Exception as e:
            print(f"Retry {attempt+1} for {url}: {e}")
            time.sleep(3)
    raise RuntimeError(f"Failed to fetch {url}")

print("Fetching Quran Uthmani text...")
uthmani = fetch_json("https://api.alquran.cloud/v1/quran/quran-uthmani")["data"]["surahs"]
print("Fetching Al-Tafsir Al-Muyassar...")
muyassar = fetch_json("https://api.alquran.cloud/v1/quran/ar.muyassar")["data"]["surahs"]

pages = {str(p): [] for p in range(1, 605)}

for s_idx, surah in enumerate(uthmani):
    s_num = surah["number"]
    m_ayahs = muyassar[s_idx]["ayahs"]
    for a_idx, ayah in enumerate(surah["ayahs"]):
        p_str = str(ayah["page"])
        if p_str not in pages:
            pages[p_str] = []
        txt = ayah["text"]
        pages[p_str].append({
            "s": s_num,
            "a": ayah["numberInSurah"],
            "t": txt,
            "c": normalize_ar(txt),
            "m": m_ayahs[a_idx]["text"],
        })

with open(OUT_FILE, "w", encoding="utf-8") as f:
    json.dump(pages, f, ensure_ascii=False, separators=(",", ":"))

print(f"Saved {OUT_FILE} ({os.path.getsize(OUT_FILE)/(1024*1024):.2f} MB)")

# Bundle 1 famous Ma'ani (Gharib) book + 1 famous I'rab book 100% OFFLINE inside assets/data/
from concurrent.futures import ThreadPoolExecutor

HTML_TAG_RE = re.compile(r"<[^>]*>")
MOSAHAF_BASES = [
    "https://cdn.jsdelivr.net/gh/meibassam/mosahaf-tafseer@main",
    "https://raw.githubusercontent.com/meibassam/mosahaf-tafseer/main",
]

def _strip_html(raw):
    return " ".join(HTML_TAG_RE.sub(" ", str(raw)).split()).strip()

def _fetch_mosahaf_surah(folder, slug, s_num):
    padded = f"{s_num:03d}"
    for b in MOSAHAF_BASES:
        url = f"{b}/{folder}/ar/{slug}/{padded}.json"
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "MushafAlAbadBuilder/2.0"})
            with urllib.request.urlopen(req, timeout=20) as resp:
                dec = json.loads(resp.read().decode("utf-8"))
            out = {}
            ay = dec.get("ayahs") if isinstance(dec, dict) else None
            if isinstance(ay, dict):
                for k, v in ay.items():
                    t = _strip_html(v.get("text", v) if isinstance(v, dict) else v)
                    if t:
                        out[f"{s_num}:{k}"] = t
            elif isinstance(ay, list):
                for item in ay:
                    if isinstance(item, dict):
                        an = item.get("ayah") or item.get("numberInSurah") or item.get("id")
                        t = _strip_html(item.get("text") or item.get("tafsir") or "")
                        if an and t:
                            out[f"{s_num}:{an}"] = t
            return out
        except Exception:
            continue
    return {}

def bundle_mosahaf_book(folder, slug, out_path, label):
    print(f"Bundling offline {label} ({folder}/ar/{slug})...")
    merged = {}
    with ThreadPoolExecutor(max_workers=12) as ex:
        futs = [ex.submit(_fetch_mosahaf_surah, folder, slug, s) for s in range(1, 115)]
        for fut in futs:
            merged.update(fut.result())
    with open(out_path, "w", encoding="utf-8") as f:
        json.dump(merged, f, ensure_ascii=False, separators=(",", ":"))
    print(f"Saved {out_path}: {len(merged)} ayahs ({os.path.getsize(out_path)/(1024*1024):.2f} MB)")

bundle_mosahaf_book("gharib", "quranpedia-tafsir-2013", "assets/data/builtin_gharib.json", "Al-Siraj fi Bayan Gharib Al-Quran")
bundle_mosahaf_book("irab", "al-i-rab-al-muyassar", "assets/data/builtin_irab.json", "Al-Irab Al-Muyassar")

def build_builtin_tajweed(out_dir):
    out_path = os.path.join(out_dir, "builtin_tajweed.json")
    if os.path.exists(out_path) and os.path.getsize(out_path) > 500_000:
        print("builtin_tajweed.json already exists, skipping.")
        return
    print("Fetching full official quran-tajweed for 100% offline bundling...")
    url = "https://api.alquran.cloud/v1/quran/quran-tajweed"
    req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
    with urllib.request.urlopen(req, timeout=75) as r:
        raw = json.loads(r.read().decode("utf-8"))
    surahs = raw["data"]["surahs"]
    tmap = {}
    for s in surahs:
        snum = s["number"]
        for a in s["ayahs"]:
            tmap[f"{snum}:{a['numberInSurah']}"] = a["text"]
    with open(out_path, "w", encoding="utf-8") as f:
        json.dump(tmap, f, ensure_ascii=False, separators=(",", ":"))
    print(f"Saved {out_path} ({len(tmap)} ayahs, {os.path.getsize(out_path)/1024:.1f} KB)")

build_builtin_tajweed("assets/data")
