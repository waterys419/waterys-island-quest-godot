extends Node
## Bug-hunt tour of the reworked dungeons (King Bat's Grotto, Tortuga Temple, Frostcopper Mine, Shellstone
## Ruins) and Mossback Woods F1-F5. With every flag the map mentions set (all gates, doors and puzzles open)
## and every rhythm state tried (breath phases, heart gates, rib turns, rides), it walks the game's own
## collision (WorldView.can_stand, 4 px grid) and checks:
##  - landings: the spawn and every pad that leads here put you on standable ground joined to the spawn
##  - reach: every pad, chest, NPC, sign and boss can be reached / used from there
##  - foes: no patrol frame puts a foe's feet inside a wall
##  - fog: every reachable tile shows on the minimap once visited
##  - text: floor banners, signs and scenes, chest finds fit their boxes
## Prints TOUR_ISSUE lines and DUNGEON_TOUR maps=N issues=M.
const MOSS := preload("res://scripts/mossback.gd")
const MAPS := ["cave_d", "cave_d_b2", "cave_d_b3", "cave_d_b4", "shrine_f", "shrine_f_b2", "shrine_f_b3", "shrine_f_b4",
	"mine_e", "mine_b2", "mine_b3", "mine_depths", "ruins_c",
	"mossback_f1", "mossback_f2", "mossback_f3", "mossback_f4", "mossback_f5"]
const STEP := 4
var issues := 0
var main
var w


func issue(map_id: String, kind: String, detail: String) -> void:
	issues += 1
	print("TOUR_ISSUE ", map_id, " ", kind, " ", detail)


func _ready() -> void:
	call_deferred("run")


func flags_in(v, out: Dictionary) -> void:
	if v is Dictionary:
		for k in v:
			var x = v[k]
			if x is String and ("flag" in str(k) or str(k) == "when") and not x.is_empty():
				var f: String = x.trim_prefix("flag:")
				if f == f.to_upper() and not "=" in f:
					out[f] = true
			flags_in(x, out)
	elif v is Array:
		for x in v:
			flags_in(x, out)


## The rhythm states a floor can be in. Each callable puts the world in one state.
func states(m: Dictionary) -> Array:
	var out: Array = [func() -> void: pass]
	var moss = w.moss
	var rhythm := str(m.get("rhythm", ""))
	if rhythm == "breath":
		out = []
		for b in 4:
			for inhale in [true, false]:
				for t in [0.4, 1.5, 2.7]:
					out.append(func() -> void: moss.set_phase(b, inhale, t))
	elif rhythm == "heart":
		out = [func() -> void: moss.set_beat(0.05), func() -> void: moss.set_beat(MOSS.DUB + 0.2)]
		if not moss.ribs.is_empty():
			for k in 4:
				out.append(func() -> void:
					for r in moss.ribs:
						r.dir = k
					moss._index_ribs())
	return out


## The 4 px grid point nearest a real position that the hero can stand on (in some rhythm state).
func snap(m: Dictionary, p: Vector2) -> Vector2i:
	var best := Vector2i(roundi(p.x / STEP) * STEP, roundi(p.y / STEP) * STEP)
	var best_d := INF
	for dy in [-STEP, 0, STEP]:
		for dx in [-STEP, 0, STEP]:
			var c := Vector2i(roundi(p.x / STEP) * STEP + dx, roundi(p.y / STEP) * STEP + dy)
			var d := Vector2(c).distance_to(p)
			if d < best_d and standable_any(m, Vector2(c)):
				best = c
				best_d = d
	return best


func feet_at(p: Vector2) -> Rect2:
	return Rect2(p.x + 4, p.y + 10, 8, 6)


## Every 4 px point the hero can reach from the seeds, through all states and rides.
func closure(m: Dictionary, seeds: Array) -> Dictionary:
	var reach := {}
	var sts := states(m)
	var queue: Array[Vector2i] = []
	for s in seeds:
		var c := snap(m, s)
		reach[c] = true
		queue.append(c)
	var grew := true
	var rides: Array = []
	for r in m.get("rafts", []):
		rides.append([r.rect, r.path[-1]])
	for l in m.get("lifts", []):
		rides.append([l.rect, l.to])
		rides.append([l.perch, l.down])
	for f in m.get("falls", []):
		rides.append([f.rect, f.to])
	while grew:
		grew = false
		for st in sts:
			st.call()
			var frontier: Array[Vector2i] = []
			for k in reach:
				frontier.append(k)
			var head := 0
			while head < frontier.size():
				var c: Vector2i = frontier[head]
				head += 1
				if not w.can_stand(float(c.x), float(c.y)) and not reach.has(c):
					continue
				for d in [Vector2i(STEP, 0), Vector2i(-STEP, 0), Vector2i(0, STEP), Vector2i(0, -STEP)]:
					var n: Vector2i = c + d
					if not reach.has(n) and w.can_stand(float(n.x), float(n.y)) and w.can_stand(float(c.x), float(c.y)):
						reach[n] = true
						frontier.append(n)
						grew = true
		for ride in rides:
			var r := Rect2(float(ride[0][0]) * 8, float(ride[0][1]) * 8, float(ride[0][2]) * 8, float(ride[0][3]) * 8)
			var to := snap(m, Vector2(ride[1][0], ride[1][1]))
			if reach.has(to):
				continue
			for k in reach:
				if feet_at(Vector2(k)).intersects(r):
					reach[to] = true
					grew = true
					break
	return reach


func any_near(reach: Dictionary, test: Callable) -> bool:
	for k in reach:
		if test.call(Vector2(k)):
			return true
	return false


func standable_any(m: Dictionary, p: Vector2) -> bool:
	for st in states(m):
		st.call()
		if w.can_stand(p.x, p.y):
			return true
	return false


func text_fits(map_id: String, scene_id: String) -> void:
	if scene_id.is_empty():
		return
	var boxes: Array = DataStore.get_scene(scene_id)
	if boxes.is_empty():
		issue(map_id, "text", "missing scene " + scene_id)
		return
	var font := UiTheme.get_pixel_font()
	for box in boxes:
		if box.lines.size() > 3:
			issue(map_id, "text", "%s has a %d-line box" % [scene_id, box.lines.size()])
		for line in box.lines:
			var px := font.get_string_size(str(line), HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
			if px > 300:
				issue(map_id, "text", "%s line too wide (%d px): %s" % [scene_id, px, line])


func run() -> void:
	AudioManager._headless = true
	GameState.save_path = "user://test_dungeon_tour_%d.json" % Time.get_ticks_usec()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	w = main.world_view
	GameState.new_game(0, false)
	GameState.join_waterys()
	GameState.join_gamersnacks()
	# Pads from anywhere into each toured map.
	var landings := {}
	for id in MAPS:
		landings[id] = []
	for id in MAPS + ["ow_present", "ow_past", "ow_future", "town_a", "forest_b", "coast_g"]:
		for p in DataStore.get_map(id).get("pads", []):
			var t := str(p.get("target", ""))
			if landings.has(t) and p.has("spawn_px") and float(p.spawn_px[0]) >= 0:
				landings[t].append([id + ":" + str(p.id), Vector2(p.spawn_px[0], p.spawn_px[1])])
	var font := UiTheme.get_pixel_font()
	var only := OS.get_environment("TOUR_MAPS")
	for id in MAPS:
		if not only.is_empty() and not id in only.split(","):
			continue
		var m := DataStore.get_map(id)
		var fl := {}
		flags_in(m, fl)
		for f in ["MELTED", "LANTERN", "MOSS_OPEN", "MOSS_INSIDE", "FOUNDER", "MOSS_SEED_0", "MOSS_SEED_1", "MOSS_SEED_2"] + m.get("holes", {}).keys():
			fl[f] = true
		GameState.flags.clear()
		for f in fl:
			GameState.flags[f] = true
		GameState.chests_open.clear()
		GameState.foes_dead.clear()
		var spawn := Vector2(m.spawn_px[0], m.spawn_px[1])
		main.enter_world(id, spawn)
		for i in 60:
			if not main.dialogue_box.active: break
			main.dialogue_box.advance()
		w.paused = false
		var t0 := Time.get_ticks_msec()
		var reach := closure(m, [spawn])
		var ms := Time.get_ticks_msec() - t0
		# Landings.
		if not standable_any(m, spawn):
			issue(id, "landing", "spawn_px %s is not standable" % spawn)
		for l in landings[id]:
			var lp: Vector2 = l[1]
			if not standable_any(m, lp):
				issue(id, "landing", "%s lands on a blocked spot %s" % [l[0], lp])
			elif not any_near(reach, func(p: Vector2) -> bool: return p.distance_to(lp) <= 6.0):
				issue(id, "landing", "%s lands at %s, cut off from the spawn" % [l[0], lp])
		# Stuck: after any one-way move (fall, raft, lift, drop) you can still get back to the spawn.
		var ends: Array = []
		for r in m.get("rafts", []): ends.append(r.path[-1])
		for l in m.get("lifts", []): ends.append(l.to); ends.append(l.down)
		for f in m.get("falls", []): ends.append(f.to)
		var sc := snap(m, spawn)
		for e in ends:
			var back := closure(m, [Vector2(e[0], e[1])])
			if not back.has(sc):
				issue(id, "stuck", "after landing at %s you cannot get back to the spawn" % str(e))
		# Reach.
		for p in m.get("pads", []):
			var c: Vector2 = w._pad_rect_px(p).get_center() - Vector2(8, 13)
			if not any_near(reach, func(q: Vector2) -> bool: return feet_at(q).intersects(w._pad_rect_px(p))):
				issue(id, "reach", "pad %s unreachable" % p.id)
		for ch in m.get("chests", []):
			var cp: Vector2 = w._entity_px(ch)
			if not any_near(reach, func(q: Vector2) -> bool: return absf(q.x + 8 - (cp.x + 8)) < 18 and absf(q.y + 13 - (cp.y + 12)) < 20):
				issue(id, "reach", "chest %s at %s unreachable" % [ch.id, ch.get("tile", ch.get("px"))])
			var gid := int(ch.get("gear_id", -1))
			if str(ch.get("kind", "")) == "gear":
				var g := DataStore.get_gear(gid)
				# The box wraps and pages every 3 lines: a long find spills onto a second page (not an overflow).
				if UiTheme.wrap_display_lines(["You found:", str(g.get("name", "")), str(g.get("desc", ""))], 300).size() > 3:
					print("TOUR_NOTE ", id, " chest ", ch.id, " find takes two pages: ", g.get("desc", ""))
		for n in m.get("npcs", []):
			var np: Vector2 = w._entity_px(n)
			if not any_near(reach, func(q: Vector2) -> bool: return absf(q.x - np.x) < 26 and absf(q.y - np.y) < 26):
				issue(id, "reach", "npc %s unreachable" % n.get("id", "?"))
		for s in m.get("signs", []):
			var sp := Vector2(float(s.px[0]), float(s.px[1])) if s.has("px") else Vector2(float(s.tile[0]) * 8.0, float(s.tile[1]) * 8.0)
			if not any_near(reach, func(q: Vector2) -> bool: return absf(q.x - sp.x) < 22 and absf(q.y - sp.y) < 22):
				issue(id, "reach", "sign %s unreachable" % s.get("id", "?"))
			text_fits(id, str(s.get("scene", "")))
		for b in m.get("bosses", []):
			var bp: Vector2 = w._entity_px(b)
			var br := float(b.get("radius", 26.0))
			if not any_near(reach, func(q: Vector2) -> bool: return absf(q.x - bp.x) < br and absf(q.y - bp.y) < br):
				issue(id, "reach", "boss %s cannot be triggered" % b.get("id", "?"))
			text_fits(id, str(b.get("intro_scene", "")))
			text_fits(id, str(b.get("after_scene", "")))
		for p in m.get("pads", []):
			text_fits(id, str(p.get("locked_scene", "")))
		# Foes in walls: every patrol frame, feet and both feet corners.
		for f in m.get("foes", []):
			var bad := false
			for ph in 32:
				w.anim_t = float(ph) / 15.0
				var fp: Vector2 = w._foe_patrol_pos(f)
				for dx in [-4.0, 0.0, 4.0]:
					var foot := fp + Vector2(8.0 + dx, 14.0)
					if w._solid_tile(int(foot.x) >> 3, int(foot.y) >> 3):
						bad = true
			if bad:
				issue(id, "foe", "foe %s (%s) patrols into a wall from tile %s" % [f.get("slot", "?"), f.get("enemy", "?"), f.get("tile", f.get("px"))])
		# Fog: walk every reachable point; each tile under the feet must then show on the minimap.
		if w._fog != null:
			w._ensure_geometry_cache(true)
			var img: Image = w._map_image
			if img == null or img.get_size() != Vector2i(w.map_w * 2, w.map_h * 2):
				issue(id, "fog", "minimap image size %s for a %dx%d map" % [img.get_size() if img else "null", w.map_w, w.map_h])
			else:
				var blank := {}
				for k in reach:
					var c := Vector2i((k.x + 8) >> 3, (k.y + 13) >> 3)
					w._fog.visit(c)
				var tex: Texture2D = w._fog.render(img)
				var hidden := Rect2i()
				if m.has("passage"):
					hidden = Rect2i(m.passage[0], m.passage[1], m.passage[2], m.passage[3])
				for k in reach:
					var c := Vector2i((k.x + 8) >> 3, (k.y + 13) >> 3)
					# The secret passage stays wall on the minimap, and F5's rib arms move (the chasm stays dark).
					if hidden.has_point(c) or w._raw_tile_char(c.x, c.y) == "~":
						continue
					if not w._fog.known(c):
						blank[c] = "unrevealed"
					elif img.get_pixel(c.x * 2, c.y * 2).a < 0.1:
						blank[c] = "blank on the minimap"
				if not blank.is_empty():
					var sample: Array = blank.keys().slice(0, 6)
					issue(id, "fog", "%d walkable tiles %s, e.g. %s" % [blank.size(), blank[sample[0]], str(sample)])
				if tex == null:
					issue(id, "fog", "fog render returned null")
		else:
			print("TOUR_NOTE ", id, " has no minimap/fog")
		var banner := ThemeDB.fallback_font.get_string_size(str(m.get("subtitle", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		if banner > 390:
			issue(id, "text", "floor banner too wide (%d px): %s" % [banner, m.get("subtitle", "")])
		print("TOUR ", id, " reach=", reach.size(), " states=", states(m).size(), " ms=", ms)
	check_fade()
	var long_finds := 0
	for gid in DataStore.gear:
		# The Rusty Cog is handed over in the Secret Island script (text from the SNES export), never a find box.
		if gid == 108:
			continue
		var g: Dictionary = DataStore.gear[gid]
		if UiTheme.wrap_display_lines(["You found:", str(g.get("name", "")), str(g.get("desc", ""))], 300).size() > 3:
			long_finds += 1
			print("TOUR_NOTE two-page find: gear ", gid, " ", g.get("name", ""), " (", int(font.get_string_size(str(g.get("desc", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x), " px)")
	print("TOUR_NOTE gear finds taking two pages game-wide: ", long_finds)
	if long_finds > 0:
		issue("gear", "text", "%d gear finds take two You-found pages" % long_finds)
	print("DUNGEON_TOUR maps=", MAPS.size(), " issues=", issues)
	get_tree().quit(int(issues > 0))


## Stairs fade: instant under the headless display; forced on it darkens, loads behind full black and
## brightens again, each way under 0.3 s, holding the hero still; off again by fade_mode -1.
func check_fade() -> void:
	GameState.flags.clear()
	for f in ["MELTED", "LANTERN"]:
		GameState.flags[f] = true
	var m := DataStore.get_map("cave_d")
	var pad: Dictionary = {}
	for p in m.pads:
		if WorldView.is_dungeon_floor(str(p.get("target", ""))):
			pad = p
	if pad.is_empty():
		issue("cave_d", "fade", "no stairs pad to test")
		return
	var stand := func() -> void:
		main.enter_world("cave_d", Vector2(m.spawn_px[0], m.spawn_px[1]))
		w.paused = false
		if pad.has("guard_slot"):
			GameState.foes_dead[int(pad.guard_slot)] = true
		var r: Rect2 = w._pad_rect_px(pad)
		GameState.px = r.get_center().x - 8
		GameState.py = r.get_center().y - 13
		w._latched_pads.clear()
		w.run_cool = 0
		w.check_world_events()
	stand.call()
	if GameState.map_id != str(pad.target) or w.fading():
		issue("cave_d", "fade", "headless stairs should load at once")
	WorldView.fade_mode = 1
	stand.call()
	if GameState.map_id != "cave_d" or not w.fading():
		issue("cave_d", "fade", "forced fade did not start")
	var t := 0.0
	var black_at := -1.0
	var px := GameState.px
	var held := true
	while w.fading() and t < 2.0:
		if GameState.map_id == "cave_d":
			Input.action_press("move_left")
		w._process(1.0 / 60.0)
		Input.action_release("move_left")
		t += 1.0 / 60.0
		if GameState.map_id == "cave_d" and GameState.px != px:
			held = false
		if GameState.map_id != "cave_d" and black_at < 0.0:
			black_at = t
			if w._fade_rect.color.a < 0.99:
				issue("cave_d", "fade", "map loaded before the screen was black")
	if not held:
		issue("cave_d", "fade", "hero moved during the fade")
	if GameState.map_id != str(pad.target):
		issue("cave_d", "fade", "fade did not reach " + str(pad.target))
	if black_at < 0.0 or black_at > 0.3 or t - black_at > 0.3:
		issue("cave_d", "fade", "fade too slow: out %.2f s, in %.2f s" % [black_at, t - black_at])
	if w._fade_layer.visible:
		issue("cave_d", "fade", "black overlay left up")
	var sp: Array = pad.spawn_px
	if Vector2(GameState.px, GameState.py).distance_to(Vector2(sp[0], sp[1])) > 8.0:
		issue("cave_d", "fade", "landed away from the pad spawn")
	WorldView.fade_mode = -1
	stand.call()
	if w.fading():
		issue("cave_d", "fade", "fade_mode -1 should be instant")
	WorldView.fade_mode = 0
	print("TOUR fade out=%.2fs in=%.2fs" % [black_at, t - black_at])

