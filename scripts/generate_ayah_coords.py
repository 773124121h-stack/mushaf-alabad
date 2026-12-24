import json
import os
import numpy as np
from PIL import Image

PAGES_DIR = "assets/pages"
QURAN_DATA = "assets/data/quran_data.json"
OUT_COORDS = "assets/data/ayah_coords.json"

def find_inner_box(arr):
    """Detect the inner white text box inside the ornamental Mushaf border."""
    h, w, _ = arr.shape
    gray = arr.mean(axis=2)
    # Find outer border bounds first (dark/colored pixels)
    dark = gray < 210
    row_density = dark.mean(axis=1)
    col_density = dark.mean(axis=0)

    # Default safe inner margins (fraction of image) if detection is ambiguous
    x1, x2 = int(w * 0.145), int(w * 0.855)
    y1, y2 = int(h * 0.125), int(h * 0.875)

    # Refine left/right inner edge of the vertical decorative frame
    # Scan from left (5% to 28%) for dense frame then white gap
    left_region = col_density[int(w*0.04):int(w*0.25)]
    if len(left_region) > 10 and left_region.max() > 0.35:
        frame_peak = int(w*0.04) + int(np.argmax(left_region))
        for x in range(frame_peak, int(w*0.28)):
            if col_density[x] < 0.12:
                x1 = x + 4
                break

    right_region = col_density[int(w*0.75):int(w*0.96)]
    if len(right_region) > 10 and right_region.max() > 0.35:
        frame_peak = int(w*0.75) + int(np.argmax(right_region))
        for x in range(frame_peak, int(w*0.72), -1):
            if col_density[x] < 0.12:
                x2 = x - 4
                break

    top_region = row_density[int(h*0.04):int(h*0.22)]
    if len(top_region) > 10 and top_region.max() > 0.35:
        frame_peak = int(h*0.04) + int(np.argmax(top_region))
        for y in range(frame_peak, int(h*0.25)):
            if row_density[y] < 0.12:
                y1 = y + 4
                break

    bot_region = row_density[int(h*0.78):int(h*0.96)]
    if len(bot_region) > 10 and bot_region.max() > 0.35:
        frame_peak = int(h*0.78) + int(np.argmax(bot_region))
        for y in range(frame_peak, int(h*0.75), -1):
            if row_density[y] < 0.12:
                y2 = y - 4
                break

    if x2 - x1 < w * 0.45 or y2 - y1 < h * 0.45:
        return int(w * 0.145), int(h * 0.125), int(w * 0.855), int(h * 0.875)
    return x1, y1, x2, y2


def detect_gold_banners(arr, x1, y1, x2, y2):
    """Detect golden/olive Surah header banner vertical ranges inside inner box."""
    sub = arr[y1:y2, x1:x2].astype(np.int16)
    r, g, b = sub[:, :, 0], sub[:, :, 1], sub[:, :, 2]
    # Gold/olive banner pixels: warm yellow-olive (R > 100, G > 95, B < 120, (R+G)/2 - B > 30)
    gold = (r > 95) & (g > 90) & (((r + g) // 2 - b) > 28)
    row_gold = gold.mean(axis=1)
    banners = []
    in_band = False
    start = 0
    for i, val in enumerate(row_gold):
        if val > 0.25 and not in_band:
            in_band = True
            start = i
        elif val <= 0.15 and in_band:
            in_band = False
            if i - start >= 18:
                banners.append((y1 + start, y1 + i))
    if in_band and (len(row_gold) - start >= 18):
        banners.append((y1 + start, y2))
    return banners


def segment_text_lines(arr, x1, y1, x2, y2, banners, expected_lines=15):
    """Find horizontal calligraphy lines inside inner box, excluding Surah header banners."""
    sub_gray = arr[y1:y2, x1:x2].mean(axis=2)
    ink = sub_gray < 200
    # Mask out gold banners
    for by1, by2 in banners:
        ry1 = max(0, by1 - y1 - 4)
        ry2 = min(ink.shape[0], by2 - y1 + 4)
        ink[ry1:ry2, :] = False

    row_ink = ink.mean(axis=1)
    # Find contiguous line bands
    bands = []
    in_band = False
    start = 0
    for i, val in enumerate(row_ink):
        if val > 0.015 and not in_band:
            in_band = True
            start = i
        elif val <= 0.010 and in_band:
            in_band = False
            if i - start >= 12:
                bands.append((y1 + start, y1 + i))
    if in_band and (len(row_ink) - start >= 12):
        bands.append((y1 + start, y2))

    # Merge very close tiny bands or split overly tall bands
    merged = []
    for b in bands:
        if merged and b[0] - merged[-1][1] < 8:
            merged[-1] = (merged[-1][0], b[1])
        else:
            merged.append(b)

    # If line segmentation looks cleanly structured, use it; otherwise divide evenly avoiding banners
    if len(merged) >= 3:
        final_lines = []
        avg_h = (y2 - y1) / max(expected_lines, 1)
        for ly1, ly2 in merged:
            span = ly2 - ly1
            if span > avg_h * 1.65:
                n_split = max(2, int(round(span / avg_h)))
                step = span / n_split
                for k in range(n_split):
                    final_lines.append((int(ly1 + k * step), int(ly1 + (k + 1) * step)))
            else:
                final_lines.append((ly1, ly2))
        return final_lines

    # Fallback: uniform grid skipping banners
    lines = []
    step = (y2 - y1) / expected_lines
    for k in range(expected_lines):
        ly1 = int(y1 + k * step)
        ly2 = int(y1 + (k + 1) * step)
        cy = (ly1 + ly2) / 2
        if any(by1 <= cy <= by2 for by1, by2 in banners):
            continue
        lines.append((ly1, ly2))
    return lines


def detect_ayah_rosettes(arr, x1, y1, x2, y2, lines):
    """Detect red-accented Ayah end markers inside detected text lines."""
    sub = arr[y1:y2, x1:x2].astype(np.int16)
    r, g, b = sub[:, :, 0], sub[:, :, 1], sub[:, :, 2]
    # Crimson/dark-red ink inside Ayah rosettes: R clearly higher than G and B
    red = (r > 95) & (r - g > 35) & (r - b > 35) & (g < 130)
    # Simple connected-component-like grid clustering (fast pure NumPy)
    ys, xs = np.where(red)
    if len(xs) == 0:
        return []

    # Bucket into 24x24 cells to locate candidate red clusters
    cell = 22
    buckets = {}
    for py, px in zip(ys, xs):
        key = (int(py // cell), int(px // cell))
        if key not in buckets:
            buckets[key] = [0, 0, 0]
        buckets[key][0] += px
        buckets[key][1] += py
        buckets[key][2] += 1

    centers = []
    for (cy, cx), (sx, sy, cnt) in buckets.items():
        if cnt < 18 or cnt > 900:
            continue
        mx = x1 + sx / cnt
        my = y1 + sy / cnt
        # Check if surrounded by dark outline (rosette) vs pure red word (Lafz al-Jalalah)
        py1, py2 = max(0, int(my) - 18), min(arr.shape[0], int(my) + 18)
        px1, px2 = max(0, int(mx) - 16), min(arr.shape[1], int(mx) + 16)
        patch = arr[py1:py2, px1:px2]
        if patch.size == 0:
            continue
        pgray = patch.mean(axis=2)
        dark_ratio = (pgray < 85).mean()
        white_center = (pgray > 210).mean()
        if dark_ratio > 0.08 and white_center > 0.15:
            centers.append((mx, my))

    # Merge nearby centers within 32px
    merged = []
    for mx, my in centers:
        found = False
        for idx, (ex, ey, n) in enumerate(merged):
            if abs(mx - ex) < 32 and abs(my - ey) < 32:
                merged[idx] = ((ex * n + mx) / (n + 1), (ey * n + my) / (n + 1), n + 1)
                found = True
                break
        if not found:
            merged.append((mx, my, 1))

    # Assign each marker to nearest line and sort RTL (top-to-bottom, right-to-left)
    assigned = []
    for mx, my, _ in merged:
        best_li = None
        best_d = 9999
        for li, (ly1, ly2) in enumerate(lines):
            cy = (ly1 + ly2) / 2
            d = abs(my - cy)
            if d < best_d and d <= (ly2 - ly1) * 0.9:
                best_d = d
                best_li = li
        if best_li is not None:
            assigned.append((best_li, -mx, mx, my))
    assigned.sort()
    return [(li, mx, my) for li, _, mx, my in assigned]


def build_rects_for_page(page_num, ayahs, img_path):
    if not ayahs:
        return []
    if os.path.exists(img_path):
        img = Image.open(img_path).convert("RGB")
        arr = np.array(img)
        h, w, _ = arr.shape
        x1, y1, x2, y2 = find_inner_box(arr)
        banners = detect_gold_banners(arr, x1, y1, x2, y2)
        expected = 7 if page_num in (1, 2) else 15
        lines = segment_text_lines(arr, x1, y1, x2, y2, banners, expected_lines=expected)
        rosettes = detect_ayah_rosettes(arr, x1, y1, x2, y2, lines)
    else:
        w, h = 1000, 1400
        x1, y1, x2, y2 = 145, 175, 855, 1225
        step = (y2 - y1) / 15
        lines = [(int(y1 + i * step), int(y1 + (i + 1) * step)) for i in range(15)]
        rosettes = []

    if not lines:
        step = (y2 - y1) / 15
        lines = [(int(y1 + i * step), int(y1 + (i + 1) * step)) for i in range(15)]

    # Method A: Exact rosette match!
    if len(rosettes) == len(ayahs):
        out = []
        cur_line = 0
        cur_right = x2
        for idx, ayah in enumerate(ayahs):
            end_line, end_x, _ = rosettes[idx]
            rects = []
            if end_line < cur_line:
                end_line = cur_line
            if end_line == cur_line:
                lx = max(x1, int(end_x - 14))
                rx = min(x2, int(cur_right))
                if rx - lx < 16:
                    lx = max(x1, rx - 24)
                ly1, ly2 = lines[cur_line]
                rects.append([round(lx/w, 4), round(ly1/h, 4), round((rx-lx)/w, 4), round((ly2-ly1)/h, 4)])
            else:
                # First line from cur_right to x1
                ly1, ly2 = lines[cur_line]
                if cur_right - x1 > 12:
                    rects.append([round(x1/w, 4), round(ly1/h, 4), round((cur_right-x1)/w, 4), round((ly2-ly1)/h, 4)])
                # Middle full lines
                for mid in range(cur_line + 1, end_line):
                    my1, my2 = lines[mid]
                    rects.append([round(x1/w, 4), round(my1/h, 4), round((x2-x1)/w, 4), round((my2-my1)/h, 4)])
                # Last line from x2 to end_x
                ey1, ey2 = lines[end_line]
                lx = max(x1, int(end_x - 14))
                rects.append([round(lx/w, 4), round(ey1/h, 4), round((x2-lx)/w, 4), round((ey2-ey1)/h, 4)])
            out.append({"s": ayah["s"], "a": ayah["a"], "r": rects})
            cur_line = end_line
            cur_right = max(x1, int(end_x - 16))
            if cur_right - x1 < 28 and cur_line + 1 < len(lines):
                cur_line += 1
                cur_right = x2
        return out

    # Method B: Character-length proportional layout across detected calligraphy lines (100% coverage fallback)
    # Exclude short centered Basmalah lines when a new Surah (ayah==1, surah not 1 or 9) appears
    usable_lines = list(lines)
    lengths = [max(len(a["c"]), 8) for a in ayahs]
    total_chars = sum(lengths)
    total_width = len(usable_lines) * (x2 - x1)

    out = []
    pos = 0.0
    line_w = float(x2 - x1)
    for idx, ayah in enumerate(ayahs):
        span = (lengths[idx] / total_chars) * total_width
        start_pos = pos
        end_pos = min(total_width, pos + span)
        pos = end_pos

        rects = []
        s_line = min(len(usable_lines) - 1, int(start_pos // line_w))
        e_line = min(len(usable_lines) - 1, int(max(start_pos, end_pos - 1e-4) // line_w))
        for li in range(s_line, e_line + 1):
            l_start = max(start_pos, li * line_w) - li * line_w
            l_end = min(end_pos, (li + 1) * line_w) - li * line_w
            # RTL: 0 is right edge (x2), line_w is left edge (x1)
            rx = x2 - l_start
            lx = x2 - l_end
            if rx - lx < 8:
                continue
            ly1, ly2 = usable_lines[li]
            rects.append([round(lx/w, 4), round(ly1/h, 4), round((rx-lx)/w, 4), round((ly2-ly1)/h, 4)])
        out.append({"s": ayah["s"], "a": ayah["a"], "r": rects})
    return out


def main():
    with open(QURAN_DATA, "r", encoding="utf-8") as f:
        qdata = json.load(f)

    coords = {}
    exact_matches = 0
    for p in range(1, 605):
        p_str = str(p)
        img_path = os.path.join(PAGES_DIR, f"{p:03d}.webp")
        ayahs = qdata.get(p_str, [])
        coords[p_str] = build_rects_for_page(p, ayahs, img_path)
        if p % 100 == 0:
            print(f"Processed coordinates for page {p}/604...")

    with open(OUT_COORDS, "w", encoding="utf-8") as f:
        json.dump(coords, f, separators=(",", ":"))
    print(f"Saved {OUT_COORDS} ({os.path.getsize(OUT_COORDS)/(1024*1024):.2f} MB)")

if __name__ == "__main__":
    main()
