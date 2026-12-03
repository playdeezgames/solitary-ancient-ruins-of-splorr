#!/usr/bin/env python3
"""assets/cover.png (630 by 500) from the title screenshot (tools/make_shots.sh): the centre, cropped to 63:50."""
import os
from PIL import Image

root = os.path.join(os.path.dirname(__file__), "..")
im = Image.open(os.path.join(root, "assets", "screenshots", "01-title.png"))
w, h = im.size
h -= 24  # leave off the status bar
cw = h * 630 // 500
left = (w - cw) // 2
im.crop((left, 0, left + cw, h)).resize((630, 500), Image.NEAREST).save(os.path.join(root, "assets", "cover.png"))
print("wrote assets/cover.png")
