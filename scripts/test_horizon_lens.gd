extends Node

var main: MainController
var w: WorldView
var failures := 0
var checks := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("LENS_FAIL " + label)

func enter(mid: String, p := Vector2(124,95)) -> void:
	main.enter_world(mid, p)
	w.lens.tick(3)

func press(action: String) -> void:
	Input.action_press(action)
	w._process(0.0)
	Input.action_release(action)

func check_bindings() -> void:
	GameState.new_game(0,false)
	enter("spire_f01",Vector2(-1,-1))
	await get_tree().process_frame
	await get_tree().process_frame
	var room := w.spire_room
	var era := room.current_era()
	for action in ["era_shift","era_shift_prev"]:
		for binding in InputMap.action_get_events(action):
			room.show_toast("Existing hint")
			for pressed in [true,false]:
				var event := binding.duplicate()
				event.pressed = pressed
				Input.parse_input_event(event)
				await get_tree().process_frame
				await get_tree().process_frame
			check(room.toast_text=="Existing hint" and room.current_era()==era,"F1 ignores "+binding.as_text())


func hidden_controls() -> void:
	const Art = preload("res://scripts/spire_draw.gd")
	GameState.new_game(0,false)
	var menu := main.start_menu
	for mid in ["spire_f01","spire_f03","spire_f02"]:
		if mid == "spire_f02": GameState.flags.ERA_LENS = true
		enter(mid,Vector2(-1,-1))
		var room := w.spire_room
		var era := room.current_era()
		check(Art.era_label(room).is_empty(),mid+" hides entire era badge")
		room.show_toast("Existing hint")
		for direction in [-1,1]:
			check(not room.try_era_shift(w,-1,direction) and room.toast_text == "Existing hint" and room.current_era() == era,mid+" silent shift")
		main._on_open_start_menu()
		menu.select_main_by_name("Key Items")
		check(menu.get_mode()=="main",mid+" no lens controls")
		menu.close_menu()
	enter("spire_f03",Vector2(-1,-1))
	check("[" in Art.era_label(w.spire_room),"Shift prompt after lens")
	main._on_open_start_menu()
	menu.select_main_by_name("Key Items")
	check(menu.get_mode()=="keys" and menu._sub_rows[0].text=="Era Lens","Usable Spire hints")
	menu.close_menu()
	enter("ow_present")
	var badge: ClockBadge = main.get_node("FieldLayer/ClockBadge")
	badge._process(0.2)
	check(badge.era == -1 and not w.lens.shift(w,1) and w.lens.toast_time == 0,"No Horizon controls with just Spire lens")
	main._on_open_start_menu()
	menu.select_main_by_name("Key Items")
	check(menu.get_mode()=="main","No Spire shortcuts outdoors")
	check(not menu._pause.commands.has("Talk"),"No empty Talk")
	menu.select_main_by_name("Talk")
	check(menu.active and menu.get_mode()=="main","Unavailable Talk cannot be selected")
	menu.close_menu()
	GameState.join_waterys()
	main._on_open_start_menu()
	check(menu._pause.commands.has("Talk"),"Talk returns with a companion")
	menu.close_menu()


func reward() -> void:
	GameState.new_game(0, false)
	GameState.flags.ERA_LENS = true
	enter("ow_present")
	check(not w.lens.shift(w,1), "F3 alone")
	enter("spire_f30_arena")
	main._begin_boss_from_map(w.map_data.bosses[0].id)
	check(w.in_battle and not GameState.flags.has("HORIZON_LENS"), "no reward at boss start")
	main.battle_view.visible = false
	main._on_battle_ended("win",254)
	check(GameState.flags.has("HORIZON_LENS") and main.dialogue_box.active, "victory award and scene")
	var shards := GameState.spire.shards
	for i in 32:
		if not main.dialogue_box.active:
			break
		main.dialogue_box.advance()
	check(not main.dialogue_box.active and shards == GameState.spire.shards, "no duplicate reward")
	GameState.flags.erase("HORIZON_LENS")
	check(GameState.save_game() and GameState.load_game(), "pre-lens cleared save")
	check(GameState.flags.has("HORIZON_LENS") and GameState.spire.shards == shards, "fallback without duplicate shards")
	check(not GameState.inv.has("HORIZON_LENS"), "outside sellable inventory")
	for key in ["PORTAL","FOREMAN","FUT_ARRIVED","PAST_ARRIVED","LANTERN","MINE_LIT","MELTED"]:
		GameState.flags[key] = true
	GameState.qstate = 4
	GameState.gate_open = true

func field_hud() -> void:
	var badge: ClockBadge = main.get_node("FieldLayer/ClockBadge")
	var scale_before := main.ui_layer.scale
	for mid in ["ow_past", "ow_present", "ow_future"]:
		enter(mid)
		badge._process(0.2)
		check(badge.visible and badge.dial and badge.era == w.lens.place(mid).find(mid), mid + " shared HUD")
		check(badge.size.x * badge.size.y <= 2600, mid + " compact frame")
		for window in [Vector2i(640,360), Vector2i(768,432), Vector2i(1152,648), Vector2i(1536,864)]:
			var corner := badge.corner(Vector2(768,432), window)
			check(corner.x + badge.size.x == mini(768, window.x) - 6 and corner.y == maxi(0, 432 - window.y) + 6, mid + " window " + str(window))
		var labels: Array[Rect2] = []
		for pad in w.map_data.pads:
			labels.append(w.overworld_label_rect(pad))
		var clear := true
		var moved := false
		for zoom in [1, 2, 3]:
			main.ui_layer.scale = Vector2.ONE * zoom
			for y in range(0, w.map_h * 8 - 216 + 1, 4):
				w.cam_offset = Vector2((zoom - 1) * 64, y)
				badge._process(0.1)
				var bounds := badge.get_rect()
				moved = moved or bounds.position.y > badge.MARGIN
				clear = clear and bounds.position == bounds.position.round() and bounds.end.x == 762
				clear = clear and bounds.position.x > 422 and bounds.end.y < 292
				for label in labels:
					var screen := label
					screen.position -= w.cam_offset * 2
					clear = clear and not bounds.intersects(screen)
		check(clear and moved, mid + " avoids scrolling labels, left HUD and minimap at all UI scales")
	main.ui_layer.scale = scale_before
	enter("town_a")
	SettingsManager.day_night = false
	badge._process(0.2)
	check(badge.visible and badge.era == 1 and not badge.dial, "day/night off keeps Lens")
	SettingsManager.day_night = true
	SettingsManager.ambient_effects = false
	badge._process(0.2)
	check(badge.visible and not badge.dial, "ambient off keeps Lens")
	SettingsManager.ambient_effects = true
	w.lens.cooldown = w.lens.RECHARGE
	check(badge.lens_charge() == 0, "empty recharge ring")
	w.lens.tick(1)
	check(badge.lens_charge() == 0.5, "half recharge ring")
	w.lens.tick(1)
	check(badge.lens_charge() == 1, "full recharge ring")
	for overlay in [main.dialogue_box, main.finale_card]:
		overlay.visible = true
		badge._process(0.05)
		check(badge.modulate.a > 0 and badge.modulate.a < 1, "HUD fading")
		badge._process(0.1)
		check(not badge.visible, "hidden under " + str(overlay.name))
		overlay.visible = false
		badge._process(0.2)
	w.in_battle = true
	badge._process(0.2)
	check(not badge.visible, "hidden in battle")
	w.in_battle = false
	enter("cave_d")
	badge._process(0.2)
	check(badge.visible and not badge.dial and not badge.get_rect().intersects(w._minimap_rect()), "cave Lens only")
	for mid in ["spire_base", "spire_f03"]:
		enter(mid)
		badge._process(0.2)
		check(not badge.visible, "Spire owns " + mid)

func guards() -> void:
	enter("ow_present")
	for key in ["PORTAL","FOREMAN","FUT_ARRIVED","PAST_ARRIVED","HORIZON_LENS"]:
		GameState.flags.erase(key)
		check(not w.lens.shift(w,-1 if key == "PAST_ARRIVED" else 1) and GameState.map_id == "ow_present" and w.lens.toast_time == 0, key)
		GameState.flags[key] = true
	GameState.flags.erase("FUT_ARRIVED")
	main._on_open_start_menu()
	main.start_menu.select_main_by_name("Key Items")
	check(main.start_menu._sub_rows[3].visible and not main.start_menu._sub_rows[4].visible,"Only visited direction shown")
	main.start_menu.close_menu()
	GameState.flags.FUT_ARRIVED = true
	main._on_open_start_menu()
	main.start_menu.select_main_by_name("Key Items")
	check(main.start_menu.get_mode() == "keys" and main.start_menu._sub_rows[0].text == "Horizon Lens", "key list")
	check(not w.lens.shift(w,1), "menu")
	main.start_menu.close_menu()
	main._on_world_dynamic("Guide",["Wait."],"")
	check(not w.lens.shift(w,1), "dialogue")
	main.dialogue_box.advance()
	main.dialogue_box.advance()
	w.paused = true
	main.finale_card.visible = true
	check(not w.lens.shift(w,1), "cutscene")
	main._close_finale()
	w.in_battle = true
	check(not w.lens.shift(w,1), "battle")
	w.in_battle = false
	w.visible = false
	check(not w.lens.shift(w,1), "hidden")
	w.visible = true
	for mid in ["tea_house","cave_d_b2","portal_hub","spire_base","spire_f03"]:
		enter(mid)
		check(not w.lens.shift(w,1) and GameState.map_id == mid and w.lens.toast_time == 0, "no field shift in "+mid)
	enter("deep_hollow")
	for key in ["LANTERN","MINE_LIT"]:
		GameState.flags.erase(key)
		check(not w.lens.shift(w,1), "mine "+key)
		GameState.flags[key] = true
	enter("ow_present")
	var d := DataStore.get_map("ow_future")
	var original: Array = d.rows
	var walls := []
	for y in int(d.height):
		walls.append("~".repeat(int(d.width)))
	d.rows = walls
	check(not w.lens.shift(w,1) and w.lens.message == "Nothing to anchor to in the Future" and w.lens.cooldown == 0, "no floor")
	d.rows = original

func gates() -> void:
	var beyond := Vector2(196,95)
	check(w.lens.anchor(w,"deep_hollow",0,beyond).x < 172, "closed EXEC seal")
	GameState.flags.EXEC = true
	check(w.lens.anchor(w,"deep_hollow",0,beyond) == beyond, "open EXEC seal")
	check(w.lens.anchor(w,"deep_hollow",0,Vector2(204,23)).y >= 39, "CDOOR still closed")
	GameState.flags.erase("EXEC")
	var upper := Vector2(108,23)
	check(w.lens.anchor(w,"snowstorm_tower",2,upper).y >= 39, "closed tower gate")
	GameState.flags.GATE1 = true
	check(w.lens.anchor(w,"snowstorm_tower",2,upper) == upper, "open tower gate")
	GameState.flags.erase("GATE1")
	var npc := w._entity_px(DataStore.get_map("village_a").npcs[0])
	var adjacent := w.lens.anchor(w,"village_a",0,npc)
	check(adjacent.distance_to(npc) == 8, "nearest free cell beside NPC")
	enter("village_a", adjacent)
	check(w.can_stand(adjacent.x,adjacent.y), "NPC collision agrees")
	var fractional := Vector2(107.5, 91.5)
	check(w.lens.anchor(w,"snowstorm_tower",2,fractional) == fractional, "retain sub-tile position")

func routes() -> void:
	var before := GameState.flags.duplicate(true)
	var spire_era := GameState.spire.era
	for row in w.lens.PLACES:
		for i in 3:
			var mid: String = row[i]
			var from: String = row[(i+2)%3]
			enter(from)
			var here: Vector2 = w.lens.spot(from, (i+2)%3)
			var there: Vector2 = w.lens.spot(mid, i)
			var same_spot: bool = here == w.lens.NONE or (there != w.lens.NONE and here.distance_to(there) <= 24.0)
			var expect: String = mid if same_spot else w.lens.PLACES[0][i]
			check(w.lens.shift(w,1) and GameState.map_id == expect, "route %s -> %s" % [from, expect])
			check(w.can_stand(GameState.px, GameState.py) and w._latched_pads.is_empty(), "walkable, off pads "+mid)
			# Never across the island: the landing is at the same overworld spot as where you were.
			if here != w.lens.NONE:
				var at: Vector2 = w.lens.spot(GameState.map_id, i) if GameState.map_id != w.lens.PLACES[0][i] else Vector2(GameState.px + 8, GameState.py + 13)
				check(at.distance_to(here) <= 72.0, "lens stays put: %s -> %s (%.0f px)" % [from, GameState.map_id, at.distance_to(here)])
	# Turtle Town Woods and the old forest (now Mossback's spot) are different places: no zone jumps.
	enter("old_forest")
	check(w.lens.shift(w,1) and GameState.map_id == "ow_present" and Vector2(GameState.px, GameState.py).distance_to(Vector2(41*8+4, 22*8+12) - Vector2(8,13)) < 80, "old forest -> Present: outside Mossback, not Turtle Town Woods")
	enter("forest_b")
	check(w.lens.shift(w,-1) and GameState.map_id == "ow_past" and Vector2(GameState.px, GameState.py).distance_to(Vector2(188,231)) < 72, "Turtle Town Woods -> Past: by Turtle Town's spot, not the old forest")
	enter("ow_present", Vector2(41*8-4, 27*8-10))
	check(w.lens.shift(w,-1) and GameState.map_id == "ow_past" and Vector2(GameState.px, GameState.py).distance_to(Vector2(41*8-4, 27*8-10)) < 48, "by Mossback's head -> same spot in the Past")
	w.lens.cooldown = 0
	enter("mossback_f1")
	check(not w.lens.shift(w,1) and GameState.map_id == "mossback_f1", "inside the giant the lens stays put")
	w.lens.cooldown = 0
	check(GameState.flags == before and GameState.qstate == 4 and GameState.spire.era == spire_era, "quest and Spire untouched")
	enter("ow_present", Vector2(188,231))
	press("era_shift")
	check(GameState.map_id == "ow_future" and w.lens.cooldown == 2, "E/RB")
	var p := Vector2(GameState.px,GameState.py)
	w.set_process(false)
	await get_tree().process_frame
	check(p != Vector2(188,231), "move off town pad")
	w.lens.tick(1.99)
	check(not w.lens.shift(w,-1) and GameState.map_id == "ow_future", "cooldown at 1.99")
	w.lens.tick(0.01)
	press("era_shift_prev")
	check(GameState.map_id == "ow_present" and Vector2(GameState.px,GameState.py) == p, "Q/LB at 2s, exact position")
	enter("ow_present", p)
	check(w.lens.shift(w,-1), "Past wrap")
	var saved := Vector2(GameState.px,GameState.py)
	GameState.map_id = "town_a"
	check(GameState.load_game() and GameState.map_id == "ow_past" and saved == Vector2(GameState.px,GameState.py) and GameState.flags == before, "autosave reload")

func capture() -> void:
	enter("ow_present", Vector2(188,231))
	w.lens.shift(w,1)
	w.set_process(false)
	w.lens.tick(0.18)
	for label in ["shift","keys"]:
		if label == "keys":
			main._on_open_start_menu()
			main.start_menu.select_main_by_name("Key Items")
		w.queue_redraw()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		check(get_viewport().get_texture().get_image().save_png(OS.get_environment("D")+"/"+label+".png")==OK,"capture")

func _ready() -> void:
	AudioManager._headless = true
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	w = main.world_view
	await check_bindings()
	hidden_controls()
	reward()
	field_hud()
	guards()
	gates()
	await routes()
	if "--capture" in OS.get_cmdline_user_args():
		await capture()
	print("HORIZON_LENS ", checks, " checks, ", failures, " failures")
	get_tree().quit(1 if failures else 0)
