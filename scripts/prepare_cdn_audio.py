#!/usr/bin/env python3
"""Compresses 16 Adhan voices + 2 extra Asma Al-Husna voices into assets/cdn_audio/ (~280-450 KB each)
so mobile users download/preview in 2-5 seconds via jsDelivr CDN with 0 MB increase in APK size."""
import os, subprocess

UA = "Mozilla/5.0 (compatible; Google-Agent; +https://developers.google.com/crawling/docs/crawlers-fetchers/google-agent)"

ADHAN_SOURCES = {
    "makkah": "https://cdn.aladhan.com/audio/adhans/a1.mp3",
    "madinah": "https://cdn.aladhan.com/audio/adhans/a2.mp3",
    "aqsa": "https://cdn.aladhan.com/audio/adhans/a3.mp3",
    "mishary": "https://cdn.aladhan.com/audio/adhans/a4.mp3",
    "egypt_refaat": "https://cdn.aladhan.com/audio/adhans/a5.mp3",
    "qatami": "https://cdn.aladhan.com/audio/adhans/a6.mp3",
    "abdulbasit": "https://cdn.aladhan.com/audio/adhans/a7.mp3",
    "husary": "https://cdn.aladhan.com/audio/adhans/a8.mp3",
    "mansour": "https://cdn.aladhan.com/audio/adhans/a9.mp3",
    "ali_mulla": "https://cdn.aladhan.com/audio/adhans/a10.mp3",
    "makkah_fajr": "https://www.islamcan.com/audio/adhan/azan1.mp3",
    "madinah_classic": "https://www.islamcan.com/audio/adhan/azan2.mp3",
    "hijazi": "https://www.islamcan.com/audio/adhan/azan3.mp3",
    "shami": "https://www.islamcan.com/audio/adhan/azan4.mp3",
    "turkish": "https://www.islamcan.com/audio/adhan/azan5.mp3",
    "bosnian": "https://www.islamcan.com/audio/adhan/azan7.mp3",
}

ASMA_SOURCES = {
    "fayoumi": "https://archive.org/download/54696850/%D8%A3%D8%B3%D9%85%D8%A7%D8%A1%20%D8%A7%D9%84%D9%84%D9%87%20%D8%A7%D9%84%D8%AD%D8%B3%D9%86%D9%89%20-%D8%A8%D8%B5%D9%88%D8%AA%20%D8%A7%D9%84%D8%B4%D9%8A%D8%AE%20%D9%85%D8%AD%D9%85%D8%AF%20%D8%A7%D9%84%D9%81%D9%8A%D9%88%D9%85%D9%89%20%D9%88%D8%A8%D8%B7%D8%A7%D9%86%D8%AA%D9%87-99911489.mp3",
    "complete99": "https://archive.org/download/AsmaUlHusna99NamesofALLAH_201808/Asma-ul-Husna-99Nam-Download-From-YTPak.com.mp3",
}

def process_group(sources, out_dir, bitrate="24k"):
    os.makedirs(out_dir, exist_ok=True)
    changed = 0
    for key, url in sources.items():
        dst = os.path.join(out_dir, f"{key}.mp3")
        if os.path.exists(dst) and os.path.getsize(dst) > 20000:
            continue
        tmp = f"/tmp/raw_{key}.mp3"
        try:
            r = subprocess.run(["curl", "-sSL", "--retry", "3", "-A", UA, "-o", tmp, url], timeout=45)
            if r.returncode == 0 and os.path.exists(tmp) and os.path.getsize(tmp) > 10000:
                subprocess.run(
                    ["ffmpeg", "-y", "-i", tmp, "-ac", "1", "-ar", "22050", "-b:a", bitrate, dst],
                    check=True, capture_output=True
                )
                print(f"Compressed {dst}: {os.path.getsize(dst)//1024} KB")
                changed += 1
        except Exception as e:
            print(f"Skip {key}: {e}")
        finally:
            if os.path.exists(tmp):
                os.remove(tmp)
    return changed

if __name__ == "__main__":
    c1 = process_group(ADHAN_SOURCES, "assets/cdn_audio/adhan", "24k")
    c2 = process_group(ASMA_SOURCES, "assets/cdn_audio/asma", "22k")
    print(f"CDN audio preparation done (new files: {c1 + c2}).")
