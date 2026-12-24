extends "res://scripts/test_dungeon_tour.gd"
## Frame-time tour (private Xvfb only, not a headless suite): the real game loop runs, battles are cut off so
## foes keep drawing, and the hero sweeps every reachable 32 px cell of each toured floor, one cell a frame,
## then stands still for 4 s of rhythm (breaths, heartbeats, tremors). Prints per-floor median / p99 / max and
## each spike (a frame over max(3x median, median + 25 ms)) with where it happened. FRAME_TOUR_DONE at the end.
const CELL := 32


func cut_battles() -> void:
	for c in w.start_battle.get_connections():
		w.start_battle.disconnect(c.callable)


func frame() -> float:
	var t := Time.get_ticks_usec()
	await get_tree().process_frame
	return float(Time.get_ticks_usec() - t) / 1000.0


func clear_dialogue() -> void:
	for i in 20:
		if not main.dialogue_box.active: break
		main.dialogue_box.advance()
	w.paused = false


func run() -> void:
	AudioManager._headless = true
	GameState.save_path = "user://frame_tour_%d.json" % Time.get_ticks_usec()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	w = main.world_view
	GameState.new_game(0, false)
	GameState.join_waterys()
	GameState.join_gamersnacks()
	cut_battles()
	var only := OS.get_environment("TOUR_MAPS")
	var worst := 0.0
	for id in MAPS:
		if not only.is_empty() and not id in only.split(","):
			continue
		var m := DataStore.get_map(id)
		var fl := {}
		flags_in(m, fl)
		GameState.flags.clear()
		for f in ["MELTED", "LANTERN", "MOSS_OPEN", "MOSS_INSIDE", "FOUNDER", "MOSS_SEED_0", "MOSS_SEED_1", "MOSS_SEED_2"] + m.get("holes", {}).keys():
			fl[f] = true
		for f in fl:
			GameState.flags[f] = true
		GameState.chests_open.clear()
		GameState.foes_dead.clear()
		var spawn := Vector2(m.spawn_px[0], m.spawn_px[1])
		var t0 := Time.get_ticks_usec()
		main.enter_world(id, spawn)
		var reach := closure(m, [spawn])
		if w.moss != null and m.has("mossback_floor"):
			w.moss.enter(w)
		clear_dialogue()
		var enter_ms := float(Time.get_ticks_usec() - t0) / 1000.0
		# One reachable point per 32 px cell, visited depth-first from the spawn so neighbours follow.
		# Pads load another floor: their hitch is a map load, so the sweep keeps off them.
		var pad_rects: Array = []
		for pd in m.get("pads", []):
			pad_rects.append(w._pad_rect_px(pd).grow(6))
		var cells := {}
		for k in reach:
			var c := Vector2i(k.x / CELL, k.y / CELL)
			var on_pad := false
			for r in pad_rects:
				if feet_at(Vector2(k)).intersects(r): on_pad = true
			if not on_pad and not cells.has(c): cells[c] = k
		var order: Array = []
		var seen := {}
		var stack: Array = [Vector2i(int(spawn.x) / CELL, int(spawn.y) / CELL)]
		while not stack.is_empty():
			var c: Vector2i = stack.pop_back()
			if seen.has(c) or not cells.has(c): continue
			seen[c] = true
			order.append(cells[c])
			for d in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
				stack.append(c + d)
		for c in cells:
			if not seen.has(c): order.append(cells[c])
		for i in 10:
			await frame()
		var times: Array[float] = []
		var where: Array = []
		for p in order:
			GameState.px = float(p.x)
			GameState.py = float(p.y)
			w._update_camera()
			if main.dialogue_box.active or w.paused: clear_dialogue()
			var ms := await frame()
			times.append(ms)
			where.append(p)
			if GameState.map_id != id:
				print("FRAME_NOTE ", id, " left the floor at ", p, " for ", GameState.map_id)
				main.enter_world(id, spawn)
				clear_dialogue()
		for i in 240:
			if main.dialogue_box.active or w.paused: clear_dialogue()
			times.append(await frame())
			where.append("idle %d" % i)
		var sorted := times.duplicate()
		sorted.sort()
		var med: float = sorted[sorted.size() / 2]
		var p99: float = sorted[int(sorted.size() * 0.99)]
		var mx: float = sorted[-1]
		worst = maxf(worst, mx)
		var limit := maxf(3.0 * med, med + 25.0)
		var spikes := 0
		for i in times.size():
			if times[i] > limit:
				spikes += 1
				if spikes <= 5:
					print("FRAME_SPIKE ", id, " %.1f ms at %s" % [times[i], where[i]])
		print("FRAME ", id, " setup=%.0fms frames=%d median=%.1f p99=%.1f max=%.1f spikes=%d" % [enter_ms, times.size(), med, p99, mx, spikes])
	print("FRAME_TOUR_DONE worst=%.1f" % worst)
	get_tree().quit(0)
