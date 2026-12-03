package game

import "core:strconv"
import "core:strings"

// A saved world is one line of integers: the original wrote its WorldData as JSON files (scum.json, slot1.json
// to slot5.json); here each slot is a localStorage value. Validated on load, so a bad value never loads.

SAVE_TAG :: "SAROS1"

save_world :: proc(w: ^World, allocator := context.temp_allocator) -> string {
	b := strings.builder_make(allocator)
	strings.write_string(&b, SAVE_TAG)
	num :: proc(b: ^strings.Builder, v: int) {
		strings.write_byte(b, ' ')
		strings.write_int(b, v)
	}
	a := &w.avatar
	num(&b, a.column)
	num(&b, a.row)
	num(&b, int(a.facing))
	num(&b, a.sanity)
	for t in Trauma {
		if t == .None {
			continue
		}
		num(&b, a.trigger[t])
		num(&b, a.awareness[t])
		num(&b, a.escalation[t])
	}
	for it in Item_Type {
		num(&b, a.items[it])
	}
	for l in w.locations {
		doors := 0
		for d in Direction {
			if d in l.doors {
				doors |= 1 << uint(d)
			}
		}
		num(&b, doors)
		num(&b, int(l.trauma))
		num(&b, 1 if l.known else 0)
		for it in Item_Type {
			num(&b, l.items[it])
		}
	}
	return strings.to_string(b)
}

load_world :: proc(w: ^World, text: string) -> bool {
	rest := strings.trim_space(text)
	tag, _ := strings.fields_iterator(&rest)
	if tag != SAVE_TAG {
		return false
	}
	ok := true
	next :: proc(rest: ^string, ok: ^bool, lo, hi: int) -> int {
		field, found := strings.fields_iterator(rest)
		if !found {
			ok^ = false
			return 0
		}
		v, parsed := strconv.parse_int(field, 10)
		if !parsed || v < lo || v > hi {
			ok^ = false
			return 0
		}
		return v
	}
	n: World
	a := &n.avatar
	a.column = next(&rest, &ok, 0, MAZE_COLUMNS - 1)
	a.row = next(&rest, &ok, 0, MAZE_ROWS - 1)
	a.facing = Direction(next(&rest, &ok, 0, 3))
	a.sanity = next(&rest, &ok, 0, MAXIMUM_SANITY)
	for t in Trauma {
		if t == .None {
			continue
		}
		a.trigger[t] = next(&rest, &ok, 0, TRIGGER_MAXIMUM)
		a.awareness[t] = next(&rest, &ok, 0, AWARENESS_MAXIMUM)
		a.escalation[t] = next(&rest, &ok, 0, 1 << 30)
	}
	for it in Item_Type {
		a.items[it] = next(&rest, &ok, 0, 1000)
	}
	for &l in n.locations {
		doors := next(&rest, &ok, 0, 15)
		for d in Direction {
			if doors & (1 << uint(d)) != 0 {
				l.doors += {d}
			}
		}
		l.trauma = Trauma(next(&rest, &ok, 0, len(Trauma) - 1))
		l.known = next(&rest, &ok, 0, 1) == 1
		for it in Item_Type {
			l.items[it] = next(&rest, &ok, 0, 1000)
		}
	}
	if _, more := strings.fields_iterator(&rest); more || !ok {
		return false
	}
	// Doors must match on both sides and stay on the map.
	for row in 0 ..< MAZE_ROWS {
		for column in 0 ..< MAZE_COLUMNS {
			l := location_at(&n, column, row)
			for d in l.doors {
				nc, nr := column + DELTA_X[d], row + DELTA_Y[d]
				if nc < 0 || nr < 0 || nc >= MAZE_COLUMNS || nr >= MAZE_ROWS {
					return false
				}
				if opposite_of(d) not_in location_at(&n, nc, nr).doors {
					return false
				}
			}
		}
	}
	n.board_row = BOARD_ROWS / 2
	w^ = n
	return true
}
