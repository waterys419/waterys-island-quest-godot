extends Node
## Boat departure from the secret island (Waterys, Dec 17): no square sea seam past the island picture, two
## sprite oars with a full stroke cycle instead of one stick through the hull, and a finished dock end.
## Draws the real secret_island.gd into a recording canvas (headless, no screenshots needed).

var count := 0
var fails := 0

class Rec:
	var cam_offset := Vector2.ZERO
	var anim_t := 10.0
	var moving := false
	var paused := false
	var in_battle := false
	var calls: Array = []
	var origin := Vector2.ZERO
	func draw_set_transform(p, _rot = 0.0, _scale = Vector2.ONE): origin = p
	func draw_texture(t, p, _m = Color.WHITE): calls.append({"k": "tex", "tex": t, "rect": Rect2(origin + p, t.get_size())})
	func draw_texture_rect(t, r, _tile, _m = Color.WHITE): calls.append({"k": "tex", "tex": t, "rect": Rect2(origin + r.position, r.size)})
	func draw_texture_rect_region(t, r, src, _m = Color.WHITE): calls.append({"k": "region", "tex": t, "rect": Rect2(origin + r.position, r.size), "src": src})
	func draw_line(a, b, _c, _w = -1.0): calls.append({"k": "line", "a": a, "b": b})
	func draw_circle(p, r, _c): calls.append({"k": "circle", "p": p, "r": r})
	func draw_rect(r, _c, _f = true, _w = -1.0): calls.append({"k": "rect", "rect": r})
	func draw_string(_f, _p, _t, _a = 0, _w = -1, _s = 16, _c = Color.WHITE): pass
	func draw_colored_polygon(_p, _c, _uv = PackedVector2Array(), _t = null): pass

func check(ok: bool, label: String) -> void:
	count += 1
	if not ok:
		fails += 1
		push_error("BOAT_FAIL " + label)

func _ready() -> void:
	call_deferred("run")

func frame(world, clock: float) -> Rec:
	var rec := Rec.new()
	world.secret.clock = clock
	rec.cam_offset = world.cam_offset
	world.secret.draw(rec)
	return rec

func run() -> void:
	AudioManager._headless = true
	GameState.save_path = "user://boat_scene_%d.json" % Time.get_ticks_usec()
	var world = WorldView.new()
	add_child(world)
	GameState.new_game(4, false)
	GameState.join_waterys()
	GameState.flags.ISLE_BOAT = true
	world.load_map("secret_island", Vector2(624, 236))
	world._update_camera()
	var secret = world.secret
	var island: Texture2D = secret.art.island
	var edge: Texture2D = secret.art.get("sea-edge")
	var oars: Texture2D = secret.art.get("oars")
	check(edge != null and oars != null and secret.art.get("dock-end") != null, "boat art loaded")

	# 1. The open sea: tiles on the island picture's 32 px grid, covering every screen pixel the picture leaves.
	secret.row()
	var seen_frames := {}
	for i in 24:
		var clock := 0.15 + i * 0.24
		var rec := frame(world, clock)
		var pic := Rect2()
		var sea: Array = []
		for c in rec.calls:
			if c.k == "tex" and c.tex == island: pic = c.rect
			elif c.k in ["tex", "region"] and c.tex != null and (c.tex == edge or c.tex == secret.art.sea): sea.append(c)
		check(pic.size == island.get_size(), "island picture drawn at %.2f" % clock)
		var aligned := true
		for c in sea:
			var d: Vector2 = c.rect.position - pic.position
			if posmod(int(round(d.x)), 32) != 0 or posmod(int(round(d.y)), 32) != 0: aligned = false
		check(aligned, "sea tiles sit on the island grid at %.2f (no seam)" % clock)
		var holes := 0
		for y in range(4, 432, 24):
			for x in range(4, 768, 24):
				var p := Vector2(x, y)
				if pic.has_point(p): continue
				var hit := false
				for c in sea:
					if c.rect.has_point(p):
						hit = true
						break
				if not hit: holes += 1
		check(holes == 0, "open sea fills the screen past the picture at %.2f (%d gaps)" % [clock, holes])
		# 2. Oars: one each side, from the sheet, far before the boat, near after it; no straight sticks.
		var boat_at := -1
		var near_at := -1
		var far_at := -1
		var lines := 0
		for k in rec.calls.size():
			var c: Dictionary = rec.calls[k]
			if c.k == "tex" and c.tex == secret.art.boat: boat_at = k
			if c.k == "line" and absf(c.b.y - c.a.y) > 20: lines += 1
			if c.k == "region" and oars != null and c.tex == oars:
				if c.src.position.y == 0: near_at = k
				else: far_at = k
				seen_frames[int(c.src.position.x) / 96] = true
		check(near_at > boat_at and far_at >= 0 and far_at < boat_at, "two oars round the hull at %.2f" % clock)
		check(lines == 0, "no stick through the hull at %.2f" % clock)
	check(seen_frames.size() == 8, "every stroke frame shows (%d of 8)" % seen_frames.size())
	var order: Array = []
	for i in 8:
		if not secret.has_method("stroke_frame"): break
		secret.clock = 2.0 + i / 6.4 + 0.01
		order.append(secret.stroke_frame())
	check(order == [4, 5, 6, 7, 0, 1, 2, 3], "stroke frames run in order " + str(order))

	# 3. The sea tiles are the island's own deep-sea tiles (same pattern and colour as the water inside the map).
	# Imported (lossless) textures, so this works from source and from the packed exe alike.
	var isl: Image = load("res://assets/art_v2/secret/island.png").get_image()
	var sea_path := "res://assets/art_v2/secret/sea-edge.png"
	var sea_img: Image = load(sea_path).get_image() if ResourceLoader.exists(sea_path) else Image.create(32, 32, false, Image.FORMAT_RGB8)
	isl.convert(Image.FORMAT_RGB8)
	sea_img.convert(Image.FORMAT_RGB8)
	var cells := {}
	for ty in isl.get_height() / 32:
		for tx in isl.get_width() / 32:
			cells[isl.get_region(Rect2i(tx * 32, ty * 32, 32, 32)).get_data()] = true
	var kinds: int = sea_img.get_width() / 32
	var own := 0
	for k in kinds:
		own += int(cells.has(sea_img.get_region(Rect2i(k * 32, 0, 32, 32)).get_data()))
	check(kinds >= 2 and own == kinds, "sea-edge tiles all come from the island's sea (%d of %d)" % [own, kinds])

	# 4. The dock ends in pilings, not a sawn-off plank edge.
	secret.phase = ""
	var rec := frame(world, 0.0)
	var dock := false
	for c in rec.calls:
		if c.k == "tex" and c.tex == secret.art.get("dock-end"): dock = true
	check(dock, "dock end drawn")
	# Confirm during open water or the approach ends at the same saved landing.
	world.paused = true
	world.set_process(false)
	var scenes: Array = []
	world.trigger_scenes.connect(func(ids, _tag): scenes.append_array(ids))
	for time in [1.0, secret.CROSSING + 1.0]:
		world.load_map("secret_island", Vector2(624,236))
		GameState.flags.erase("BOAT_WRECKED")
		GameState.flags.erase("ISLE_LANDED")
		secret.row()
		secret.tick(world,time)
		check(scenes.is_empty() and not secret.wreck_visible(),"No premature landing")
		Input.action_press("confirm")
		await get_tree().process_frame
		secret.tick(world,0.02)
		Input.action_release("confirm")
		secret.tick(world,10.0)
		check(scenes==["isle_land"] and secret.phase=="", "Skip triggers dialogue once")
		check(GameState.map_id=="coast_g" and secret.wreck_visible() and GameState.flags.has("ISLE_LANDED"),"Skip leaves wreck")
		scenes.clear()
		await get_tree().process_frame
	finish()

func finish() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameState.save_path))
	print("BOAT_SCENE checks=", count, " failures=", fails)
	get_tree().quit(int(fails > 0))
