extends "res://scripts/test_secret_island.gd"
## Mossback Woods: The Sleeping Giant (Dec 17 build). Turtle Town Woods rename, overworld shell dome,
## the final-act gate and the dungeon floors. Prints MOSSBACK checks=N failures=0.

const MOSS := preload("res://scripts/mossback.gd")


func fill(start_px: Vector2) -> Dictionary:
	## 4 px flood fill over WorldView.can_stand.
	var seen := {}
	var s := Vector2i(int(start_px.x) / 4 * 4, int(start_px.y) / 4 * 4)
	if not w.can_stand(float(s.x), float(s.y)): return seen
	var q: Array[Vector2i] = [s]
	seen[s] = true
	var head := 0
	while head < q.size():
		var c: Vector2i = q[head]
		head += 1
		for d in [Vector2i(4, 0), Vector2i(-4, 0), Vector2i(0, 4), Vector2i(0, -4)]:
			var n: Vector2i = c + d
			if not seen.has(n) and w.can_stand(float(n.x), float(n.y)):
				seen[n] = true
				q.append(n)
	return seen


func near(seen: Dictionary, p: Vector2, r: float) -> bool:
	for k: Vector2i in seen:
		if Vector2(k).distance_to(p) <= r: return true
	return false


func pad(map_id: String, pid: String) -> Dictionary:
	for p in DataStore.get_map(map_id).get("pads", []):
		if p.id == pid: return p
	return {}


func step_on(p: Dictionary) -> void:
	## Stand on a pad's centre and run the field events once.
	var r: Rect2 = w._pad_rect_px(p)
	GameState.px = r.get_center().x - 8
	GameState.py = r.get_center().y - 13
	w._latched_pads.clear()
	w.run_cool = 0
	w.check_world_events()


func fits_dialogue(scene_id: String) -> bool:
	var font := UiTheme.get_pixel_font()
	for box in DataStore.get_scene(scene_id):
		if box.lines.size() > 3: return false
		for line in box.lines:
			if font.get_string_size(str(line), HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x > 300: return false
	return DataStore.get_scene(scene_id).size() > 0


func run() -> void:
	AudioManager._headless = true
	GameState.save_path = "user://mossback_%d.json" % Time.get_ticks_usec()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	w = main.world_view
	b = main.battle_view
	m1()
	m2()
	m3()
	m4()
	print("MOSSBACK checks=", count, " failures=", fails)
	get_tree().quit(int(fails > 0))


func m1() -> void:
	# Turtle Town Woods: only the shown name changes, the id and contents stay.
	var fb := DataStore.get_map("forest_b")
	check(fb.name == "Turtle Town Woods" and fb.subtitle == "Turtle Town Woods", "forest_b is shown as Turtle Town Woods")
	check(fb.has("vine_gate") and fb.chests.size() == 3 and fb.foes.size() == 3, "Turtle Town Woods keeps its gate, chests and foes")
	check(pad("town_a", "town_east_road").label == "Turtle Town Woods >", "Turtle Town east road label")
	check(pad("ruins_c", "ruins_west_road").label == "< Turtle Town Woods", "Ruins west road label")
	check(DataStore.get_scene("sign_1")[0].lines[0] == "Turtle Town Woods", "woods sign")
	var back := pad("forest_b", "forest_overworld_pad")
	check(back.target == "ow_present" and Vector2(back.spawn_px[0], back.spawn_px[1]) == Vector2(188, 231), "the woods' X pad lands by Turtle Town")
	for sid in ["mossback_sleeping", "moss_tremor", "moss_enter", "moss_sign_f1"]:
		check(fits_dialogue(sid), "dialogue fits: " + sid)
	# Overworld: one shell dome, the head by the pond, the pad at its chin, a grove by Turtle Town.
	var ow := DataStore.get_map("ow_present")
	var rows: Array = ow.rows
	var dome := 0
	for y in range(14, 26):
		for x in range(34, 51):
			if str(rows[y])[x] == "T": dome += 1
	check(dome >= 90 and dome <= 115, "Mossback is one round dome (%d cells)" % dome)
	check(str(rows[20]).substr(31, 3) == "===" and str(rows[20]).substr(34, 2) == ".." and str(rows[20])[49] == ".", "grass gap between the dome and both roads")
	check(str(rows[24]).substr(41, 3) == "TTT" and str(rows[27])[40] == "~", "the head rests by the pond")
	var grove := 0
	for y in range(26, 29):
		for x in range(27, 31):
			if str(rows[y])[x] == "T": grove += 1
	check(grove == 8, "Turtle Town Woods grove east of town (%d trees)" % grove)
	var mp := pad("ow_present", "ow_mossback")
	check(mp.target == "mossback_f1" and Rect2(mp.rect_tiles[0], mp.rect_tiles[1], mp.rect_tiles[2], mp.rect_tiles[3]) == Rect2(41, 25, 3, 3) and mp.when == "flag:FOUNDER" and mp.locked_scene == "mossback_sleeping", "Mossback pad at the chin, gated to the final act")
	check(pad("ow_present", "ow_forest_b").is_empty(), "no overworld pad into the small woods")
	var plate := AssetStore.get_v2_tex("overworld/present-island.png")
	var marks := AssetStore.get_v2_tex("overworld/present-landmarks.png")
	check(plate != null and plate.get_size() == Vector2(1024, 896) and marks != null and marks.get_size() == Vector2(448, 48), "overworld plate and landmark strip sizes")
	GameState.new_game(0, false)
	GameState.join_waterys()
	GameState.join_gamersnacks()
	main.enter_world("ow_present", Vector2(188, 231))
	drain()
	var reach := fill(Vector2(GameState.px, GameState.py))
	check(near(reach, w._pad_rect_px(mp).get_center() - Vector2(8, 13), 10), "Mossback pad reachable from Turtle Town")
	for other in ["ow_town_a", "ow_ruins_c", "ow_cave_d", "ow_mine_e", "ow_shrine_f", "ow_coast_g"]:
		check(near(reach, w._pad_rect_px(pad("ow_present", other)).get_center() - Vector2(8, 13), 12), "still reachable: " + other)
	# Before the final act: the sleeping woods turn you away.
	step_on(mp)
	check(GameState.map_id == "ow_present" and main.dialogue_box.active and "sleeping" in main.dialogue_box._full_text, "sleeping woods before the final act")
	drain()
	check(not GameState.flags.has("MOSS_OPEN"), "no tremor before FOUNDER")
	check("Mossback" not in main.start_menu.get_next_goal_text(), "no Mossback goal before the final act")
	# The final act: back in the Present, the ground trembles once and the moss parts.
	for f in ["TUCK", "LANTERN", "EMBER", "FOREMAN", "PORTAL", "FUT_ARRIVED", "PIP_MET", "OVERSEER", "HEARTH", "RECORDS", "HRSHADE", "PIP_CARD", "GATE1", "SW_B", "PASSWORD", "EXEC", "SITE0", "ROWAN_MET", "THORNHORN", "GRUDGE", "WRAITH", "CONTRACT", "CDOOR", "FOUNDER", "PAST_END"]:
		GameState.flags[f] = true
	check(main.start_menu.get_next_goal_text().contains("Mossback Woods (north-east)"), "goal: something is wrong with Mossback Woods")
	main.enter_world("ow_present", Vector2(188, 231))
	w.check_world_events()
	check(main.dialogue_box.active and "parts" in main.dialogue_box._full_text.to_lower() + " " + str(DataStore.get_scene("moss_tremor")), "tremor scene plays")
	drain()
	check(GameState.flags.has("MOSS_OPEN") and not w.paused, "MOSS_OPEN set once")
	w.check_world_events()
	check(not main.dialogue_box.active, "tremor plays only once")
	step_on(mp)
	check(GameState.map_id == "mossback_f1" and w.can_stand(GameState.px, GameState.py), "the chin pad enters Mossback Woods F1")
	check(w._use_v2_world() and w.map_data.mossback_floor == 0, "F1 uses the Mossback renderer")
	w.check_world_events()
	check(main.dialogue_box.active, "first entry narration")
	drain()
	check(GameState.flags.has("MOSS_INSIDE") and main.start_menu.get_next_goal_text().contains("Sleeping Giant"), "goal: calm the Sleeping Giant")
	var f1_reach := fill(Vector2(GameState.px, GameState.py))
	var exit_pad := pad("mossback_f1", "moss_f1_exit")
	check(near(f1_reach, w._pad_rect_px(exit_pad).get_center() - Vector2(8, 13), 10), "F1 exit pad reachable")
	step_on(exit_pad)
	check(GameState.map_id == "ow_present" and w.can_stand(GameState.px, GameState.py), "F1 exit returns to the overworld")
	w.check_world_events()
	check(GameState.map_id == "ow_present" and not main.dialogue_box.active, "no bounce back into the dungeon")
	check(GameState.save_game() and GameState.load_game() and GameState.flags.has("MOSS_OPEN") and GameState.flags.has("MOSS_INSIDE"), "Mossback flags persist")


func path_steps(start_px: Vector2, goal: Rect2, diag: bool) -> int:
	## Fewest 4 px steps from start to any hero position whose feet touch goal (-1 if none).
	var s := Vector2i(int(start_px.x) / 4 * 4, int(start_px.y) / 4 * 4)
	var dist := {s: 0}
	var q: Array[Vector2i] = [s]
	var dirs := [Vector2i(4, 0), Vector2i(-4, 0), Vector2i(0, 4), Vector2i(0, -4)]
	if diag: dirs += [Vector2i(4, 4), Vector2i(-4, 4), Vector2i(4, -4), Vector2i(-4, -4)]
	var head := 0
	while head < q.size():
		var c: Vector2i = q[head]
		head += 1
		if Rect2(c.x + 4, c.y + 10, 8, 6).intersects(goal): return dist[c]
		for d in dirs:
			var n: Vector2i = c + d
			if not dist.has(n) and w.can_stand(float(n.x), float(n.y)):
				dist[n] = dist[c] + 1
				q.append(n)
	return -1


func trect(a: Array) -> Rect2:
	return Rect2(float(a[0]) * 8, float(a[1]) * 8, float(a[2]) * 8, float(a[3]) * 8)


func at_tile(x: int, y: int) -> void:
	GameState.px = x * 8 - 4
	GameState.py = y * 8 - 10


func tick_until(cond: Callable, seconds: float) -> bool:
	var t := 0.0
	while t < seconds:
		w.moss.tick(w, 1.0 / 60.0)
		t += 1.0 / 60.0
		if cond.call(): return true
	return false


func m2() -> void:
	# The breath: three ordinary breaths (4 s in, 3 s out) and one long held breath (15 s in).
	check(is_equal_approx(MOSS.CYCLE, 39.0), "one breath cycle is 39 s")
	var p := MOSS.phase_at(5.0)
	check(p.breath == 0 and not p.inhale and p.tin == 1.0, "breath out after 4 s")
	p = MOSS.phase_at(22.0)
	check(p.breath == 3 and p.inhale and p.held and p.dur == 15.0, "the fourth breath is held")
	var moss = w.moss
	moss.set_phase(1, true, 1.0)
	check(not moss.is_solid("=") and moss.curtain_open() and moss.ridge_frame_now() == 3, "breath in: ridges up, ferns open")
	moss.set_phase(1, false, 1.0)
	check(moss.is_solid("=") and moss.is_solid("F") and moss.ridge_frame_now() == 0 and not moss.is_solid("."), "breath out: ridges sunk, ferns shut")
	moss.set_phase(0, true, 0.1)
	check(moss.is_solid("="), "ridges still rising at the start of a breath in")
	var normal: float = MOSS.IN - MOSS.RISE + MOSS.SINK
	var held: float = MOSS.HELD - MOSS.RISE + MOSS.SINK
	var fern_normal: float = MOSS.IN - MOSS.CURTAIN_OPEN
	var fern_held: float = MOSS.HELD - MOSS.CURTAIN_OPEN
	for sid in ["moss_sign_f1", "moss_sign_f2", "moss_knot_dark"]:
		check(fits_dialogue(sid), "dialogue fits: " + sid)

	# ---- F1 The Rim ----
	var f1: Dictionary = DataStore.get_map("mossback_f1")
	main.enter_world("mossback_f1", Vector2(f1.spawn_px[0], f1.spawn_px[1]))
	drain()
	var md: Dictionary = w.map_data
	check(md.rhythm == "breath" and md.chests.size() == 4 and md.foes.size() == 6, "F1 has the breath, four chests, six foes")
	check(AssetStore.get_v2_tex("mossback/f1-ground.png") != null and AssetStore.get_v2_tex("mossback/f1-ground.png").get_size() == Vector2(md.width * 16, md.height * 16), "F1 painted ground matches the map")
	var spawn := Vector2(GameState.px, GameState.py)
	var T := func(x: int, y: int) -> Vector2: return Vector2(x * 8 - 4, y * 8 - 10)
	moss.set_phase(0, false, 1.0)
	var low := fill(spawn)
	var up_pad := pad("mossback_f1", "moss_f1_up")
	var open_tiles := 0
	for row in md.rows:
		for c in str(row):
			if c in [".", ","]: open_tiles += 1
	check(open_tiles > 1100, "the Rim is wide open (%d open tiles)" % open_tiles)
	check(near(low, T.call(13, 33), 8) and near(low, T.call(54, 36), 8) and near(low, T.call(36, 32), 8), "ridges down: the whole south side is open")
	for spot in [Vector2i(31, 10), Vector2i(33, 25), Vector2i(60, 10), Vector2i(6, 45), Vector2i(7, 3)]:
		check(not near(low, T.call(spot.x, spot.y), 10), "ridges down: (%d,%d) out of reach" % [spot.x, spot.y])
	check(not near(low, w._pad_rect_px(up_pad).get_center() - Vector2(8, 13), 16), "ridges down: no way up")
	moss.set_phase(0, true, 1.0)
	check(not near(fill(spawn), T.call(33, 25), 8), "an ordinary breath leaves the spiral sunk")
	moss.set_phase(3, true, 1.0)
	var high := fill(spawn)
	check(not near(high, T.call(60, 10), 10), "even the long breath cannot reach the lookout without the raft")
	for spot in [Vector2i(31, 10), Vector2i(33, 25), Vector2i(6, 45), Vector2i(7, 3), Vector2i(50, 10)]:
		check(near(high, T.call(spot.x, spot.y), 10), "ridges up: (%d,%d) reachable" % [spot.x, spot.y])
	check(near(high, w._pad_rect_px(up_pad).get_center() - Vector2(8, 13), 10), "ridges up: the climb to F2")
	# The secret nest: only the walk-through thicket ('q') leads in.
	var walls_ok := true
	for y in range(1, 6):
		for x in range(2, 11):
			if str(md.rows[y])[x] in [".", ","]:
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var n := str(md.rows[y + d.y])[x + d.x]
					if not n in [".", ",", "T", "q"]: walls_ok = false
	var q_count := 0
	for row in md.rows: q_count += str(row).count("q")
	check(walls_ok and q_count == 6 and not moss.is_solid("q") and moss.is_solid("T"), "the nest is behind a walk-through thicket")
	# Timing: the west ridge and the Sunning Rock ridge fit an ordinary breath; the spiral needs the held breath.
	var px_s: float = w.WALK_SPEED
	var r1 := path_steps(T.call(9, 30), Rect2(9 * 8, 20 * 8 + 7, 16, 1), false) * 4.0 / px_s
	var r3 := path_steps(T.call(7, 39), Rect2(6 * 8, 43 * 8 + 7, 24, 1), false) * 4.0 / px_s
	check(r1 > 0.0 and r1 < normal - 1.0 and r3 > 0.0 and r3 < normal - 1.0, "short ridges cross in one breath (%.2f s, %.2f s of %.2f)" % [r1, r3, normal])
	var islet := Rect2(30 * 8, 25 * 8, 48, 16)
	var r2_fast := path_steps(T.call(42, 33), islet, true) * 4.0 / px_s
	var r2_slow := path_steps(T.call(42, 33), islet, false) * 4.0 / px_s
	check(r2_slow > 0.0 and r2_slow * 2.0 < held - 1.0, "the spiral fits the held breath there and back (2 x %.2f s < %.2f)" % [r2_slow, held])
	print("MOSS_TIMING f1 west=%.2f sunning=%.2f spiral=%.2f..%.2f (normal %.2f, held %.2f)" % [r1, r3, r2_fast, r2_slow, normal, held])
	# Falling: stand on a ridge as it sinks, land back on the near bank, no damage.
	var hp_before := GameState.hp
	moss.set_phase(0, true, MOSS.IN - 0.1)
	at_tile(9, 24)
	check(w.can_stand(GameState.px, GameState.py), "standing on the west ridge while it is up")
	check(tick_until(func(): return GameState.py > 28 * 8, 1.0), "the ridge sinks and you tumble")
	check(w.can_stand(GameState.px, GameState.py) and GameState.hp == hp_before, "back on the south bank, unhurt")
	check(moss.toast.contains("moss"), "a fall message")
	at_tile(27, 22)
	moss.set_phase(1, true, MOSS.IN - 0.05)
	tick_until(func(): return GameState.py > 32 * 8, 1.0)
	check(w.can_stand(GameState.px, GameState.py) and Vector2(GameState.px, GameState.py).distance_to(T.call(41, 32)) < 4, "falling off the spiral lands by its start")
	# The Exhale Express: the gust carries the raft up the gust channel to the east lookout.
	var raft: Dictionary = md.rafts[0]
	GameState.px = trect(raft.rect).get_center().x - 8
	GameState.py = trect(raft.rect).get_center().y - 13
	moss.puff_time = MOSS.PUFF - 0.02
	check(tick_until(func(): return not moss.ride.is_empty(), 0.2) and moss.ride.kind == "raft", "the gust launches the raft")
	check(tick_until(func(): return moss.ride.is_empty(), 4.0), "the raft arrives")
	check(w.can_stand(GameState.px, GameState.py) and GameState.py < 14 * 8, "the raft lands at the lookout")
	check(near(fill(Vector2(GameState.px, GameState.py)), T.call(60, 10), 10), "the lookout chest is reachable")
	raft = md.rafts[1]
	GameState.px = trect(raft.rect).get_center().x - 8
	GameState.py = trect(raft.rect).get_center().y - 13
	moss.puff_time = MOSS.PUFF - 0.02
	check(tick_until(func(): return not moss.ride.is_empty(), 0.2) and tick_until(func(): return moss.ride.is_empty(), 4.0), "the return raft rides")
	moss.set_phase(0, false, 1.0)
	check(w.can_stand(GameState.px, GameState.py) and near(fill(Vector2(GameState.px, GameState.py)), spawn, 8), "the return raft lands in the east meadow")
	# Every chest, foe and sign stands on open moss; chest ids are unique.
	for mid in ["mossback_f1", "mossback_f2"]:
		var m: Dictionary = DataStore.get_map(mid)
		for e in m.chests + m.foes + m.signs:
			check(str(m.rows[int(e.tile[1])])[int(e.tile[0])] in [".", ",", "_"], "%s %s stands on open ground" % [mid, str(e.get("id", e.get("slot", "")))])
	var ids := {}
	for mid in DataStore.maps:
		for c in DataStore.get_map(mid).get("chests", []):
			ids[int(c.id)] = int(ids.get(int(c.id), 0)) + 1
	for cid in [9301, 9302, 9303, 9304, 9311, 9312, 9313, 9314]:
		check(ids.get(cid, 0) == 1, "chest id %d is unique" % cid)

	# ---- F2 Canopy Crown ----
	moss.set_phase(0, false, 1.0)
	step_on(up_pad)
	check(GameState.map_id == "mossback_f2" and w.can_stand(GameState.px, GameState.py), "the climb reaches Canopy Crown")
	md = w.map_data
	check(AssetStore.get_v2_tex("mossback/f2-ground.png") != null and AssetStore.get_v2_tex("mossback/f2-ground.png").get_size() == Vector2(md.width * 16, md.height * 16), "F2 painted ground matches the map")
	var start := Vector2(GameState.px, GameState.py)
	var down := pad("mossback_f2", "moss_f2_down")
	var shut := fill(start)
	check(near(shut, w._pad_rect_px(down).get_center() - Vector2(8, 13), 10), "F2 ladder back down reachable")
	for spot in [Vector2i(31, 28), Vector2i(34, 9), Vector2i(48, 8), Vector2i(43, 44), Vector2i(59, 36), Vector2i(7, 8)]:
		check(near(shut, T.call(spot.x, spot.y), 10), "F2 open ground: (%d,%d) reachable even with the ferns shut" % [spot.x, spot.y])
	var glade: Vector2 = T.call(31, 49)
	check(not near(shut, glade, 8), "ferns shut: Moonfern Glade is hidden")
	moss.set_phase(0, true, 1.0)
	check(not near(fill(start), glade, 8), "an ordinary breath leaves the long ferns shut")
	moss.set_phase(3, true, 1.0)
	check(near(fill(start), glade, 8), "ferns open: Moonfern Glade")
	var t_short := path_steps(T.call(10, 18), Rect2(9 * 8, 12 * 8, 24, 1), false) * 4.0 / px_s
	var t_trunk := path_steps(T.call(50, 33), Rect2(55 * 8, 32 * 8, 1, 24), false) * 4.0 / px_s
	check(t_short > 0.0 and t_short < fern_normal - 1.5 and t_trunk > 0.0 and t_trunk < fern_normal - 1.5, "short curtains fit a breath (%.2f s, %.2f s)" % [t_short, t_trunk])
	var glade_rect := Rect2(26 * 8, 48 * 8, 72, 8)
	var t_fast := path_steps(T.call(26, 34), glade_rect, true) * 4.0 / px_s
	var t_slow := path_steps(T.call(26, 34), glade_rect, false) * 4.0 / px_s
	check(t_slow > 0.0 and t_slow * 2.0 < fern_held - 1.0, "the fern tunnel fits the held breath there and back (2 x %.2f s < %.2f)" % [t_slow, fern_held])
	print("MOSS_TIMING f2 curtains=%.2f,%.2f tunnel=%.2f..%.2f (normal %.2f, held %.2f)" % [t_short, t_trunk, t_fast, t_slow, fern_normal, fern_held])
	# Ferns closing on you push you back out where you came in.
	at_tile(26, 34)
	moss.set_phase(3, true, MOSS.HELD - 0.5)
	moss.tick(w, 0.01)
	at_tile(26, 41)
	check(tick_until(func(): return GameState.py < 36 * 8 - 10, 1.5), "closing ferns push you out")
	check(w.can_stand(GameState.px, GameState.py), "pushed back onto moss")
	# The hollow trunk: gust lifts, next gust drops you from a perch.
	var lifts: Array = md.lifts
	moss.set_phase(0, true, 1.0)
	check(near(fill(start), trect(lifts[0].rect).get_center() - Vector2(8, 13), 10), "trunk foot vent reachable")
	var hero_to := func(r: Rect2) -> void:
		GameState.px = r.get_center().x - 8
		GameState.py = r.get_center().y - 13
	hero_to.call(trect(lifts[0].rect))
	moss.puff_time = MOSS.PUFF - 0.02
	check(tick_until(func(): return not moss.ride.is_empty(), 0.2) and tick_until(func(): return moss.ride.is_empty(), 2.0), "vent 1 lifts you")
	check(w._hero_feet_rect().intersects(trect(lifts[0].perch)) and w.can_stand(GameState.px, GameState.py), "on branch 1's perch")
	moss.puff_time = MOSS.PUFF - 0.02
	check(tick_until(func(): return not moss.ride.is_empty(), 0.2) and moss.ride.kind == "drop", "the next gust drops you from the perch")
	tick_until(func(): return moss.ride.is_empty(), 2.0)
	check(w.can_stand(GameState.px, GameState.py) and GameState.py > 31 * 8, "dropped back to the trunk foot")
	for i in 3:
		hero_to.call(trect(lifts[i].rect))
		moss.puff_time = MOSS.PUFF - 0.02
		tick_until(func(): return not moss.ride.is_empty(), 0.2)
		tick_until(func(): return moss.ride.is_empty(), 2.0)
		var branch := fill(Vector2(GameState.px, GameState.py))
		var nxt: Rect2 = trect(lifts[i + 1].rect) if i < 2 else w._pad_rect_px(pad("mossback_f2", "moss_f2_knot"))
		check(near(branch, nxt.get_center() - Vector2(8, 13), 12), "branch %d leads on" % (i + 1))
		if i < 2:
			var walk_t := path_steps(Vector2(GameState.px, GameState.py), nxt, false) * 4.0 / px_s
			check(walk_t >= 0.0 and walk_t < MOSS.PUFF - MOSS.LIFT_TIME - 0.5, "off the perch before the next gust (%.2f s)" % walk_t)
	check(near(fill(Vector2(GameState.px, GameState.py)), T.call(60, 8), 10), "the trunk-top chest")
	step_on(pad("mossback_f2", "moss_f2_knot"))
	check(GameState.map_id == "mossback_f3" and not main.dialogue_box.active, "the knot hole leads down to the Shell Hollows")
	drain()
	check(fits_dialogue("moss_nest"), "dialogue fits: moss_nest")

	# ---- Foes, gear, art ----
	for key in ["elder_mossling", "elder_sprout", "moss_tortlet", "shell_mite"]:
		var e: Dictionary = DataStore.enemies[key]
		check(int(e.hp) >= 60 and int(e.hp) <= 95 and int(e.xp) >= 50 and int(e.behaviour) >= 60, key + " level 18-22 stats")
		check(AssetStore.get_v2_tex("field/%s.png" % key) != null and AssetStore.get_v2_tex("battle/%s.png" % key) != null, key + " art")
	check(AssetStore.get_v2_battle_bg_tex("mossback_f1") == AssetStore.get_v2_tex("battle/mossback-canopy-background.png") and AssetStore.get_v2_tex("battle/mossback-canopy-background.png") != null, "canopy battle background")
	var g32: Dictionary = DataStore.get_gear(32)
	var g33: Dictionary = DataStore.get_gear(33)
	check(g32.name == "Breathleaf Charm" and g32.owner == "Waterys" and g33.name == "Mossbark Buckler" and g33.slot == "shield", "Mossback F1-F2 gear")
	m2_battle()


func m2_battle() -> void:
	GameState.new_game(0, false)
	GameState.lv = 20
	GameState.hp = GameState.max_hp()
	GameState.join_waterys(20)
	GameState.join_gamersnacks(20)
	GameState.map_id = "mossback_f1"
	# Tortlet: shell up on odd turns (a hit does a quarter), Shell Bump on even turns.
	b.begin_battle_group(["moss_tortlet"], 9102, "moss_tortlet")
	var f: Dictionary = b.foes[0]
	b.enemy_turn_pos = 0
	b.b_turn = 1
	b._enemy_act()
	check(f.get("shelled", false) and b.msg1.contains("shell"), "Tortlet hides in its shell")
	check(b.MossBattle.adjust_damage(f, 40) == 10, "a shelled Tortlet takes a quarter")
	b.b_turn = 2
	b._enemy_act()
	check(not f.get("shelled", true) and b.msg1.contains("Shell Bump") and b.MossBattle.adjust_damage(f, 40) == 40, "Tortlet pops out to bump")
	# Elder Mossling soaks up DEF at most twice.
	b.begin_battle_group(["elder_mossling"], 9101, "elder_mossling")
	f = b.foes[0]
	var def0 := int(f.def)
	for t in [1, 4, 7]:
		b.b_turn = t
		b.enemy_turn_pos = 0
		b._enemy_act()
	check(int(f.def) == def0 + 6 and b.msg1.contains("Soggy Slam"), "Elder Mossling soaks twice, then slams")
	# Elder Sprout volleys the whole party on its third turn; Shell Mite drains.
	b.begin_battle_group(["elder_sprout"], 9103, "elder_sprout")
	b.b_turn = 2
	b.enemy_turn_pos = 0
	b._enemy_act()
	check(b.msg1.contains("Thorn Volley"), "Elder Sprout volley")
	b.begin_battle_group(["shell_mite"], 9111, "shell_mite")
	f = b.foes[0]
	f.hp = 20
	b.b_turn = 1
	b.enemy_turn_pos = 0
	b._enemy_act()
	check(b.msg1.contains("Sap Drain") and (int(f.hp) > 20 or b.msg2.contains("dodge")), "Shell Mite drains")



func spawn_px3() -> Vector2:
	var sp: Array = DataStore.get_map("mossback_f3").spawn_px
	return Vector2(float(sp[0]) + 8, float(sp[1]) + 13)


func gate_state(open: bool) -> void:
	w.moss.set_beat(MOSS.DUB + 0.2 if open else 0.0, 0.0)


func m3() -> void:
	var moss = w.moss
	# The heartbeat: lub-dub every 1.6 s, the gates open just after the dub for 0.6 s.
	check(is_equal_approx(MOSS.BEAT_CALM, 1.6) and is_equal_approx(MOSS.BEAT_FAST, 1.0), "heartbeat 1.6 s, racing 1.0 s")
	for sid in ["moss_sign_f3", "moss_sign_drums", "moss_borer_intro", "moss_borer_after", "moss_borer_block", "moss_sign_f4", "moss_sign_seeds", "moss_heart_dark"]:
		check(fits_dialogue(sid), "dialogue fits: " + sid)
	var f3 := DataStore.get_map("mossback_f3")
	var f4 := DataStore.get_map("mossback_f4")
	check(f3.rhythm == "heart" and f4.rhythm == "heart" and f4.tremor == 25.0 and f3.mossback_floor == 2 and f4.mossback_floor == 3, "F3 and F4 beat with the heart; F4 trembles every 25 s")
	for n in [3, 4]:
		var g := AssetStore.get_v2_tex("mossback/f%d-ground.png" % n)
		check(g != null and g.get_size() == Vector2(1152, 896), "painted ground for F%d" % n)
	for t in ["membrane", "drum", "valve", "seed", "coldvent", "pit", "ice", "rootdoor", "seedtree"]:
		check(AssetStore.get_v2_tex("mossback/%s.png" % t) != null, "prop art: " + t)
	check(AssetStore.get_v2_battle_bg_tex("mossback_f3") != null and AssetStore.get_v2_battle_bg_tex("mossback_f3") != AssetStore.get_v2_battle_bg_tex("mossback_f1"), "heart battle background")
	for k in ["sap_slime", "sap_droplet", "cold_spike_drone", "heart_crawler", "shell_borer"]:
		check(not DataStore.get_enemy(k).is_empty() and AssetStore.get_v2_battle_foe_frame(k) != null, "foe and art: " + k)
	var names := {34: ["Sapglass Rod", "Waterys"], 35: ["Borer's Gear", "hero"], 36: ["Scute Mail", "Gamersnacks"], 37: ["Heartwood Blade", "hero"]}
	for gid in names:
		var g: Dictionary = DataStore.get_gear(gid)
		check(g.name == names[gid][0] and g.owner == names[gid][1], "gear %d %s" % [gid, names[gid][0]])
	# --- F3: the Shell Hollows ---
	GameState.flags.erase("MOSS_DRUMS")
	GameState.flags.erase("MOSS_BORER")
	GameState.flags["MOSS_OPEN"] = true
	GameState.flags["MOSS_INSIDE"] = true
	main.enter_world("mossback_f3", Vector2(f3.spawn_px[0], f3.spawn_px[1]))
	drain()
	check(GameState.map_id == "mossback_f3" and moss.heart_floor, "in the Shell Hollows")
	check(w._fog != null and w._explored_at(spawn_px3()) and not w._explored_at(Vector2(66 * 8, 44 * 8)), "minimap fog: the arrival is explored, the den is not")
	gate_state(false)
	check(moss.is_solid("M") and not moss.gates_open(), "gates shut on the lub")
	gate_state(true)
	check(not moss.is_solid("M"), "gates open after the dub")
	moss.set_beat(MOSS.DUB + MOSS.GATE_OPEN + 0.05)
	check(moss.is_solid("M"), "and shut again before the next beat")
	moss.set_beat(MOSS.DUB + 0.2, 1.5)
	check(moss.racing() and moss.is_solid("M") and is_equal_approx(moss.beat_period(), 1.0), "racing heart: fast beats, gates stay shut")
	# Foes close by make it race; standing still calms it.
	var spawn := Vector2(f3.spawn_px[0], f3.spawn_px[1])
	var foe0: Vector2 = w._foe_patrol_pos(f3.foes[0])
	GameState.px = foe0.x + 40
	GameState.py = foe0.y
	moss.set_beat(0.0, 0.0)
	check(tick_until(func(): return moss.racing(), 1.5), "a foe nearby makes the heart race")
	GameState.px = spawn.x
	GameState.py = spawn.y
	check(tick_until(func(): return not moss.racing() and moss.heat == 0.0, 2.5), "standing still calms it")
	# Reachability with every gate shut, the membrane sealed.
	var T := func(x: int, y: int) -> Vector2: return Vector2(x * 8 - 4, y * 8 - 10)
	gate_state(false)
	var shut := fill(spawn)
	check(near(shut, T.call(15, 7), 12), "save crystal by the arrival")
	check(near(shut, T.call(8, 47), 12) and near(shut, T.call(45, 43), 12), "the Sap Pools and the Drum Hollow, the long way round")
	check(near(shut, T.call(27, 7), 12), "the secret root curtain to the Lantern Nook")
	check(not near(shut, T.call(59, 7), 24), "the Amber Window needs the gates")
	check(not near(shut, T.call(59, 45), 12) and not near(shut, T.call(66, 43), 16), "the den is sealed")
	gate_state(true)
	var open := fill(spawn)
	check(near(open, T.call(59, 8), 12), "the Amber Window through two gates")
	# Each gate: from the pocket above to the pocket below fits in one open window.
	var worst := 0.0
	for gy in [29, 35, 38]:
		gate_state(true)
		var t := path_steps(T.call(53, gy - 1), Rect2(52 * 8, (gy + 1) * 8, 24, 8), false) * 4.0 / 112.0
		worst = maxf(worst, t)
	check(worst > 0.0 and worst < MOSS.GATE_OPEN, "each Pulse Gate crossing fits the open window")
	print("MOSS_TIMING F3 gate crossing %.2f s (window %.2f s)" % [worst, MOSS.GATE_OPEN])
	# A gate closing on you nudges you back, no damage.
	at_tile(53, 28)
	gate_state(true)
	moss.tick(w, 0.01)
	at_tile(53, 29)
	moss.set_beat(MOSS.DUB + MOSS.GATE_OPEN + 0.01)
	var hp0 := GameState.hp
	moss.tick(w, 0.01)
	check(w.can_stand(GameState.px, GameState.py) and GameState.hp == hp0 and not w._hero_feet_rect().intersects(Rect2(52 * 8, 29 * 8, 24, 8)), "a closing gate nudges you back")
	# Echo Drums: three different drums on three beats in a row.
	var drums: Array = f3.drums
	var hit := func(i: int, beat: int, bt: float) -> void:
		at_tile(int(drums[i][0]), int(drums[i][1]) + 1)
		moss.beats = beat
		moss.beat_t = bt
		w.try_interact()
	hit.call(0, 10, 0.05)
	check(moss.drum_hits.size() == 1 and moss.drum_lit(0), "drum 1 on the beat")
	hit.call(1, 11, 0.7)
	check(moss.drum_hits.is_empty() and "off the beat" in moss.toast, "off the beat: start over")
	hit.call(0, 12, 0.1)
	hit.call(0, 13, 0.1)
	check(moss.drum_hits.size() == 1, "the same drum twice starts over")
	moss.beats = 15
	moss._on_beat(w)
	check(moss.drum_hits.is_empty(), "a missed beat lets the drums fall silent")
	hit.call(2, 19, 0.2)
	hit.call(0, 19, 1.5)
	check(moss.drum_hits.size() == 2, "a strike just before the lub counts for that beat")
	hit.call(1, 21, 0.25)
	check(GameState.flags.has("MOSS_DRUMS") and not moss.is_solid("W"), "three beats in a row open the sealed membrane")
	gate_state(false)
	var after := fill(spawn)
	check(near(after, T.call(59, 45), 12) and near(after, T.call(66, 43), 20), "the den and the Sapglass Rod chest")
	# The Shell Borer Mk II: intro, a boss fight, the Borer's Gear, the way down.
	step_on(pad("mossback_f3", "moss_f3_down"))
	check(GameState.map_id == "mossback_f3" and main.dialogue_box.active and "drill" in main.dialogue_box._full_text.to_lower(), "the drill blocks the way down")
	drain()
	at_tile(66, 44)
	w.run_cool = 0
	w.check_world_events()
	check(main.dialogue_box.active and "machine" in main.dialogue_box._full_text, "the Borer's intro")
	drain()
	check(b.foes.size() >= 1 and str(b.foes[0].key) == "shell_borer" and main._active_boss_def.get("id", "") == "borer", "the Borer fight starts")
	main._on_battle_ended("win", 254)
	check(GameState.flags.has("MOSS_BORER") and main.dialogue_box.active, "Borer down, the after scene")
	drain()
	check(GameState.gear_owned.has(35), "got the Borer's Gear")
	step_on(pad("mossback_f3", "moss_f3_down"))
	check(GameState.map_id == "mossback_f4", "down to the Heartwood")
	m3_battle()
	m3_f4()


func m3_battle() -> void:
	GameState.map_id = "mossback_f3"
	GameState.hp = GameState.max_hp()
	b.begin_battle_group(["shell_borer"], 254, "borer")
	var f: Dictionary = b.foes[0]
	var seq: Array = []
	var shudder := false
	for t in 4:
		b.b_turn = t + 1
		b.enemy_turn_pos = 0
		b._enemy_act()
		seq.append(b.msg1)
		if "DRILL" in b.msg1:
			shudder = "shudders" in b.msg2
	check("spins up" in seq[0] and "DRILL" in seq[1] and "Coolant" in seq[2] and "spins up" in seq[3], "Borer: spin up, drill, coolant, again (%s)" % str(seq))
	check(shudder, "the drill makes the giant's breath shudder")
	f.hp = int(f.max_hp) / 2 - 1
	b.enemy_turn_pos = 0
	b._enemy_act()
	check("DRILL" in b.msg1, "a spun-up drill still fires")
	b.enemy_turn_pos = 0
	b._enemy_act()
	check("Call Drone" in b.msg1 and b.foes.size() == 2 and str(b.foes[1].key) == "cold_spike_drone", "at half HP it calls a Cold Spike Drone")
	b.begin_battle_group(["sap_slime"], 9121, "sap_slime")
	f = b.foes[0]
	b.enemy_turn_pos = 0
	b._enemy_act()
	check("Sticky Splash" in b.msg1, "Sap Slime splashes")
	f.hp = 20
	b.enemy_turn_pos = 0
	b._enemy_act()
	check("splits" in b.msg1 and b.foes.size() == 2 and str(b.foes[1].key) == "sap_droplet", "Sap Slime splits once")
	b.enemy_turn_pos = 0
	b._enemy_act()
	check("Sticky Splash" in b.msg1, "and only once")
	b.begin_battle_group(["cold_spike_drone"], 9122, "cold_spike_drone")
	b.b_turn = 2
	b.enemy_turn_pos = 0
	b._enemy_act()
	check("Frost Hum" in b.msg1, "Cold Spike Drone hums at everyone")
	b.b_turn = 3
	b.enemy_turn_pos = 0
	b._enemy_act()
	check("Ice Drill" in b.msg1, "and drills one")


func m3_f4() -> void:
	var moss = w.moss
	var f4 := DataStore.get_map("mossback_f4")
	for k in ["MOSS_ROOTDOOR", "MOSS_VALVE_1", "MOSS_VALVE_2", "MOSS_VALVE_3", "MOSS_VENT_A", "MOSS_VENT_B", "MOSS_PIT", "MOSS_SEED_0", "MOSS_SEED_1", "MOSS_SEED_2"]:
		GameState.flags.erase(k)
	main.enter_world("mossback_f4", Vector2(f4.spawn_px[0], f4.spawn_px[1]))
	drain()
	check(GameState.map_id == "mossback_f4" and moss.heart_floor and moss.seeds.size() == 3, "in the Heartwood, three seeds on the slope")
	var spawn := Vector2(f4.spawn_px[0], f4.spawn_px[1])
	var T := func(x: int, y: int) -> Vector2: return Vector2(x * 8 - 4, y * 8 - 10)
	var reach := fill(spawn)
	check(near(reach, T.call(14, 44), 12) and near(reach, T.call(3, 47), 12), "the South Hall's Scute Mail and the secret Hollow Root")
	check(near(reach, T.call(47, 30), 12) and near(reach, T.call(63, 28), 12), "the seed slope from the chambers")
	check(not near(reach, T.call(59, 8), 20), "the Heart Vein Gallery is behind the root door")
	check(not near(reach, T.call(54, 49), 12), "the stair room is across the pit")
	# The four chambers: wrong flaps send the sap round short or in circles.
	var steps := func(n: int) -> void:
		for i in n:
			moss.sap_step(w)
	moss.sap = ""
	steps.call(8)
	check(not GameState.flags.has("MOSS_ROOTDOOR"), "the sap is too thin the short way (RA, LA)")
	var valves: Array = f4.pump.valves
	at_tile(int(valves[0].tile[0]) - 1, int(valves[0].tile[1]))
	w.try_interact()
	check(moss.valve_state(0) == 1 and moss.valve_target(w, 0) == "RV", "turning the first flap sends it down")
	moss.sap = ""
	var seen := {}
	for i in 12:
		moss.sap_step(w)
		seen[moss.sap] = true
	check(not GameState.flags.has("MOSS_ROOTDOOR") and seen.keys().size() == 2, "round in circles (RA, RV)")
	at_tile(int(valves[1].tile[0]) - 1, int(valves[1].tile[1]))
	w.try_interact()
	moss.sap = ""
	steps.call(5)
	check(GameState.flags.has("MOSS_ROOTDOOR") and not moss.is_solid("R"), "through all four chambers: the root door opens")
	check(near(fill(spawn), T.call(59, 8), 12), "the Heartwood Blade chest behind the root door")
	# Seeds and tremors.
	moss.tremor_t = 23.95
	moss.tick(w, 0.1)
	check(moss.tremor_warned and moss.shake > 0.0, "a rumble a second before the tremor")
	at_tile(30, 10)
	check(tick_until(func(): return moss.tremor_t < 1.0, 1.2), "the tremor")
	var at := func(i: int) -> Vector2i: return moss.seeds[i].at
	check(at.call(0) == Vector2i(47, 45) and at.call(1) == Vector2i(54, 45) and at.call(2) == Vector2i(60, 45), "every seed rolls down until something stops it")
	check(moss.is_solid_at(47, 45, "."), "a seed blocks the way")
	for i in 3:
		var c: Vector2i = at.call(i)
		at_tile(c.x - 1, c.y)
		moss.push_cool = 0.0
		check(moss.try_push(w, c, Vector2i(1, 0)), "push seed %d east" % i)
	# One seed waits under the hero: it stops above you.
	at_tile(61, 46)
	moss.tremor(w)
	check(GameState.flags.has("MOSS_VENT_A") and GameState.flags.has("MOSS_PIT") and moss.seeds.size() == 1 and at.call(0) == Vector2i(61, 45), "two seeds drop in; the third stops above you")
	at_tile(30, 10)
	moss.tremor(w)
	check(GameState.flags.has("MOSS_VENT_B") and moss.ice_melted() and moss.seeds.is_empty() and not moss.is_solid("I"), "both vents plugged: the ice melts")
	check(not moss.is_solid_at(55, 47, "p") and moss.is_solid_at(55, 47, "p") == false, "the pit is a bridge")
	reach = fill(spawn)
	check(near(reach, w._pad_rect_px(pad("mossback_f4", "moss_f4_down")).get_center() - Vector2(8, 13), 10) and near(reach, T.call(47, 49), 12), "the way down and the stair-room chest")
	at_tile(62, 27)
	w.try_interact()
	check(moss.seeds.is_empty() and "home" in moss.toast, "the seed tree: all seeds placed")
	GameState.flags.erase("MOSS_SEED_1")
	moss.reset_seeds(w, true)
	check(moss.seeds.size() == 1 and moss.seeds[0].at == Vector2i(54, 28), "the seed tree gives back an unused seed")
	step_on(pad("mossback_f4", "moss_f4_down"))
	check(GameState.map_id == "mossback_f5" and w.can_stand(GameState.px, GameState.py), "down into the Heart Chamber")
	drain()
	step_on(pad("mossback_f5", "moss_f5_up"))
	check(GameState.map_id == "mossback_f4" and w.can_stand(GameState.px, GameState.py), "and back up to the Heartwood, clear of the ice")
	drain()
	step_on(pad("mossback_f4", "moss_f4_up"))
	check(GameState.map_id == "mossback_f3" and w.can_stand(GameState.px, GameState.py), "back up to the Shell Hollows")


func feet_tile() -> Vector2i:
	return Vector2i(w.feet_tile_x(), w.feet_tile_y())


func m4() -> void:
	var moss = w.moss
	var f5 := DataStore.get_map("mossback_f5")
	for sid in ["moss_sign_f5", "moss_sign_ribs", "moss_giant_intro", "moss_giant_after", "hub_sign_awake"]:
		check(fits_dialogue(sid), "dialogue fits: " + sid)
	for k in ["old_mossback", "cold_spike"]:
		check(AssetStore.get_v2_tex("battle/%s.png" % k) != null, k + " battle art")
	for k in ["heart", "heart-spikes", "rib", "rib-pivot", "f5-ground"]:
		check(AssetStore.get_v2_tex("mossback/%s.png" % k) != null, k + " art")
	check(str(DataStore.get_enemy("old_mossback").name).length() <= 15 and str(DataStore.get_enemy("cold_spike").name).length() <= 15, "boss names fit the battle panel")
	main.enter_world("mossback_f5", Vector2(f5.spawn_px[0], f5.spawn_px[1]))
	drain()
	check(GameState.map_id == "mossback_f5" and moss.heart_floor and moss.ribs.size() == 3 and not moss.has_gates, "in the Heart Chamber: three ribs, no gates")
	var spawn := Vector2(f5.spawn_px[0], f5.spawn_px[1])
	var T := func(x: int, y: int) -> Vector2: return Vector2(x * 8 - 4, y * 8 - 10)
	var reach := fill(spawn)
	check(near(reach, T.call(20, 10), 8) and near(reach, T.call(20, 19), 8), "two lanes through the Long Hall, round the spine")
	check(near(reach, T.call(16, 7), 8) and near(reach, T.call(26, 24), 8), "alcoves north and south")
	check(near(reach, T.call(32, 29), 10) and near(reach, T.call(37, 30), 10), "the side room: the Giant's Scute and a cache")
	check(not near(reach, T.call(61, 10), 16) and not near(reach, T.call(66, 22), 16), "the chasm keeps you from the heart until the ribs swing")
	check(moss.is_solid("H") and moss.is_solid("~") and not moss.is_solid("x") and not moss.is_solid("a") and not moss.is_solid("P"), "heart and chasm solid; hall, alcoves and pivots walkable")
	# Tremors speed up toward the heart.
	at_tile(6, 16)
	var e1: float = moss.tremor_every(w)
	at_tile(30, 10)
	var e2: float = moss.tremor_every(w)
	at_tile(39, 14)
	var e3: float = moss.tremor_every(w)
	check(e1 == 20.0 and e2 == 12.0 and e3 == 6.0, "tremors every 20 s, 12 s, 6 s (%s %s %s)" % [e1, e2, e3])
	# Bark falls on the shadow marks.
	GameState.heal_all()
	var hp0 := GameState.member_hp(GameState.active_party_ids()[0])
	at_tile(16, 7)
	moss.tick(w, 1.0 / 60.0)
	moss.tremor(w)
	check(feet_tile() == Vector2i(16, 7) and GameState.member_hp(GameState.active_party_ids()[0]) == hp0, "safe in an alcove")
	at_tile(20, 10)
	moss.tick(w, 1.0 / 60.0)
	moss.tremor(w)
	check(feet_tile() == Vector2i(16, 7) and "Bark" in moss.toast, "caught on the marks: bark knocks you back to the alcove")
	var low := GameState.member_hp(GameState.active_party_ids()[0])
	check(low < hp0 and low > 0, "it stings, but never the last HP (%d -> %d)" % [hp0, low])
	for i in 30:
		at_tile(20, 10)
		moss.tick(w, 1.0 / 60.0)
		moss.tremor(w)
	var alive := true
	for mid in GameState.active_party_ids():
		alive = alive and GameState.member_hp(mid) >= 1
	check(alive, "bark never knocks anyone out")
	GameState.heal_all()
	# The rib bridges: ride each one round. Ribs reset on entry.
	main.enter_world("mossback_f5", spawn)
	drain()
	check(not moss.is_solid_at(41, 14, "~") and moss.is_solid_at(43, 17, "~"), "rib 1 starts pointing west, at the bank")
	at_tile(41, 14)
	moss.tick(w, 1.0 / 60.0)
	moss.tremor(w)
	check(feet_tile() == Vector2i(43, 17) and w.can_stand(GameState.px, GameState.py) and "swings" in moss.toast, "a tremor swings rib 1 south and carries you")
	var a_reach := fill(Vector2(GameState.px, GameState.py))
	check(near(a_reach, T.call(43, 20), 8) and near(a_reach, T.call(47, 19), 8), "onto island A; rib 2 now points at it")
	at_tile(47, 19)
	moss.tremor(w)
	check(feet_tile() == Vector2i(49, 22), "rib 2 swings you south")
	var b_reach := fill(Vector2(GameState.px, GameState.py))
	check(near(b_reach, T.call(49, 25), 8) and near(b_reach, T.call(53, 24), 8), "onto island B; rib 3 points at it after two tremors")
	at_tile(53, 24)
	moss.tremor(w)
	check(feet_tile() == Vector2i(55, 27), "rib 3 swings south...")
	moss.tremor(w)
	check(feet_tile() == Vector2i(58, 24), "...and east: the last rib takes two tremors")
	var e_reach := fill(T.call(59, 24) + Vector2(0, 4))
	check(near(e_reach, T.call(60, 10), 12) and near(e_reach, T.call(64, 24), 12) and near(e_reach, T.call(62, 18), 8), "across: the save crystal and the heart")
	# Step off an arm as it swings away: you land on solid ground, not in the chasm.
	at_tile(57, 24)
	moss.tremor(w)
	check(w.can_stand(GameState.px, GameState.py), "never left standing over the chasm")
	# Old Mossback.
	at_tile(60, 21)
	w.run_cool = 0
	w.check_world_events()
	check(main.dialogue_box.active and "heart" in main.dialogue_box._full_text.to_lower(), "the heart chamber intro")
	drain()
	check(b.foes.size() >= 1 and str(b.foes[0].key) == "old_mossback" and main._active_boss_def.get("id", "") == "giant", "the fight with Old Mossback starts")
	main._on_battle_ended("win", 254)
	check(GameState.flags.has("MOSS_GIANT") and main.dialogue_box.active, "the giant wakes: the after scene")
	var said := ""
	for i in 40:
		if not main.dialogue_box.active: break
		said += " " + main.dialogue_box._full_text
		main.dialogue_box.advance()
	check("I am the island" in said and "long, slow breath" in said and "Learned Shell Ward" in said, "the full reveal: the island is the turtle")
	check(GameState.map_id == "ow_present" and w.can_stand(GameState.px, GameState.py) and not w.paused, "back up into the light, on the overworld")
	check(not w._pad_rect_px(pad("ow_present", "ow_mossback")).intersects(w._hero_feet_rect()), "landing beside the Mossback pad, not on it")
	check(GameState.flags.has("SHELL_WARD"), "Shell Ward learned")
	var all_ward := true
	for mid in GameState.active_party_ids():
		all_ward = all_ward and MOSS_SKILL_WARD in GameState.member_learned_skills(mid)
	check(all_ward, "the whole party has Shell Ward")
	var dests: Array = main.travel_menu.dests()
	check(dests.size() == 6 and dests[4].id == "mossback_f1" and dests[4].label == "Mossback Woods (North-East)" and dests[5].id == "", "a Mossback Woods waystone in the travel menu")
	main.travel_menu.open_travel()
	main.travel_menu.sel = 4
	main.travel_menu.confirm_selection()
	check(GameState.map_id == "mossback_f1" and w.can_stand(GameState.px, GameState.py), "the waystone goes to Mossback Woods")
	var sign_d: Dictionary = DataStore.get_map("town_a").signs[0]
	check(sign_d.after_flag == "MOSS_GIANT" and sign_d.after_scene == "hub_sign_awake", "the Turtle Town sign gets a second look")
	m4_battle()


const MOSS_SKILL_WARD := 33


func m4_battle() -> void:
	GameState.map_id = "mossback_f5"
	GameState.heal_all()
	b.begin_battle_group(["old_mossback"], 254, "giant")
	var f: Dictionary = b.foes[0]
	b.actor_mid = b.party_ids[0]
	check(int(f.hp) == 900 and int(f.atk) == 26, "Old Mossback: 900 HP, ATK 26")
	var seq: Array = []
	for t in 4:
		b.b_turn = t + 1
		b.enemy_turn_pos = 0
		b._enemy_act()
		seq.append(b.msg1)
	check("deep breath" in seq[0] and "Sleepy Gust" in seq[1] and "Snore" in seq[2] and "deep breath" in seq[3], "Dreaming: Deep Breath, Sleepy Gust, Snore (%s)" % str(seq))
	b._damage_foe(0, 999, false)
	check(int(f.hp) == 540, "phase 1 holds at 60 %% (%d)" % int(f.hp))
	b.enemy_turn_pos = 0
	b._enemy_act()
	check("races" in b.msg1 and b.foes.size() == 3 and str(b.foes[1].key) == "cold_spike" and str(b.foes[2].key) == "cold_spike" and int(b.foes[1].hp) == 120, "Heart Racing: two Cold Spikes")
	var before := int(f.hp)
	b._damage_foe(0, 40, false)
	var shell_cut := before - int(f.hp)
	b.enemy_turn_pos = 0
	b._enemy_act()
	check("Shell Up" in b.msg1 and "1/3" in b.msg2, "hit the giant: Shell Up, heartbeat 1/3 (%s)" % b.msg2)
	var spike: Dictionary = b.foes[1]
	var sp0 := int(spike.hp)
	b._damage_foe(1, 40, false)
	check(sp0 - int(spike.hp) > shell_cut * 2, "the spikes take full hits, the shelled giant a quarter (%d vs %d)" % [sp0 - int(spike.hp), shell_cut])
	check(MOSS_BATTLE.adjust_damage({"key": "cold_spike"}, 10, "light") == 20 and str(DataStore.get_enemy("cold_spike").weak_to) == "fire", "fire and light hit the spikes double")
	b.enemy_turn_pos = 0
	b._enemy_act()
	check("2/3" in b.msg1, "heartbeat 2/3")
	b.enemy_turn_pos = 0
	b._enemy_act()
	check("HEARTQUAKE" in b.msg1 and int(f.meter) == 0, "at 3/3: Heartquake, and the beat resets")
	f.hp = 230
	b._damage_foe(0, 999, false)
	check(int(f.hp) == 225, "he cannot drop below 25 %% while the spikes last (%d)" % int(f.hp))
	b.foes[1].hp = 0
	b.foes[2].hp = 0
	b.enemy_turn_pos = 0
	b._enemy_act()
	check("eyes open" in b.msg1 and int(f.mp) == 3 and not f.get("shelled", false), "Waking: the spikes are gone, his eyes open")
	var iid := -1
	for k in DataStore.items:
		if int(DataStore.items[k].get("kind", 0)) == 1:
			iid = int(k)
			break
	GameState.give_item(iid, 3)
	b._begin_target("ally", b.ITEM_CODE, iid)
	check(MOSS_BATTLE.GIANT in b.target_ids and b.target_ids.size() == b.party_ids.size() + 1, "a heal can target the giant")
	b.target_sel = b.target_ids.find(MOSS_BATTLE.GIANT)
	check(bool(b.get_active_target_info().active) and int(b.get_active_target_info().slot_index) == 0, "the arrow points at the giant")
	var gh := int(f.hp)
	b._execute_item(iid, MOSS_BATTLE.GIANT)
	check(int(f.hp) > gh and int(f.calm) == 1 and "calms (1/3)" in b.msg2, "healing him calms him (%s)" % b.msg2)
	b.enemy_turn_pos = 0
	b._enemy_act()
	check("softly" in b.msg1 and "longest breath" in b.msg2, "a heal skips his next tremor; Last Yawn is announced 2 turns ahead")
	b.enemy_turn_pos = 0
	b._enemy_act()
	check("Waking Tremor" in b.msg1 and "Guard" in b.msg2, "Waking Tremor, Last Yawn next turn")
	b.enemy_turn_pos = 0
	b._enemy_act()
	check("LAST YAWN" in b.msg1, "Last Yawn")
	b.bstate = "menu"
	b._heal_hp(MOSS_BATTLE.GIANT, 10)
	b._heal_hp(MOSS_BATTLE.GIANT, 10)
	check(int(f.hp) == 0 and f.get("calmed", false) and b._all_foes_dead(), "three heals and he wakes up calm: the fight is won")
	# Phase 1-2: no heals on the giant.
	b.begin_battle_group(["old_mossback"], 254, "giant")
	b.actor_mid = b.party_ids[0]
	b._begin_target("ally", b.ITEM_CODE, iid)
	check(MOSS_BATTLE.GIANT not in b.target_ids, "no healing the giant while he sleeps")
	# Shell Ward.
	var ward := GameState.skill_for_member(b.actor_mid, MOSS_SKILL_WARD)
	b.ultimate_protection = 0.0
	b.ultimate_protection_rounds = 0
	b._execute_skill(ward, -1)
	check(is_equal_approx(b.ultimate_protection, 0.35) and b.ultimate_protection_rounds == 2 and "2 rounds" in b.msg2, "Shell Ward: -35 %% damage for 2 rounds (%s)" % b.msg2)


const MOSS_BATTLE := preload("res://scripts/mossback_battle.gd")
