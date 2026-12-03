package game

import "core:fmt"
import "core:strconv"

// The screens of the original (AOS.UI's boilerplate states and SAROS.Presentation's game states), one State
// each. Input is the original's six commands; a key press is one command, and nothing moves on its own.

Command :: enum u8 {
	Up,
	Right,
	Down,
	Left,
	A, // Space or Enter
	B, // Escape
}

State :: enum u8 {
	Splash,
	Main_Menu,
	About,
	Load,
	Game_Menu,
	Save,
	Options,
	Sfx_Volume,
	Confirm_Abandon,
	Navigation,
	Action_Menu,
	Ground,
	Inventory,
	Map,
	Status,
	Combat,
	Combat_Result,
	Win,
	Lose,
}

// Sounds the page plays (index into its SOUNDS table). The original's .wav effects and music are not shipped
// (their source is not recorded); the page synthesises a short tone for each instead.
Sfx :: enum u8 {
	None,
	Triggered, // Sfx.PlayerHit: the memory landed on a trigger
	Healthy, // Sfx.WooHoo: you processed it
	Failure, // BoilerplateSfx.Failure: nothing to load
	Victory, // the victory theme
	Volume_Test,
}

Storage :: struct {
	get: proc(key: string) -> (string, bool),
	set: proc(key: string, value: string),
}

SLOT_COUNT :: 5 // slots 1 to 5; slot 0 is the scum save
SFX_KEY :: "saros:sfx"

Out :: struct {
	sfx:       [16]Sfx,
	sfx_count: int,
}

Menu_Item :: struct {
	text:  string,
	value: int,
}

Game :: struct {
	rng:                Rng,
	world:              World,
	in_game:            bool,
	state:              State,
	options_return:     State,
	menu:               [dynamic; 16]Menu_Item,
	menu_index:         int,
	menu_texts:         [16][40]u8,
	sfx_volume:         int, // 0 to 10 (tenths)
	storage:            Storage,
	screen:             Screen,
	out:                Out,
	fullscreen_request: bool,
}

play :: proc(g: ^Game, s: Sfx) {
	if g.out.sfx_count < len(g.out.sfx) {
		g.out.sfx[g.out.sfx_count] = s
		g.out.sfx_count += 1
	}
}

game_init :: proc(g: ^Game, seed: u64, storage: Storage) {
	g^ = {}
	rng_seed(&g.rng, seed)
	g.storage = storage
	g.sfx_volume = 5 // SAROSSettings' default SfxVolume 0.5
	if storage.get != nil {
		if v, ok := storage.get(SFX_KEY); ok {
			if n, parsed := strconv.parse_int(v, 10); parsed && n >= 0 && n <= 10 {
				g.sfx_volume = n
			}
		}
	}
	set_state(g, .Splash)
}

slot_key :: proc(slot: int) -> string {
	return fmt.tprintf("saros:slot%d", slot)
}

slot_exists :: proc(g: ^Game, slot: int) -> bool {
	if g.storage.get == nil {
		return false
	}
	_, ok := g.storage.get(slot_key(slot))
	return ok
}

save_slot :: proc(g: ^Game, slot: int) {
	if g.storage.set != nil {
		g.storage.set(slot_key(slot), save_world(&g.world))
	}
}

load_slot :: proc(g: ^Game, slot: int) -> bool {
	if g.storage.get == nil {
		return false
	}
	text, ok := g.storage.get(slot_key(slot))
	if !ok || !load_world(&g.world, text) {
		return false
	}
	g.in_game = true
	return true
}

// ---- menus (BasePickerState) ----

add_item :: proc(g: ^Game, value: int, format: string, args: ..any) {
	i := len(g.menu)
	if i >= len(g.menu_texts) {
		return
	}
	text := fmt.bprintf(g.menu_texts[i][:], format, ..args)
	append(&g.menu, Menu_Item{text, value})
}

MAIN_EMBARK :: 0
MAIN_SCUM_LOAD :: 1
MAIN_LOAD :: 2
MAIN_OPTIONS :: 3
MAIN_ABOUT :: 4

GAME_CONTINUE :: 0
GAME_SCUM_SAVE :: 1
GAME_SAVE :: 2
GAME_SCUM_LOAD :: 3
GAME_OPTIONS :: 4
GAME_ABANDON :: 5

ACTION_GO_BACK :: 0
ACTION_MAP :: 1
ACTION_STATUS :: 2
ACTION_FACE :: 3
ACTION_GROUND :: 4
ACTION_INVENTORY :: 5

OPTION_FULL_SCREEN :: 0
OPTION_SFX_VOLUME :: 1

GO_BACK :: -1

build_menu :: proc(g: ^Game) {
	clear(&g.menu)
	g.menu_index = 0
	w := &g.world
	#partial switch g.state {
	case .Main_Menu:
		// The original's Quit (and its confirmation) has no meaning in a browser tab.
		add_item(g, MAIN_EMBARK, "Embark!")
		add_item(g, MAIN_SCUM_LOAD, "Scum Load")
		add_item(g, MAIN_LOAD, "Load...")
		add_item(g, MAIN_OPTIONS, "Options...")
		add_item(g, MAIN_ABOUT, "About...")
	case .Game_Menu:
		add_item(g, GAME_CONTINUE, "Continue Game")
		add_item(g, GAME_SCUM_SAVE, "Scum Save")
		add_item(g, GAME_SAVE, "Save...")
		add_item(g, GAME_SCUM_LOAD, "Scum Load")
		add_item(g, GAME_OPTIONS, "Options...")
		add_item(g, GAME_ABANDON, "Abandon Game")
	case .Load:
		for slot in 1 ..= SLOT_COUNT {
			if slot_exists(g, slot) {
				add_item(g, slot, "Slot %d", slot)
			}
		}
		if len(g.menu) == 0 {
			add_item(g, 0, "No Saves Exist!")
		}
	case .Save:
		for slot in 1 ..= SLOT_COUNT {
			add_item(g, slot, "Slot %d%s", slot, "(will overwrite)" if slot_exists(g, slot) else "")
		}
	case .Options:
		// Window Size and Mux Volume are gone: the page sizes itself and there is no music.
		add_item(g, OPTION_FULL_SCREEN, "Toggle Full Screen")
		add_item(g, OPTION_SFX_VOLUME, "Sfx Volume...")
	case .Sfx_Volume:
		for i in 0 ..= 10 {
			add_item(g, i, "%d%%", i * 10)
		}
		g.menu_index = g.sfx_volume
	case .Confirm_Abandon:
		add_item(g, 0, "No")
		add_item(g, 1, "Yes")
	case .Action_Menu:
		add_item(g, ACTION_GO_BACK, "Go Back")
		add_item(g, ACTION_MAP, "Map...")
		add_item(g, ACTION_STATUS, "Status...")
		if trigger_level(w) > 0 {
			add_item(g, ACTION_FACE, "Face memory...")
		}
		if has_ground_items(w) {
			add_item(g, ACTION_GROUND, "Ground...")
		}
		if has_inventory(w) {
			add_item(g, ACTION_INVENTORY, "Inventory...")
		}
	case .Ground:
		add_item(g, GO_BACK, "Go Back")
		for it in Item_Type {
			if n := here(w).items[it]; n > 0 {
				add_item(g, int(it), "%s x%d", ITEMS[it].name, n)
			}
		}
	case .Inventory:
		add_item(g, GO_BACK, "Go Back")
		for it in Item_Type {
			if n := w.avatar.items[it]; n > 0 {
				add_item(g, int(it), "%s x%d", ITEMS[it].name, n)
			}
		}
	}
}

is_menu :: proc(s: State) -> bool {
	#partial switch s {
	case .Main_Menu, .Game_Menu, .Load, .Save, .Options, .Sfx_Volume, .Confirm_Abandon, .Action_Menu, .Ground, .Inventory:
		return true
	}
	return false
}

set_state :: proc(g: ^Game, s: State) {
	g.state = s
	if is_menu(s) {
		build_menu(g)
	}
	#partial switch s {
	case .Combat:
		begin_combat(&g.world, &g.rng)
	case .Win:
		play(g, .Victory)
	}
}

// NeutralState: the first of win, lose, a memory in this room, or walking around.
go_neutral :: proc(g: ^Game) {
	w := &g.world
	switch {
	case has_won(w):
		set_state(g, .Win)
	case is_insane(w):
		set_state(g, .Lose)
	case trigger_level(w) > 0:
		set_state(g, .Combat)
	case:
		set_state(g, .Navigation)
	}
}

embark :: proc(g: ^Game) {
	world_init(&g.world, &g.rng)
	g.in_game = true
	go_neutral(g)
}

abandon :: proc(g: ^Game) {
	g.in_game = false
	g.world = {}
}

menu_cancel_state :: proc(g: ^Game) -> (State, bool) {
	#partial switch g.state {
	case .Main_Menu:
		return .Splash, true
	case .Game_Menu:
		return .Navigation, true // Neutral, below
	case .Load:
		return .Main_Menu, true
	case .Save, .Confirm_Abandon:
		return .Game_Menu, true
	case .Options:
		return g.options_return, true
	case .Sfx_Volume:
		return .Options, true
	case .Action_Menu, .Ground:
		return .Navigation, true
	case .Inventory:
		return .Action_Menu, true
	}
	return .Splash, false
}

activate :: proc(g: ^Game, item: Menu_Item) {
	w := &g.world
	#partial switch g.state {
	case .Main_Menu:
		switch item.value {
		case MAIN_EMBARK:
			embark(g)
		case MAIN_SCUM_LOAD:
			if load_slot(g, 0) {
				go_neutral(g)
			} else {
				set_state(g, .Main_Menu)
			}
		case MAIN_LOAD:
			set_state(g, .Load)
		case MAIN_OPTIONS:
			g.options_return = .Main_Menu
			set_state(g, .Options)
		case MAIN_ABOUT:
			set_state(g, .About)
		}
	case .Game_Menu:
		switch item.value {
		case GAME_CONTINUE:
			go_neutral(g)
		case GAME_SCUM_SAVE:
			save_slot(g, 0)
			go_neutral(g)
		case GAME_SAVE:
			set_state(g, .Save)
		case GAME_SCUM_LOAD:
			if load_slot(g, 0) {
				go_neutral(g)
			} else {
				set_state(g, .Game_Menu)
			}
		case GAME_OPTIONS:
			g.options_return = .Game_Menu
			set_state(g, .Options)
		case GAME_ABANDON:
			set_state(g, .Confirm_Abandon)
		}
	case .Load:
		if item.value > 0 && load_slot(g, item.value) {
			go_neutral(g)
		} else {
			play(g, .Failure)
			set_state(g, .Main_Menu)
		}
	case .Save:
		save_slot(g, item.value)
		set_state(g, .Game_Menu)
	case .Options:
		switch item.value {
		case OPTION_FULL_SCREEN:
			g.fullscreen_request = true
		case OPTION_SFX_VOLUME:
			set_state(g, .Sfx_Volume)
		}
	case .Sfx_Volume:
		g.sfx_volume = item.value
		if g.storage.set != nil {
			g.storage.set(SFX_KEY, fmt.tprintf("%d", g.sfx_volume))
		}
		play(g, .Volume_Test)
	case .Confirm_Abandon:
		if item.value == 1 {
			abandon(g)
			set_state(g, .Main_Menu)
		} else {
			set_state(g, .Game_Menu)
		}
	case .Action_Menu:
		switch item.value {
		case ACTION_GO_BACK:
			set_state(g, .Navigation)
		case ACTION_MAP:
			set_state(g, .Map)
		case ACTION_STATUS:
			set_state(g, .Status)
		case ACTION_FACE:
			go_neutral(g)
		case ACTION_GROUND:
			set_state(g, .Ground)
		case ACTION_INVENTORY:
			set_state(g, .Inventory)
		}
	case .Ground:
		if item.value != GO_BACK {
			pick_up(w, Item_Type(item.value))
		}
		set_state(g, .Navigation)
	case .Inventory:
		if item.value == GO_BACK {
			set_state(g, .Action_Menu)
		} else {
			use_item(w, &g.rng, Item_Type(item.value))
			set_state(g, .Navigation)
		}
	}
}

game_command :: proc(g: ^Game, c: Command) {
	w := &g.world
	if is_menu(g.state) {
		n := len(g.menu)
		switch c {
		case .Up:
			g.menu_index = (g.menu_index + n - 1) % n
		case .Down:
			g.menu_index = (g.menu_index + 1) % n
		case .A:
			activate(g, g.menu[g.menu_index])
		case .B:
			if s, ok := menu_cancel_state(g); ok {
				if s == .Navigation {
					go_neutral(g) // the game menu's cancel goes to Neutral
				} else {
					set_state(g, s)
				}
			}
		case .Left, .Right:
		}
		return
	}
	#partial switch g.state {
	case .Splash:
		if c == .A {
			set_state(g, .Main_Menu)
		}
	case .About:
		set_state(g, .Main_Menu)
	case .Navigation:
		switch c {
		case .A:
			set_state(g, .Action_Menu)
		case .B:
			set_state(g, .Game_Menu)
		case .Left:
			turn_left(w)
		case .Right:
			turn_right(w)
		case .Up:
			move_ahead(w)
			go_neutral(g)
		case .Down:
			turn_around(w)
		}
	case .Map, .Status:
		if c == .B {
			set_state(g, .Navigation)
		}
	case .Combat:
		#partial switch c {
		case .Up:
			previous_board_row(w)
		case .Down:
			next_board_row(w)
		case .A:
			enemy_move(w, &g.rng)
			play(g, .Triggered if landed_on_trigger(w) else .Healthy)
			set_state(g, .Combat_Result)
		case .B:
			if can_avoid(w) {
				avoid(w)
				set_state(g, .Navigation)
			}
		}
	case .Combat_Result:
		if c == .A {
			complete_combat(w)
			switch {
			case is_insane(w):
				set_state(g, .Lose)
			case has_won(w):
				set_state(g, .Win)
			case:
				set_state(g, .Navigation)
			}
		}
	case .Win, .Lose:
		if c == .A {
			abandon(g)
			set_state(g, .Main_Menu)
		}
	}
}

// ---- drawing ----

controls_text :: proc(a_text, b_text: string) -> string {
	switch {
	case a_text != "" && b_text != "":
		return fmt.tprintf("Space/(A) - %s | Esc/(B) - %s", a_text, b_text)
	case a_text != "":
		return fmt.tprintf("Space/(A) - %s", a_text)
	case b_text != "":
		return fmt.tprintf("Esc/(B) - %s", b_text)
	}
	return ""
}

TITLE :: "Solitary Ancient Ruins of SPLORR!!"
SUBTITLE :: "The Cosmic Horror of Infinity"

menu_header :: proc(g: ^Game) -> string {
	#partial switch g.state {
	case .Main_Menu:
		return "Main Menu"
	case .Game_Menu:
		return "Game Menu"
	case .Load:
		return "Load Game"
	case .Save:
		return "Save Game"
	case .Options:
		return "Options"
	case .Sfx_Volume:
		return fmt.tprintf("Sfx Volume (Currently: %d%%)", g.sfx_volume * 10)
	case .Confirm_Abandon:
		return "Are you sure you want to abandon the game?"
	case .Action_Menu:
		return "Action Menu"
	case .Ground:
		return "On the Ground"
	case .Inventory:
		return "Inventory"
	}
	return ""
}

menu_controls :: proc(g: ^Game) -> string {
	#partial switch g.state {
	case .Main_Menu:
		return controls_text("Select", "Title")
	case .Ground:
		return controls_text("Pick Up", "Cancel")
	case .Inventory:
		return controls_text("Use", "Cancel")
	}
	return controls_text("Select", "Cancel")
}

draw_menu :: proc(g: ^Game) {
	s := &g.screen
	fill(s, .Black)
	band := VIEW_HEIGHT / 2 - LINE_HEIGHT / 2
	fill_rect(s, 0, band, VIEW_WIDTH, LINE_HEIGHT, .Blue)
	y := band - g.menu_index * LINE_HEIGHT
	for item, i in g.menu {
		draw_centered(s, y, item.text, .Black if i == g.menu_index else .Blue)
		y += LINE_HEIGHT
	}
	draw_header(s, menu_header(g), .Orange, .Black)
	draw_status_bar(s, menu_controls(g))
}

// SAROSContext.ShowTitle: the title outlined in tan around brown.
draw_title :: proc(s: ^Screen) {
	x := VIEW_WIDTH / 2 - text_width(TITLE) / 2
	y := VIEW_HEIGHT / 2 - LINE_HEIGHT * 3 / 2
	for dy in -1 ..= 1 {
		for dx in -1 ..= 1 {
			if dx != 0 || dy != 0 {
				draw_text(s, x + dx, y + dy, TITLE, .Tan)
			}
		}
	}
	draw_text(s, x, y, TITLE, .Brown)
}

ABOUT_LINES := [?]struct {
	row:  int,
	text: string,
	hue:  Hue,
} {
	{0, "About Solitary Ancient Ruins of SPLORR!!", .Orange},
	{2, "Art:", .White},
	{3, "https://vurmux.itch.io/urizen-onebit-tileset", .White},
	{5, "Font: DINOBYTE by mby (CC BY 4.0)", .White},
	{6, "https://mby.itch.io/dinobyte", .White},
	{8, "A Production of TheGrumpyGameDev", .White},
	{10, "For Dungeon Crawler Jam 2024", .White},
	{12, "Ported to Odin and WebAssembly in 2026", .White},
	{13, "by Claude Code, an AI agent", .White},
	{15, "Content warning: mental health and trauma.", .Yellow},
	{16, "The enemies are painful memories.", .Yellow},
}

draw_navigation :: proc(g: ^Game) {
	s := &g.screen
	w := &g.world
	fill(s, .Black)
	draw_room(s, room_frame(w), 0, 8, .Red if trigger_level(w) > 0 else .Dark_Gray)
	if has_ground_items(w) {
		for it in Item_Type {
			if here(w).items[it] > 0 {
				d := ITEMS[it]
				draw_item_glyph(s, d.glyph, d.x, d.y, d.hue)
			}
		}
	}
	buf: [2]u8
	draw_centered(s, 0, fmt.tprintf("Section %s Facing %s", section_name(w, buf[:]), DIRECTION_NAMES[w.avatar.facing]), .Light_Blue)
	sanity := w.avatar.sanity
	hue := Hue.Green
	if sanity <= 33 {
		hue = .Red
	} else if sanity <= 66 {
		hue = .Yellow
	}
	draw_centered(s, 200, fmt.tprintf("Sanity: %d/%d", sanity, MAXIMUM_SANITY), hue)
	draw_status_bar(s, controls_text("Action Menu", "Game Menu"))
}

draw_map :: proc(g: ^Game) {
	s := &g.screen
	w := &g.world
	fill(s, .Black)
	OFFSET_X :: 192 - 7 * 25 / 2
	OFFSET_Y :: 96 - 7 * 25 / 2
	for row in 0 ..< MAZE_ROWS {
		for column in 0 ..< MAZE_COLUMNS {
			l := location_at(w, column, row)
			x, y := column * MAP_CELL + OFFSET_X, row * MAP_CELL + OFFSET_Y
			if !l.known {
				draw_map_glyph(s, 20, x, y, .White)
				continue
			}
			flags := 0
			if .North in l.doors {
				flags += 1
			}
			if .East in l.doors {
				flags += 2
			}
			if .South in l.doors {
				flags += 4
			}
			if .West in l.doors {
				flags += 8
			}
			triggered := l.trauma != .None && w.avatar.trigger[l.trauma] > 0
			items := location_has_items(l^)
			hue := Hue.White
			if triggered {
				hue = .Yellow if items else .Red
			} else if items {
				hue = .Green
			}
			draw_map_glyph(s, flags, x, y, hue)
		}
	}
	draw_map_glyph(s, 16 + int(w.avatar.facing), w.avatar.column * MAP_CELL + OFFSET_X, w.avatar.row * MAP_CELL + OFFSET_Y, .White)
	draw_header(s, "MAP", .Brown, .Black)
	draw_status_bar(s, controls_text("", "Close"))
}

draw_status :: proc(g: ^Game) {
	s := &g.screen
	w := &g.world
	fill(s, .Black)
	y := VIEW_HEIGHT / 2 - LINE_HEIGHT / 2 * (len(Trauma) - 1)
	for t in Trauma {
		if t == .None {
			continue
		}
		text: string
		hue := Hue.Yellow
		if w.avatar.awareness[t] > 0 {
			hue = .Red if w.avatar.trigger[t] > 0 else .Green
			text = fmt.tprintf("%s %d", TRAUMA_DESCRIPTIONS[t], w.avatar.trigger[t])
		} else {
			text = fmt.tprintf("%s ??", TRAUMA_DESCRIPTIONS[t])
		}
		draw_centered(s, y, text, hue)
		y += LINE_HEIGHT
	}
	draw_header(s, "Trauma Trigger Statuses", .Brown, .Black)
	draw_status_bar(s, "Esc/(B): Close")
}

BOARD_CELL_W :: FONT_WIDTH
BOARD_CELL_H :: LINE_HEIGHT
BOARD_X :: (VIEW_WIDTH - BOARD_CELL_W * BOARD_COLUMNS) / 2
BOARD_Y :: (VIEW_HEIGHT - BOARD_CELL_H * BOARD_ROWS) / 2

draw_combat :: proc(g: ^Game) {
	s := &g.screen
	w := &g.world
	fill(s, .Black)
	fill_rect(s, BOARD_X, BOARD_Y + BOARD_CELL_H * w.board_row, BOARD_CELL_W * BOARD_COLUMNS, BOARD_CELL_H, .Blue)
	for row in 0 ..< BOARD_ROWS {
		for column in 0 ..< BOARD_COLUMNS {
			cell := w.board[column][row]
			x, y := BOARD_X + column * BOARD_CELL_W, BOARD_Y + row * BOARD_CELL_H
			if !cell.visible {
				draw_text(s, x, y, "?", .Light_Gray)
			} else if cell.trigger {
				draw_text(s, x, y, "X", .Red)
			}
		}
	}
	draw_centered(s, 0, fmt.tprintf("You face a painful memory about %s!", TRAUMA_DESCRIPTIONS[current_trauma(w)]), .White)
	if can_avoid(w) {
		draw_centered(s, 160, "You can avoid dealing with this... for now.", .Yellow)
		draw_status_bar(s, "Up/Down: Select Row | A/Space: Deal! | B/Esc: Avoid!")
	} else {
		draw_status_bar(s, "Up/Down: Select Row | A/Space: Deal!")
	}
}

draw_combat_result :: proc(g: ^Game) {
	s := &g.screen
	w := &g.world
	fill(s, .Black)
	row_band :: proc(s: ^Screen, w: ^World) {
		fill_rect(s, BOARD_X, BOARD_Y + BOARD_CELL_H * w.board_row, BOARD_CELL_W * BOARD_COLUMNS, BOARD_CELL_H, .Light_Green)
	}
	column_band :: proc(s: ^Screen, w: ^World) {
		fill_rect(s, BOARD_X + BOARD_CELL_W * w.board_column, BOARD_Y, BOARD_CELL_W, BOARD_CELL_H * BOARD_ROWS, .Pink)
	}
	draw_centered(s, 0, fmt.tprintf("You faced a painful memory about %s!", TRAUMA_DESCRIPTIONS[current_trauma(w)]), .White)
	if landed_on_trigger(w) {
		row_band(s, w)
		column_band(s, w)
		draw_centered(s, 8, "You are triggered!", .Red)
		draw_centered(s, 16, fmt.tprintf("You lose %d sanity!", enemy_damage(w)), .Red)
		draw_centered(s, 24, fmt.tprintf("You have %d/%d sanity!", max(0, w.avatar.sanity - enemy_damage(w)), MAXIMUM_SANITY), .Red)
	} else {
		column_band(s, w)
		row_band(s, w)
		draw_centered(s, 8, "You process it in a healthy way!", .Green)
		draw_centered(s, 16, fmt.tprintf("Triggers decrease by %d!", player_damage(w)), .Green)
		draw_centered(s, 24, fmt.tprintf("Trigger level now is %d!", max(0, trigger_level(w) - player_damage(w))), .Green)
	}
	for row in 0 ..< BOARD_ROWS {
		for column in 0 ..< BOARD_COLUMNS {
			if w.board[column][row].trigger {
				draw_text(s, BOARD_X + column * BOARD_CELL_W, BOARD_Y + row * BOARD_CELL_H, "X", .Red)
			}
		}
	}
	draw_status_bar(s, controls_text("Continue", ""))
}

draw_ending :: proc(g: ^Game, first, second: string, hue: Hue) {
	s := &g.screen
	fill(s, .Black)
	draw_centered(s, VIEW_HEIGHT / 3 - LINE_HEIGHT / 2, first, hue)
	draw_centered(s, 2 * VIEW_HEIGHT / 3 - LINE_HEIGHT / 2, second, hue)
	draw_status_bar(s, "(A)/Space: Continue")
}

game_render :: proc(g: ^Game) {
	s := &g.screen
	if is_menu(g.state) {
		draw_menu(g)
		return
	}
	#partial switch g.state {
	case .Splash:
		fill(s, .Black)
		draw_room(s, 7, 0, 0, .White)
		draw_title(s)
		draw_text(s, VIEW_WIDTH / 2 - text_width(SUBTITLE) / 2, VIEW_HEIGHT / 2 + LINE_HEIGHT * 3 / 2, SUBTITLE, .Dark_Gray)
		draw_status_bar(s, controls_text("Continue", ""))
	case .About:
		fill(s, .Black)
		for line in ABOUT_LINES {
			draw_text(s, 0, line.row * LINE_HEIGHT, line.text, line.hue)
		}
		draw_status_bar(s, "Any key: Back")
	case .Navigation:
		draw_navigation(g)
	case .Map:
		draw_map(g)
	case .Status:
		draw_status(g)
	case .Combat:
		draw_combat(g)
	case .Combat_Result:
		draw_combat_result(g)
	case .Win:
		draw_ending(g, "You win!", "You are the epitome of mental health!", .Green)
	case .Lose:
		draw_ending(g, "You have gone mad!", "Nothing matters.", .Red)
	}
}

game_frame :: proc(g: ^Game) {
	game_render(g)
	free_all(context.temp_allocator)
}
