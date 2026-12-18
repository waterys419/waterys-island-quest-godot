extends "res://scripts/test_spire_warp.gd"
## Keep Main and BattleView processing normally, including during focus changes.

func bindings() -> Dictionary:
	var snapshot := {}
	for action in InputMap.get_actions():
		snapshot[action] = InputMap.action_get_events(action)
	return snapshot


func patrols(mid: String, expected: Array) -> void:
	check(GameState.map_id == mid and w.map_data.foes == expected, "All groups " + mid)
	check(GameState.foes_dead.is_empty() and w.run_cool == 0 and not w.in_battle, "Fresh room " + mid)
	var objects := []
	w._append_common_dungeon_entities_v2(objects, 0, 0, false)
	for foe in expected:
		check(not w._cave_foe_cleared(foe), "Live slot %d on %s" % [foe.slot, mid])
		var foot := w._foe_patrol_pos(foe) * 2 + Vector2(16, 28)
		check(objects.any(func(obj): return obj.tex != null and Rect2(obj.pos, obj.size).grow(6).has_point(foot)), "Sprite at " + str(foot) + mid)
		GameState.foes_dead[int(foe.slot)] = true
	w.run_cool = 1.0


func test_grotto() -> void:
	main.enter_world("cave_d", Vector2(-1,-1))
	var mole: Dictionary = w.map_data.foes[1]
	var pos := w._foe_patrol_pos(mole)
	GameState.px = pos.x
	GameState.py = pos.y
	w.run_cool = 0
	w.check_world_events()
	var b := main.battle_view
	if not check(b.active and b.enemy_key == "mole", "Grotto mole contact"): return
	b.step_confirm()
	b.foes[0].hp = 999
	b.foes[0].max_hp = 999
	for device in ["keyboard", "pad", "mouse", "timeout"]:
		if not check(b.bstate == "menu", "Ready to attack " + device): return
		b.menu_sel = 0
		b.step_confirm()
		if b.bstate == "target": b.step_confirm()
		if not check(b.bstate == "timing", "Ring " + device): return
		var ring = b.attack_timing
		if device == "keyboard": ring.button = 0
		var button: int = ring.button
		await get_tree().create_timer(0.18).timeout
		b.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
		var elapsed: float = ring.elapsed
		var anim := b.anim_t
		await get_tree().create_timer(1.1).timeout
		check(b._timing_prompt.is_visible_in_tree() and ring.paused and ring.elapsed == elapsed and b.anim_t == anim, "Visible pause " + device)
		b.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
		check(not ring.paused and ring.elapsed == 0 and ring.button == button and not ring.armed, "Restart same ring " + device)
		await get_tree().process_frame
		await get_tree().process_frame
		if device != "timeout":
			var event: InputEvent
			match device:
				"keyboard":
					event = InputEventKey.new()
					event.keycode = KEY_ENTER
				"pad":
					event = InputEventJoypadButton.new()
					event.button_index = button
				"mouse":
					event = InputEventMouseButton.new()
					event.button_index = MOUSE_BUTTON_LEFT
			b._timing_last_usec = Time.get_ticks_usec() - int((0.8-ring.elapsed)*1000000)
			event.pressed = true
			get_viewport().push_input(event)
			event.pressed = false
			get_viewport().push_input(event)
			check(ring.used and ring.result == "Perfect", "Fresh press " + device)
		await get_tree().create_timer(1.15).timeout
		check(ring.finished and b.bstate != "timing" and ring.results == ["Miss" if device == "timeout" else "Perfect"], "Resolved " + device)
		if device != "timeout":
			for i in 8:
				if b.bstate == "menu": break
				b.step_confirm()


func _ready() -> void:
	GameState.save_path = "user://playfix_%d.json" % Time.get_ticks_usec()
	AudioManager._headless = false
	SettingsManager.attack_timing = "normal"
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	menu = main.start_menu
	w = main.world_view
	await get_tree().process_frame
	party(18)
	GameState.recruit_warlock()
	main.enter_world("cave_d", Vector2(-1,-1))
	var original := bindings()
	select_item("Debug Room")
	portal()
	main.debug_room.start_fight()
	main.debug_room.battle._leave("run")
	finish()
	var groups := GameState._read_json_dict("res://data/spire_encounters.json")
	check(groups.size() == 29, "All non-boss rooms")
	for mid in groups:
		if mid.ends_with("_r2"): continue
		warp_to(int(mid.right(2)))
		patrols(mid, groups[mid])
	warp_to(14, false, 2)
	patrols("spire_f14", groups.spire_f14)
	select_item("Leave Test")
	portal()
	check(original == bindings() and not GameState.debug_room_active, "Practice and warp preserve actions")
	for mid in groups:
		main.enter_world(mid, Vector2(-1,-1))
		patrols(mid, groups[mid])
	await test_grotto()
	AudioManager.stop_music()
	AudioManager.stop_effects()
	for player in AudioManager.get_children():
		if player is AudioStreamPlayer:
			player.stop()
			player.stream = null
	main.queue_free()
	AudioManager._headless = true
	await get_tree().create_timer(0.8).timeout
	print("PLAYFIX checks=", checks, " failures=", failures)
	get_tree().quit(int(failures > 0))
