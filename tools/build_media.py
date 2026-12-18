"""Draw the Soft Slate shapes (3.0) into addon/LootGoblin/Media/: white rounded rectangles the window tints.

Each radius gets two 64x64 textures: the fill (`r<N>.tga`) and a 1 px outline (`r<N>e.tga`). The addon stretches the
middle and keeps the corners (a nine-slice), so one file covers every card, row and button of that radius. They're
our own shapes, drawn here (no copied art), as 32-bit uncompressed TGA, which the game reads as it is.

    python tools/build_media.py
"""
import math
import os
import struct

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "addon", "LootGoblin", "Media")
SIZE = 64
RADII = (4, 8, 12)
SS = 8  # samples per pixel side, for smooth edges


def inside(x, y, r, inset=0.0):
    """Is the point inside the rounded rectangle [inset, SIZE - inset] with corner radius r - inset?"""
    lo, hi = inset, SIZE - inset
    if x < lo or x > hi or y < lo or y > hi:
        return False
    rr = max(0.0, r - inset)
    cx = min(max(x, lo + rr), hi - rr)
    cy = min(max(y, lo + rr), hi - rr)
    return (x - cx) ** 2 + (y - cy) ** 2 <= rr * rr


def coverage(px, py, r, edge):
    n = 0
    for sy in range(SS):
        for sx in range(SS):
            x, y = px + (sx + 0.5) / SS, py + (sy + 0.5) / SS
            a = inside(x, y, r)
            if edge:
                a = a and not inside(x, y, r, 1.0)
            n += a
    return n / (SS * SS)


def tga(path, alpha):
    # uncompressed true-colour, 32 bits, origin top-left (descriptor bit 5) with 8 alpha bits
    head = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 32, 0x28)
    body = bytearray()
    for row in alpha:
        for a in row:
            body += bytes((255, 255, 255, int(round(a * 255))))
    with open(path, "wb") as f:
        f.write(head + bytes(body))


def main():
    os.makedirs(OUT, exist_ok=True)
    for r in RADII:
        for edge, name in ((False, "r%d.tga" % r), (True, "r%de.tga" % r)):
            alpha = [[coverage(x, y, r, edge) for x in range(SIZE)] for y in range(SIZE)]
            tga(os.path.join(OUT, name), alpha)
            print("wrote", os.path.relpath(os.path.join(OUT, name), ROOT))


if __name__ == "__main__":
    main()
