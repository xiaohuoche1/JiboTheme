#!/usr/bin/env python3
"""生成示例主题的 PNG（纯 Python 手写 PNG，无需 Pillow）"""
import os, zlib, struct, math

OUT = os.path.dirname(os.path.abspath(__file__)) + "/demo-green"
os.makedirs(OUT + "/images", exist_ok=True)


def chunk(t, d):
    c = struct.pack(">I", len(d)) + t + d
    return c + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)


def png(w, h, pixels):
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        raw += pixels[y * w * 4:(y + 1) * w * 4]
    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr)
            + chunk(b"IDAT", zlib.compress(bytes(raw), 9))
            + chunk(b"IEND", b""))


def newbuf(w, h): return bytearray(w * h * 4)


def put(buf, w, x, y, r, g, b, a=255):
    if 0 <= x < w and 0 <= y < len(buf) // (w * 4):
        i = (y * w + x) * 4
        buf[i:i+4] = bytes((r, g, b, a))


def aa_rrect(buf, w, h, x0, y0, x1, y1, rad, c, alpha=255):
    ss = 4
    for y in range(max(0, int(y0)), min(h, int(y1))):
        for x in range(max(0, int(x0)), min(w, int(x1))):
            hit = 0
            for sy in range(ss):
                for sx in range(ss):
                    px = x + (sx + 0.5) / ss
                    py = y + (sy + 0.5) / ss
                    dx = max(x0 + rad - px, px - (x1 - rad), 0)
                    dy = max(y0 + rad - py, py - (y1 - rad), 0)
                    if dx * dx + dy * dy <= rad * rad:
                        hit += 1
            if hit:
                put(buf, w, x, y, c[0], c[1], c[2], int(alpha * hit / (ss * ss)))


def aa_ring(buf, w, h, x0, y0, x1, y1, rad, thick, c, alpha=255):
    ss = 3
    for y in range(max(0, int(y0)), min(h, int(y1))):
        for x in range(max(0, int(x0)), min(w, int(x1))):
            hit = 0
            for sy in range(ss):
                for sx in range(ss):
                    px = x + (sx + 0.5) / ss
                    py = y + (sy + 0.5) / ss
                    dx = max(x0 + rad - px, px - (x1 - rad), 0)
                    dy = max(y0 + rad - py, py - (y1 - rad), 0)
                    outer = (dx * dx + dy * dy) <= rad * rad
                    ix0, iy0, ix1, iy1 = x0 + thick, y0 + thick, x1 - thick, y1 - thick
                    ir = max(rad - thick, 0.5)
                    idx = max(ix0 + ir - px, px - (ix1 - ir), 0)
                    idy = max(iy0 + ir - py, py - (iy1 - ir), 0)
                    inner = (idx * idx + idy * idy) <= ir * ir
                    if px >= ix0 and px <= ix1 and py >= iy0 and py <= iy1 and inner:
                        continue
                    if outer:
                        hit += 1
            if hit:
                al = int(alpha * hit / (ss * ss))
                put(buf, w, x, y, c[0], c[1], c[2], max(al, 1))


def aa_tri(buf, w, h, p0, p1, p2, c, alpha=255):
    ss = 3
    x0 = int(min(p0[0], p1[0], p2[0])) - 1
    x1 = int(max(p0[0], p1[0], p2[0])) + 2
    y0 = int(min(p0[1], p1[1], p2[1])) - 1
    y1 = int(max(p0[1], p1[1], p2[1])) + 2

    def sign(ax, ay, bx, by, cx_, cy_):
        return (ax - cx_) * (by - cy_) - (bx - cx_) * (ay - cy_)

    for y in range(max(0, y0), min(h, y1)):
        for x in range(max(0, x0), min(w, x1)):
            hit = 0
            for sy in range(ss):
                for sx in range(ss):
                    px = x + (sx + 0.5) / ss
                    py = y + (sy + 0.5) / ss
                    d1 = sign(px, py, p0[0], p0[1], p1[0], p1[1])
                    d2 = sign(px, py, p1[0], p1[1], p2[0], p2[1])
                    d3 = sign(px, py, p2[0], p2[1], p0[0], p0[1])
                    if not ((d1 < 0) or (d2 < 0) or (d3 < 0)) or not ((d1 > 0) or (d2 > 0) or (d3 > 0)):
                        hit += 1
            if hit:
                put(buf, w, x, y, c[0], c[1], c[2], int(alpha * hit / (ss * ss)))


GREEN = (26, 173, 25)
WHITE = (255, 255, 255)
GREY = (170, 175, 172)


def bubble_icon(sel):
    w = h = 60
    b = newbuf(w, h)
    c = WHITE if sel else GREY
    aa_rrect(b, w, h, 5, 11, 37, 41, 10, c)
    if sel:
        aa_ring(b, w, h, 25, 25, 55, 51, 9, 4.5, c)
    else:
        aa_rrect(b, w, h, 25, 25, 55, 51, 9, c)
    return png(w, h, b)


def contacts_icon(sel):
    w = h = 60
    b = newbuf(w, h)
    c = WHITE if sel else GREY
    for y in range(12, 26):
        for x in range(23, 37):
            if (x - 30) ** 2 + (y - 19) ** 2 <= 56:
                put(b, w, x, y, *c)
    for y in range(28, 50):
        for x in range(12, 48):
            if ((x - 30) / 18.0) ** 2 + ((y - 52) / 26.0) ** 2 <= 1.0:
                put(b, w, x, y, *c)
    return png(w, h, b)


def discover_icon(sel):
    w = h = 60
    b = newbuf(w, h)
    c = WHITE if sel else GREY
    cx, cy, R = 30.0, 30.0, 18.0
    aa_ring(b, w, h, cx - R, cy - R, cx + R, cy + R, R, 3.2, c)
    tip_hi = (cx + 10.5, cy - 10.5)
    tip_lo = (cx - 10.5, cy + 10.5)
    side_a = (cx + 3.2, cy + 3.2)
    side_b = (cx - 3.2, cy - 3.2)
    aa_tri(b, w, h, tip_hi, side_a, side_b, c)
    aa_tri(b, w, h, tip_lo, side_a, side_b, c)
    return png(w, h, b)


def me_icon(sel):
    w = h = 60
    b = newbuf(w, h)
    c = WHITE if sel else GREY
    for y in range(10, 28):
        for x in range(20, 40):
            if (x - 30) ** 2 + (y - 19) ** 2 <= 80:
                put(b, w, x, y, *c)
    for y in range(31, 52):
        for x in range(10, 50):
            if ((x - 30) / 20.0) ** 2 + ((y - 54) / 24.0) ** 2 <= 1.0:
                put(b, w, x, y, *c)
    return png(w, h, b)


def gradient(w, h, top, bottom):
    b = newbuf(w, h)
    for y in range(h):
        t = y / (h - 1)
        r = int(top[0] + (bottom[0] - top[0]) * t)
        g = int(top[1] + (bottom[1] - top[1]) * t)
        bl = int(top[2] + (bottom[2] - top[2]) * t)
        for x in range(w):
            put(b, w, x, y, r, g, bl)
    return png(w, h, b)


def bubble(w, h, fill, border=None):
    b = newbuf(w, h)
    aa_rrect(b, w, h, 2, 2, w - 2, h - 2, 16, fill)
    if border:
        aa_ring(b, w, h, 2, 2, w - 2, h - 2, 16, 2.2, border)
    return png(w, h, b)


def cover(w, h):
    b = newbuf(w, h)
    for y in range(h):
        t = y / (h - 1)
        r = int(20 + (10 - 20) * t)
        g = int(160 + (90 - 160) * t)
        bl = int(70 + (40 - 70) * t)
        for x in range(w):
            put(b, w, x, y, r, g, bl)
    cx, cy = w // 2, h // 2
    aa_rrect(b, w, h, cx - 70, cy - 50, cx + 10, cy + 20, 18, WHITE)
    aa_rrect(b, w, h, cx - 10, cy - 10, cx + 70, cy + 55, 18, (215, 235, 215))
    for i in range(20):
        put(b, w, cx - 58 + i, cy + 2, *GREEN)
        put(b, w, cx - 58 + i, cy + 8, *GREEN)
    for i in range(30):
        put(b, w, cx - 58 + i, cy + 14, *GREEN)
    return png(w, h, b)


files = {
    "images/icons_outlined_chats.png": bubble_icon(False),
    "images/icons_filled_chats.png": bubble_icon(True),
    "images/icons_outlined_contacts.png": contacts_icon(False),
    "images/icons_filled_contacts.png": contacts_icon(True),
    "images/icons_outlined_discover.png": discover_icon(False),
    "images/icons_filled_discover.png": discover_icon(True),
    "images/icons_outlined_me.png": me_icon(False),
    "images/icons_filled_me.png": me_icon(True),
    "images/ChatBackground.png": gradient(480, 854, (222, 236, 220), (200, 226, 205)),
    "images/ChatBubble_Other.png": bubble(200, 120, (250, 252, 248), (222, 230, 222)),
    "images/ChatBubble_Self.png": bubble(200, 120, (95, 236, 105)),
    "images/Sns_Cover.png": gradient(600, 400, (30, 170, 90), (12, 100, 55)),
    "images/Me_Header_Background.png": gradient(600, 160, (26, 173, 25), (16, 130, 22)),
    "cover.png": cover(480, 270),
}

for rel, data in files.items():
    p = os.path.join(OUT, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    open(p, "wb").write(data)
    print(f"  {rel:<45} {len(data):>7,} B")

print(f"\n生成完成：{OUT}")
