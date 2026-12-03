# Quirks

The Odin port keeps the 2024 original's rules, screens and text (`src/`, in git history at `ad78b6b`). Where the original had a quirk, it is listed here with what the port does. "Kept" means the port behaves as the 2024 game did.

## Kept

- Trigger levels belong to the memory, not the room: processing "your mother" in one room calms every room that holds her.
- Pressing Up where there is no door still checks the room: in a room whose memory can trigger you, that starts a fight.
- After a fight you stay in the room and walk; "Face memory..." on the action menu starts the next one.
- Escalation is counted (the same memory twice in a row) and saved, but nothing uses it.
- A CBT reveals five random rooms, repeats allowed.
- Avoidance is not used up by "using" it from the inventory; only avoiding a memory spends one.
- The fight board is small (one text cell per square), as it was.

## Changed

- **The starting room is chosen before the memories are spread.** The original spread them first and then emptied the starting room, so a memory placed only there disappeared and the game could not be won. Its code checked "no character here" when spreading, which shows the intent.
- **Text is DINOBYTE (6 by 8)** in place of CyFont5x7, whose origin is not recorded. The room, map and item pictures are the original's own.
- **No music, and synthesised tones for the sound effects.** The original's .ogg themes and .wav effects have no recorded source, so they are not shipped.
- **Options** keep "Toggle Full Screen" and "Sfx Volume..."; Window Size and Mux Volume are gone (the page sizes itself; there is no music). **Quit** is gone from the main menu (a browser tab has nothing to quit to); Esc there returns to the title.
- **Saves** are localStorage values (`saros:slot0` for the scum save, `saros:slot1` to `saros:slot5`) instead of JSON files, validated on load.
- **Picking items up and the inventory** list item types in a fixed order (Red Pill, Mindfulness, CBT, Avoidance) rather than the order they were found.
- **About** credits the font and the port, and carries the content warning; the victory theme credit is gone with the music.
