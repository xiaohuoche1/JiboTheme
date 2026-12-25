#!/usr/bin/env python3
"""生成插件图标（设置面板入口），纯 Python PNG"""
import os, zlib, struct, math, shutil

OUT = os.path.dirname(os.path.abspath(__file__)) + "/../JiboTheme/Resources"
os.makedirs(OUT, exist_ok=True)


def chunk(t, d):
    c = struct.pack('>I', len(d)) + t + d
    return c + struct.pack('>I', zlib.crc32(t + d) & 0xffffffff)


def save(w, h, buf, path):
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        raw += buf[y*w*4:(y+1)*w*4]
    data = (b'\x89PNG\r\n\x1a\n'
            + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 6, 0, 0, 0))
            + chunk(b'IDAT', zlib.compress(bytes(raw), 9))
            + chunk(b'IEND', b''))
    open(path, 'wb').write(data)
    return len(data)


def draw(size):
    w = h = size
    buf = bytearray(w*h*4)
    cx = cy = size/2.0

    def rrect(px, py, x0, y0, x1, y1, rd):
        if px < x0 or px > x1 or py < y0 or py > y1:
            return False
        ddx = max(x0+rd-px, px-(x1-rd), 0)
        ddy = max(y0+rd-py, py-(y1-rd), 0)
        return ddx*ddx + ddy*ddy <= rd*rd

    for y in range(h):
        for x in range(w):
            cxs, cys = x + .5, y + .5
            rad = size*0.235
            dx = max(rad - cxs, cxs - (size - rad), 0)
            dy = max(rad - cys, cys - (size - rad), 0)
            if (dx*dx + dy*dy) > rad*rad:
                continue
            t = (x/float(size) + y/float(size)) / 2.0
            r = int(30 + (8-30)*t)
            g = int(178 + (118-178)*t)
            b = int(88 + (52-88)*t)
            d = math.hypot(cxs-cx*0.72, cys-cy*0.58)/(size*0.75)
            glow = max(0.0, 1.0 - d)
            r = min(255, int(r + 60*glow*glow))
            g = min(255, int(g + 70*glow*glow))
            b = min(255, int(b + 30*glow*glow))

            big = rrect(cxs, cys, size*.20, size*.28, size*.60, size*.66, size*.10)
            small = rrect(cxs, cys, size*.42, size*.46, size*.80, size*.74, size*.09)
            if big or small:
                inner = rrect(cxs, cys, size*.47, size*.51, size*.75, size*.69, size*.055)
                if not (small and inner):
                    r = g = b = 255
            buf[(y*w+x)*4:(y*w+x)*4+4] = bytes((r, g, b, 255))
    return w, h, buf


sizes = [29, 58, 87, 120, 180, 1024]
for s in sizes:
    w, h, buf = draw(s)
    n = save(w, h, buf, os.path.join(OUT, f"icon_{s}.png"))
    print(f"  icon_{s}.png  {n:,} B")

shutil.copyfile(os.path.join(OUT, "icon_120.png"), os.path.join(OUT, "icon.png"))
print("  icon.png（副本）")
print("完成")
