#!/usr/bin/env bash
# assets/screenshots/*.png (3x) from the real renderer (odin/shots).
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
odin run odin/shots -collection:saros=odin -out:"$tmp/shots" -- "$tmp" >/dev/null
mkdir -p assets/screenshots
python3 - "$tmp" <<'PY'
import sys, glob, os
from PIL import Image
for f in sorted(glob.glob(sys.argv[1] + "/*.rgba")):
    im = Image.frombytes("RGBA", (384, 216), open(f, "rb").read()).convert("RGB").resize((1152, 648), Image.NEAREST)
    out = "assets/screenshots/" + os.path.basename(f)[:-5] + ".png"
    im.save(out)
    print(out)
PY
rm -rf "$tmp"
