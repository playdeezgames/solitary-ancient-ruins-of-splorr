package game

// The rules of the VB.NET original (SAROS.Business and SAROS.Persistence, in git history): a 7 by 7 maze of
// rooms, each holding a painful memory (a trauma), your sanity, and the 5 by 5 board you face a memory on.
// The original kept the world in JSON-serialised dictionaries keyed by strings; here it is plain arrays.

MAZE_COLUMNS :: 7
MAZE_ROWS :: 7
LOCATION_COUNT :: MAZE_COLUMNS * MAZE_ROWS
MAXIMUM_SANITY :: 99
TRIGGER_MAXIMUM :: 24
AWARENESS_MAXIMUM :: 25
BOARD_COLUMNS :: 5
BOARD_ROWS :: 5
FILLED_CELL_MAXIMUM :: BOARD_COLUMNS * BOARD_ROWS - 1

Direction :: enum u8 {
	North,
	East,
	South,
	West,
}

DIRECTION_NAMES := [Direction]string {
	.North = "NORTH",
	.East  = "EAST",
	.South = "SOUTH",
	.West  = "WEST",
}

DELTA_X := [Direction]int {
	.North = 0,
	.East  = 1,
	.South = 0,
	.West  = -1,
}

DELTA_Y := [Direction]int {
	.North = -1,
	.East  = 0,
	.South = 1,
	.West  = 0,
}

left_of :: proc(d: Direction) -> Direction {
	return Direction((int(d) + 3) % 4)
}

right_of :: proc(d: Direction) -> Direction {
	return Direction((int(d) + 1) % 4)
}

opposite_of :: proc(d: Direction) -> Direction {
	return Direction((int(d) + 2) % 4)
}

// Traumas.All, in the original's order. None is a room with no memory (only the starting room).
Trauma :: enum u8 {
	None,
	Mother,
	Father,
	Teacher,
	School,
	Best_Friend,
	First_Crush,
	Body_Image,
	Being_In_Public,
}

TRAUMA_DESCRIPTIONS := [Trauma]string {
	.None            = "",
	.Mother          = "your mother",
	.Father          = "your father",
	.Teacher         = "a teacher",
	.School          = "your school",
	.Best_Friend     = "your best friend",
	.First_Crush     = "your first crush",
	.Body_Image      = "your body image",
	.Being_In_Public = "being in public",
}

Item_Type :: enum u8 {
	Red_Pill,
	Mindfulness,
	CBT,
	Avoidance,
}

Item_Descriptor :: struct {
	name:     string,
	x, y:     int, // where it is drawn in the room (the original's Item font, 12 by 12)
	glyph:    int,
	hue:      Hue,
	spawn:    int,
	consumed: bool,
}

// ItemTypes.vb: SanityPotion, IdeaBomb, Compass, Avoidance.
ITEMS := [Item_Type]Item_Descriptor {
	.Red_Pill    = {"Red Pill", 96, 160, 0, .Red, 10, true},
	.Mindfulness = {"Mindfulness", 288, 160, 1, .Yellow, 25, true},
	.CBT         = {"CBT", 192, 160, 2, .Light_Gray, 15, true},
	.Avoidance   = {"Avoidance", 240, 160, 4, .Tan, 15, false},
}

Location :: struct {
	doors:  bit_set[Direction],
	trauma: Trauma,
	known:  bool,
	items:  [Item_Type]int,
}

Avatar :: struct {
	column, row: int,
	facing:      Direction,
	sanity:      int,
	trigger:     [Trauma]int,
	awareness:   [Trauma]int,
	escalation:  [Trauma]int, // counted as in the original; nothing reads it
	items:       [Item_Type]int,
}

Board_Cell :: struct {
	trigger: bool,
	visible: bool,
}

World :: struct {
	locations:       [LOCATION_COUNT]Location,
	avatar:          Avatar,
	// WorldModel's combat state; not saved, as in the original (saving is only possible between fights).
	board:           [BOARD_COLUMNS][BOARD_ROWS]Board_Cell,
	board_row:       int,
	board_column:    int,
	previous_combat: Trauma,
}

location_at :: proc(w: ^World, column, row: int) -> ^Location {
	return &w.locations[row * MAZE_COLUMNS + column]
}

here :: proc(w: ^World) -> ^Location {
	return location_at(w, w.avatar.column, w.avatar.row)
}

// ---- world generation (WorldInitializer.vb) ----

// Maze.Generate: Prim's algorithm from a random cell.
generate_maze :: proc(w: ^World, r: ^Rng) {
	inside: [LOCATION_COUNT]bool
	frontier: [dynamic; LOCATION_COUNT]int
	start := rng_range(r, 0, MAZE_COLUMNS - 1) + rng_range(r, 0, MAZE_ROWS - 1) * MAZE_COLUMNS
	inside[start] = true
	add_neighbors :: proc(cell: int, inside: ^[LOCATION_COUNT]bool, frontier: ^[dynamic; LOCATION_COUNT]int) {
		for d in Direction {
			nc, nr := cell % MAZE_COLUMNS + DELTA_X[d], cell / MAZE_COLUMNS + DELTA_Y[d]
			if nc < 0 || nr < 0 || nc >= MAZE_COLUMNS || nr >= MAZE_ROWS {
				continue
			}
			n := nr * MAZE_COLUMNS + nc
			already := inside[n]
			for f in frontier {
				already ||= f == n
			}
			if !already {
				append(frontier, n)
			}
		}
	}
	add_neighbors(start, &inside, &frontier)
	for len(frontier) > 0 {
		pick := rng_below(r, len(frontier))
		cell := frontier[pick]
		column, row := cell % MAZE_COLUMNS, cell / MAZE_COLUMNS
		choices: [dynamic; 4]Direction
		for d in Direction {
			nc, nr := column + DELTA_X[d], row + DELTA_Y[d]
			if nc >= 0 && nr >= 0 && nc < MAZE_COLUMNS && nr < MAZE_ROWS && inside[nr * MAZE_COLUMNS + nc] {
				append(&choices, d)
			}
		}
		d := choices[rng_below(r, len(choices))]
		w.locations[cell].doors += {d}
		location_at(w, column + DELTA_X[d], row + DELTA_Y[d]).doors += {opposite_of(d)}
		inside[cell] = true
		ordered_remove(&frontier, pick)
		add_neighbors(cell, &inside, &frontier)
	}
}

world_init :: proc(w: ^World, r: ^Rng) {
	w^ = {}
	generate_maze(w, r)
	// The original chose the starting room after spreading the memories, so a memory placed only in that room
	// could vanish and leave the game unwinnable. The start is chosen first here and left out of that first
	// spread, which is what its "Not x.HasCharacter" test meant to do.
	start := rng_below(r, LOCATION_COUNT)
	for t in Trauma {
		if t == .None {
			continue
		}
		free: [dynamic; LOCATION_COUNT]int
		for l, i in w.locations {
			if i != start && l.trauma == .None {
				append(&free, i)
			}
		}
		w.locations[free[rng_below(r, len(free))]].trauma = t
	}
	for &l, i in w.locations {
		if i != start && l.trauma == .None {
			l.trauma = Trauma(rng_range(r, 1, len(Trauma) - 1))
		}
	}
	a := &w.avatar
	a.column, a.row = start % MAZE_COLUMNS, start / MAZE_COLUMNS
	a.facing = Direction(rng_below(r, 4))
	a.sanity = MAXIMUM_SANITY
	for t in Trauma {
		if t != .None {
			a.trigger[t] = rng_range(r, 1, 6) + rng_range(r, 1, 6) + 12 // "2d6+12d1"
		}
	}
	w.locations[start].trauma = .None
	w.locations[start].known = true
	for it in Item_Type {
		for _ in 0 ..< ITEMS[it].spawn {
			w.locations[rng_below(r, LOCATION_COUNT)].items[it] += 1
		}
	}
	w.board_row = BOARD_ROWS / 2
}

// ---- reading the world ----

current_trauma :: proc(w: ^World) -> Trauma {
	return here(w).trauma
}

trigger_level :: proc(w: ^World) -> int {
	t := current_trauma(w)
	return 0 if t == .None else w.avatar.trigger[t]
}

is_insane :: proc(w: ^World) -> bool {
	return w.avatar.sanity <= 0
}

has_won :: proc(w: ^World) -> bool {
	for t in Trauma {
		if t != .None && w.avatar.trigger[t] > 0 {
			return false
		}
	}
	return true
}

has_ground_items :: proc(w: ^World) -> bool {
	for n in here(w).items {
		if n > 0 {
			return true
		}
	}
	return false
}

has_inventory :: proc(w: ^World) -> bool {
	for n in w.avatar.items {
		if n > 0 {
			return true
		}
	}
	return false
}

location_has_items :: proc(l: Location) -> bool {
	for n in l.items {
		if n > 0 {
			return true
		}
	}
	return false
}

can_avoid :: proc(w: ^World) -> bool {
	return w.avatar.items[.Avoidance] > 0
}

// The room picture: bit 1 a door on the left, 2 ahead, 4 on the right.
room_frame :: proc(w: ^World) -> int {
	doors := here(w).doors
	f := w.avatar.facing
	frame := 0
	if left_of(f) in doors {
		frame += 1
	}
	if f in doors {
		frame += 2
	}
	if right_of(f) in doors {
		frame += 4
	}
	return frame
}

// "A1" to "G7".
section_name :: proc(w: ^World, buf: []u8) -> string {
	letters := "ABCDEFG"
	buf[0] = letters[w.avatar.column]
	buf[1] = u8('1' + w.avatar.row)
	return string(buf[:2])
}

// ---- actions ----

set_sanity :: proc(a: ^Avatar, value: int) {
	a.sanity = clamp(value, 0, MAXIMUM_SANITY)
}

set_trigger :: proc(a: ^Avatar, t: Trauma, value: int) {
	a.trigger[t] = clamp(value, 0, TRIGGER_MAXIMUM)
}

set_awareness :: proc(a: ^Avatar, t: Trauma, value: int) {
	a.awareness[t] = clamp(value, 0, AWARENESS_MAXIMUM)
}

turn_left :: proc(w: ^World) {
	w.avatar.facing = left_of(w.avatar.facing)
}

turn_right :: proc(w: ^World) {
	w.avatar.facing = right_of(w.avatar.facing)
}

turn_around :: proc(w: ^World) {
	turn_right(w)
	turn_right(w)
}

move_ahead :: proc(w: ^World) {
	f := w.avatar.facing
	if f in here(w).doors {
		w.avatar.column += DELTA_X[f]
		w.avatar.row += DELTA_Y[f]
		here(w).known = true
	}
}

pick_up :: proc(w: ^World, it: Item_Type) {
	l := here(w)
	w.avatar.items[it] += l.items[it]
	l.items[it] = 0
}

use_item :: proc(w: ^World, r: ^Rng, it: Item_Type) {
	a := &w.avatar
	if a.items[it] <= 0 {
		return
	}
	if ITEMS[it].consumed {
		a.items[it] -= 1
	}
	switch it {
	case .Red_Pill:
		set_sanity(a, a.sanity + 25)
	case .Mindfulness:
		t := current_trauma(w)
		if t != .None {
			set_awareness(a, t, a.awareness[t] + 5)
		}
	case .CBT:
		// The compass: five random rooms become known (repeats allowed, as in the original).
		for _ in 0 ..< 5 {
			w.locations[rng_below(r, LOCATION_COUNT)].known = true
		}
	case .Avoidance:
	// Using it does nothing; it is spent only by avoiding a memory.
	}
}

avoid :: proc(w: ^World) {
	if w.avatar.items[.Avoidance] > 0 {
		w.avatar.items[.Avoidance] -= 1
	}
}

// ---- facing a memory (WorldModel.BeginCombat and friends) ----

begin_combat :: proc(w: ^World, r: ^Rng) {
	t := current_trauma(w)
	a := &w.avatar
	if w.previous_combat == t {
		a.escalation[t] += 1
	}
	w.previous_combat = t
	w.board_row = BOARD_ROWS / 2
	w.board_column = BOARD_COLUMNS // off the board until the memory moves
	w.board = {}
	for _ in 0 ..< a.awareness[t] {
		for {
			x, y := rng_range(r, 0, BOARD_COLUMNS - 1), rng_range(r, 0, BOARD_ROWS - 1)
			if !w.board[x][y].visible {
				w.board[x][y].visible = true
				break
			}
		}
	}
	for _ in 0 ..< min(a.trigger[t], FILLED_CELL_MAXIMUM) {
		for {
			x, y := rng_range(r, 0, BOARD_COLUMNS - 1), rng_range(r, 0, BOARD_ROWS - 1)
			if !w.board[x][y].trigger {
				w.board[x][y].trigger = true
				break
			}
		}
	}
}

previous_board_row :: proc(w: ^World) {
	w.board_row = (w.board_row + BOARD_ROWS - 1) % BOARD_ROWS
}

next_board_row :: proc(w: ^World) {
	w.board_row = (w.board_row + 1) % BOARD_ROWS
}

enemy_move :: proc(w: ^World, r: ^Rng) {
	w.board_column = rng_range(r, 0, BOARD_COLUMNS - 1)
}

// Triggers in the memory's column: what you lose when it lands on one.
enemy_damage :: proc(w: ^World) -> int {
	n := 0
	for row in 0 ..< BOARD_ROWS {
		if w.board[w.board_column][row].trigger {
			n += 1
		}
	}
	return n
}

// Triggers in your row: how far the trigger level falls when you process it.
player_damage :: proc(w: ^World) -> int {
	n := 0
	for column in 0 ..< BOARD_COLUMNS {
		if w.board[column][w.board_row].trigger {
			n += 1
		}
	}
	return n
}

landed_on_trigger :: proc(w: ^World) -> bool {
	return w.board[w.board_column][w.board_row].trigger
}

complete_combat :: proc(w: ^World) {
	t := current_trauma(w)
	a := &w.avatar
	if !w.board[w.board_column][w.board_row].visible {
		set_awareness(a, t, a.awareness[t] + 1)
	}
	if landed_on_trigger(w) {
		set_sanity(a, a.sanity - enemy_damage(w))
	} else {
		set_trigger(a, t, a.trigger[t] - player_damage(w))
	}
}
