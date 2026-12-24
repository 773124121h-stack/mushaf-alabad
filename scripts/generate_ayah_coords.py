import json
import os
from collections import deque
import numpy as np
from PIL import Image

PAGES_DIR = "assets/pages"
QURAN_DATA = "assets/data/quran_data.json"
OUT_COORDS = "assets/data/ayah_coords.json"


def find_inner_box(arr):
    """Detect the tight inner white text box inside Mushaf Al-Abad's ornamental border."""
    h, w, _ = arr.shape
    gray = arr.mean(axis=2)
    dark = gray < 210
    row_density = dark.mean(axis=1)
    col_density = dark.mean(axis=0)

    # Mushaf Al-Abad default tight inner margins
    x1, x2 = int(w * 0.075), int(w * 0.925)
    y1, y2 = int(h * 0.055), int(h * 0.945)

    # Left vertical border: scan 0%..18% for dense border, then find inner white gap
    left_region = col_density[0:int(w * 0.18)]
    if len(left_region) > 10 and left_region.max() > 0.30:
        frame_peak = int(np.argmax(left_region))
        for x in range(frame_peak, int(w * 0.22)):
            if col_density[x] < 0.14:
                x1 = x + 2
                break

    # Right vertical border: scan 82%..100%
    right_start = int(w * 0.82)
    right_region = col_density[right_start:w]
    if len(right_region) > 10 and right_region.max() > 0.30:
        frame_peak = right_start + int(np.argmax(right_region))
        for x in range(frame_peak, int(w * 0.78), -1):
            if col_density[x] < 0.14:
                x2 = x - 2
                break

    # Top horizontal border: scan 0%..16%
    top_region = row_density[0:int(h * 0.16)]
    if len(top_region) > 10 and top_region.max() > 0.30:
        frame_peak = int(np.argmax(top_region))
        for y in range(frame_peak, int(h * 0.20)):
            if row_density[y] < 0.14:
                y1 = y + 2
                break

    # Bottom horizontal border: scan 84%..100%
    bot_start = int(h * 0.84)
    bot_region = row_density[bot_start:h]
    if len(bot_region) > 10 and bot_region.max() > 0.30:
        frame_peak = bot_start + int(np.argmax(bot_region))
        for y in range(frame_peak, int(h * 0.80), -1):
            if row_density[y] < 0.14:
                y2 = y - 2
                break

    if x2 - x1 < w * 0.55 or y2 - y1 < h * 0.55:
        return int(w * 0.075), int(h * 0.055), int(w * 0.925), int(h * 0.945)
    return x1, y1, x2, y2


def detect_gold_banners(arr, x1, y1, x2, y2):
    """Detect golden/olive Surah header banner vertical ranges inside inner box."""
    sub = arr[y1:y2, x1:x2].astype(np.int16)
    r, g, b = sub[:, :, 0], sub[:, :, 1], sub[:, :, 2]
    gold = (r > 95) & (g > 90) & (((r + g) // 2 - b) > 26)
    row_gold = gold.mean(axis=1)
    banners = []
    in_band = False
    start = 0
    for i, val in enumerate(row_gold):
        if val > 0.22 and not in_band:
            in_band = True
            start = i
        elif val <= 0.12 and in_band:
            in_band = False
            if i - start >= 18:
                banners.append((y1 + start, y1 + i))
    if in_band and (len(row_gold) - start >= 18):
        banners.append((y1 + start, y2))
    return banners


def segment_text_lines(arr, x1, y1, x2, y2, banners, expected_lines=15):
    """Find exact horizontal calligraphy lines inside inner box, excluding Surah banners."""
    sub_gray = arr[y1:y2, x1:x2].mean(axis=2)
    ink = sub_gray < 200
    for by1, by2 in banners:
        ry1 = max(0, by1 - y1 - 4)
        ry2 = min(ink.shape[0], by2 - y1 + 4)
        ink[ry1:ry2, :] = False

    row_ink = ink.mean(axis=1)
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

    merged = []
    for b in bands:
        if merged and b[0] - merged[-1][1] < 6:
            merged[-1] = (merged[-1][0], b[1])
        else:
            merged.append(b)

    if len(merged) >= 3:
        final_lines = []
        avg_h = (y2 - y1) / max(expected_lines, 1)
        for ly1, ly2 in merged:
            span = ly2 - ly1
            if span > avg_h * 1.60:
                n_split = max(2, int(round(span / avg_h)))
                step = span / n_split
                for k in range(n_split):
                    final_lines.append((int(ly1 + k * step), int(ly1 + (k + 1) * step)))
            else:
                final_lines.append((ly1, ly2))
        return final_lines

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
    """Detect crimson-ringed dark-outlined Ayah rosettes using downsampled connected components."""
    # Downsample 2x inside inner box for very fast & clean connected-component labeling
    sub = arr[y1:y2:2, x1:x2:2].astype(np.int16)
    sh, sw, _ = sub.shape
    r, g, b = sub[:, :, 0], sub[:, :, 1], sub[:, :, 2]
    # Crimson ink in Ayah rosettes (also picks up red Lafz al-Jalalah, filtered below)
    red = (r > 85) & (r - g > 28) & (r - b > 28) & (g < 145)

    # Dilate 3x3 so broken pixels of a single rosette ring connect into one component
    padded = np.pad(red, 1, mode='constant', constant_values=False)
    dilated = (
        padded[:-2, :-2] | padded[:-2, 1:-1] | padded[:-2, 2:] |
        padded[1:-1, :-2] | padded[1:-1, 1:-1] | padded[1:-1, 2:] |
        padded[2:, :-2] | padded[2:, 1:-1] | padded[2:, 2:]
    )

    visited = np.zeros((sh, sw), dtype=np.bool_)
    ys, xs = np.where(dilated)
    candidates = []

    for sy, sx in zip(ys, xs):
        if visited[sy, sx]:
            continue
        q = deque([(int(sy), int(sx))])
        visited[sy, sx] = True
        min_x = max_x = int(sx)
        min_y = max_y = int(sy)
        count = 0
        while q:
            cy, cx = q.popleft()
            count += 1
            if cx < min_x: min_x = cx
            if cx > max_x: max_x = cx
            if cy < min_y: min_y = cy
            if cy > max_y: max_y = cy
            for ny in (cy - 1, cy, cy + 1):
                if 0 <= ny < sh:
                    for nx in (cx - 1, cx, cx + 1):
                        if 0 <= nx < sw and dilated[ny, nx] and not visited[ny, nx]:
                            visited[ny, nx] = True
                            q.append((ny, nx))

        # Back to full-resolution coordinates
        bw = (max_x - min_x + 1) * 2
        bh = (max_y - min_y + 1) * 2
        if bw < 14 or bw > 76 or bh < 14 or bh > 80 or count < 8:
            continue
        aspect = bw / max(bh, 1)
        if aspect < 0.50 or aspect > 1.75:
            continue

        mx = x1 + (min_x + max_x)  # (avg * 2)
        my = y1 + (min_y + max_y)

        # Distinguish Ayah rosette (dark black outer outline + white center) from red word "الله"
        py1, py2 = max(0, int(my) - 22), min(arr.shape[0], int(my) + 22)
        px1, px2 = max(0, int(mx) - 20), min(arr.shape[1], int(mx) + 20)
        patch = arr[py1:py2, px1:px2].astype(np.int16)
        if patch.size == 0:
            continue
        pr, pg, pb = patch[:, :, 0], patch[:, :, 1], patch[:, :, 2]
        pgray = (pr + pg + pb) / 3.0
        # Pure black/dark-gray outline pixels (not red!)
        dark_neutral = (pgray < 85) & ((pr - pg) < 25)
        white_interior = pgray > 195
        if dark_neutral.mean() >= 0.055 and white_interior.mean() >= 0.14:
            candidates.append((float(mx), float(my), float(bw)))

    # Merge any duplicate candidates within 26px
    merged = []
    for mx, my, bw in candidates:
        found = False
        for idx, (ex, ey, ew, n) in enumerate(merged):
            if abs(mx - ex) < 26 and abs(my - ey) < 26:
                merged[idx] = ((ex * n + mx) / (n + 1), (ey * n + my) / (n + 1), max(ew, bw), n + 1)
                found = True
                break
        if not found:
            merged.append((mx, my, bw, 1))

    # Assign each rosette to its nearest text line & sort RTL (line asc, x desc)
    assigned = []
    for mx, my, bw, _ in merged:
        best_li = None
        best_d = 9999.0
        for li, (ly1, ly2) in enumerate(lines):
            cy = (ly1 + ly2) / 2.0
            d = abs(my - cy)
            if d < best_d and d <= (ly2 - ly1) * 0.85:
                best_d = d
                best_li = li
        if best_li is not None:
            assigned.append((best_li, -mx, mx, my, bw))
    assigned.sort()
    return [(li, mx, my, bw) for li, _, mx, my, bw in assigned]


def match_rosettes_dp(exp_ends, ros_positions, line_w):
    """
    Monotonic DP matching expected Ayah end positions (len N) to detected rosette positions (len M).
    Returns dict {ayah_idx: ros_idx} for high-confidence anchors.
    """
    n = len(exp_ends)
    m = len(ros_positions)
    if n == 0 or m == 0:
        return {}

    max_err = line_w * 0.95
    skip_ayah_penalty = max_err * 1.05
    skip_ros_penalty = max_err * 0.12

    INF = 1e12
    dp = [[INF] * (m + 1) for _ in range(n + 1)]
    back = [[0] * (m + 1) for _ in range(n + 1)]  # 1=match, 2=skip ayah, 3=skip ros

    for j in range(m + 1):
        dp[0][j] = j * skip_ros_penalty
        back[0][j] = 3
    for i in range(n + 1):
        dp[i][0] = i * skip_ayah_penalty
        back[i][0] = 2
    back[0][0] = 0

    for i in range(1, n + 1):
        for j in range(1, m + 1):
            # Option 2: skip ayah i-1
            best = dp[i - 1][j] + skip_ayah_penalty
            act = 2
            # Option 3: skip rosette j-1
            v3 = dp[i][j - 1] + skip_ros_penalty
            if v3 < best:
                best = v3
                act = 3
            # Option 1: match ayah i-1 with rosette j-1
            err = abs(ros_positions[j - 1] - exp_ends[i - 1])
            if err <= max_err:
                v1 = dp[i - 1][j - 1] + err
                if v1 < best:
                    best = v1
                    act = 1
            dp[i][j] = best
            back[i][j] = act

    matches = {}
    i, j = n, m
    while i > 0 or j > 0:
        act = back[i][j]
        if act == 1:
            matches[i - 1] = j - 1
            i -= 1
            j -= 1
        elif act == 2:
            i -= 1
        elif act == 3:
            j -= 1
        else:
            break
    return matches


def linear_span_to_rects(start_pos, end_pos, lines, x1, x2, w, h):
    """Convert linear RTL track interval [start_pos, end_pos] into normalized [x,y,w,h] rects."""
    line_w = float(x2 - x1)
    total_w = len(lines) * line_w
    s_pos = max(0.0, min(total_w, start_pos))
    e_pos = max(s_pos + 6.0, min(total_w, end_pos))

    s_line = min(len(lines) - 1, int(s_pos // line_w))
    e_line = min(len(lines) - 1, int(max(s_pos, e_pos - 1e-4) // line_w))
    rects = []
    for li in range(s_line, e_line + 1):
        l_start = max(s_pos, li * line_w) - li * line_w
        l_end = min(e_pos, (li + 1) * line_w) - li * line_w
        rx = x2 - l_start
        lx = x2 - l_end
        if rx - lx < 8:
            continue
        ly1, ly2 = lines[li]
        rects.append([round(lx / w, 4), round(ly1 / h, 4), round((rx - lx) / w, 4), round((ly2 - ly1) / h, 4)])
    return rects


def build_rects_for_page(page_num, ayahs, img_path):
    if not ayahs:
        return [], 0, 0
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
        x1, y1, x2, y2 = 75, 77, 925, 1323
        step = (y2 - y1) / 15
        lines = [(int(y1 + i * step), int(y1 + (i + 1) * step)) for i in range(15)]
        rosettes = []

    if not lines:
        step = (y2 - y1) / 15
        lines = [(int(y1 + i * step), int(y1 + (i + 1) * step)) for i in range(15)]

    line_w = float(x2 - x1)
    total_w = len(lines) * line_w

    # Expected cumulative end positions based on character lengths
    lengths = [max(len(a["c"]), 8) for a in ayahs]
    total_chars = float(sum(lengths))
    exp_ends = []
    acc = 0.0
    for L in lengths:
        acc += (L / total_chars) * total_w
        exp_ends.append(acc)

    # Convert detected rosettes to linear RTL track end-positions (right edge of rosette = end of ayah)
    ros_positions = []
    for li, mx, my, bw in rosettes:
        # Linear position just past the left side of the rosette so highlight includes the rosette
        pos = li * line_w + (x2 - (mx - bw * 0.45))
        pos = max(12.0, min(total_w, pos))
        ros_positions.append(pos)

    # Anchor matching via monotonic DP
    if len(rosettes) == len(ayahs):
        matches = {i: i for i in range(len(ayahs))}
    else:
        matches = match_rosettes_dp(exp_ends, ros_positions, line_w)

    # Build final snapped end positions with piecewise proportional interpolation between anchors
    n = len(ayahs)
    final_ends = [0.0] * n
    anchor_indices = sorted(matches.keys())
    for ai in anchor_indices:
        final_ends[ai] = ros_positions[matches[ai]]

    # Fill segments between anchors (-1 .. a0 .. a1 .. n-1)
    prev_idx = -1
    prev_pos = 0.0
    for ai in anchor_indices + [n]:
        if ai == n:
            next_pos = total_w
            end_i = n - 1
        else:
            next_pos = final_ends[ai]
            end_i = ai - 1

        if end_i >= prev_idx + 1:
            seg_chars = sum(lengths[prev_idx + 1: end_i + 1])
            cur = prev_pos
            span_avail = max(10.0, next_pos - prev_pos)
            for k in range(prev_idx + 1, end_i + 1):
                cur += (lengths[k] / max(seg_chars, 1)) * span_avail
                final_ends[k] = cur
        if ai < n:
            prev_idx = ai
            prev_pos = next_pos

    # Ensure strictly monotonic
    out = []
    cur_start = 0.0
    for idx, ayah in enumerate(ayahs):
        end_p = max(cur_start + 12.0, min(total_w, final_ends[idx]))
        rects = linear_span_to_rects(cur_start, end_p, lines, x1, x2, w, h)
        out.append({"s": ayah["s"], "a": ayah["a"], "r": rects})
        cur_start = end_p
        # If very close to end of a line (< 26px remaining), snap next ayah start to beginning of next line
        rem = line_w - (cur_start % line_w)
        if rem < 26.0 and cur_start + rem < total_w:
            cur_start += rem

    return out, len(matches), n


def main():
    with open(QURAN_DATA, "r", encoding="utf-8") as f:
        qdata = json.load(f)

    coords = {}
    total_snapped = 0
    total_ayahs = 0
    for p in range(1, 605):
        p_str = str(p)
        img_path = os.path.join(PAGES_DIR, f"{p:03d}.webp")
        ayahs = qdata.get(p_str, [])
        rects, snapped, cnt = build_rects_for_page(p, ayahs, img_path)
        coords[p_str] = rects
        total_snapped += snapped
        total_ayahs += cnt
        if p % 100 == 0:
            print(f"Processed page {p}/604 (snapped {total_snapped}/{total_ayahs} ayahs so far)...")

    with open(OUT_COORDS, "w", encoding="utf-8") as f:
        json.dump(coords, f, separators=(",", ":"))
    pct = (100.0 * total_snapped / max(total_ayahs, 1))
    print(f"Saved {OUT_COORDS} ({os.path.getsize(OUT_COORDS)/(1024*1024):.2f} MB) | Rosette-snapped: {total_snapped}/{total_ayahs} ({pct:.1f}%)")


if __name__ == "__main__":
    main()
