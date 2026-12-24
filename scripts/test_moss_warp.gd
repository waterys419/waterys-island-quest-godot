extends Node
## Debug Room "Mossback Test": from a low-level save that has never met the Founder, warp to every floor, walk the
## stairs, lose and win, then leave by the menu, by the woods' edge and to the title. The real session, its map and
## its save file must come back exactly, without one Mossback flag.
var checks := 0
var failures := 0
var main
var w
var menu
var room


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("MOSS_WARP_FAIL: " + message)


func state() -> Dictionary:
	var d := {}
	for prop in GameState.get_property_list():
		if int(prop.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE and not GameState.get(prop.name) is Object:
			var v = GameState.get(prop.name)
			d[prop.name] = v.duplicate(true) if (v is Array or v is Dictionary) else v
	d["spire"] = GameState.spire.serialize()
	return d


func portal() -> void:
	check(room.busy(), "portal plays")
	room.fx._process(1.0)
	await get_tree().process_frame
	await get_tree().process_frame


func select(label: String) -> void:
	main._on_open_start_menu()
	menu.select_main_by_name(label)


func press(action: String) -> void:
	Input.action_press(action)
	menu.handle_input()
	Input.action_release(action)
	await get_tree().process_frame


func finish() -> void:
	for i in 60:
		if not main.dialogue_box.active: return
		main.dialogue_box.advance()


func warp(n: int) -> void:
	select("Mossback Test")
	check(menu.get_mode() == "moss_test", "picker open")
	menu.moss_warp.floor_no = n
	menu._refresh()
	for label in menu._sub_rows:
		check(label.get_minimum_size().x <= 288, "picker fits: " + label.text)
	menu.step_confirm()
	check(GameState.map_id == "mossback_f%d" % n and GameState.moss_test and GameState.in_spire_test() and not w.paused, "warp F%d" % n)
	check(w.can_stand(GameState.px, GameState.py), "standing F%d" % n)
	check(GameState.active_party_ids().size() >= 3, "full party F%d" % n)
	for mid in GameState.active_party_ids():
		check(GameState.member_lv(mid) >= 17 + n and GameState.member_hp(mid) == GameState.member_max_hp(mid), "member %d ready F%d" % [mid, n])
	check(not GameState.flags.has("MOSS_GIANT") and not GameState.flags.has("SHELL_WARD") and GameState.flags.has("MOSS_BORER") == (n > 3), "progress F%d" % n)


func step_on(id: String) -> void:
	for p in w.map_data.pads:
		if p.id == id:
			var c: Vector2 = w._pad_rect_px(p).get_center()
			GameState.px = c.x - 8
			GameState.py = c.y - 13
	w._latched_pads.clear()
	w.run_cool = 0
	w.check_world_events()


func same(before: Dictionary, what: String) -> void:
	var now := state()
	for k in before:
		check(var_to_str(before[k]) == var_to_str(now.get(k)), what + ": " + str(k) + " changed")
	for f in GameState.flags:
		check(not (str(f).begins_with("MOSS_") or f in ["FOUNDER", "SHELL_WARD"]), what + ": flag leaked " + str(f))


func _ready() -> void:
	call_deferred("run")


func run() -> void:
	AudioManager._headless = true
	GameState.save_path = "user://moss_warp_%d.json" % Time.get_ticks_usec()
	SettingsManager.battle_animation = "off"
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	menu = main.start_menu
	w = main.world_view
	room = main.debug_room

	# An early game: level 5, Waterys only, inside a fogged dungeon floor.
	GameState.new_game(1, false)
	GameState.lv = 5
	GameState.join_waterys(5)
	GameState.give_gear(0)
	GameState.gold = 123
	GameState.flags["MELTED"] = true
	var m := DataStore.get_map("cave_d")
	main.enter_world("cave_d", Vector2(m.spawn_px[0], m.spawn_px[1]))
	finish()
	w._update_camera()
	GameState.save_game()
	var path := GameState.save_path
	var digest := FileAccess.get_sha256(path)
	check(not digest.is_empty(), "real save written")
	var before := state()
	var real_moss = w.moss
	check(menu.main_label(menu.MAIN_OPTS.find("Talk")) == "Talk", "no test entry outside the room")
	select("Debug Room")
	await portal()
	check(GameState.map_id == "debug_room", "in the room")

	# The picker, by buttons.
	select("Mossback Test")
	await press("move_up")
	check(menu.moss_warp.floor_no == 5, "wraps to F5")
	await press("move_down")
	check(menu.moss_warp.floor_no == 1, "wraps to F1")
	await press("cancel")
	check(menu.get_mode() == "main" and GameState.map_id == "debug_room", "cancel")
	menu.close_menu()

	# F1's arrival scene plays, and the stairs join all five floors.
	warp(1)
	w.check_world_events()
	check(main.dialogue_box.active, "arrival scene")
	finish()
	check(GameState.flags.has("MOSS_INSIDE"), "arrival scene done")
	GameState.flags["MOSS_BORER"] = true
	for n in range(1, 5):
		var up := ""
		for p in w.map_data.pads:
			if str(p.target) == "mossback_f%d" % (n + 1): up = p.id
		step_on(up)
		check(GameState.map_id == "mossback_f%d" % (n + 1), "stairs F%d to F%d" % [n, n + 1])
	for n in range(1, 6): warp(n)

	# Saving stays in memory; a lost fight retries here.
	check(GameState.save_game() and not GameState.save_to_slot(1), "saves blocked")
	main._on_save_requested()
	check("Mossback tests never save." in main.dialogue_box._full_text and not main.slot_menu.visible, "save message")
	finish()
	menu.close_menu()
	warp(2)
	var foe: Dictionary = w.map_data.foes[0]
	w.start_battle.emit(str(foe.enemy), int(foe.slot), w._entity_px(foe), foe.get("group", [foe.enemy]))
	check(main.battle_view.active, "fight starts")
	main.battle_view._lose_battle()
	main.battle_view.step_confirm()
	check(GameState.map_id == "mossback_f2" and GameState.moss_test, "loss retries on the floor")

	# Calming the giant, then the menu exit.
	warp(5)
	preload("res://scripts/mossback.gd").on_action(main, "giant")
	check(GameState.map_id == "ow_present" and GameState.flags.has("SHELL_WARD"), "ending plays in the sandbox")
	warp(5)
	select("Leave Test")
	await portal()
	same(before, "menu exit")
	check(w.map_data.id == "cave_d" and w.moss == real_moss and not GameState.debug_room_active and not GameState.in_spire_test(), "back on the real map")

	# Walking out of the woods also ends the test.
	select("Debug Room")
	await portal()
	warp(1)
	GameState.flags["MOSS_INSIDE"] = true
	step_on("moss_f1_exit")
	check(GameState.map_id == "mossback_f1", "the edge never loads the overworld")
	await portal()
	same(before, "edge exit")
	check(w.map_data.id == "cave_d" and FileAccess.get_sha256(path) == digest, "save file untouched")

	# A stronger party is never lowered, and a Spire test after a Mossback one is a Spire test.
	GameState.lv = 30
	GameState.member_state[GameState.WATERYS_MEMBER].lv = 31
	select("Debug Room")
	await portal()
	warp(3)
	check(GameState.lv == 30 and GameState.member_lv(GameState.WATERYS_MEMBER) == 31, "levels kept")
	room.start_spire_test("spire_f01", 1)
	check(GameState.map_id == "spire_f01" and not GameState.moss_test and not GameState.flags.has("MOSS_OPEN"), "Spire test after it")
	select("Leave Test")
	await portal()

	# From the title: a practice party, and back to the title.
	main._show_title()
	main.title_screen.select_option_by_name("DEBUG ROOM")
	await portal()
	warp(4)
	select("Leave Test")
	await portal()
	check(main.title_screen.visible and not GameState.debug_room_active and not GameState.moss_test, "back to the title")
	check(FileAccess.get_sha256(path) == digest, "save file untouched at the end")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("MOSS_WARP checks=", checks, " failures=", failures)
	get_tree().quit(int(failures > 0))
