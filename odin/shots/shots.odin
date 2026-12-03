// Renders the release screenshots from the real game: tools/make_shots.sh runs it and turns the raw frames into PNGs.
#+build !js
package shots

import "core:fmt"
import "core:os"
import "saros:game"

dump :: proc(g: ^game.Game, dir, name: string) {
	game.game_render(g)
	bytes := make([]u8, len(g.screen.pixels) * 4, context.temp_allocator)
	for p, i in g.screen.pixels {
		bytes[i * 4 + 0] = u8(p)
		bytes[i * 4 + 1] = u8(p >> 8)
		bytes[i * 4 + 2] = u8(p >> 16)
		bytes[i * 4 + 3] = 255
	}
	_ = os.write_entire_file(fmt.tprintf("%s/%s.rgba", dir, name), bytes)
}

main :: proc() {
	dir := os.args[1] if len(os.args) > 1 else "."
	g := new(game.Game)
	game.game_init(g, 1234, {})
	dump(g, dir, "01-title")
	game.game_command(g, .A)
	game.embark(g)
	w := &g.world
	// A room with something on the floor and a door ahead, for the walking shot.
	for l, i in w.locations {
		if game.location_has_items(l) && l.trauma != .None && card(l.doors) >= 2 {
			w.avatar.column, w.avatar.row = i % game.MAZE_COLUMNS, i / game.MAZE_COLUMNS
			for d in game.Direction {
				if d in l.doors {
					w.avatar.facing = d
				}
			}
			w.avatar.trigger[l.trauma] = 0
			break
		}
	}
	game.set_state(g, .Navigation)
	dump(g, dir, "02-ruins")
	// Face a memory you have some awareness of.
	for l, i in w.locations {
		if l.trauma != .None && l.trauma != w.locations[w.avatar.row * game.MAZE_COLUMNS + w.avatar.column].trauma {
			w.avatar.column, w.avatar.row = i % game.MAZE_COLUMNS, i / game.MAZE_COLUMNS
			w.avatar.awareness[l.trauma] = 12
			w.avatar.items[.Avoidance] = 1
			break
		}
	}
	game.set_state(g, .Combat)
	dump(g, dir, "03-memory")
	for {
		game.game_command(g, .A)
		if !game.landed_on_trigger(w) {
			break
		}
		game.set_state(g, .Combat)
	}
	dump(g, dir, "04-processed")
	for &l, i in w.locations {
		if i % 3 != 0 {
			l.known = true
		}
	}
	game.set_state(g, .Map)
	dump(g, dir, "05-map")
	for t in game.Trauma {
		if t != .None && int(t) % 2 == 0 {
			w.avatar.awareness[t] = 3
		}
	}
	game.set_state(g, .Status)
	dump(g, dir, "06-status")
}
