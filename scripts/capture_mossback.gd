extends "res://scripts/test_mossback.gd"
## Screenshots for the Mossback build report: MOSS_SHOTS=<dir> MOSS_STAGE=m1|m2|m3|m4 (private display only).

func snap(id: String) -> void:
	w.queue_redraw()
	main.battle_stage.visible = b.active
	main.battle_stage.queue_redraw()
	if main.dialogue_box.active and main.dialogue_box._shown_chars < main.dialogue_box._full_text.length():
		main.dialogue_box.advance()
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	check(img.save_png(OS.get_environment("MOSS_SHOTS") + "/" + id + ".png") == OK, id)


func at(map_id: String, tile: Vector2i) -> void:
	main.enter_world(map_id, Vector2(tile.x * 8 - 4, tile.y * 8 - 10))
	w.anim_t = 1.0
	w._update_camera()


func run() -> void:
	AudioManager._headless = true
	GameState.save_path = "user://mossback_shots_%d.json" % Time.get_ticks_usec()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	w = main.world_view
	b = main.battle_view
	GameState.new_game(0, false)
	GameState.join_waterys()
	GameState.join_gamersnacks()
	var stage := OS.get_environment("MOSS_STAGE")
	if stage == "m1":
		at("ow_present", Vector2i(42, 29))
		await snap("m1-overworld-locked")
		step_on(pad("ow_present", "ow_mossback"))
		await snap("m1-sleeping-woods")
		drain()
		at("ow_present", Vector2i(28, 31))
		await snap("m1-turtle-town-woods-grove")
		at("forest_b", Vector2i(6, 11))
		await snap("m1-turtle-town-woods")
		for f in ["TUCK", "LANTERN", "EMBER", "FOREMAN", "PORTAL", "FUT_ARRIVED", "FOUNDER", "PAST_END"]:
			GameState.flags[f] = true
		at("ow_present", Vector2i(42, 29))
		w.check_world_events()
		await snap("m1-tremor")
		drain()
		at("ow_present", Vector2i(48, 30))
		await snap("m1-overworld-open")
		at("mossback_f1", Vector2i(30, 34))
		await snap("m1-f1-entrance")
		at("mossback_f1", Vector2i(30, 24))
		await snap("m1-f1-ravine")
	if stage == "rim":
		for f in ["MOSS_OPEN", "MOSS_INSIDE", "FOUNDER"]:
			GameState.flags[f] = true
		var moss = w.moss
		moss.set_phase(1, true, 1.5)
		at("mossback_f1", Vector2i(34, 45))
		await snap("rim-entrance")
		at("mossback_f1", Vector2i(36, 32))
		await snap("rim-basin")
		moss.set_phase(1, false, 1.5)
		await snap("rim-basin-breath-out")
		moss.set_phase(1, true, 1.5)
		at("mossback_f1", Vector2i(9, 31))
		await snap("rim-west")
		at("mossback_f1", Vector2i(55, 12))
		await snap("rim-lookout")
		at("mossback_f2", Vector2i(31, 28))
		await snap("crown-meadow")
		at("mossback_f2", Vector2i(10, 42))
		await snap("crown-arrival")
		moss.set_phase(3, true, 2.0)
		at("mossback_f2", Vector2i(26, 41))
		await snap("crown-fern-tunnel")
		at("mossback_f2", Vector2i(59, 36))
		await snap("crown-trunk")
	if stage == "m2":
		for f in ["MOSS_OPEN", "MOSS_INSIDE", "FOUNDER"]:
			GameState.flags[f] = true
		var moss = w.moss
		moss.set_phase(1, true, 1.5)
		at("mossback_f1", Vector2i(34, 45))
		await snap("m2-f1-entrance-over-the-neck")
		moss.set_phase(0, false, 1.5)
		at("mossback_f1", Vector2i(36, 32))
		await snap("m2-f1-seam-breath-out")
		moss.set_phase(1, true, 1.5)
		await snap("m2-f1-seam-breath-in")
		moss.set_phase(3, true, 3.0)
		at("mossback_f1", Vector2i(27, 22))
		await snap("m2-f1-held-breath-spiral")
		moss.set_phase(1, true, 1.0)
		at("mossback_f1", Vector2i(9, 30))
		await snap("m2-f1-west-ridge")
		moss.set_phase(0, true, MOSS.IN - 0.1)
		at("mossback_f1", Vector2i(9, 24))
		tick_until(func(): return GameState.py > 28 * 8, 1.0)
		w._update_camera()
		await snap("m2-f1-tumble-into-the-seam")
		at("mossback_f1", Vector2i(57, 35))
		moss.set_phase(0, true, MOSS.IN - 0.02)
		tick_until(func(): return GameState.py < 24 * 8, 3.0)
		w._update_camera()
		await snap("m2-f1-exhale-express-raft")
		tick_until(func(): return moss.ride.is_empty(), 3.0)
		w._update_camera()
		await snap("m2-f1-east-lookout")
		moss.set_phase(1, true, 1.0)
		at("mossback_f1", Vector2i(7, 7))
		await snap("m2-f1-secret-thicket")
		at("mossback_f1", Vector2i(5, 3))
		await snap("m2-f1-hatchling-nest")
		at("mossback_f1", Vector2i(9, 44))
		await snap("m2-f1-sunning-rock")
		moss.set_phase(0, false, 1.0)
		at("mossback_f2", Vector2i(10, 42))
		await snap("m2-f2-arrival-glade")
		moss.set_phase(2, false, 0.2)
		moss.bell_ring = 1.2
		moss.bell_double = true
		at("mossback_f2", Vector2i(33, 27))
		await snap("m2-f2-crown-meadow-bell")
		moss.bell_ring = 0.0
		moss.set_phase(0, false, 1.0)
		at("mossback_f2", Vector2i(10, 18))
		await snap("m2-f2-fern-curtain-shut")
		moss.set_phase(0, true, 1.0)
		await snap("m2-f2-fern-curtain-open")
		moss.set_phase(3, true, 2.0)
		at("mossback_f2", Vector2i(26, 41))
		await snap("m2-f2-held-breath-fern-tunnel")
		at("mossback_f2", Vector2i(31, 50))
		await snap("m2-f2-moonfern-glade")
		at("mossback_f2", Vector2i(34, 8))
		await snap("m2-f2-fallen-giant")
		at("mossback_f2", Vector2i(62, 38))
		moss.set_phase(0, true, MOSS.IN - 0.02)
		tick_until(func(): return not moss.ride.is_empty() and moss.ride.t > 30.0, 1.0)
		w._update_camera()
		await snap("m2-f2-trunk-updraft")
		tick_until(func(): return moss.ride.is_empty(), 2.0)
		at("mossback_f2", Vector2i(60, 9))
		await snap("m2-f2-trunk-top")
		step_on(pad("mossback_f2", "moss_f2_knot"))
		await snap("m2-f2-knot-hole-dark")
		drain()
		GameState.lv = 20
		GameState.join_waterys(20)
		GameState.join_gamersnacks(20)
		GameState.heal_all()
		GameState.map_id = "mossback_f1"
		b.begin_battle_group(["moss_tortlet", "shell_mite"], 9105, "moss_tortlet")
		await snap("m2-battle-tortlet-mite")
		b.begin_battle_group(["elder_mossling", "elder_sprout"], 9104, "elder_mossling")
		await snap("m2-battle-elders")
	if stage == "m3":
		for f in ["MOSS_OPEN", "MOSS_INSIDE", "FOUNDER"]:
			GameState.flags[f] = true
		var moss = w.moss
		at("mossback_f3", Vector2i(10, 9))
		moss.set_beat(0.02)
		await snap("m3-f3-arrival-hollow")
		at("mossback_f3", Vector2i(34, 26))
		moss.set_beat(0.03)
		await snap("m3-f3-amber-hall-heartbeat")
		at("mossback_f3", Vector2i(53, 30))
		moss.set_beat(0.05)
		await snap("m3-f3-pulse-gates-shut")
		moss.set_beat(MOSS.DUB + 0.25)
		await snap("m3-f3-pulse-gates-open")
		at("mossback_f3", Vector2i(46, 15))
		moss.set_beat(MOSS.DUB + 0.2, 1.6)
		moss.toast = "Its heart races while foes are near. The gates stay shut."
		moss.toast_time = 2.0
		await snap("m3-f3-heart-racing")
		at("mossback_f3", Vector2i(58, 8))
		await snap("m3-f3-amber-window")
		at("mossback_f3", Vector2i(20, 7))
		await snap("m3-f3-secret-root-curtain")
		at("mossback_f3", Vector2i(18, 46))
		await snap("m3-f3-sap-pools")
		at("mossback_f3", Vector2i(48, 44))
		moss.beats = 30
		moss.drum_hits = [[0, 29], [1, 30]]
		moss.set_beat(0.05)
		moss.toast = "BOOM! BOOM!  (next drum, next beat)"
		moss.toast_time = 1.4
		await snap("m3-f3-echo-drums")
		GameState.flags["MOSS_DRUMS"] = true
		moss.drum_hits = []
		moss.toast_time = 0.0
		at("mossback_f3", Vector2i(60, 44))
		await snap("m3-f3-borer-den")
		at("mossback_f3", Vector2i(66, 44))
		w.run_cool = 0
		w.check_world_events()
		await snap("m3-f3-borer-intro")
		drain()
		await snap("m3-battle-shell-borer")
		b.enemy_turn_pos = 0
		b.b_turn = 1
		b._enemy_act()
		await snap("m3-battle-borer-spins-up")
		main._on_battle_ended("win", 254)
		drain()
		GameState.lv = 20
		GameState.join_waterys(20)
		GameState.join_gamersnacks(20)
		GameState.heal_all()
		GameState.map_id = "mossback_f3"
		b.begin_battle_group(["sap_slime", "cold_spike_drone"], 9124, "sap_slime")
		await snap("m3-battle-slime-drone")
		b.active = false
		at("mossback_f4", Vector2i(8, 9))
		await snap("m3-f4-arrival")
		at("mossback_f4", Vector2i(33, 10))
		moss.sap = "RV"
		moss.sap_from = "RA"
		moss.sap_seen = ["RA", "RV"]
		moss.set_beat(0.3)
		await snap("m3-f4-four-chambers")
		at("mossback_f4", Vector2i(25, 11))
		await snap("m3-f4-valve-flap")
		at("mossback_f4", Vector2i(45, 9))
		await snap("m3-f4-root-door-shut")
		at("mossback_f4", Vector2i(54, 33))
		await snap("m3-f4-seed-slope")
		moss.tremor(w)
		moss.shake = 0.6
		for k in moss.seeds:
			k.roll = 0.2
		await snap("m3-f4-tremor-rolls-the-seeds")
		at("mossback_f4", Vector2i(54, 40))
		moss.tremor(w)
		for k in moss.seeds:
			k.roll = 0.0
		await snap("m3-f4-seeds-at-the-foot")
		GameState.flags["MOSS_ROOTDOOR"] = true
		at("mossback_f4", Vector2i(56, 8))
		await snap("m3-f4-heart-vein-gallery")
		for f in ["MOSS_VENT_A", "MOSS_VENT_B", "MOSS_PIT"]:
			GameState.flags[f] = true
		at("mossback_f4", Vector2i(54, 48))
		await snap("m3-f4-stair-room-ice-melted")
		at("mossback_f4", Vector2i(12, 30))
		await snap("m3-f4-west-roots")
		at("mossback_f4", Vector2i(4, 46))
		await snap("m3-f4-secret-hollow-root")
	if stage == "m4":
		for f in ["MOSS_OPEN", "MOSS_INSIDE", "FOUNDER", "MOSS_BORER", "MOSS_DRUMS", "MOSS_ROOTDOOR", "MOSS_VENT_A", "MOSS_VENT_B", "MOSS_PIT"]:
			GameState.flags[f] = true
		GameState.lv = 20
		GameState.join_waterys(20)
		GameState.join_gamersnacks(20)
		GameState.heal_all()
		var moss = w.moss
		at("mossback_f5", Vector2i(7, 16))
		moss.set_beat(0.03)
		await snap("m4-f5-arrival")
		at("mossback_f5", Vector2i(18, 9))
		moss.tremor_t = 19.4
		moss.shake = 0.3
		await snap("m4-f5-long-hall-shadows-darken")
		at("mossback_f5", Vector2i(23, 7))
		moss.tremor_t = 0.1
		moss.bark_t = 0.45
		moss.shake = 0.7
		await snap("m4-f5-safe-in-an-alcove-bark-falls")
		at("mossback_f5", Vector2i(20, 19))
		moss.tremor_t = 4.0
		await snap("m4-f5-south-lane")
		at("mossback_f5", Vector2i(31, 28))
		await snap("m4-f5-scute-room")
		at("mossback_f5", Vector2i(41, 14))
		moss.tremor_t = 0.0
		await snap("m4-f5-ribs-over-the-chasm")
		moss.tremor(w)
		for r in moss.ribs:
			r.swing = MOSS.RIB_SWING * 0.5
		w._update_camera()
		await snap("m4-f5-rib-swings-mid-turn")
		for r in moss.ribs:
			r.swing = 0.0
		moss.toast_time = 0.0
		at("mossback_f5", Vector2i(47, 19))
		moss.tremor(w)
		moss.tremor(w)
		for r in moss.ribs:
			r.swing = 0.0
		at_tile(53, 24)
		w._update_camera()
		await snap("m4-f5-riding-rib-3")
		at("mossback_f5", Vector2i(61, 12))
		moss.set_beat(0.02)
		await snap("m4-f5-save-crystal-east-bank")
		at("mossback_f5", Vector2i(62, 22))
		moss.set_beat(0.02)
		await snap("m4-f5-the-heart-with-cold-spikes")
		at_tile(60, 21)
		w.run_cool = 0
		w.check_world_events()
		await snap("m4-f5-giant-intro")
		drain()
		await snap("m4-battle-old-mossback-dreaming")
		var f: Dictionary = b.foes[0]
		b.enemy_turn_pos = 0
		b._enemy_act()
		await snap("m4-battle-deep-breath")
		f.hp = 540
		b.enemy_turn_pos = 0
		b._enemy_act()
		await snap("m4-battle-heart-racing-cold-spikes")
		b.foes[1].hp = 0
		b.foes[2].hp = 0
		b.enemy_turn_pos = 0
		b._enemy_act()
		await snap("m4-battle-waking")
		b.actor_mid = b.party_ids[0]
		var iid := -1
		for k in DataStore.items:
			if int(DataStore.items[k].get("kind", 0)) == 1:
				iid = int(k)
				break
		GameState.give_item(iid, 3)
		b._begin_target("ally", b.ITEM_CODE, iid)
		b.target_sel = b.target_ids.find(MOSS_BATTLE.GIANT)
		b._refresh_ui()
		await snap("m4-battle-heal-the-giant-target")
		b._execute_item(iid, MOSS_BATTLE.GIANT)
		await snap("m4-battle-he-calms")
		b.active = false
		b.visible = false
		main._on_battle_ended("win", 254)
		await snap("m4-after-cold-spike-cracks")
		for i in 4:
			main.dialogue_box.advance()
			main.dialogue_box.advance()
		await snap("m4-after-i-am-the-island")
		drain()
		w._update_camera()
		w.anim_t = 1.5
		await snap("m4-overworld-forest-breathes-in")
		w.anim_t = 4.5
		await snap("m4-overworld-forest-breathes-out")
		main.travel_menu.open_travel()
		main.travel_menu.sel = 4
		main.travel_menu._refresh()
		await snap("m4-travel-mossback-waystone")
		main.travel_menu.active = false
		main.travel_menu.visible = false
		GameState.map_id = "mossback_f5"
		b.visible = true
		b.begin_battle_group(["old_mossback"], 254, "giant")
		b.actor_mid = b.party_ids[0]
		b._execute_skill(GameState.skill_for_member(b.actor_mid, MOSS_SKILL_WARD), -1)
		await snap("m4-battle-shell-ward")
		b.active = false
		b.visible = false
		at("town_a", Vector2i(27, 10))
		GameState.px = 234
		GameState.py = 66
		w._update_camera()
		w.try_interact()
		main.dialogue_box.advance()
		main.dialogue_box.advance()
		await snap("m4-town-sign-second-look")
		drain()
	print("MOSS_SHOTS checks=", count, " failures=", fails)
	get_tree().quit(int(fails > 0))
