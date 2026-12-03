package game

// The original drew into a 384 by 216 pixel buffer (AOS.UI's software pixel sink) with a 16-colour palette
// (Content/hue.json) and bitmap fonts (Content/Fonts/*.json). Here the frame is the same 384 by 216 RGBA buffer;
// text is DINOBYTE (6 by 8) in place of CyFont5x7, whose origin is not recorded; the room, map and item
// pictures are the original's own glyphs, packed by tools/gen_art.py.

VIEW_WIDTH :: 384
VIEW_HEIGHT :: 216

Hue :: enum u8 {
	Black,
	Blue,
	Green,
	Cyan,
	Red,
	Purple,
	Brown,
	Light_Gray,
	Dark_Gray,
	Light_Blue,
	Light_Green,
	Orange,
	Pink,
	Tan,
	Yellow,
	White,
}

rgb :: proc "contextless" (r, g, b: u32) -> u32 {
	return 0xFF000000 | b << 16 | g << 8 | r
}

// Content/hue.json, in order.
PALETTE := [Hue]u32 {
	.Black       = 0xFF000000,
	.Blue        = 0xFFD74B2A,
	.Green       = 0xFF14691D,
	.Cyan        = 0xFFD0D029,
	.Red         = 0xFF2323AD,
	.Purple      = 0xFFC02681,
	.Brown       = 0xFF194A81,
	.Light_Gray  = 0xFFA0A0A0,
	.Dark_Gray   = 0xFF575757,
	.Light_Blue  = 0xFFFFAF9D,
	.Light_Green = 0xFF7AC581,
	.Orange      = 0xFF3392FF,
	.Pink        = 0xFFF3CDFF,
	.Tan         = 0xFFBBDEE9,
	.Yellow      = 0xFF33EEFF,
	.White       = 0xFFFFFFFF,
}

Screen :: struct {
	pixels: [VIEW_WIDTH * VIEW_HEIGHT]u32,
}

fill :: proc(s: ^Screen, hue: Hue) {
	c := PALETTE[hue]
	for &p in s.pixels {
		p = c
	}
}

fill_rect :: proc(s: ^Screen, x, y, w, h: int, hue: Hue) {
	c := PALETTE[hue]
	for yy in max(y, 0) ..< min(y + h, VIEW_HEIGHT) {
		for xx in max(x, 0) ..< min(x + w, VIEW_WIDTH) {
			s.pixels[yy * VIEW_WIDTH + xx] = c
		}
	}
}

put :: #force_inline proc(s: ^Screen, x, y: int, c: u32) {
	if x >= 0 && y >= 0 && x < VIEW_WIDTH && y < VIEW_HEIGHT {
		s.pixels[y * VIEW_WIDTH + x] = c
	}
}

// ---- text (DINOBYTE) ----

LINE_HEIGHT :: FONT_HEIGHT

text_width :: proc(text: string) -> int {
	return len(text) * FONT_WIDTH
}

// Lit pixels only, like the original's fonts: the background shows through.
draw_text :: proc(s: ^Screen, x, y: int, text: string, hue: Hue) {
	c := PALETTE[hue]
	for i in 0 ..< len(text) {
		code := int(text[i])
		if code < FONT_FIRST || code >= FONT_FIRST + len(FONT) {
			code = '?'
		}
		glyph := FONT[code - FONT_FIRST]
		gx := x + i * FONT_WIDTH
		for row in 0 ..< FONT_HEIGHT {
			bits := glyph[row]
			for col in 0 ..< FONT_WIDTH {
				if bits & (1 << uint(col)) != 0 {
					put(s, gx + col, y + row, c)
				}
			}
		}
	}
}

draw_centered :: proc(s: ^Screen, y: int, text: string, hue: Hue) {
	draw_text(s, (VIEW_WIDTH - text_width(text)) / 2, y, text, hue)
}

// UIContext.ShowHeader and ShowStatusBar: a band at the top or bottom with centred text.
draw_header :: proc(s: ^Screen, text: string, foreground, background: Hue) {
	fill_rect(s, 0, 0, VIEW_WIDTH, LINE_HEIGHT, background)
	draw_centered(s, 0, text, foreground)
}

draw_status_bar :: proc(s: ^Screen, text: string, foreground := Hue.Black, background := Hue.Light_Gray) {
	fill_rect(s, 0, VIEW_HEIGHT - LINE_HEIGHT, VIEW_WIDTH, LINE_HEIGHT, background)
	draw_centered(s, VIEW_HEIGHT - LINE_HEIGHT, text, foreground)
}

// ---- the original's picture glyphs ----

ROOM_BITS := #load("art/room.bin")
MAP_BITS := #load("art/map.bin")
ITEM_BITS := #load("art/item.bin")

ROOM_W :: 384
ROOM_H :: 192
MAP_CELL :: 25
MAP_GLYPHS :: 21
ITEM_CELL :: 12
ITEM_GLYPHS :: 5

// One cell of a 1-bit sheet (gen_art.py's layout), lit pixels in the hue.
blit_bits :: proc(s: ^Screen, bits: []u8, sheet_w, cell_x, cell_y, w, h, x, y: int, hue: Hue) {
	c := PALETTE[hue]
	stride := (sheet_w + 7) / 8
	for row in 0 ..< h {
		line := (cell_y + row) * stride
		for col in 0 ..< w {
			sx := cell_x + col
			if bits[line + sx / 8] & (0x80 >> uint(sx % 8)) != 0 {
				put(s, x + col, y + row, c)
			}
		}
	}
}

// frame: bit 1 a door on the left, 2 ahead, 4 on the right.
draw_room :: proc(s: ^Screen, frame, x, y: int, hue: Hue) {
	blit_bits(s, ROOM_BITS, ROOM_W, 0, frame * ROOM_H, ROOM_W, ROOM_H, x, y, hue)
}

draw_map_glyph :: proc(s: ^Screen, glyph, x, y: int, hue: Hue) {
	blit_bits(s, MAP_BITS, MAP_CELL * MAP_GLYPHS, glyph * MAP_CELL, 0, MAP_CELL, MAP_CELL, x, y, hue)
}

draw_item_glyph :: proc(s: ^Screen, glyph, x, y: int, hue: Hue) {
	blit_bits(s, ITEM_BITS, ITEM_CELL * ITEM_GLYPHS, glyph * ITEM_CELL, 0, ITEM_CELL, ITEM_CELL, x, y, hue)
}
