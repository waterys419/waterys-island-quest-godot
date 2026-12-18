extends "res://scripts/test_spire_checkpoint.gd"

var menu: StartMenu

func portal() -> void:
	check(main.debug_room.busy(), "Portal started")
	main.debug_room.fx._process(1.0)


func select_item(label: String) -> void:
	main._on_open_start_menu()
	menu.select_main_by_name(label)


func warp_to(n: int, arena_start := false, era := 1) -> void:
	select_item("Spire Test")
	check(menu.get_mode() == "spire_test", "Picker available")
	menu.warp.floor_no = n
	menu.warp.arena = arena_start
	menu.warp.era = era
	menu._refresh()
	for label in menu._sub_rows:
		check(label.get_minimum_size().x <= 288, "Picker fits: " + label.text)
	menu.step_confirm()
	var mid := "spire_f%02d" % n + ("_arena" if arena_start else "")
	check(GameState.map_id == mid and GameState.in_spire_test() and not w.paused, "Warp " + mid)
	check(w.can_stand(GameState.px, GameState.py), "Valid entry " + mid)
	check(GameState.spire.keys.is_empty() and GameState.spire.shards == 0 and GameState.spire.best_floor == n, "Fresh progress " + mid)
	check(GameState.flags.has("PORTAL") and GameState.flags.has("ERA_LENS"), "Portal and lens")
	if arena_start:
		check(not GameState.flags.has(w.map_data.bosses[0].flag), "Fresh arena " + mid)


func press(action: String) -> void:
	Input.action_press(action)
	menu.handle_input()
	Input.action_release(action)
	await get_tree().process_frame


func _ready() -> void:
	GameState.save_path = "user://warp_%d.json" % Time.get_ticks_usec()
	AudioManager._headless = false
	SettingsManager.battle_animation = "off"
	SettingsManager.attack_timing = "normal"
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	menu = main.start_menu
	w = main.world_view
	w.trigger_scenes.connect(func(s,a): events.append([s,a]))
	check_prompts()
	main.title_screen.select_option_by_name("DEBUG ROOM")
	portal()
	select_item("Spire Test")
	await press("move_left")
	check(menu.warp.floor_no == 30, "Floor wraps to 30")
	await press("move_down")
	await press("move_left")
	check(menu.warp.floor_no == 20, "Wing shortcut")
	await press("move_down")
	await press("move_right")
	check(menu.warp.map_id() == "spire_f20_arena", "Arena choice")
	await press("cancel")
	check(menu.get_mode() == "main" and GameState.map_id == "debug_room", "Cancel stays in room")
	menu.close_menu()
	for n in range(1,31):
		warp_to(n)
		check(GameState.active_party_ids() == [0,1,2] and GameState.member_lv(1) == GameState.lv, "Practice party F%d" % n)
		if n % 5 == 0: warp_to(n, true)
	check_art(true)
	warp_to(14, false, 0)
	check(GameState.spire.era == 0, "Past start")
	warp_to(14, false, 2)
	check(GameState.spire.era == 2, "Future start")
	warp_to(25, true)
	check(GameState.lv == 22 and not GameState.save_to_slot(1), "Upper wing party and save block")
	var boss: Dictionary = w.map_data.bosses[0]
	approach(boss)
	main.battle_view._lose_battle()
	main.battle_view.step_confirm()
	check(GameState.map_id == "spire_f25_arena" and not GameState.flags.has(boss.flag), "Retry from memory without a save")
	seed(4281)
	approach(boss)
	check(AudioManager.get_current_song() == "battle", "Battle music")
	check(play(main.battle_view, true), "Win a normal fight")
	check(AudioManager._victory_player.stream != null and GameState.flags.has(boss.flag), "Victory fanfare and flag")
	finish()
	pad(2)
	check(GameState.map_id == "spire_f26", "Unlocked stairs")
	warp_to(25, true)
	check(not GameState.gear_owned.has(30), "Retest discards loot")
	select_item("Leave Test")
	portal()
	check(main.title_screen.visible and not GameState.debug_room_active and not GameState.has_any_save(), "Back to title, no file")

	party(18)
	GameState.recruit_warlock()
	GameState.custom_hero_name = "Audrey"
	GameState.flags["SPIRE_F30_BOSS"] = true
	GameState.flags["SPIRE_CHEST_test"] = true
	GameState.spire.grant_key("spire_f30")
	GameState.spire.add_shards(77)
	main.enter_world("spire_f15_arena", Vector2(-1,-1))
	check(GameState.save_to_slot(2), "Fixture in slot 2")
	var path := GameState.save_path
	var digest := FileAccess.get_sha256(path)
	main.enter_world("spire_f14", Vector2(-1,-1))
	var old_room := w.spire_room
	old_room.water_level = 1
	old_room.persist_room_state()
	var old_spire := GameState.spire
	var old_state := GameState._save_payload().duplicate(true)
	var old_trail := GameState.trail.duplicate()
	select_item("Debug Room")
	portal()
	warp_to(30, true)
	check(GameState.lv == 18 and GameState.warlock_joined() and GameState.hero_name() == "Audrey", "Saved party retained")
	check(not GameState.flags.has("SPIRE_CHEST_test") and not GameState.spire.rooms.has("spire_f14"), "Chest and room reset")
	check(GameState.save_game() and not GameState.save_to_slot(2), "Autosave sandboxed")
	main._on_save_requested()
	check(main.dialogue_box.active and not main.slot_menu.visible, "Manual save blocked")
	finish()
	menu.close_menu()
	approach(w.map_data.bosses[0])
	check(AudioManager.get_current_song() == "final_boss", "Final boss theme")
	main.battle_view._lose_battle()
	main.battle_view.step_confirm()
	check(GameState.map_id == "spire_f30_arena", "Retry ignores real checkpoint")
	warp_to(14)
	check(w.spire_room.water_level == 0 and old_room.water_level == 1, "Real puzzle unchanged")
	select_item("Leave Test")
	portal()
	check(w.spire_room == old_room and GameState.spire == old_spire, "Original runtime objects restored")
	check(GameState._save_payload() == old_state and GameState.trail == old_trail, "Real party, position and progress restored")
	check(not GameState.in_spire_test() and not GameState.debug_room_active and GameState.active_slot == 2, "Save guards released on original slot")
	check(FileAccess.get_sha256(path) == digest and not FileAccess.file_exists(GameState.slot_path(1)), "Slot bytes unchanged")
	GameState.spire.last_enemy = "snowstorm_intern"
	check_art(false)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	AudioManager.stop_music()
	AudioManager.stop_effects()
	# The accelerated portal steps can finish before the title fade has run.
	for player in AudioManager.get_children():
		if player is AudioStreamPlayer:
			player.stop()
			player.stream = null
	main.queue_free()
	AudioManager._headless = true
	await get_tree().create_timer(0.8).timeout
	print("SPIRE_WARP checks=", checks, " failures=", failures)
	get_tree().quit(int(failures > 0))


func check_prompts() -> void:
	const Art = preload("res://scripts/spire_draw.gd")
	var room := SpireRoom.new()
	room.room_lens = true
	var pad := InputEventJoypadButton.new()
	pad.pressed = true
	var key := InputEventKey.new()
	key.keycode = KEY_E
	key.pressed = true
	var box := DialogueBox.new()
	add_child(box)
	for row in [
		["DualSense", "", "L1", "R1"],
		["Xbox", "", "LB", "RB"],
		["Wireless Controller", "030000004c0500000000000000000000", "L1", "R1"],
		["Nintendo Switch Pro", "", "L", "R"],
		["", "", "Q", "E"],
	]:
		if row[0] == "": InputPrompts.observe(key)
		else: InputPrompts.observe(pad,row[0],row[1])
		var pair := "%s/%s" % [row[2],row[3]] if InputPrompts.last_pad else "E/Q"
		var label: String = Art.era_label(room)
		check(label.ends_with("["+pair+"]"), "HUD "+pair)
		check(ThemeDB.fallback_font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,11).x < 150,"HUD fits")
		box.start_scenes(["spire_era_lens_found","spire_f30_after"])
		var lines := ""
		for i in box._boxes.size():
			box._box_idx = i
			box._load_current_box()
			lines += box._full_text
		check(("[%s] goes forward" % row[3]) in lines and ("[%s] goes back" % row[2]) in lines, "Lens directions "+pair)
		check((pair+" shift between") in lines, "Horizon Lens "+pair)
	box.free()
	room.era_locked = true
	check(Art.era_label(room).ends_with("[LOCK]"), "Locked HUD")
	room.era_locked = false
	room.room_lens = false
	check("[" not in Art.era_label(room), "No lens HUD")


func check_art(testing: bool) -> void:
	var seen := {}
	for mid in DataStore.maps:
		if not str(mid).begins_with("spire_f"): continue
		var room := DataStore.get_map(mid)
		if testing: main.debug_room.start_spire_test(mid, 1)
		else: main.enter_world(mid, Vector2(-1,-1))
		check(GameState.map_id == mid and GameState.in_spire_test() == testing, "Entry "+mid)
		var old_era := GameState.spire.era
		if not room.get("signs", []).is_empty():
			for era in 3:
				GameState.spire.era = era
				var objects := []
				w._append_common_dungeon_entities_v2(objects, 0, 0, false)
				var wing := (int(room.spire_floor) - 1) / 10 + 1
				var path := "objects/signpost.png" if wing == 1 else "spire/wing%d-notice-%s.png" % [wing, SpireState.ERA_NAMES[era].to_lower()]
				var sign := AssetStore.get_v2_tex(path)
				for i in room.signs.size():
					check(sign != null and objects[i].tex == sign, "Sign "+mid+" "+path)
		for pack in room.get("bosses", []) + room.get("foes", []):
			for k in pack.group:
				if seen.has(k): continue
				seen[k] = true
				check(not DataStore.get_enemy(k).is_empty(), "Enemy "+k)
				if k == "tidebinder":
					check_frames(k, "tidebinder_past", SpireState.ERA_PAST)
					check_frames(k, "tidebinder_future", SpireState.ERA_FUTURE)
				else:
					check_frames(k, k, SpireState.ERA_PRESENT)
		GameState.spire.era = old_era
	check(seen.size() == 16, "All patrols and bosses")


func check_frames(key: String, expected: String, era: int) -> void:
	GameState.spire.era = era
	# A fallback can be non-null. Check the source sheet and the frame column.
	var field := AssetStore.get_v2_foe_frame(key)
	var sheet := AssetStore.get_v2_tex("field/"+expected+".png")
	check(sheet != null and field is AtlasTexture and field.atlas == sheet, "Field sheet "+expected)
	var classic_field := w._classic_foe_frame(key)
	check(classic_field is AtlasTexture and classic_field.atlas == sheet, "Classic field "+expected)
	sheet = AssetStore.get_v2_tex("battle/"+expected+".png")
	for hit in [false, true]:
		var frame := BattleStage.foe_frame(key, hit, era)
		check(main.battle_view._classic_foe_frame(expected, hit) == frame, "Classic battle "+expected)
		check(sheet != null and frame is AtlasTexture and frame.atlas == sheet
			and frame.region.position.x == (sheet.get_width()/2 if hit else 0), "Battle sheet "+expected)
