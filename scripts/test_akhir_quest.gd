extends Node
## End-to-end automated test for Akhir's Quest (1C Frost Scout, 2A Akhir's Taper, 3B Frozen Reliquary).
var failures: Array[String] = []
var _watchdog_frames := 0

func _process(_delta: float) -> void:
	_watchdog_frames += 1
	if _watchdog_frames > 240:
		push_error("AKHIR_QUEST_TIMEOUT: watchdog triggered")
		get_tree().quit(2)

func check(ok: bool, note: String) -> void:
	if not ok:
		failures.append(note)
		push_error("AKHIR_QUEST_FAIL: " + note)

func _ready() -> void:
	call_deferred("run")

func flood(w, start: Vector2) -> Dictionary:
	var seen: Dictionary = {start: start}
	var queue: Array[Vector2] = [start]
	var head := 0
	while head < queue.size():
		var here := queue[head]
		head += 1
		for dir in [Vector2(4, 0), Vector2(-4, 0), Vector2(0, 4), Vector2(0, -4)]:
			var to: Vector2 = here + dir
			if not seen.has(to) and w.can_stand(to.x, to.y):
				seen[to] = here
				queue.append(to)
	return seen

func near(seen: Dictionary, target: Vector2) -> Vector2:
	var best := Vector2(-10000, -10000)
	for v in seen:
		if v.distance_to(target) < best.distance_to(target):
			best = v
	return best

func route(seen: Dictionary, end: Vector2) -> Array[Vector2]:
	var result: Array[Vector2] = [end]
	var now := end
	while seen[now] != now:
		now = seen[now]
		result.push_front(now)
	return result

func drain(main) -> void:
	for i in 60:
		if not main.dialogue_box.active: return
		main.dialogue_box.advance()
	check(false,"Akhir dialogue stalled")


func run() -> void:
	AudioManager._headless = true
	GameState.save_path = "user://akhir_quest_test.json"
	SettingsManager.set_config_path("user://akhir_quest_test.cfg")
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame

	GameState.new_game(0)
	GameState.join_waterys()
	GameState.flags["ISLE_LANDED"] = true
	GameState.flags["AKHIR_MET"] = true
	# Match a return visit before the Warden, with no dog quest or third member.
	main.enter_world("shrine_f", Vector2(36,76))
	check(main.world_view.try_interact(),"Talk to Akhir")
	check(main.choice_menu.active and main.choice_menu.options.has("Temple trouble"),"Visible quest lead before Warden")
	if main.choice_menu.options.has("Temple trouble"):
		main.choice_menu.choose(3)
		check(main.dialogue_box.active and "Warden" in main.dialogue_box._full_text, "Akhir explains the prerequisite")
		drain(main)
	else:
		main.choice_menu.choose(-1)
	check(not GameState.flags.has("AKHIR_QUEST") and not main.world_view.paused,"hint does not start the quest")

	# Frost Scout must not appear on Floor 2 before AKHIR_QUEST
	var w = main.world_view
	w.load_map("shrine_f_b2", Vector2(272, 64))
	w.run_cool = 0.0
	var triggered := []
	w.trigger_scenes.connect(func(sc, act): triggered.append([sc, act]))
	w.check_world_events()
	check(triggered.is_empty(), "Frost Scout does not trigger before AKHIR_QUEST")

	# 2. After WARDEN, Akhir offers quest -> accept -> Frost Scout active -> defeat -> Akhir's Taper
	GameState.flags["WARDEN"] = true
	main.enter_world("shrine_f", Vector2(36,76))
	check(w.try_interact(),"Return to Akhir")
	check(main.choice_menu.options.size() == 4 and main.choice_menu.options[3] == "Temple trouble", "Akhir offers 'Temple trouble' after WARDEN")
	main.choice_menu.choose(3)
	check(main.dialogue_box._action_tag == "akhir_accept_quest","Actual quest offer")
	drain(main)
	check(GameState.qstate == 0 and not GameState.gamersnacks_joined,"independent of Coldmountain and Gamersnacks")
	check(GameState.flags.has("AKHIR_QUEST"), "AKHIR_QUEST flag set")

	# Frost Scout triggers on shrine_f_b2 once AKHIR_QUEST is active
	w.load_map("shrine_f_b2", Vector2(272, 64))
	w.run_cool = 0.0
	triggered.clear()
	w.check_world_events()
	check(not triggered.is_empty() and triggered[0][1] == "start_boss:frost_scout", "Frost Scout mini-boss triggers on Floor 2")
	var scout := DataStore.get_enemy("frost_scout")
	check(int(scout.get("hp", 0)) == 150 and int(scout.get("behaviour", 0)) == 18, "Frost Scout stats & behaviour 18")
	check(AssetStore.get_v2_foe_frame("frost_scout", 0) != null and AssetStore.get_v2_battle_foe_frame("frost_scout", false) != null, "Frost Scout approved drone art loads")

	# Return to Akhir after defeating Frost Scout -> receive Akhir's Taper
	GameState.flags["AKHIR_DRONE"] = true
	main.enter_world("shrine_f", Vector2(36,76))
	check(w.try_interact(),"Return after Frost Scout")
	check(main.choice_menu.options.size() == 4 and main.choice_menu.options[3] == "Report back", "Akhir shows 'Report back' after Frost Scout")
	main.choice_menu.choose(3)
	drain(main)
	check(GameState.flags.has("AKHIR_TAPER"), "AKHIR_TAPER key item flag granted")

	# 3. Locked Tortuga Temple gate: solid before unlock, opens with Akhir's Taper
	GameState.flags.erase("AKHIR_TAPER")
	w.load_map("locked_shrine", Vector2(120, 74))
	GameState.face = 1
	check(w._solid_tile(15, 4) and w._solid_tile(16, 4), "locked_shrine north gate solid before unlock")
	triggered.clear()
	w.try_interact()
	check(not triggered.is_empty() and triggered[0][0] == ["altar_future"] and triggered[0][1] == "", "altar stays locked without AKHIR_TAPER")

	GameState.flags["AKHIR_TAPER"] = true
	triggered.clear()
	w.try_interact()
	check(not triggered.is_empty() and triggered[0][0] == ["locked_shrine_unlock"] and triggered[0][1] == "unlock_locked_shrine", "altar triggers unlock with AKHIR_TAPER")
	main._on_dialogue_finished("unlock_locked_shrine")
	check(GameState.flags.has("LOCKED_SHRINE_OPEN"), "LOCKED_SHRINE_OPEN flag set")
	check(not w._solid_tile(15, 4) and not w._solid_tile(16, 4), "north passage opens after Akhir's Taper")

	# Walk from locked_shrine into locked_shrine_b1 via north pad
	var seen_ls := flood(w, Vector2(120, 74))
	var pad_ls: Dictionary = w.map_data.pads[-1]
	var target_ls := near(seen_ls, w._pad_rect_px(pad_ls).get_center() - Vector2(8, 13))
	for pos in route(seen_ls, target_ls):
		w._step_x(pos.x - GameState.px, false)
		w._step_y(pos.y - GameState.py, false)
	w.check_world_events()
	check(GameState.map_id == "locked_shrine_b1", "walking north in locked_shrine enters locked_shrine_b1")

	# 4. Flood-fill reachability, pad traversal, chests, boss, and save/load on all 4 Frozen Reliquary floors!
	for i in range(3):
		GameState.flags["RELIQUARY_GUARD_%d" % i] = true
	var floors := ["locked_shrine_b1", "locked_shrine_b2", "locked_shrine_b3", "locked_shrine_b4"]
	for fid in floors:
		var m: Dictionary = DataStore.get_map(fid)
		check(not m.is_empty(), "registered " + fid)
		var spawn := Vector2(m.spawn_px[0], m.spawn_px[1])
		w.load_map(fid, spawn)
		w.run_cool = 999
		check(w.can_stand(GameState.px, GameState.py), "safe spawn " + fid)
		var seen := flood(w, spawn)
		for chest in m.chests:
			var cp: Vector2 = w._entity_px(chest)
			check(near(seen, cp).distance_to(cp) < 20, "reachable chest %s/%s" % [fid, chest.id])
		for pad in m.pads:
			var pr: Rect2 = w._pad_rect_px(pad)
			var tgt := near(seen, pr.get_center() - Vector2(8, 13))
			check(Rect2(tgt + Vector2(4, 10), Vector2(8, 6)).intersects(pr), "reachable pad " + pad.id)
			var pts := route(seen, tgt)
			w.load_map(fid, spawn)
			w.run_cool = 999
			for pos in pts:
				w._step_x(pos.x - GameState.px, false)
				w._step_y(pos.y - GameState.py, false)
				check(Vector2(GameState.px, GameState.py).distance_to(pos) < 0.1, "walk edge " + fid)
			w.check_world_events()
			check(GameState.map_id == pad.target, "pad %s reaches %s" % [pad.id, pad.target])
			w.run_cool = 999
			check(w.can_stand(GameState.px, GameState.py), "safe destination " + pad.id)
			w.check_world_events()
			check(GameState.map_id == pad.target, "no arrival bounce " + pad.id)
		# Save/load persistence on every floor
		w.load_map(fid, spawn)
		GameState.save_game()
		GameState.map_id = "town_a"
		check(GameState.load_game(), "save/load succeeds on " + fid)
		check(GameState.map_id == fid and GameState.flags.has("AKHIR_TAPER") and GameState.flags.has("LOCKED_SHRINE_OPEN"), "floor & quest flags persist on " + fid)

	# 5. Cinderkeeper boss, sprites, Hearthlight Shawl armor (+5 DEF for Waterys, NOT weapon), and Warm Brazier!
	var ck := DataStore.get_enemy("cinderkeeper")
	check(int(ck.get("hp", 0)) == 430 and int(ck.get("behaviour", 0)) == 19, "Cinderkeeper stats & behaviour 19")
	var cf := AssetStore.get_v2_foe_frame("cinderkeeper", 0)
	var cb0 := AssetStore.get_v2_battle_foe_frame("cinderkeeper", false)
	var cb1 := AssetStore.get_v2_battle_foe_frame("cinderkeeper", true)
	check(cf != null and cf.get_width() == 64 and cf.get_height() == 64, "Cinderkeeper 64x64 field sprite loads")
	check(cb0 != null and cb1 != null and cb0.get_width() == 80 and cb0.get_height() == 80, "Cinderkeeper 80x80 battle sprites load")

	var shawl := DataStore.get_gear(24)
	check(str(shawl.get("name", "")) == "Hearthlight Shawl", "Hearthlight Shawl gear 24 exists")
	check(str(shawl.get("slot", "")) == "robes" and int(shawl.get("member", -1)) == GameState.WATERYS_MEMBER and int(shawl.get("stat", -1)) == 1 and int(shawl.get("amt", 0)) == 5, "Hearthlight Shawl is Waterys robes armor +5 DEF (not weapon)")
	var def_before := GameState.member_def(GameState.WATERYS_MEMBER)
	GameState.give_gear(24)
	GameState.equip_gear(GameState.WATERYS_MEMBER, "robes", 24)
	check(GameState.member_def(GameState.WATERYS_MEMBER) == def_before + 5, "Equipping Hearthlight Shawl adds +5 DEF to Waterys")

	# Warm Sanctuary Brazier heals full HP & EN after Cinderkeeper!
	GameState.flags["CINDERKEEPER"] = true
	GameState.member_set_hp(0, 1)
	GameState.member_set_hp(GameState.WATERYS_MEMBER, 1)
	w.load_map("locked_shrine_b4", Vector2(464, 74))
	GameState.face = 1
	triggered.clear()
	w.try_interact()
	check(not triggered.is_empty() and triggered[0][0] == ["reliquary_brazier_warm"], "Warm Sanctuary Brazier triggers warm scene")
	check(GameState.member_hp(0) == GameState.member_max_hp(0) and GameState.member_hp(GameState.WATERYS_MEMBER) == GameState.member_max_hp(GameState.WATERYS_MEMBER), "Warm Sanctuary Brazier heals party to full HP")

	if failures.is_empty():
		print("AKHIR_QUEST_OK: quest gating, Frost Scout, Akhir's Taper, Locked Tortuga Temple gate, 4 Frozen Reliquary floors, Cinderkeeper, Hearthlight Shawl, Warm Brazier, and save/load all verified!")
	else:
		print("AKHIR_QUEST_FAILED: %d failures" % failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)
