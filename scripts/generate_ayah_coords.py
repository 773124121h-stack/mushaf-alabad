import json
import os
from collections import deque
import numpy as np
from PIL import Image

PAGES_DIR = "assets/pages"
PAGES_RASM_DIR = "assets/pages_plain"
QURAN_DATA = "assets/data/quran_data.json"
OUT_COORDS = "assets/data/ayah_coords.json"
OUT_BOXES = "assets/data/page_boxes.json"
OUT_COORDS_RASM = "assets/data/ayah_coords_rasm.json"
OUT_BOXES_RASM = "assets/data/page_boxes_rasm.json"


def find_inner_box(arr, page_num):
    """Detect the exact inner white text box inside Mushaf Al-Abad's ornamental border."""
    h, w, _ = arr.shape
    sub = arr.astype(np.int16)
    r, g, b = sub[:, :, 0], sub[:, :, 1], sub[:, :, 2]
    gray = (r + g + b) / 3.0
    gold = (r > 95) & (g > 90) & (((r + g) // 2 - b) > 26)
    dark = (gray < 175) & (~gold)

    if page_num in (1, 2):
        # Use outer border bands with high threshold (>0.68) so dense calligraphy
        # on lines 5-6 of Al-Fatiha / Al-Baqarah never triggers y2 early!
        mid_col = dark[int(h * 0.36):int(h * 0.62), :].mean(axis=0)
        mid_row = dark[:, int(w * 0.30):int(w * 0.70)].mean(axis=1)
        l_band = np.where(mid_col[int(w * 0.15):int(w * 0.28)] > 0.68)[0]
        r_band = np.where(mid_col[int(w * 0.69):int(w * 0.85)] > 0.68)[0]
        t_band = np.where(mid_row[int(h * 0.22):int(h * 0.33)] > 0.68)[0]
        b_band = np.where(mid_row[int(h * 0.62):int(h * 0.78)] > 0.68)[0]
        x1 = (int(w * 0.15) + int(l_band[-1]) + 4) if len(l_band) else int(w * 0.248)
        x2 = (int(w * 0.69) + int(r_band[0]) - 4) if len(r_band) else int(w * 0.716)
        y1 = (int(h * 0.22) + int(t_band[-1]) + 3) if len(t_band) else int(h * 0.307)
        y2 = (int(h * 0.62) + int(b_band[0]) - 3) if len(b_band) else int(h * 0.648)
        return x1, y1, x2, y2

    mid_col = dark[int(h * 0.22):int(h * 0.78), :].mean(axis=0)
    mid_row = dark[:, int(w * 0.24):int(w * 0.76)].mean(axis=1)

    l_band = np.where(mid_col[int(w * 0.08):int(w * 0.23)] > 0.55)[0]
    r_band = np.where(mid_col[int(w * 0.77):int(w * 0.92)] > 0.55)[0]
    # Top & bottom inner frame lines sit strictly in [0.112..0.145] and [0.855..0.905];
    # using raw gray<175 (including gold-touched inner frame) avoids jumping to the outer border (e.g. Page 586)!
    frame_row = (gray[:, int(w * 0.24):int(w * 0.76)] < 175).mean(axis=1)
    t_band = np.where(frame_row[int(h * 0.112):int(h * 0.145)] > 0.65)[0]
    b_band = np.where(frame_row[int(h * 0.855):int(h * 0.905)] > 0.65)[0]

    # Tight inner edge of the ornamental frame (keeps 100% of edge calligraphy & top Surah banners unclipped!)
    x1 = (int(w * 0.08) + int(l_band[-1]) + 2) if len(l_band) else int(w * 0.180)
    x2 = (int(w * 0.77) + int(r_band[0]) - 2) if len(r_band) else int(w * 0.830)
    y1 = (int(h * 0.112) + int(t_band[-1]) + 2) if len(t_band) else int(h * 0.132)
    y2 = (int(h * 0.855) + int(b_band[0]) - 2) if len(b_band) else int(h * 0.872)

    if x2 - x1 < w * 0.50 or y2 - y1 < h * 0.55:
        return int(w * 0.180), int(h * 0.132), int(w * 0.830), int(h * 0.872)
    return x1, y1, x2, y2


def find_outer_box(arr, page_num, inner_box):
    """Detect the exact outer edge of Mushaf Al-Abad's ornamental frame on all 4 sides (zero white margin/footer)."""
    h, w, _ = arr.shape
    ix1, iy1, ix2, iy2 = inner_box
    gray = arr.mean(axis=2)
    ink = gray < 190
    if page_num in (1, 2):
        # Opening pages (Al-Fatihah & Al-Baqarah): threshold > 0.35 excludes bottom page number (٢) & catchword
        col_dens = ink[int(h * 0.15):int(h * 0.85), :].mean(axis=0)
        row_dens = ink[:, int(w * 0.15):int(w * 0.85)].mean(axis=1)
        cols = np.where(col_dens > 0.35)[0]
        rows = np.where(row_dens > 0.35)[0]
        if len(cols) and len(rows):
            return max(0, int(cols[0])), max(0, int(rows[0])), min(w, int(cols[-1]) + 1), min(h, int(rows[-1]) + 1)
        return int(w * 0.058), int(h * 0.044), int(w * 0.896), int(h * 0.910)

    # Regular pages (3..604): detect outer ornamental border directly in outer bands so pages like 499 & 501
    # never fall back to ix1 - 0.048 and never show any left/right/bottom white margin!
    col_dens = ink[int(h * 0.25):int(h * 0.75), :].mean(axis=0)
    row_dens = ink[:, int(w * 0.25):int(w * 0.75)].mean(axis=1)

    l_cands = np.where(col_dens[int(w * 0.04):int(w * 0.25)] > 0.35)[0]
    r_cands = np.where(col_dens[int(w * 0.75):int(w * 0.96)] > 0.35)[0]
    t_cands = np.where(row_dens[int(h * 0.03):int(h * 0.20)] > 0.35)[0]
    b_cands = np.where(row_dens[int(h * 0.80):int(h * 0.97)] > 0.35)[0]

    ox1 = (int(w * 0.04) + int(l_cands[0])) if len(l_cands) else max(0, ix1 - int(round(w * 0.048)))
    ox2 = (int(w * 0.75) + int(r_cands[-1]) + 1) if len(r_cands) else min(w, ix2 + int(round(w * 0.048)))
    oy1 = (int(h * 0.03) + int(t_cands[0])) if len(t_cands) else max(0, iy1 - int(round(h * 0.036)))
    oy2 = (int(h * 0.80) + int(b_cands[-1]) + 1) if len(b_cands) else min(h, iy2 + int(round(h * 0.036)))
    return ox1, oy1, ox2, oy2


def detect_gold_banners(arr, x1, y1, x2, y2, max_banners=99):
    """Detect golden/olive Surah header banner vertical ranges inside inner box.
    Capped by max_banners (number of Surah starts on the page) so golden calligraphic
    openings (like Qaf, Ar-Rahman, Al-Qalam) are never mistaken for a second banner."""
    if max_banners <= 0:
        return []
    sub = arr[y1:y2, x1:x2].astype(np.int16)
    r, g, b = sub[:, :, 0], sub[:, :, 1], sub[:, :, 2]
    gold = (r > 95) & (g > 90) & (((r + g) // 2 - b) > 26)
    row_gold = gold.mean(axis=1)
    cands = []
    in_band = False
    start = 0
    for i, val in enumerate(row_gold):
        if val > 0.22 and not in_band:
            in_band = True
            start = i
        elif val <= 0.12 and in_band:
            in_band = False
            h_band = i - start
            if h_band >= 28:
                score = float(row_gold[start:i].mean()) * min(h_band, 80)
                cands.append((score, y1 + start, y1 + i))
    if in_band and (len(row_gold) - start >= 28):
        h_band = len(row_gold) - start
        score = float(row_gold[start:].mean()) * min(h_band, 80)
        cands.append((score, y1 + start, y2))
    cands.sort(key=lambda t: -t[0])
    return sorted([(a, b) for _, a, b in cands[:max_banners]])


def detect_ayah_rosettes(arr, x1, y1, x2, y2, lines, expected_count=None):
    """Detect crimson-ringed dark-outlined Ayah rosettes strictly inside `lines` (never Basmalah/banners),
    including rosettes touching the left/right inner border (e.g. Al-Qiyamah 40, At-Tariq 3/10/17)."""
    if not lines:
        return []
    H_img, W_img, _ = arr.shape
    # Stay strictly inside [x1 + 1, x2 - 1] so left/right red frame dots NEVER leak in!
    ix1 = x1 + 1
    ix2 = x2 - 1
    iy1 = max(y1, lines[0][0] - 4)
    iy2 = min(y2, lines[-1][1] + 4)
    if iy2 - iy1 < 8 or ix2 - ix1 < 20:
        return []

    sub = arr[iy1:iy2, ix1:ix2].astype(np.int16)
    r, g, b = sub[:, :, 0], sub[:, :, 1], sub[:, :, 2]
    red = (r > 90) & (r - g > 30) & (r - b > 30) & (g < 145)

    H2 = (red.shape[0] // 2) * 2
    W2 = (red.shape[1] // 2) * 2
    if H2 < 4 or W2 < 4:
        return []
    red2 = red[:H2:2, :W2:2] | red[1:H2:2, :W2:2] | red[:H2:2, 1:W2:2] | red[1:H2:2, 1:W2:2]
    rh, rw = red2.shape
    pad = np.pad(red2, 1, mode='constant', constant_values=False)
    dil = (
        pad[:-2, :-2] | pad[:-2, 1:-1] | pad[:-2, 2:] |
        pad[1:-1, :-2] | pad[1:-1, 1:-1] | pad[1:-1, 2:] |
        pad[2:, :-2] | pad[2:, 1:-1] | pad[2:, 2:]
    )

    vis = np.zeros((rh, rw), dtype=np.bool_)
    ys, xs = np.where(dil)
    raw = []
    for sy, sx in zip(ys, xs):
        if vis[sy, sx]:
            continue
        q = deque([(int(sy), int(sx))])
        vis[sy, sx] = True
        mnx = mxx = int(sx)
        mny = mxy = int(sy)
        cnt = 0
        while q:
            cy, cx = q.popleft()
            cnt += 1
            if cx < mnx: mnx = cx
            if cx > mxx: mxx = cx
            if cy < mny: mny = cy
            if cy > mxy: mxy = cy
            for ny in (cy - 1, cy, cy + 1):
                if 0 <= ny < rh:
                    for nx in (cx - 1, cx, cx + 1):
                        if 0 <= nx < rw and dil[ny, nx] and not vis[ny, nx]:
                            vis[ny, nx] = True
                            q.append((ny, nx))
        bw = (mxx - mnx + 1) * 2
        bh = (mxy - mny + 1) * 2
        if bw < 8 or bw > 68 or bh < 16 or bh > 76 or cnt < 7:
            continue
        # Reject wide horizontal red words like "الله" when not enclosed in a rosette ring
        if bw > bh * 1.45 and bh < 34:
            continue
        mx = ix1 + (mnx + mxx)
        my = iy1 + (mny + mxy)

        py1, py2 = max(0, int(my) - 24), min(H_img, int(my) + 24)
        px1, px2 = max(0, int(mx) - 20), min(W_img, int(mx) + 20)
        patch = arr[py1:py2, px1:px2].astype(np.int16)
        if patch.size == 0:
            continue
        pr, pg, pb = patch[:, :, 0], patch[:, :, 1], patch[:, :, 2]
        pgray = (pr + pg + pb) / 3.0
        dark_neutral = (pgray < 85) & ((pr - pg) < 22)
        red_px = (pr > 90) & (pr - pg > 30) & (pr - pb > 30)
        cy1, cy2 = max(0, patch.shape[0] // 2 - 8), min(patch.shape[0], patch.shape[0] // 2 + 8)
        cx1, cx2 = max(0, patch.shape[1] // 2 - 8), min(patch.shape[1], patch.shape[1] // 2 + 8)
        center_white = (pgray[cy1:cy2, cx1:cx2] > 185).mean()
        if mx <= x1 + 2 or mx >= x2 - 2:
            continue
        # Reject decorative red corner specks right at the top-right/top-left/bottom-right corners of the inner frame
        if (mx > x2 - 14 or mx < x1 + 14) and (my < y1 + 14 or my > y2 - 10):
            continue
        at_edge = (mx < x1 + 8) or (mx > x2 - 8)
        min_dark = 0.10 if at_edge else 0.07
        min_white = 0.12 if at_edge else 0.08
        if dark_neutral.mean() >= min_dark and red_px.mean() >= 0.03 and center_white >= min_white:
            raw.append((float(mx), float(my)))

    merged = []
    for mx, my in raw:
        found = False
        for idx, (ex, ey, n) in enumerate(merged):
            if (abs(mx - ex) <= 38 and abs(my - ey) <= 22) or (abs(mx - ex) <= 14 and abs(my - ey) <= 36):
                merged[idx] = ((ex * n + mx) / (n + 1), (ey * n + my) / (n + 1), n + 1)
                found = True
                break
        if not found:
            merged.append((mx, my, 1))

    assigned = []
    for mx, my, _ in merged:
        best_li = None
        best_d = 9999.0
        for li, (ly1, ly2) in enumerate(lines):
            # Strict line containment (+-8px) so Basmalah/neighbor rows NEVER leak into a line!
            if my < ly1 - 8 or my > ly2 + 8:
                continue
            cy = (ly1 + ly2) / 2.0
            d = abs(my - cy)
            if d < best_d:
                best_d = d
                best_li = li
        if best_li is not None:
            assigned.append((best_li, -mx, mx, my))
    assigned.sort()
    raw_base = [(li, mx, my) for li, _, mx, my in assigned]
    # Filter out fake adjacent marks right to the left of a real rosette on the same line
    # (e.g. crimson Rub' al-Hizb ۞ stars at dx=40..56px or split left-border specks at dx=30..45px)
    base = []
    for li, mx, my in raw_base:
        if base and base[-1][0] == li and (base[-1][1] - mx) <= 58.0:
            continue
        base.append((li, mx, my))

    # Deficit-gated Pass 2: if a section is missing border-touching rosettes (e.g. Abasa 3/39/42, At-Tariq 5/10/17),
    # scan each text line independently at the left/right inner border and recover ONLY up to `deficit` genuine rosettes.
    if expected_count is not None and len(base) < expected_count:
        deficit = expected_count - len(base)
        border_cands = []
        for side in ('left', 'right'):
            if side == 'left':
                bx1, bx2 = max(0, x1 - 40), min(W_img, x1 + 10)
            else:
                bx1, bx2 = max(0, x2 - 10), min(W_img, x2 + 18)
            if bx2 - bx1 < 8:
                continue
            for li, (ly1, ly2) in enumerate(lines):
                if side == 'right' and li == 0:
                    continue
                if side == 'left' and any(rli == li and rx <= x1 + 36 for rli, rx, ry in base):
                    continue
                if side == 'right' and any(rli == li and rx >= x2 - 36 for rli, rx, ry in base):
                    continue
                sy1, sy2 = max(y1, ly1 - 4), min(y2, ly2 + 4)
                if sy2 - sy1 < 10:
                    continue
                sub_b = arr[sy1:sy2, bx1:bx2].astype(np.int16)
                rb, gb, bb = sub_b[:, :, 0], sub_b[:, :, 1], sub_b[:, :, 2]
                red_b = (rb > 80) & (rb - gb > 22) & (rb - bb > 22) & (gb < 155)
                bh2, bw2 = (red_b.shape[0] // 2) * 2, (red_b.shape[1] // 2) * 2
                if bh2 < 4 or bw2 < 4:
                    continue
                red_b2 = red_b[:bh2:2, :bw2:2] | red_b[1:bh2:2, :bw2:2] | red_b[:bh2:2, 1:bw2:2] | red_b[1:bh2:2, 1:bw2:2]
                rhb, rwb = red_b2.shape
                pad_b = np.pad(red_b2, 1, mode='constant', constant_values=False)
                dil_b = (
                    pad_b[:-2, :-2] | pad_b[:-2, 1:-1] | pad_b[:-2, 2:] |
                    pad_b[1:-1, :-2] | pad_b[1:-1, 1:-1] | pad_b[1:-1, 2:] |
                    pad_b[2:, :-2] | pad_b[2:, 1:-1] | pad_b[2:, 2:]
                )
                vis_b = np.zeros((rhb, rwb), dtype=np.bool_)
                ysb, xsb = np.where(dil_b)
                best_line_cand = None
                for sy, sx in zip(ysb, xsb):
                    if vis_b[sy, sx]:
                        continue
                    q = deque([(int(sy), int(sx))])
                    vis_b[sy, sx] = True
                    mnx = mxx = int(sx)
                    mny = mxy = int(sy)
                    cnt = 0
                    while q:
                        cy, cx = q.popleft()
                        cnt += 1
                        if cx < mnx: mnx = cx
                        if cx > mxx: mxx = cx
                        if cy < mny: mny = cy
                        if cy > mxy: mxy = cy
                        for ny in (cy - 1, cy, cy + 1):
                            if 0 <= ny < rhb:
                                for nx in (cx - 1, cx, cx + 1):
                                    if 0 <= nx < rwb and dil_b[ny, nx] and not vis_b[ny, nx]:
                                        vis_b[ny, nx] = True
                                        q.append((ny, nx))
                    bw = (mxx - mnx + 1) * 2
                    bh = (mxy - mny + 1) * 2
                    mx = bx1 + (mnx + mxx)
                    my = sy1 + (mny + mxy)
                    if side == 'left' and (mx > x1 + 5 or mx < x1 - 38):
                        continue
                    if side == 'right' and (mx < x2 - 5 or mx > x2 + 17):
                        continue
                    patch = arr[max(0, my - 22):min(H_img, my + 22), max(0, mx - 18):min(W_img, mx + 18)].astype(np.int16)
                    if patch.size == 0:
                        continue
                    pr, pg, pb = patch[:, :, 0], patch[:, :, 1], patch[:, :, 2]
                    pgray = (pr + pg + pb) / 3.0
                    green_m = float(((pg > 70) & (pg - pr > 18) & (pg - pb > 18)).mean())
                    dark_m = float(((pgray < 85) & ((pr - pg) < 22)).mean())
                    is_real = (
                        (bh >= 32 and bw >= 12 and cnt >= 70 and green_m < 0.018 and dark_m >= 0.18) or
                        (bh >= 18 and green_m < 0.006 and dark_m >= 0.22 and cnt >= 42)
                    )
                    if not is_real:
                        continue
                    score = float(cnt) * (1.5 if bh >= 32 else 1.0) * (1.0 - min(green_m * 35.0, 0.80))
                    mx_clamped = float(max(mx, x1 + 2)) if side == 'left' else float(min(mx, x2 - 2))
                    if best_line_cand is None or score > best_line_cand[0]:
                        best_line_cand = (score, li, mx_clamped, float(my))
                if best_line_cand is not None:
                    border_cands.append(best_line_cand)
        # Prefer left-border candidates, especially on the last line of the section (where a missing final rosette like p584:46 / p597:19 sits)
        last_li = len(lines) - 1
        border_cands.sort(key=lambda t: -(
            t[0]
            * (1.8 if t[2] < (x1 + x2) / 2.0 else 0.7)
            * (2.5 if (t[1] == last_li and t[2] < (x1 + x2) / 2.0) else 1.0)
        ))
        added = 0
        for _, li, mx, my in border_cands:
            if added >= deficit:
                break
            if any(b_li == li and abs(b_mx - mx) <= 58.0 for b_li, b_mx, _ in base):
                continue
            base.append((li, mx, my))
            added += 1
        base.sort(key=lambda t: (t[0], -t[1]))

    return base

def match_rosettes_dp(exp_ends, ros_positions, line_w):
    n = len(exp_ends)
    m = len(ros_positions)
    if n == 0 or m == 0:
        return {}

    max_err = line_w * (1.65 if m == n else 0.95)
    skip_ayah_penalty = max_err * (1.20 if m == n else 1.05)
    skip_ros_penalty = max_err * (1.20 if m == n else (0.95 if m <= n else 0.35))

    INF = 1e12
    dp = [[INF] * (m + 1) for _ in range(n + 1)]
    back = [[0] * (m + 1) for _ in range(n + 1)]

    for j in range(m + 1):
        dp[0][j] = j * skip_ros_penalty
        back[0][j] = 3
    for i in range(n + 1):
        dp[i][0] = i * skip_ayah_penalty
        back[i][0] = 2
    back[0][0] = 0

    for i in range(1, n + 1):
        for j in range(1, m + 1):
            best = dp[i - 1][j] + skip_ayah_penalty
            act = 2
            v3 = dp[i][j - 1] + skip_ros_penalty
            if v3 < best:
                best = v3
                act = 3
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


def _line_has_text_left_of(arr, ly1, ly2, x1, rx_limit):
    if arr is None or rx_limit <= x1 + 36:
        return False
    sub = arr[ly1 + 6:max(ly1 + 7, ly2 - 6), x1 + 6:int(rx_limit) - 14].astype(np.int16)
    if sub.size == 0:
        return False
    r, g, b = sub[:, :, 0], sub[:, :, 1], sub[:, :, 2]
    gray = (r + g + b) / 3.0
    gold = (r > 95) & (g > 90) & (((r + g) // 2 - b) > 26)
    dark_text = (gray < 90) & (~gold)
    return dark_text.mean() >= 0.060


def layout_section(ayahs, lines, rosettes, x1, x2, w, h, arr=None):
    """Layout a single Surah section (bounded strictly within its own lines & rosettes)."""
    if not ayahs or not lines:
        return [], 0
    line_w = float(x2 - x1)
    total_w = len(lines) * line_w

    def _visible_len(a):
        txt = a["c"].strip()
        if a["a"] == 1 and a["s"] not in (1, 9) and txt.startswith("بسم "):
            parts = txt.split()
            if len(parts) > 4:
                txt = " ".join(parts[4:])
        return max(len(txt), 8)

    lengths = [_visible_len(a) for a in ayahs]
    total_chars = float(sum(lengths))
    exp_ends = []
    acc = 0.0
    for L in lengths:
        acc += (L / total_chars) * total_w
        exp_ends.append(acc)

    ros_positions = []
    for li, mx, my in rosettes:
        pos = li * line_w + (x2 - max(x1, mx - 22.0))
        pos = max(12.0, min(total_w, pos))
        ros_positions.append(pos)

    def _spans_plausible(m_dict):
        prev_p = 0.0
        for ii in range(len(ayahs)):
            if ii not in m_dict:
                continue
            cur_p = ros_positions[m_dict[ii]]
            exp_len = exp_ends[ii] - (exp_ends[ii - 1] if ii > 0 else 0.0)
            act_len = cur_p - prev_p
            if exp_len >= 0.22 * line_w and act_len < 0.26 * exp_len:
                return False
            if exp_len >= 0.22 * line_w and act_len > 2.6 * exp_len and len(ayahs) > 2:
                return False
            prev_p = cur_p
        return True

    n_a = len(ayahs)
    m_r = len(rosettes)
    if m_r == n_a and _spans_plausible({i: i for i in range(n_a)}):
        matches = {i: i for i in range(n_a)}
    elif m_r == n_a - 1 and m_r > 0 and ros_positions[-1] < total_w - 0.22 * line_w:
        max_dev = max(abs(ros_positions[i] - exp_ends[i]) for i in range(m_r))
        cand = {i: i for i in range(m_r)}
        if max_dev <= line_w * 1.45 and _spans_plausible(cand):
            matches = cand
        else:
            matches = match_rosettes_dp(exp_ends, ros_positions, line_w)
    else:
        matches = match_rosettes_dp(exp_ends, ros_positions, line_w)

    # Guard against any remaining false rosette crushing an ayah into a tiny sliver (accounting for line-wrap snap)
    dropped_r = set()
    for _ in range(5):
        bad_ai = None
        prev_p = 0.0
        for ii in sorted(matches.keys()):
            cur_p = ros_positions[matches[ii]]
            exp_len = exp_ends[ii] - (exp_ends[ii - 1] if ii > 0 else 0.0)
            eff_start = prev_p
            rem_p = line_w - (eff_start % line_w)
            if eff_start > 0.0 and rem_p < 28.0 and eff_start + rem_p < total_w:
                eff_start += rem_p
            act_len = cur_p - eff_start
            if act_len < 36.0 or (exp_len >= 0.20 * line_w and act_len < 0.25 * exp_len):
                bad_ai = ii
                break
            prev_p = cur_p
        if bad_ai is None:
            break
        dropped_r.add(matches[bad_ai])
        filtered_pos = [pos for idx_r, pos in enumerate(ros_positions) if idx_r not in dropped_r]
        idx_map = [idx_r for idx_r in range(len(ros_positions)) if idx_r not in dropped_r]
        sub_m = match_rosettes_dp(exp_ends, filtered_pos, line_w)
        matches = {k: idx_map[v] for k, v in sub_m.items()}

    n = len(ayahs)
    final_ends = [0.0] * n
    anchor_indices = sorted(matches.keys())
    for ai in anchor_indices:
        final_ends[ai] = ros_positions[matches[ai]]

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
            # Include lengths[ai] when ai < n because ayahs prev_idx+1..ai ALL share [prev_pos, next_pos]!
            seg_end_excl = (ai + 1) if ai < n else n
            seg_chars = sum(lengths[prev_idx + 1: seg_end_excl])
            cur = prev_pos
            span_avail = max(10.0, next_pos - prev_pos)
            for k in range(prev_idx + 1, end_i + 1):
                cur += (lengths[k] / max(seg_chars, 1)) * span_avail
                final_ends[k] = cur
        if ai < n:
            prev_idx = ai
            prev_pos = next_pos

    # Micro-center each line vertically onto its detected rosettes' actual Y (within +-18px)
    adj_lines = list(lines)
    by_line_y = {}
    for li, _rx, ry in rosettes:
        by_line_y.setdefault(li, []).append(ry)
    for li, ys in by_line_y.items():
        if 0 <= li < len(adj_lines) and ys:
            ly1, ly2 = adj_lines[li]
            mid = (ly1 + ly2) / 2.0
            med_y = float(np.median(ys))
            dy = max(-18.0, min(18.0, med_y - mid))
            adj_lines[li] = (max(0, int(round(ly1 + dy))), min(h, int(round(ly2 + dy))))

    out = []
    cur_start = 0.0
    for idx, ayah in enumerate(ayahs):
        end_p = max(cur_start + 12.0, min(total_w, final_ends[idx]))
        rects = linear_span_to_rects(cur_start, end_p, adj_lines, x1, x2, w, h)
        out.append({"s": ayah["s"], "a": ayah["a"], "r": rects})
        cur_start = end_p
        rem = line_w - (cur_start % line_w)
        if rem < 28.0 and cur_start + rem < total_w:
            cur_start += rem
        elif idx == 0 and ayah["a"] == 1 and arr is not None and cur_start + rem < total_w:
            li = min(len(lines) - 1, int(cur_start // line_w))
            rx_lim = x2 - (cur_start % line_w)
            ly1, ly2 = lines[li]
            if not _line_has_text_left_of(arr, ly1, ly2, x1, rx_lim):
                cur_start += rem
    return out, len(matches)


def build_rasm_special(page_num, ayahs, arr, x1, y1, x2, y2, w, h):
    """Exact layout for the calligraphic-art opening pages of Mushaf Al-Abad bil-Rasm."""
    step = (y2 - y1) / 15.0
    all_rows = [(int(y1 + i * step), int(y1 + (i + 1) * step)) for i in range(15)]

    def _rect(lx, ty, rx, by):
        return [round(lx / w, 4), round(ty / h, 4), round((rx - lx) / w, 4), round((by - ty) / h, 4)]

    if page_num == 208:
        lines = all_rows[1:]
        ros = detect_ayah_rosettes(arr, x1, y1, x2, y2, lines, expected_count=len(ayahs))
        return layout_section(ayahs, lines, ros, x1, x2, w, h, arr=arr)

    if page_num == 531:
        grp1 = [a for a in ayahs if a["s"] == 54]
        grp2 = [a for a in ayahs if a["s"] == 55]
        lines1 = all_rows[0:4]
        ros1 = detect_ayah_rosettes(arr, x1, y1, x2, y2, lines1, expected_count=len(grp1))
        out1, sn1 = layout_section(grp1, lines1, ros1, x1, x2, w, h, arr=arr)
        cy1, cy2 = all_rows[6][0], all_rows[7][1]
        iw = x2 - x1
        out_art = [
            {"s": 55, "a": 1, "r": [_rect(x1 + iw * 0.67, cy1, x2, cy2)]},
            {"s": 55, "a": 2, "r": [_rect(x1 + iw * 0.34, cy1, x1 + iw * 0.67, cy2)]},
            {"s": 55, "a": 3, "r": [_rect(x1, cy1, x1 + iw * 0.34, cy2)]},
        ]
        lines2 = all_rows[8:15]
        ros2 = detect_ayah_rosettes(arr, x1, y1, x2, y2, lines2, expected_count=len(grp2) - 3)
        out2, sn2 = layout_section(grp2[3:], lines2, ros2, x1, x2, w, h, arr=arr)
        return out1 + out_art + out2, sn1 + 3 + sn2

    if page_num == 564:
        grp1 = [a for a in ayahs if a["s"] == 67]
        grp2 = [a for a in ayahs if a["s"] == 68]
        lines1 = all_rows[0:4]
        ros1 = detect_ayah_rosettes(arr, x1, y1, x2, y2, lines1, expected_count=len(grp1))
        out1, sn1 = layout_section(grp1, lines1, ros1, x1, x2, w, h, arr=arr)
        cy1, cy2 = all_rows[6][0], all_rows[7][1]
        out_art = [{"s": 68, "a": 1, "r": [_rect(x1, cy1, x2, cy2)]}]
        lines2 = all_rows[8:15]
        ros2 = detect_ayah_rosettes(arr, x1, y1, x2, y2, lines2, expected_count=len(grp2) - 1)
        out2, sn2 = layout_section(grp2[1:], lines2, ros2, x1, x2, w, h, arr=arr)
        return out1 + out_art + out2, sn1 + 1 + sn2

    if page_num == 515:
        grp1 = [a for a in ayahs if a["s"] == 48]
        grp2 = [a for a in ayahs if a["s"] == 49]
        out1 = [{"s": 48, "a": grp1[0]["a"], "r": [_rect(x1, all_rows[r][0], x2, all_rows[r][1]) for r in range(0, 6)]}]
        lines2 = all_rows[8:15]
        ros2 = detect_ayah_rosettes(arr, x1, y1, x2, y2, lines2, expected_count=len(grp2))
        out2, sn2 = layout_section(grp2, lines2, ros2, x1, x2, w, h, arr=arr)
        return out1 + out2, 1 + sn2

    if page_num == 312:
        grp1 = [a for a in ayahs if a["s"] == 19]
        grp2 = [a for a in ayahs if a["s"] == 20]
        lines1 = all_rows[0:4]
        ros1 = detect_ayah_rosettes(arr, x1, y1, x2, y2, lines1, expected_count=len(grp1))
        out1, sn1 = layout_section(grp1, lines1, ros1, x1, x2, w, h, arr=arr)
        iw = x2 - x1
        out_art = [{"s": 20, "a": 1, "r": [_rect(x1 + iw * 0.20, all_rows[6][0], x1 + iw * 0.80, all_rows[6][1])]}]
        lines2 = all_rows[7:15]
        ros2 = detect_ayah_rosettes(arr, x1, y1, x2, y2, lines2, expected_count=len(grp2) - 1)
        out2, sn2 = layout_section(grp2[1:], lines2, ros2, x1, x2, w, h, arr=arr)
        return out1 + out_art + out2, sn1 + 1 + sn2

    if page_num == 440:
        grp1 = [a for a in ayahs if a["s"] == 35]
        grp2 = [a for a in ayahs if a["s"] == 36]
        out1 = [{"s": 35, "a": grp1[0]["a"], "r": [_rect(x1, all_rows[r][0], x2, all_rows[r][1]) for r in range(0, 4)]}]
        iw = x2 - x1
        out_art = [{"s": 36, "a": 1, "r": [_rect(x1 + iw * 0.28, all_rows[6][0], x1 + iw * 0.72, all_rows[7][0] + int(step * 0.35))]}]
        lines2 = all_rows[7:15]
        ros2 = detect_ayah_rosettes(arr, x1, y1, x2, y2, lines2, expected_count=len(grp2) - 1)
        out2, sn2 = layout_section(grp2[1:], lines2, ros2, x1, x2, w, h, arr=arr)
        return out1 + out_art + out2, 1 + sn2

    return None


def build_rects_for_page(page_num, ayahs, img_path, is_rasm=False, next_page_starts_new=False):
    default_box = [0.180, 0.132, 0.830, 0.870, 0.130, 0.094, 0.880, 0.910]
    if not ayahs:
        return [], default_box, 0, 0

    if os.path.exists(img_path):
        img = Image.open(img_path).convert("RGB")
        arr = np.array(img)
        h, w, _ = arr.shape
        x1, y1, x2, y2 = find_inner_box(arr, page_num)
        ox1, oy1, ox2, oy2 = find_outer_box(arr, page_num, (x1, y1, x2, y2))
        n_surah_starts = sum(1 for a in ayahs if a["a"] == 1)
        max_b = 0 if page_num in (1, 2) else (n_surah_starts + (1 if next_page_starts_new else 0))
        banners = detect_gold_banners(arr, x1, y1, x2, y2, max_banners=max_b)
    else:
        arr = None
        w, h = 1000, 1400
        x1, y1, x2, y2 = 180, 185, 830, 1218
        ox1, oy1, ox2, oy2 = 130, 131, 880, 1274
        banners = []

    box_norm = [
        round(x1 / w, 4), round(y1 / h, 4), round(x2 / w, 4), round(y2 / h, 4),
        round(ox1 / w, 4), round(oy1 / h, 4), round(ox2 / w, 4), round(oy2 / h, 4),
    ]

    if is_rasm and arr is not None:
        special = build_rasm_special(page_num, ayahs, arr, x1, y1, x2, y2, w, h)
        if special is not None:
            out_sp, sn_sp = special
            return out_sp, box_norm, sn_sp, len(ayahs)

    n_rows = 7 if page_num in (1, 2) else 15
    step = (y2 - y1) / float(n_rows)
    all_rows = [(int(y1 + i * step), int(y1 + (i + 1) * step)) for i in range(n_rows)]

    # Group ayahs by Surah in reading order
    surah_groups = []
    for a in ayahs:
        if not surah_groups or surah_groups[-1][0]["s"] != a["s"]:
            surah_groups.append([a])
        else:
            surah_groups[-1].append(a)

    # Unified row classifier for ALL 604 pages:
    # - Maps each golden banner to its exact single row index
    # - Skips bottom orphan banners (row 14 when next page starts a new Surah, e.g. Page 584, 586, 590)
    # - Skips top orphan Basmalah (row 0 when Surah starts at top & its banner was on previous page, e.g. Page 585, 587, 591)
    # - Skips banner + Basmalah for every Surah start (except Al-Fatiha s=1 and At-Tawbah s=9)
    banner_rows = set()
    for by1, by2 in banners:
        cy = (by1 + by2) / 2.0
        r_idx = int(round((cy - y1) / step - 0.5))
        r_idx = max(0, min(n_rows - 1, r_idx))
        banner_rows.add(r_idx)

    if page_num in (1, 2):
        row_sections = [all_rows]
    else:
        skip_rows = set(banner_rows)
        g0 = surah_groups[0][0]
        if g0["a"] == 1 and g0["s"] not in (1, 9):
            if 0 in banner_rows:
                skip_rows.add(1)  # Banner at row 0 -> Basmalah at row 1
            else:
                skip_rows.add(0)  # Banner was at row 14 of previous page -> Basmalah at row 0!

        mid_banners = sorted(r for r in banner_rows if 0 < r < n_rows - 1)
        for bi, r_idx in enumerate(mid_banners):
            g_idx = bi + 1
            if g_idx < len(surah_groups):
                g_next = surah_groups[g_idx][0]
                if g_next["a"] == 1 and g_next["s"] not in (1, 9) and r_idx + 1 < n_rows:
                    skip_rows.add(r_idx + 1)

        row_sections = [[]]
        mid_set = set(mid_banners)
        for r_idx in range(n_rows):
            if r_idx in mid_set:
                if row_sections[-1]:
                    row_sections.append([])
                continue
            if r_idx in skip_rows:
                continue
            row_sections[-1].append(all_rows[r_idx])

    if len(row_sections) == len(surah_groups) and all(len(rs) >= 1 for rs in row_sections):
        out = []
        snapped_total = 0
        for grp, sec_lines in zip(surah_groups, row_sections):
            sec_ros = detect_ayah_rosettes(arr, x1, y1, x2, y2, sec_lines, expected_count=len(grp)) if arr is not None else []
            if page_num in (1, 2) and sec_ros:
                # Filter out the bottom-right red decorative corner flower inside the opening frame
                sec_ros = [r for r in sec_ros if not (r[0] == len(sec_lines) - 1 and r[1] > x2 - (x2 - x1) * 0.15)]
            sec_out, sec_snapped = layout_section(grp, sec_lines, sec_ros, x1, x2, w, h, arr=arr)
            out.extend(sec_out)
            snapped_total += sec_snapped
        return out, box_norm, snapped_total, len(ayahs)

    # Safe fallback if banner count ever differs from surah_groups
    flat_lines = [r for sec in row_sections for r in sec]
    if len(flat_lines) < 2:
        flat_lines = all_rows
    rosettes = detect_ayah_rosettes(arr, x1, y1, x2, y2, flat_lines, expected_count=len(ayahs)) if arr is not None else []
    out, snapped = layout_section(ayahs, flat_lines, rosettes, x1, x2, w, h, arr=arr)
    return out, box_norm, snapped, len(ayahs)


def main():
    with open(QURAN_DATA, "r", encoding="utf-8") as f:
        qdata = json.load(f)

    coords = {}
    boxes = {}
    total_snapped = 0
    total_ayahs = 0
    exact_pages = 0
    for p in range(1, 605):
        p_str = str(p)
        img_path = os.path.join(PAGES_DIR, f"{p:03d}.webp")
        ayahs = qdata.get(p_str, [])
        next_ayahs = qdata.get(str(p + 1), [])
        next_new = bool(next_ayahs and next_ayahs[0]["a"] == 1)
        rects, box_norm, snapped, cnt = build_rects_for_page(p, ayahs, img_path, next_page_starts_new=next_new)
        coords[p_str] = rects
        boxes[p_str] = box_norm
        total_snapped += snapped
        total_ayahs += cnt
        if cnt > 0 and snapped == cnt:
            exact_pages += 1
        if p % 100 == 0:
            print(f"Processed page {p}/604 (snapped {total_snapped}/{total_ayahs}, exact pages: {exact_pages})...")

    with open(OUT_COORDS, "w", encoding="utf-8") as f:
        json.dump(coords, f, separators=(",", ":"))
    with open(OUT_BOXES, "w", encoding="utf-8") as f:
        json.dump(boxes, f, separators=(",", ":"))
    pct = 100.0 * total_snapped / max(total_ayahs, 1)
    print(f"Saved {OUT_COORDS} + {OUT_BOXES} | Exact pages: {exact_pages}/604 | Snapped ayahs: {total_snapped}/{total_ayahs} ({pct:.1f}%)")

    # Generate dedicated coordinates & boxes for the 17 calligraphic ("bil-Rasm") pages
    coords_rasm = {}
    boxes_rasm = {}
    if os.path.isdir(PAGES_RASM_DIR):
        rasm_snapped = 0
        rasm_total = 0
        for fname in sorted(os.listdir(PAGES_RASM_DIR)):
            if not fname.endswith(".webp"):
                continue
            stem = fname[:-5]
            if not stem.isdigit():
                continue
            p = int(stem)
            p_str = str(p)
            ayahs = qdata.get(p_str, [])
            img_path = os.path.join(PAGES_RASM_DIR, fname)
            next_ayahs = qdata.get(str(p + 1), [])
            next_new = bool(next_ayahs and next_ayahs[0]["a"] == 1)
            rects, box_norm, snapped, cnt = build_rects_for_page(p, ayahs, img_path, is_rasm=True, next_page_starts_new=next_new)
            coords_rasm[p_str] = rects
            boxes_rasm[p_str] = box_norm
            rasm_snapped += snapped
            rasm_total += cnt
        print(f"Saved {OUT_COORDS_RASM} + {OUT_BOXES_RASM} | Pages: {len(coords_rasm)} | Snapped ayahs: {rasm_snapped}/{rasm_total}")
    with open(OUT_COORDS_RASM, "w", encoding="utf-8") as f:
        json.dump(coords_rasm, f, separators=(",", ":"))
    with open(OUT_BOXES_RASM, "w", encoding="utf-8") as f:
        json.dump(boxes_rasm, f, separators=(",", ":"))


if __name__ == "__main__":
    main()
