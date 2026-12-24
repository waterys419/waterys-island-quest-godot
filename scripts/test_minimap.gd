extends Node
## Run at native resolution in GL Compatibility. -- before/after saves representative screenshots.
const SHOTS := ["locked_shrine_b1","mine_b2","cave_d_b2"]
const ORIGIN := Vector2i(612,299)
var failed := 0
var count := 0

func _ready() -> void:
	call_deferred("run")

func check(pass_test: bool, label: String) -> void:
	count += 1
	if not pass_test:
		failed += 1
		print("FAIL ",label)

func snap(w: WorldView) -> Image:
	w._update_camera()
	w.queue_redraw()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()

func point(w: WorldView, reverse: bool) -> Vector2i:
	var my := 2 if w.map_data.has("spire_floor") else 3
	var mx := 2 if w.map_data.has("spire_floor") else 5
	var pad_clear := 16.0 if w.map_data.has("spire_floor") else 32.0
	var ys := range(my, w.map_h - my)
	if reverse: ys.reverse()
	var xs := range(mx, w.map_w - mx)
	if reverse and w.map_data.has("spire_floor"): xs.reverse()
	for y in ys:
		for x in xs:
			var pos := Vector2(x*8+4,y*8+4)
			if w._solid_tile(x,y) or not w.can_stand(pos.x-8,pos.y-13): continue
			var clear := true
			for pad in w.map_data.pads:
				if w._pad_rect_px(pad).get_center().distance_to(pos) < pad_clear: clear=false
			if clear:return Vector2i(x,y)
	return Vector2i(-1,-1)

func run() -> void:
	AudioManager._headless=true
	GameState.save_path="user://minimap_test.json"
	SettingsManager.set_config_path("user://minimap_test.cfg")
	SettingsManager.reset_defaults()
	SettingsManager.art_style="v2"
	SettingsManager.graphics_quality="high"
	var main=load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	GameState.new_game(0, false)
	GameState.qstate=4
	var w: WorldView=main.world_view
	var mode := OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() else ""
	var render := DisplayServer.get_name()!="headless"
	var floors := 0
	var spawn: Array=DataStore.get_map("cave_d").spawn_px
	main.enter_world("cave_d",Vector2(spawn[0],spawn[1]))
	w.paused=true
	var distant:=point(w,true)
	w._ensure_geometry_cache(true)
	var test_map:=w._visible_minimap()
	check(test_map.get_image().get_pixelv(distant*2).a==0,"unvisited floor hidden")
	var near_tile:=Vector2i(w.feet_tile_x(),w.feet_tile_y())
	check(test_map.get_image().get_pixelv(near_tile*2).a>0,"spawn revealed")
	GameState.px=distant.x*8-4
	GameState.py=distant.y*8-9
	w._update_camera()
	check(w._visible_minimap()==test_map and w._fog.revealed.get_pixelv(distant*2).a>0,"walk updates the same texture from newly visible floor")
	main.enter_world("spire_f01",Vector2(-1,-1))
	var spire_origin:=Vector2i(w.feet_tile_x(),w.feet_tile_y())
	check(w._fog.known(spire_origin),"Spire entrance revealed")
	main.enter_world("cave_d",Vector2(distant*8-Vector2i(4,9)))
	check(GameState.save_game(),"save fog")
	var legacy:=GameState._save_payload()
	legacy.erase("explored")
	GameState.new_game(0,false)
	check(GameState.load_game(),"reload fog")
	main.enter_world("cave_d",Vector2(GameState.px,GameState.py))
	check(w._visible_minimap().get_image().get_pixelv(near_tile*2).a>0,"spawn remembered after reload")
	check(GameState.explored.has("spire_f01") and GameState.explored.size()==2,"separate Spire and Grotto progress")
	check(GameState._apply_save_payload(legacy),"load pre-fog save")
	main.enter_world("cave_d",Vector2(GameState.px,GameState.py))
	check(w._visible_minimap().get_image().get_pixelv(near_tile*2).a==0,"legacy starts locally")
	GameState.new_game(0,false)
	main.enter_world("ow_present",Vector2(-1,-1))
	check(w._fog==null and GameState.explored.is_empty(),"overworld and new game have no dungeon fog")
	var spire_floors := 0
	for id in DataStore.maps:
		var data: Dictionary=DataStore.maps[id]
		var is_spire := data.has("spire_floor")
		if not (data.has("cave_floor") or data.has("mine_floor") or data.has("reliquary_floor") or data.has("shrine_floor") or is_spire):continue
		floors+=1
		if is_spire: spire_floors+=1
		main.enter_world(id,Vector2(data.spawn_px[0],data.spawn_px[1]))
		w.paused=true
		if not render:
			# Headless has no framebuffer. Check cached terrain, not the render path.
			w.call("_ensure_geometry_cache",true)
			check(w._cave_minimap!=null,id+" has terrain texture")
			if w._cave_minimap!=null:
				var image:=w._cave_minimap.get_image()
				var matches:=true
				var fog:Image=w._visible_minimap().get_image()
				var origin:=Vector2i(w.feet_tile_x(),w.feet_tile_y())
				var concealed:=true
				for y in w.map_h:
					for x in w.map_w:
						var c:=image.get_pixel(2*x,2*y)
						if Vector2i(x,y).distance_squared_to(origin)>36:
							if fog.get_pixel(2*x,2*y).a>0: concealed=false
						var is_water := (w.spire_room.terrain_at(w.spire_room.tile_to_cell(x,y), w.spire_room.current_era()) == "~") if (is_spire and w.spire_room.has_puzzle) else (w._tile_char(x,y) == "~")
						if is_water: matches=matches and c.b>c.g and c.g>c.r
						elif w._solid_tile(x,y): matches=matches and c.a==0.0
						else: matches=matches and c.r>0.5 and c.a==1.0
				check(matches,id+" terrain matches collision")
				check(concealed,id+" unknown terrain hidden")
				if is_spire:
					for foe in data.get("foes",[]):
						var pos:=w._foe_patrol_pos(foe)+Vector2(8,8)
						if Vector2i(pos/8).distance_squared_to(origin)>36:
							check(not w._explored_at(pos),id+" remote patrol hidden")
				for pad in data.pads:
					var center:=w._pad_rect_px(pad).get_center()
					if Vector2i(center/8).distance_squared_to(origin)>36:
						check(not w._explored_at(center),id+" remote exit hidden")
			continue
		var a:=point(w,false)
		var b:=point(w,true)
		var min_dist := 3.0 if is_spire else 6.0
		check(a.x>=0 and b.x>=0 and a.distance_to(b)>min_dist,id+" independent probes")
		GameState.px=a.x*8-4
		GameState.py=a.y*8-9
		var first:=await snap(w)
		var first_rect := w._minimap_rect()
		check(w._cave_minimap!=null,id+" rendered terrain cache")
		if id in SHOTS and mode in ["before","after"]:
			var path := ProjectSettings.globalize_path("res://../review/"+id+"-"+mode+".png")
			check(first.save_png(path)==OK,id+" save")
		GameState.px=b.x*8-4
		GameState.py=b.y*8-9
		var second:=await snap(w)
		var rect: Rect2 = w._minimap_rect()
		var scale_px: Vector2 = rect.size / (Vector2(w.map_w, w.map_h) * 8.0)
		for tile:Vector2i in [a,b]:
			# Foyer panels move out of the way when the player approaches.
			var local := Vector2(tile.x * 8 + 4, tile.y * 8 + 4) * scale_px
			var pixel := Vector2i((first_rect if tile==a else rect).position + local)
			var other := Vector2i((rect if tile==a else first_rect).position + local)
			var under:Color=(second if tile==a else first).get_pixelv(other)
			var dot:Color=(first if tile==a else second).get_pixelv(pixel)
			print(id," ",tile," ",pixel," floor=",under.to_html(false)," dot=",dot.to_html(false)," cache=",w._cave_minimap!=null)
			if tile==a: check(under.r>0.29 and under.g>0.29 and under.b>0.29,id+" floor beneath dot")
			check(dot.r>0.41 and dot.r>under.r+0.08,id+" player position")
		for pad in data.pads:
			var at := Vector2i(first_rect.position + w._pad_rect_px(pad).get_center() * scale_px)
			var mark:=first.get_pixelv(at)
			if Vector2i(w._pad_rect_px(pad).get_center()/8).distance_squared_to(a)<=36:
				check(mark.r>0.34 and mark.r>mark.b+0.12,id+" nearby pad "+str(at))
	check(floors==16 + spire_floors and spire_floors==42,"all panel maps (16 dungeon + %d spire)" % spire_floors)
	print("MINIMAP floors=",floors," spire=",spire_floors," render=",render," checks=",count," failures=",failed)
	get_tree().quit(int(failed>0))
