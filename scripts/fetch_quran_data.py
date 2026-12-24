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
    req = urllib.request.Request(url, headers={"User-Agent": "MushafAlAbadBuilder/1.0"})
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

size_mb = os.path.getsize(OUT_FILE) / (1024 * 1024)
print(f"Saved {OUT_FILE} ({size_mb:.2f} MB) covering {len(pages)} pages.")
