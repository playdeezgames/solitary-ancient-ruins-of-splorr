# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## State of the repo

"Solitary Ancient Ruins of SPLORR!!" (Dungeon Crawler Jam 2024) was a VB.NET game on MonoGame and the author's `AOS.UI` framework. **It now has an Odin / `js_wasm32` port in `odin/`, `web/` and `tools/`, which is the only code** (ported December 3, 2026). The VB.NET original (`src/`), its 2024 screenshots (`ss/`) and the room source images (`doors.png`, `frame.png`) were removed the same day under the vault's Release standard dead-code rule; they are in git history at `ad78b6b` (`git show ad78b6b:src/SAROS.Business/Model/WorldModel.vb`), the reference for the rules and the look. `QUIRKS.md` lists what was kept and what changed.

**Content warning (the author's, on the itch page): the theme is mental health and trauma; the enemies are painful memories, chosen from the author's own recovery.** Keep the warning on the page, the footer and the About screen. Do not describe the game's deliberate design as a problem.

The user's knowledge base is the vault at `/home/yermom/git/bok-of-splorr/splorr` (read `Home.md` first; this game's note is `Games/Solitary Ancient Ruins of SPLORR!!.md`). Relevant notes: `Tech/Odin wasm recipe.md`, `Tech/Release standard.md`, `Tech/Shipping to itch.io.md`, `Tech/GitHub Pages.md`, `Tech/LootLocker.md`, `Tech/DINOBYTE font.md`, `Tech/Urizen tileset.md`, `Gotchas.md`. The port follows the Larrikin of SPLORR!! port (`/home/yermom/git/larrikin-of-splorr`).

## Commands

```bash
tools/test.sh               # regenerates font_data.odin and art/*.bin, native tests (odin/game), odin check of both packages for js_wasm32
tools/build.sh [--size]     # build/web (game.wasm, odin.js, index.html, lootlocker.js); --size for shipping
python3 -m http.server -d build/web 8332   # wasm cannot load from file://; index.html#keys=AADLU replays commands
tools/make_shots.sh         # assets/screenshots/*.png from the real renderer (odin/shots, 3x)
python3 tools/make_cover.py # assets/cover.png (630x500) from the title screenshot
python3 tools/gen_fonts.py  # assets/fonts/dbyte_1x.png -> odin/game/font_data.odin (generated; do not hand-edit)
python3 tools/gen_art.py    # assets/art/{room,map,item}.png -> odin/game/art/*.bin (#load; generated)
tools/pages.sh              # shipping build copied to docs/ for GitHub Pages (main, /docs); never commits or pushes
tools/ship.sh [--push]      # test, size build, zip; pushes to itch ONLY with --push. shippit.sh is a one-line wrapper
```

Packages are imported with `-collection:saros=odin`. The scripts pass `-vet-shadowing -vet-unused`.

**Never `git push`, run `tools/ship.sh --push`, `shippit.sh --push` or `butler push` unless the user explicitly says so**; "push" always means `git push`, "ship" always means itch.io. Ships go through Coxswain (`ship_today` first; one a day). Enabling GitHub Pages for this repo is the user's call.

## Architecture of the Odin port

- `odin/game` (package `game`, no platform imports, native-testable): `world.odin` (the 7 by 7 Prim's maze, memories, sanity, items, the 5 by 5 fight board), `save.odin` (the world as one line of integers, validated on load), `rng.odin` (SplitMix64), `gfx.odin` + `font_data.odin` + `art/*.bin` (384 by 216 frame, the original's 16-colour palette, DINOBYTE text, the original's room, map and item glyphs), `ui.odin` (one state per original screen; menus are `BasePickerState`). Tests are `#+build !js`; `the_bot_plays_through_the_real_screens` plays 200 games through the menus.
- `odin/platform/web` (`#+build js`): `step`, `platform_*` exports, imports for localStorage and entropy. `web/index.html` blits the frame, maps keys and the touch pad to `platform_command` (the `Command` enum order), plays a synthesised tone per `Sfx` (`TUNES` order must match), and holds the footer (content warning, credits, back links, a hidden LootLocker feedback link: `LL_KEY` is empty until the user makes a LootLocker game).
- `odin/shots` renders the release screenshots natively.

## Shipping (itch.io)

Page `thegrumpygamedev/solitary-ancient-ruins-of-splorr` (edit id 2601622; public, jam entry, windows/linux/mac channels; its Content section says "No generative AI was used", which must change to the AI disclosure when the port ships). The browser build goes to a new `html` channel; on ship day the old downloads come off in the dashboard and the embed is "Click to launch in fullscreen". Release layout: `ITCH_DESCRIPTION.md`, `assets/cover.png`, `assets/screenshots/`, `devlog/YYYYMMDD/devlog.md`, `tools/ship.sh`, `shippit.sh`.
