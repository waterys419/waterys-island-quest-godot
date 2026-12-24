extends Node
var checks := 0
var failures: Array[String] = []
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label);push_error(label)
func _ready() -> void: call_deferred("run")
func run() -> void:
	AudioManager._headless = true
	GameState.save_path = "user://cave-cache-test.json"
	GameState.new_game(0)
	var w = load("res://scripts/world_view.gd").new()
	add_child(w)
	w.set_process(false)
	w.hide()
	for key in w.GATE_FLAGS:
		GameState.map_id = key
		w.rows = ["GJE"]
		w.map_w = 3;w.map_h = 1
		for tile in w.GATE_FLAGS[key]:
			var flag: String = w.GATE_FLAGS[key][tile]
			GameState.flags.erase(flag)
			var x: int = "GJE".find(tile)
			check(w._tile_char(x,0) == tile, "Closed gate " + key + tile)
			GameState.flags[flag] = true
			var expected := "_" if key in ["deep_hollow","hollow_b2","locked_shrine"] else ("y" if key == "tower_2f" else "m")
			check(w._tile_char(x,0) == expected, "Live flag opens gate " + key + tile)
			GameState.flags.erase(flag)
			check(w._tile_char(x,0) == tile, "Live flag closes gate " + key + tile)
	for key in ["cave_d","cave_d_b2","cave_d_b3","cave_d_b4"]:
		w.load_map(key)
		var texture: Texture2D = w._cave_minimap
		w._ensure_geometry_cache()
		check(w._cave_minimap == texture, "Stable geometry reuses minimap " + key)
		var image: Image = texture.get_image()
		var exact := true
		for y in range(w.map_h):
			for x in range(w.map_w):
				var tile: String = w._tile_char(x,y)
				var expected := Color(0,0,0,0) if tile == "O" else (Color("#237ea5") if tile == "~" else Color("#9eabb3"))
				for dy in range(2):
					for dx in range(2):
						if image.get_pixel(x*2+dx,y*2+dy) != expected: exact = false
		check(exact,"Every minimap pixel matches floor, wall or water " + key)
		check(w._pillar_cells.is_empty(),"No false cave pillars " + key)
	w.rows = ["_~O"] # Fixture-owned geometry, never mutate DataStore rows.
	w.map_w=3;w.map_h=1
	w._ensure_geometry_cache()
	var old: Texture2D = w._cave_minimap
	w.rows[0] = "_~P"
	w._ensure_geometry_cache()
	check(w._cave_minimap != old and w._pillar_cells == [Vector2i(2,0)],"In-place geometry edit invalidates both caches")
	check(w._cave_minimap.get_image().get_pixel(4,0) == Color(0,0,0,0),"Solid pillar stays blocked on minimap")
	old = w._cave_minimap
	w.invalidate_geometry_cache()
	w._ensure_geometry_cache()
	check(w._cave_minimap != old,"Explicit invalidation rebuilds")
	# The mine barrier changes while staying on the same map.
	w.load_map("mine_e")
	GameState.flags.erase("MELTED")
	w._ensure_geometry_cache()
	w._ensure_geometry_cache(true)
	var frozen: Image = w._cave_minimap.get_image()
	GameState.flags.MELTED = true
	w._ensure_geometry_cache(true)
	var thawed: Image = w._cave_minimap.get_image()
	var ice_tiles := 0
	for y in w.map_h:
		for x in w.map_w:
			if w.rows[y][x] != "W": continue
			ice_tiles += 1
			check(frozen.get_pixel(x*2,y*2).a == 0 and thawed.get_pixel(x*2,y*2) == Color("#9eabb3"),"Ice wall becomes floor")
	check(ice_tiles > 0,"Ice wall tested")
	for dim in [Vector2i(72,56), Vector2i(144,112), Vector2i(160,60), Vector2i(80,140)]:
		w.map_w=dim.x
		w.map_h=dim.y
		var area: Rect2=w._minimap_rect()
		check(Rect2(605,292,154,129).encloses(area.grow(3)), "Fits with marker margins")
		check(is_equal_approx(area.size.aspect(), Vector2(dim).aspect()), "Aspect ratio preserved")
		if dim.x==72 or dim.x==144: check(area==Rect2(612,299,144,112),"Whole floor fits exact panel")
	# Offscreen patches are lazy. A camera shift inside one window only moves the layer.
	SettingsManager.art_style="v2"
	GameState.flags.erase("MELTED")
	w.load_map("mine_e", Vector2(80,80))
	GameState.px=360
	GameState.py=340
	w._update_camera()
	var camera_before:Vector2=w.cam_offset
	w.show()
	var layer = w._terrain
	check(layer.show_behind_parent and layer.patches.size()>0 and layer.patches.size()<80,"only visible terrain built")
	var patch = layer.patches.values()[0]
	var draws := [0]
	patch.draw.connect(func(): draws[0]+=1)
	await get_tree().process_frame
	await get_tree().process_frame
	check(draws[0]>0,"terrain drew at entry")
	var at_start: int=draws[0]
	GameState.px+=2
	w._update_camera()
	w.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	check(draws[0]==at_start and w.cam_offset!=camera_before and layer.position==-2*w.cam_offset,"camera reuses terrain")
	GameState.flags.MELTED=true
	w._update_camera()
	await get_tree().process_frame
	await get_tree().process_frame
	check(draws[0]>at_start,"ice change refreshes retained tiles")
	w.load_map("town_a")
	check(not is_instance_valid(layer),"leaving releases cached patches")
	w.free()
	check_shoreline()
	print("CAVE_RENDER_CACHE_OK checks=%d" % checks if failures.is_empty() else "CAVE_RENDER_CACHE_FAILED " + str(failures))
	get_tree().quit(0 if failures.is_empty() else 1)

func check_shoreline() -> void:
	# Compare every pixel with the original nearest-land calculation, including map edges.
	var rows := ["O~~~~~~~O","~~~O~~~~~","~~~~~~~~~","~~~~~~~O~","~~~~~~OO~","~~O~~~~~~"]
	var water = preload("res://scripts/cave_water.gd").new()
	water.configure(rows,9,6)
	var actual:Image=water.texture.get_image()
	var matches:=true
	for y in actual.get_height():
		for x in actual.get_width():
			if rows[y/8][x/8]!="~":
				if actual.get_pixel(x,y).a!=0: matches=false
				continue
			var p:=Vector2(x+0.5,y+0.5)
			var d:=32.0
			for ty in rows.size():
				for tx in 9:
					if rows[ty][tx]=="~": continue
					var start:=Vector2(tx,ty)*8
					d=minf(d,p.distance_to(p.clamp(start,start+Vector2(8,8))))
			if absf(actual.get_pixel(x,y).r-d/32.0)>1.0/255: matches=false
	check(matches,"shoreline depth and land alpha match the original mask")
	water.free()
