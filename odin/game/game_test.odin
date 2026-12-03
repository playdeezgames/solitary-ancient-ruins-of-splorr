#+build !js
package game

import "core:testing"

new_world :: proc(seed: u64) -> (World, Rng) {
	r: Rng
	rng_seed(&r, seed)
	w: World
	world_init(&w, &r)
	return w, r
}

@(test)
maze_is_a_spanning_tree :: proc(t: ^testing.T) {
	for seed in u64(1) ..= 200 {
		w, _ := new_world(seed)
		doors := 0
		for l in w.locations {
			doors += card(l.doors)
		}
		// A spanning tree of 49 rooms has 48 passages, each seen from both sides.
		testing.expect_value(t, doors, 2 * (LOCATION_COUNT - 1))
		seen: [LOCATION_COUNT]bool
		stack: [dynamic; LOCATION_COUNT]int
		append(&stack, 0)
		seen[0] = true
		count := 0
		for len(stack) > 0 {
			cell := pop(&stack)
			count += 1
			for d in w.locations[cell].doors {
				n := (cell / MAZE_COLUMNS + DELTA_Y[d]) * MAZE_COLUMNS + cell % MAZE_COLUMNS + DELTA_X[d]
				if !seen[n] {
					seen[n] = true
					append(&stack, n)
				}
			}
		}
		testing.expect_value(t, count, LOCATION_COUNT)
	}
}

@(test)
every_memory_is_somewhere_and_the_start_is_quiet :: proc(t: ^testing.T) {
	for seed in u64(1) ..= 500 {
		w, _ := new_world(seed)
		found: [Trauma]int
		quiet := 0
		for l in w.locations {
			found[l.trauma] += 1
		}
		for tr in Trauma {
			if tr != .None {
				testing.expectf(t, found[tr] > 0, "seed %d: %v is nowhere", seed, tr)
			}
		}
		quiet = found[.None]
		testing.expect_value(t, quiet, 1)
		testing.expect_value(t, here(&w).trauma, Trauma.None)
		testing.expect(t, here(&w).known)
		testing.expect_value(t, w.avatar.sanity, MAXIMUM_SANITY)
		for tr in Trauma {
			if tr != .None {
				testing.expect(t, w.avatar.trigger[tr] >= 14 && w.avatar.trigger[tr] <= 24)
				testing.expect_value(t, w.avatar.awareness[tr], 0)
			}
		}
	}
}

@(test)
items_spawn_in_the_original_numbers :: proc(t: ^testing.T) {
	w, _ := new_world(7)
	total: [Item_Type]int
	for l in w.locations {
		for it in Item_Type {
			total[it] += l.items[it]
		}
	}
	testing.expect_value(t, total[.Red_Pill], 10)
	testing.expect_value(t, total[.Mindfulness], 25)
	testing.expect_value(t, total[.CBT], 15)
	testing.expect_value(t, total[.Avoidance], 15)
}

@(test)
moving_only_through_doors_and_learning_rooms :: proc(t: ^testing.T) {
	w, _ := new_world(3)
	for _ in 0 ..< 4 {
		before_c, before_r := w.avatar.column, w.avatar.row
		facing := w.avatar.facing
		had_door := facing in here(&w).doors
		move_ahead(&w)
		if had_door {
			testing.expect_value(t, w.avatar.column, before_c + DELTA_X[facing])
			testing.expect_value(t, w.avatar.row, before_r + DELTA_Y[facing])
			testing.expect(t, here(&w).known)
		} else {
			testing.expect_value(t, w.avatar.column, before_c)
			testing.expect_value(t, w.avatar.row, before_r)
		}
		turn_left(&w)
	}
	f := w.avatar.facing
	turn_around(&w)
	testing.expect_value(t, w.avatar.facing, opposite_of(f))
}

@(test)
the_board_follows_awareness_and_triggers :: proc(t: ^testing.T) {
	w, r := new_world(11)
	// Stand in a room with a memory.
	for l, i in w.locations {
		if l.trauma != .None {
			w.avatar.column, w.avatar.row = i % MAZE_COLUMNS, i / MAZE_COLUMNS
			break
		}
	}
	tr := current_trauma(&w)
	w.avatar.trigger[tr] = 7
	w.avatar.awareness[tr] = 9
	begin_combat(&w, &r)
	visible, triggers := 0, 0
	for column in 0 ..< BOARD_COLUMNS {
		for row in 0 ..< BOARD_ROWS {
			if w.board[column][row].visible {
				visible += 1
			}
			if w.board[column][row].trigger {
				triggers += 1
			}
		}
	}
	testing.expect_value(t, visible, 9)
	testing.expect_value(t, triggers, 7)
	testing.expect_value(t, w.board_row, 2)
	// A second fight with the same memory escalates it, as the original counted.
	begin_combat(&w, &r)
	testing.expect_value(t, w.avatar.escalation[tr], 1)
	// Too many triggers still leave one cell free.
	w.avatar.trigger[tr] = 24
	w.avatar.awareness[tr] = 25
	begin_combat(&w, &r)
	triggers = 0
	for column in 0 ..< BOARD_COLUMNS {
		for row in 0 ..< BOARD_ROWS {
			if w.board[column][row].trigger {
				triggers += 1
			}
		}
	}
	testing.expect_value(t, triggers, FILLED_CELL_MAXIMUM)
}

@(test)
completing_a_fight :: proc(t: ^testing.T) {
	w, _ := new_world(5)
	for l, i in w.locations {
		if l.trauma != .None {
			w.avatar.column, w.avatar.row = i % MAZE_COLUMNS, i / MAZE_COLUMNS
			break
		}
	}
	tr := current_trauma(&w)
	w.avatar.trigger[tr] = 10
	// Row 1 has three triggers; column 4 has two, one of them in row 1.
	w.board = {}
	w.board[0][1].trigger = true
	w.board[2][1].trigger = true
	w.board[4][1].trigger = true
	w.board[4][3].trigger = true
	w.board_row = 1
	w.board_column = 2 // a trigger: lose the column's count
	complete_combat(&w)
	testing.expect_value(t, w.avatar.sanity, MAXIMUM_SANITY - 1)
	testing.expect_value(t, w.avatar.trigger[tr], 10)
	testing.expect_value(t, w.avatar.awareness[tr], 1) // the cell was hidden
	w.board_column = 1 // no trigger: the row's three come off
	w.board[1][1].visible = true
	complete_combat(&w)
	testing.expect_value(t, w.avatar.trigger[tr], 7)
	testing.expect_value(t, w.avatar.awareness[tr], 1)
}

@(test)
items_do_what_the_original_did :: proc(t: ^testing.T) {
	w, r := new_world(9)
	w.avatar.items = {.Red_Pill = 1, .Mindfulness = 1, .CBT = 1, .Avoidance = 1}
	w.avatar.sanity = 50
	use_item(&w, &r, .Red_Pill)
	testing.expect_value(t, w.avatar.sanity, 75)
	testing.expect_value(t, w.avatar.items[.Red_Pill], 0)
	w.avatar.sanity = 90
	w.avatar.items[.Red_Pill] = 1
	use_item(&w, &r, .Red_Pill)
	testing.expect_value(t, w.avatar.sanity, MAXIMUM_SANITY)
	use_item(&w, &r, .Avoidance)
	testing.expect_value(t, w.avatar.items[.Avoidance], 1) // not used up by using it
	avoid(&w)
	testing.expect_value(t, w.avatar.items[.Avoidance], 0)
	known_before := 0
	for l in w.locations {
		known_before += 1 if l.known else 0
	}
	use_item(&w, &r, .CBT)
	known_after := 0
	for l in w.locations {
		known_after += 1 if l.known else 0
	}
	testing.expect(t, known_after > known_before && known_after <= known_before + 5)
}

@(test)
save_round_trip :: proc(t: ^testing.T) {
	w, r := new_world(21)
	w.avatar.items[.CBT] = 3
	use_item(&w, &r, .CBT)
	text := save_world(&w)
	other: World
	testing.expect(t, load_world(&other, text))
	testing.expect_value(t, other.avatar, w.avatar)
	testing.expect(t, other.locations == w.locations)
	testing.expect(t, !load_world(&other, "SAROS1 1 2 3"))
	testing.expect(t, !load_world(&other, "nonsense"))
	testing.expect(t, !load_world(&other, text[:len(text) - 2]))
}

// ---- the whole game through the real screens ----

Fake_Store :: struct {
	keys:   [dynamic]string,
	values: [dynamic]string,
}
fake_store: Fake_Store

fake_get :: proc(key: string) -> (string, bool) {
	for k, i in fake_store.keys {
		if k == key {
			return fake_store.values[i], true
		}
	}
	return "", false
}

fake_set :: proc(key: string, value: string) {
	for k, i in fake_store.keys {
		if k == key {
			delete(fake_store.values[i])
			fake_store.values[i] = clone(value)
			return
		}
	}
	append(&fake_store.keys, clone(key))
	append(&fake_store.values, clone(value))
}

clone :: proc(s: string) -> string {
	b := make([]u8, len(s))
	copy(b, s)
	return string(b)
}

press :: proc(g: ^Game, c: Command) {
	game_command(g, c)
	game_frame(g)
}

choose :: proc(g: ^Game, value: int) -> bool {
	for item, i in g.menu {
		if item.value == value {
			for g.menu_index != i {
				press(g, .Down)
			}
			press(g, .A)
			return true
		}
	}
	return false
}

// Walks towards the nearest room whose memory still has triggers, fights every memory, picks up and uses
// what helps. Returns how it ended.
play_one :: proc(t: ^testing.T, seed: u64) -> State {
	g := new(Game)
	defer free(g)
	game_init(g, seed, Storage{fake_get, fake_set})
	game_frame(g)
	press(g, .A) // splash
	testing.expect_value(t, g.state, State.Main_Menu)
	choose(g, MAIN_EMBARK)
	for step in 0 ..< 20000 {
		w := &g.world
		#partial switch g.state {
		case .Win, .Lose:
			return g.state
		case .Combat:
			if w.avatar.sanity < 40 && w.avatar.items[.Red_Pill] == 0 && can_avoid(w) {
				press(g, .B)
				continue
			}
			// Pick the row with the most triggers that is not riskier than the rest.
			best, best_score := 0, -100
			for row in 0 ..< BOARD_ROWS {
				score := 0
				for column in 0 ..< BOARD_COLUMNS {
					cell := w.board[column][row]
					if cell.visible && cell.trigger {
						score += 1
					}
				}
				if score > best_score {
					best, best_score = row, score
				}
			}
			for w.board_row != best {
				press(g, .Down)
			}
			press(g, .A)
			testing.expect_value(t, g.state, State.Combat_Result)
			press(g, .A)
		case .Navigation:
			if w.avatar.sanity <= 60 && w.avatar.items[.Red_Pill] > 0 {
				press(g, .A)
				choose(g, ACTION_INVENTORY)
				choose(g, int(Item_Type.Red_Pill))
				continue
			}
			if has_ground_items(w) {
				press(g, .A)
				if choose(g, ACTION_GROUND) {
					choose(g, g.menu[1].value)
					continue
				}
				press(g, .B)
			}
			// Breadth-first search to the nearest room with a live memory.
			target := -1
			prev: [LOCATION_COUNT]int
			for &p in prev {
				p = -2
			}
			start := w.avatar.row * MAZE_COLUMNS + w.avatar.column
			queue: [dynamic; LOCATION_COUNT]int
			append(&queue, start)
			prev[start] = -1
			for head := 0; head < len(queue); head += 1 {
				cell := queue[head]
				l := w.locations[cell]
				if cell != start && l.trauma != .None && w.avatar.trigger[l.trauma] > 0 {
					target = cell
					break
				}
				for d in l.doors {
					n := (cell / MAZE_COLUMNS + DELTA_Y[d]) * MAZE_COLUMNS + cell % MAZE_COLUMNS + DELTA_X[d]
					if prev[n] == -2 {
						prev[n] = cell
						append(&queue, n)
					}
				}
			}
			if target < 0 {
				testing.fail_now(t, "nothing left to face, but the game is not won")
			}
			next := target
			for prev[next] != start {
				next = prev[next]
			}
			want: Direction
			for d in Direction {
				if (w.avatar.row + DELTA_Y[d]) * MAZE_COLUMNS + w.avatar.column + DELTA_X[d] == next && d in here(w).doors {
					want = d
				}
			}
			for w.avatar.facing != want {
				press(g, .Right)
			}
			press(g, .Up)
		case:
			testing.expectf(t, false, "seed %d step %d: stuck in %v", seed, step, g.state)
			return g.state
		}
	}
	testing.expectf(t, false, "seed %d: never ended", seed)
	return g.state
}

@(test)
the_bot_plays_through_the_real_screens :: proc(t: ^testing.T) {
	won, lost := 0, 0
	for seed in u64(1) ..= 200 {
		#partial switch play_one(t, seed) {
		case .Win:
			won += 1
		case .Lose:
			lost += 1
		}
	}
	testing.expect(t, won + lost == 200)
	testing.expect(t, won > 0)
	testing.expectf(t, true, "won %d, lost %d", won, lost)
}

@(test)
every_screen_draws :: proc(t: ^testing.T) {
	g := new(Game)
	defer free(g)
	game_init(g, 42, Storage{fake_get, fake_set})
	for s in State {
		if s == .Navigation || s == .Map || s == .Status || s == .Combat || s == .Combat_Result || s == .Action_Menu || s == .Ground || s == .Inventory || s == .Game_Menu || s == .Save || s == .Confirm_Abandon {
			world_init(&g.world, &g.rng)
			g.in_game = true
		}
		set_state(g, s)
		game_frame(g)
		lit := 0
		for p in g.screen.pixels {
			if p != PALETTE[.Black] {
				lit += 1
			}
		}
		testing.expectf(t, lit > 0, "%v drew nothing", s)
	}
}

@(test)
saving_and_loading_through_the_menus :: proc(t: ^testing.T) {
	g := new(Game)
	defer free(g)
	game_init(g, 77, Storage{fake_get, fake_set})
	press(g, .A)
	choose(g, MAIN_EMBARK)
	if g.state == .Combat {
		testing.fail_now(t, "the start room has no memory, so the game starts walking")
	}
	press(g, .B)
	testing.expect_value(t, g.state, State.Game_Menu)
	choose(g, GAME_SAVE)
	choose(g, 3)
	testing.expect(t, slot_exists(g, 3))
	saved := g.world.avatar
	choose(g, GAME_ABANDON)
	choose(g, 1)
	testing.expect_value(t, g.state, State.Main_Menu)
	choose(g, MAIN_LOAD)
	testing.expect_value(t, g.menu[0].text, "Slot 3")
	choose(g, 3)
	testing.expect_value(t, g.state, State.Navigation)
	testing.expect_value(t, g.world.avatar, saved)
}
