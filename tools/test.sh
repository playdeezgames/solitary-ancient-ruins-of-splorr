#!/usr/bin/env bash
# Native tests of the pure game package, plus type-checks of both packages for wasm.
set -euo pipefail
cd "$(dirname "$0")/.."
python3 tools/gen_fonts.py >/dev/null
python3 tools/gen_art.py >/dev/null
git diff --quiet -- odin/game/font_data.odin odin/game/art 2>/dev/null || echo "note: generated font or art data differs from the committed copy"
odin test odin/game -collection:saros=odin -o:speed -define:ODIN_TEST_THREADS=1 -vet-shadowing -vet-unused
odin check odin/game -collection:saros=odin -target:js_wasm32 -no-entry-point -vet-shadowing -vet-unused
odin check odin/platform/web -collection:saros=odin -target:js_wasm32 -vet-shadowing -vet-unused
