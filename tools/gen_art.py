#!/usr/bin/env python3
"""Packs the original's pictures (assets/art/*.png, 1-bit) into odin/game/art/*.bin for #load.

Each .bin is the sheet's pixels, one byte per row of 8 pixels, most significant bit first, rows padded to whole bytes.
room.png: 8 frames of 384 by 192 stacked downwards (bit 1 a door on the left, 2 ahead, 4 on the right).
map.png: 21 cells of 25 by 25 side by side (0 to 15 the doors, bit 1 north 2 east 4 south 8 west; 16 to 19 you,
facing north, east, south, west; 20 unknown). item.png: 5 cells of 12 by 12 (0 Red Pill, 1 Mindfulness, 2 CBT,
4 Avoidance; 3 is unused by the game but kept so the indices match the original's Item font).
"""
import os
from PIL import Image

root = os.path.join(os.path.dirname(__file__), "..")
for name in ("room", "map", "item"):
    im = Image.open(os.path.join(root, "assets", "art", name + ".png")).convert("1")
    w, h = im.size
    stride = (w + 7) // 8
    out = bytearray(stride * h)
    px = im.load()
    for y in range(h):
        for x in range(w):
            if px[x, y]:
                out[y * stride + x // 8] |= 0x80 >> (x % 8)
    path = os.path.join(root, "odin", "game", "art", name + ".bin")
    with open(path, "wb") as f:
        f.write(out)
    print("wrote", path, w, "x", h)
