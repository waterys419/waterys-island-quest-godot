extends Node
## Walk on tile centres using the game's foot and object collision. A fork
## counts only if either branch can be closed and the goal is still reachable.
const ROUTES := {
	"ruins_c": [[24,11], [3,17], [12,17], 40],
	"mine_e": [[60,48], [44,24], [67,24], 185],
	"mine_b2": [[61,48], [11,25], [36,25], 180],
	"mine_b3": [[40,48], [60,23], [79,23], 190],
	"mine_depths": [[20,14], [79,24], [102,24], 155],
	"shrine_f": [[61,46], [9,44], [32,44], 220],
	"shrine_f_b2": [[61,9], [34,55], [56,55], 220],
	"shrine_f_b3": [[61,46], [82,24], [106,24], 220],
	"shrine_f_b4": [[60,14], [34,55], [58,55], 220],
	# map: [goal, point on each arm, minimum shortest distance in tiles]
	"cave_d": [[14,49], [37,13], [37,32], 190],
	"cave_d_b2": [[60,15], [9,21], [33,21], 175],
	"cave_d_b3": [[7,12], [79,24], [100,24], 160],
	"cave_d_b4": [[62,12], [9,59], [33,59], 155],
}
var failed := 0

func check(ok: bool, msg: String) -> void:
	if not ok:
		failed += 1
		push_error(msg)

func cell(pair: Array) -> Vector2i:
	return Vector2i(pair[0], pair[1])

func flood(open: Dictionary, start: Vector2i, block := Vector2i(-100,-100), radius := 8) -> Dictionary:
	var dist := {start: 0}
	var queue := [start]
	var index := 0
	while index < queue.size():
		var here: Vector2i = queue[index]
		index += 1
		for step in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var p: Vector2i = here + step
			if open.has(p) and not dist.has(p) and p.distance_squared_to(block) > radius * radius:
				dist[p] = dist[here] + 1
				queue.append(p)
	return dist

func _ready() -> void:
	call_deferred("run")

func run() -> void:
	GameState.save_path = "user://route_test.json"
	GameState.new_game(0, false)
	GameState.flags["MELTED"] = true
	GameState.chests_open[5] = true
	var w := WorldView.new()
	add_child(w)
	w.paused = true
	for id in ROUTES:
		var spec: Array = ROUTES[id]
		var m := DataStore.get_map(id)
		var spawn := cell(m.spawn_px)
		var start := (spawn + Vector2i(8,13)) / 8
		var goal := cell(spec[0])
		w.load_map(id, Vector2(spawn))
		var legacy := GameState._save_payload()
		legacy.erase("layout_version")
		legacy.px = 0
		legacy.py = 0
		check(GameState._apply_save_payload(legacy) and GameState.map_id == id and
			Vector2i(GameState.px, GameState.py) == spawn and w.can_stand(GameState.px, GameState.py)
			and GameState.flags.has("MELTED") and GameState.chests_open.has(5), id + " legacy rescue")
		var open := {}
		for y in m.height:
			for x in m.width:
				if w.can_stand(x*8-4, y*8-9):
					open[Vector2i(x,y)] = true
		var seen := flood(open, start)
		print(id, " shortest=", seen.get(goal,-1), " reachable=", seen.size(), "/", open.size())
		check(open.has(start) and seen.size() == open.size(), id + " disconnected floor")
		check(seen.get(goal,-1) >= spec[3], id + " short or missing objective")
		if m.has("passage"):
			# The false wall must hide treasure without gating normal progression.
			var sealed := open.duplicate()
			var passage: Array = m.passage
			for y in range(passage[1], passage[1]+passage[3]):
				for x in range(passage[0], passage[0]+passage[2]):
					sealed.erase(Vector2i(x,y))
			var public_floor := flood(sealed, start)
			check(public_floor.has(goal), id + " false wall gates objective")
			var hidden := 0
			for chest in m.chests:
				var tile := cell(chest.tile)
				if not [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT].any(func(dir): return public_floor.has(tile + dir)):
					hidden += 1
			check(hidden == 1, id + " false wall must hide exactly one cache")
		for pad in m.pads:
			var r: Array = pad.rect_tiles
			if pad.id == "ruins_west_road":
				# Feet overlap the edge tile from x=0, the leftmost legal hero position.
				check(seen.has(Vector2i(1,11)) and w.can_stand(0,76), "open west road")
			else:
				check(seen.has(Vector2i(r[0]+int(r[2]/2), r[1]+int(r[3]/2))), id + " " + pad.id)
		for item in m.chests + m.npcs + m.get("bosses", []):
			var p := cell(item.tile)
			check(seen.has(p+Vector2i.UP) or seen.has(p+Vector2i.DOWN) or seen.has(p+Vector2i.LEFT) or seen.has(p+Vector2i.RIGHT), id + " inaccessible " + str(item.id))
		for n in [1,2]:
			var arm := cell(spec[n])
			var other := cell(spec[3-n])
			var alternate := flood(open, start, arm, 4 if id == "ruins_c" else 8)
			check(seen.has(arm) and alternate.has(other) and alternate.has(goal), id + " bypass " + str(arm))
		if id == "ruins_c":
			var no_arrival := open.duplicate()
			for pad in m.pads:
				if pad.id == "ruins_arrival":
					var box := w._pad_rect_px(pad)
					for p in open:
						if box.has_point(Vector2(p)*8 + Vector2(4,4)):
							no_arrival.erase(p)
			check(not flood(no_arrival, start).has(goal), "cannot skip the story arrival")
			GameState.px = 36*8-4
			GameState.py = 10*8-9
			w.check_world_events()
			w.check_world_events()
			check(GameState.map_id == id and Vector2i(GameState.px, GameState.py) == spawn, "return pad without bounce")
	print("DUNGEON_ROUTES failures=", failed)
	get_tree().quit(int(failed > 0))
