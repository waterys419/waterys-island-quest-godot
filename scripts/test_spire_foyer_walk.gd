extends "res://scripts/test_spire_walk.gd"
func _ready() -> void:
	AudioManager._headless = true
	SettingsManager.battle_animation = "off"
	SettingsManager.attack_timing = "normal"
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.process_mode = Node.PROCESS_MODE_DISABLED
	w = main.world_view
	w.trigger_scenes.connect(func(s,a): events.append([s,a]))
	paths = JSON.parse_string(FileAccess.get_file_as_string("res://tests/wing1_paths.json"))
	var tutorials := "--tutorials" in OS.get_cmdline_user_args()
	for mid in paths:
		var office: bool = mid in ["spire_f01", "spire_f02"]
		if tutorials and not office: continue
		party(15)
		if mid == "spire_f03": GameState.flags.erase("ERA_LENS")
		var sp: Array = DataStore.get_map(mid).spawn_px
		main.enter_world(mid, Vector2(sp[0],sp[1]))
		await get_tree().process_frame
		await get_tree().process_frame
		if office:
			check_office(mid)
			main.enter_world(mid, Vector2(sp[0],sp[1]))
		await puzzle(mid)
	if not tutorials: await check_lever()
	print("FOYER_WALK checks=",checks," failures=",failures)
	get_tree().quit(int(failures>0))

func tap(action: String, count: int) -> void:
	# The Lens opens dialogue halfway into its cell. Finish that walk after dismissal.
	var picking_up := GameState.map_id == "spire_f03" and not GameState.flags.has("ERA_LENS")
	await super.tap(action, count)
	if picking_up and GameState.flags.has("ERA_LENS"):
		var target := w.spire_room.cell_center_px(w.spire_room.hero_cell(w))
		var left := roundi((target.x - GameState.px) / 2.0)
		if left > 0: await super.tap(action, left)

func check_lever() -> void:
	party(15)
	GameState.spire.set_room_state("spire_f08", {"room_key_taken":true})
	GameState.flags["SPIRE_CHEST_f07_bonus"] = true
	main.enter_world("spire_f08", Vector2(128,43))
	await get_tree().process_frame
	await get_tree().process_frame
	var room := w.spire_room
	check(room.hero_cell(w) == room.entry_at and not room.room_key_taken, "legacy F8 re-enters at safe point")
	check(GameState.flags.has("SPIRE_CHEST_f07_bonus"), "legacy chest stays claimed")
	var hint: Dictionary = w.map_data.spire_switch_hint
	check(hint.id == room.switches[0].id and hint.label == "PAST LEVER", "marked approval lever")
	check(room.switches[0].at.x * 32 - 2*w.cam_offset.x > 166, "lever clear of hint")
	for state in ["  ON", "  OFF"]:
		check(ThemeDB.fallback_font.get_string_size(hint.label + state,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x <= 140, "badge fits "+state)
	for i in 4: await tap("move_up",8)
	await tap("move_right",8)
	await tap("confirm",1)
	check(room.toast_text.contains("Shift to Past") and not room.switches[0].timeline[1], "Present explains inactive lever")
	await tap("era_shift_prev",1)
	await tap("confirm",1)
	check(room.toast_text == hint.on and room.switches[0].timeline == [true,true,true], "Past ON carries forward")
	var saved := Vector2(GameState.px, GameState.py)
	main.enter_world("spire_f08", saved)
	await get_tree().process_frame
	await get_tree().process_frame
	check(w.spire_room.switches[0].timeline[2] and Vector2(GameState.px, GameState.py) == saved, "same layout restores in place")
	await tap("confirm",1)
	check(room.toast_text == hint.off and room.switches[0].timeline == [false,false,false], "Past OFF withdraws approval")

func check_office(mid: String) -> void:
	var room := w.spire_room
	check(w.map_w >= 48 and w.map_h >= 27 and room.hero_cell(w) == room.entry_at, mid + " entry")
	check(w.map_data.foes.size() in [5,6], mid + " optional packs")
	check(w.gear_floor.visible_slots(room) == 3, mid + " party present on arrival")
	var camera := w.cam_offset
	var panel := Rect2(605,292,154,129)
	GameState.px = (room.w - 4) * 16
	GameState.py = (room.h - 5) * 16 - 5
	w._update_camera()
	check(w.cam_offset.x > camera.x and w.cam_offset.y > camera.y, mid + " camera tracks both axes")
	check(w._minimap_rect().position.y < panel.position.y, mid + " minimap moves clear")
	var legacy := GameState._save_payload()
	legacy.erase("spire_expanded")
	legacy.px = 16
	legacy.py = 43 if mid == "spire_f01" else 27
	var old_crate := [3,2] if mid == "spire_f01" else [7,2]
	legacy.spire.rooms[mid] = {"blocks":{"crate":[old_crate,old_crate,old_crate]}}
	check(GameState._apply_save_payload(legacy), mid + " accepts legacy payload")
	main.enter_world(mid,Vector2(GameState.px,GameState.py))
	check(room.hero_cell(w) == room.entry_at and room.blocks[0].pos[1] == room.blocks[0].init, mid + " re-enters revised trial safely")
	var pos := Vector2(GameState.px,GameState.py)
	check(GameState._apply_save_payload(GameState._save_payload()) and pos == Vector2(GameState.px,GameState.py), mid + " migrates once")
	main.enter_world(mid,room.cell_center_px(room.blocks[0].init))
	check(w.can_stand(GameState.px, GameState.py) and room.hero_cell(w).distance_to(room.blocks[0].init) == 1, mid + " nearest clear cell")
	party(15)
