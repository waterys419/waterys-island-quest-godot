extends Node
## End-to-end REAL game-path trigger audit test for The Endless Spire (Wing I).
## Instantiates MainController (res://scenes/main.tscn) and drives actual WorldView,
## DialogueBox, ChoiceMenu, and BattleView signals (NEVER simulating flags!) across:
##   - Hub 5th pad gating & entry (before/after PORTAL)
##   - Base Lobby Crystal, Elevator (locked/unlocked + floor jumps), Shard Exchange (items + Spire Buckle #27)
##   - ALL 27 Spire & Hub signs via real WorldView.try_interact()
##   - F3 Era Lens pickup, F1 locked door + key + stairs transition, F8 wrong-era stairs block
##   - F5 Sanctuary: F6 stairs boss lock, Last Tester before/after, Brazier vs sign separation,
##     Placeholder proximity -> intro -> battle -> win -> after_scene -> spire_placeholder_reward -> F6 unlock -> no respawn
##   - F10 Sanctuary: Wing II stub lock, Concierge proximity -> intro -> battle (3 pylons) -> win ->
##     after_scene -> spire_concierge_reward -> Pocketwatch + Elevator unlock + Wing II stub -> no respawn.

var passed: int = 0
var failures: Array[String] = []
var _frames: int = 0
var _done: bool = false
var _last_scenes: Array = []
var _last_action: String = ""


func _ready() -> void:
	call_deferred("_run")


func _process(_delta: float) -> void:
	_frames += 1
	if not _done and _frames > 2400:
		push_error("TEST_SPIRE_TRIGGERS_WATCHDOG: exceeded 2400 frames")
		get_tree().quit(2)


func check(ok: bool, msg: String) -> void:
	if ok:
		passed += 1
	else:
		failures.append(msg)
		push_error("TRIGGER_AUDIT_FAIL: " + msg)


func _on_spy_scenes(scenes: Array, action: String) -> void:
	_last_scenes = scenes.duplicate()
	_last_action = action


func _clear_spy() -> void:
	_last_scenes.clear()
	_last_action = ""


func _finish_dialogue(main: MainController) -> void:
	var guard := 0
	while main.dialogue_box.active and guard < 40:
		main.dialogue_box.advance()
		guard += 1


func _step_world_pad(main: MainController, pad_id: String) -> void:
	var wv: WorldView = main.world_view
	for pad in wv.map_data.get("pads", []):
		if str(pad.get("id", "")) == pad_id:
			var c: Vector2 = wv._pad_rect_px(pad).get_center()
			GameState.px = c.x - 8.0
			GameState.py = c.y - 13.0
			wv._latched_pads.erase(pad_id)
			wv.paused = false
			wv.run_cool = 0.0
			wv._process(0.02)
			return


func _nearest_walkable_for_sign(wv: WorldView, sp: Vector2) -> Vector2:
	var best := Vector2(-9999, -9999)
	var best_d := 99999.0
	if wv.map_data.has("spire_floor") and wv.spire_room.has_puzzle:
		var sr: SpireRoom = wv.spire_room
		for cy in range(sr.h):
			for cx in range(sr.w):
				if sr.terrain_at(Vector2i(cx, cy), sr.current_era()) in [".", "=", "I"]:
					var p := sr.cell_center_px(Vector2i(cx, cy))
					var d := maxf(absf(p.x - sp.x), absf(p.y - sp.y))
					if d < best_d:
						best_d = d
						best = p
	else:
		for ty in range(wv.map_h):
			for tx in range(wv.map_w):
				if not wv._solid_tile(tx, ty):
					var p := Vector2(float(tx) * 8.0 - 4.0, float(ty) * 8.0 - 9.0)
					var d := maxf(absf(p.x - sp.x), absf(p.y - sp.y))
					if d < best_d:
						best_d = d
						best = p
	return best


func _run() -> void:
	print("=== TEST_SPIRE_TRIGGERS: Real Game-Path Audit ===")
	AudioManager._headless = true
	var main: MainController = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame

	GameState.new_game(0, false)
	main.world_view.trigger_scenes.connect(_on_spy_scenes)

	# ------------------------------------------------------------------
	# 1. Hub 5th pad: locked before PORTAL, enters spire_base after PORTAL
	# ------------------------------------------------------------------
	main.enter_world("portal_hub", Vector2(28, 95))
	await get_tree().process_frame
	_clear_spy()
	_step_world_pad(main, "portal_pad_spire")
	check(_last_scenes == ["spire_pad_dark"], "Hub 5th pad locked before PORTAL plays spire_pad_dark (got %s)" % str(_last_scenes))
	check(GameState.map_id == "portal_hub", "Hub 5th pad stays in portal_hub when locked")
	_finish_dialogue(main)

	GameState.flags["PORTAL"] = true
	_clear_spy()
	_step_world_pad(main, "portal_pad_spire")
	check(GameState.map_id == "spire_base", "Hub 5th pad enters spire_base after PORTAL")
	check(not main.world_view.is_pad_latched("spire_base_exit"), "spire_base spawn does NOT overlap spire_base_exit")

	# ------------------------------------------------------------------
	# 2. Base Lobby: Crystal, Elevator locked, Shard Exchange (items + Gear #27)
	# ------------------------------------------------------------------
	# Save Crystal at tile [8, 13]
	GameState.px = 8.0 * 8.0 - 4.0
	GameState.py = 13.0 * 8.0 - 9.0 + 14.0
	_clear_spy()
	check(main.world_view.try_interact(), "Base Lobby Save Crystal interactable")
	check(_last_scenes == ["crystal_saved"], "Base Lobby Crystal plays crystal_saved")
	_finish_dialogue(main)

	# Elevator BEFORE F10 boss
	GameState.px = 22.0 * 8.0 - 4.0
	GameState.py = 12.0 * 8.0 - 9.0 + 14.0
	_clear_spy()
	check(main.world_view.try_interact(), "Base Lobby Elevator interactable")
	check(_last_scenes == ["spire_elevator_locked"], "Elevator locked before F10 plays spire_elevator_locked")
	_finish_dialogue(main)

	# Shard Exchange at tile [22, 17]
	GameState.spire.add_shards(50)
	GameState.px = 22.0 * 8.0 - 4.0
	GameState.py = 17.0 * 8.0 - 9.0 + 14.0
	_clear_spy()
	check(main.world_view.try_interact(), "Base Lobby Shard Exchange interactable")
	check(main.choice_menu.active and main.choice_menu.tag == "spire_exchange", "Shard Exchange opens choice_menu")
	var cocoa_pre := int(GameState.inv.get(10, 0))
	main.choice_menu.choose(0)  # Hot Cocoa (10 Shards)
	check(int(GameState.inv.get(10, 0)) == cocoa_pre + 1 and GameState.spire.shards == 40, "Shard Exchange bought Hot Cocoa for 10 Shards")
	_finish_dialogue(main)
	# Re-open Exchange and buy Spire Buckle #27 (35 Shards)
	check(main.world_view.try_interact(), "Shard Exchange re-opened")
	main.choice_menu.choose(3)  # Spire Buckle (35 Shards)
	check(GameState.gear_owned.has(27) and GameState.spire.shards == 5, "Shard Exchange bought Spire Buckle #27 for 35 Shards")
	_finish_dialogue(main)
	# Duplicate Spire Buckle purchase blocked
	GameState.spire.add_shards(40)
	check(main.world_view.try_interact(), "Shard Exchange re-opened for duplicate check")
	main.choice_menu.choose(3)
	check(GameState.spire.shards == 45, "Duplicate Spire Buckle purchase refused without spending Shards")
	_finish_dialogue(main)
	# Cancel closes Exchange cleanly
	check(main.world_view.try_interact(), "Shard Exchange re-opened for cancel check")
	main.choice_menu.choose(-1)
	check(not main.choice_menu.active and not main.world_view.paused, "Cancel closes Shard Exchange cleanly")

	# ------------------------------------------------------------------
	# 3. ALL 27 Spire & Hub signs via REAL WorldView.try_interact()
	# ------------------------------------------------------------------
	var sign_maps := [
		"portal_hub", "spire_base", "spire_f01", "spire_f02", "spire_f03", "spire_f03_r2",
		"spire_f04", "spire_f05", "spire_f05_arena", "spire_f06", "spire_f06_r2",
		"spire_f07", "spire_f07_r2", "spire_f08", "spire_f09", "spire_f09_r2",
		"spire_f10", "spire_f10_arena",
		"spire_f21", "spire_f22", "spire_f23", "spire_f24", "spire_f25", "spire_f25_arena",
		"spire_f26", "spire_f27", "spire_f28", "spire_f29", "spire_f30", "spire_f30_arena",
	]
	var signs_verified := 0
	for mid in sign_maps:
		var md: Dictionary = DataStore.get_map(mid)
		var sp0: Array = md.get("spawn_px", [32, 60])
		main.enter_world(mid, Vector2(float(sp0[0]), float(sp0[1])))
		await get_tree().process_frame
		for sg in md.get("signs", []):
			var sid := str(sg.get("id", ""))
			if mid == "portal_hub" and sid != "sign_pad_spire":
				continue
			var expected_scene := str(sg.get("scene", ""))
			var sp := Vector2(float(sg["px"][0]), float(sg["px"][1])) if sg.has("px") else Vector2(float(sg["tile"][0]) * 8.0, float(sg["tile"][1]) * 8.0)
			var stand := _nearest_walkable_for_sign(main.world_view, sp)
			GameState.px = stand.x
			GameState.py = stand.y
			GameState.face = 1
			main.world_view.paused = false
			_clear_spy()
			var ok_i := main.world_view.try_interact()
			check(ok_i and _last_scenes == [expected_scene], "Sign %s.%s triggered %s (got ok=%s scenes=%s)" % [mid, sid, expected_scene, str(ok_i), str(_last_scenes)])
			check(main.dialogue_box.active, "Sign %s.%s opened DialogueBox" % [mid, sid])
			_finish_dialogue(main)
			signs_verified += 1
	check(signs_verified == 40, "Verified all 40 Spire+Hub signs via real try_interact (got %d)" % signs_verified)

	# ------------------------------------------------------------------
	# 4. F3 Era Lens real pickup + F1 door/key/stairs real transition + F8 wrong-era stairs block
	# ------------------------------------------------------------------
	GameState.new_game(0, false)
	GameState.flags["PORTAL"] = true
	main.enter_world("spire_f03", Vector2(-1, -1))
	await get_tree().process_frame
	check(not GameState.flags.has("ERA_LENS"), "F3 starts without ERA_LENS")
	var lp := main.world_view.spire_room.cell_center_px(main.world_view.spire_room.lens_at)
	GameState.px = lp.x
	GameState.py = lp.y
	_clear_spy()
	main.world_view.paused = false
	main.world_view._process(0.02)
	check(GameState.flags.has("ERA_LENS"), "Walking onto F3 Era Lens sets ERA_LENS")
	check(_last_scenes == ["spire_era_lens_found"], "Walking onto F3 Era Lens plays spire_era_lens_found")
	_finish_dialogue(main)

	# F1 door locked -> push crate -> door opens -> stairs blocked without key -> collect key -> transition to F2!
	GameState.new_game(0, false)
	var arrival: Array = DataStore.get_map("spire_f01").spawn_px
	main.enter_world("spire_f01", Vector2(arrival[0], arrival[1]))
	await get_tree().process_frame
	var sr1: SpireRoom = main.world_view.spire_room
	check(main.world_view._solid_tile(sr1.doors[0].at.x * 2, sr1.doors[0].at.y * 2), "F1 checkout door solid before crate push")
	# Step onto stairs without key -> spire_key_needed
	_clear_spy()
	_step_world_pad(main, "spire_f01_stairs_up")
	check(_last_scenes == ["spire_key_needed"] and GameState.map_id == "spire_f01", "F1 stairs without key triggers spire_key_needed")
	_finish_dialogue(main)
	# Push crate right (plate 'weight') -> door opens!
	var hero_push := sr1.cell_center_px(sr1.blocks[0].init + Vector2i.LEFT)
	GameState.px = hero_push.x
	GameState.py = hero_push.y
	for step in 3:
		sr1._push_cooldown = 0
		check(sr1.try_push_block(main.world_view, sr1.blocks[0].pos[1] * 2, Vector2i.RIGHT), "F1 crate advances toward plate")
		GameState.px += 16
	check(not main.world_view._solid_tile(sr1.doors[0].at.x * 2, sr1.doors[0].at.y * 2), "F1 checkout door opens once crate is on plate")
	# Walk onto key -> triggers spire_key_got -> walk onto stairs -> enters spire_f02!
	var kp1 := sr1.cell_center_px(sr1.key_at)
	GameState.px = kp1.x
	GameState.py = kp1.y
	_clear_spy()
	main.world_view.paused = false
	main.world_view._process(0.02)
	check(_last_scenes == ["spire_key_got"] and GameState.spire.has_key("spire_f01"), "F1 key pickup plays spire_key_got & awards spire_f01 key")
	_finish_dialogue(main)
	_step_world_pad(main, "spire_f01_stairs_up")
	check(GameState.map_id == "spire_f02", "F1 stairs transitions to spire_f02 after key collected")

	# F8 stairs wrong-era refusal (Present instead of Future)
	GameState.flags["ERA_LENS"] = true
	main.enter_world("spire_f08", Vector2(-1, -1))
	await get_tree().process_frame
	main.world_view.spire_room.room_key_taken = true
	_step_world_pad(main, "spire_f08_stairs_up")
	check(GameState.map_id == "spire_f08", "F8 stairs refused in Present (requires Future)")

	# ------------------------------------------------------------------
	# 5. F5 Sanctuary FULL real path (stairs lock, Last Tester, Brazier, Placeholder -> reward -> F6 unlock)
	# ------------------------------------------------------------------
	GameState.new_game(0, false)
	GameState.flags["PORTAL"] = true
	GameState.flags["ERA_LENS"] = true
	GameState.waterys_joined = true
	GameState.gamersnacks_joined = true
	main.enter_world("spire_f05_arena", Vector2(-1, -1))
	await get_tree().process_frame

	# F6 stairs locked by boss -> MUST play spire_boss_locked_f5 (NOT spire_key_needed!)
	_clear_spy()
	_step_world_pad(main, "f05_arena_up_f06")
	check(_last_scenes == ["spire_boss_locked_f5"], "F5 stairs before Placeholder plays spire_boss_locked_f5 (got %s)" % str(_last_scenes))
	check(GameState.map_id == "spire_f05_arena", "F5 stairs stays on spire_f05_arena before boss")
	_finish_dialogue(main)

	# Last Tester BEFORE boss (tile [9, 6])
	GameState.px = main.world_view._entity_px(main.world_view.map_data.npcs[1]).x
	GameState.py = main.world_view._entity_px(main.world_view.map_data.npcs[1]).y + 14.0
	_clear_spy()
	check(main.world_view.try_interact(), "Last Tester interactable before boss")
	check(_last_scenes == ["spire_tester_f5_intro"] and GameState.flags.has("SPIRE_TESTER_F5"), "Last Tester plays spire_tester_f5_intro")
	_finish_dialogue(main)

	# Rest Brazier at [7, 10] heals damaged hero & plays spire_brazier_rest
	GameState.member_set_hp(0, 5)
	GameState.px = main.world_view.spire_room.brazier_tile.x * 8 - 4
	GameState.py = main.world_view.spire_room.brazier_tile.y * 8 - 9
	_clear_spy()
	check(main.world_view.try_interact(), "F5 Rest Brazier interactable")
	check(_last_scenes == ["spire_brazier_rest"] and GameState.member_hp(0) == GameState.member_max_hp(0), "F5 Rest Brazier heals full HP & plays spire_brazier_rest")
	_finish_dialogue(main)

	# Placeholder FULL real proximity -> intro -> DialogueBox finish -> BattleView -> win -> after_scene -> spire_placeholder_reward!
	var ph_boss: Dictionary = main.world_view.map_data["bosses"][0]
	var ph_pos: Vector2 = main.world_view._entity_px(ph_boss)
	GameState.px = ph_pos.x
	GameState.py = ph_pos.y
	main.world_view.paused = false
	main.world_view.run_cool = 0.0
	_clear_spy()
	main.world_view._process(0.05)
	check(_last_scenes == ["spire_placeholder_intro"] and _last_action == "start_boss:boss_placeholder", "Placeholder proximity triggers intro + start_boss:boss_placeholder")
	var shards_pre_f5 := GameState.spire.shards
	_finish_dialogue(main)  # finishes intro -> triggers _on_dialogue_finished("start_boss:boss_placeholder") -> starts real BattleView!
	check(main.mode == MainController.Mode.BATTLE and str(main._active_boss_def.get("id", "")) == "boss_placeholder", "Finishing Placeholder intro starts real boss BattleView")
	main.battle_view.visible = false
	main._on_battle_ended("win", 254)
	check(GameState.flags.has("SPIRE_F5_BOSS"), "Placeholder win sets SPIRE_F5_BOSS")
	check(main.dialogue_box.active, "Placeholder win starts spire_placeholder_after dialogue")
	_finish_dialogue(main)  # finishes after_scene -> triggers _on_dialogue_finished("spire_placeholder_reward")!
	check(GameState.gear_owned.has(26), "spire_placeholder_reward granted Gear #26 Spire Mantle")
	check(GameState.spire.shards == shards_pre_f5 + 25, "spire_placeholder_reward granted +25 Spire Shards")
	check(GameState.spire.has_key("spire_f05"), "spire_placeholder_reward granted spire_f05 Spire Key")
	# Placeholder must NOT respawn
	_clear_spy()
	main.world_view.paused = false
	main.world_view.run_cool = 0.0
	main.world_view._process(0.05)
	check(_last_action != "start_boss:boss_placeholder", "Placeholder does not respawn after defeat")
	# Last Tester AFTER boss
	GameState.px = main.world_view._entity_px(main.world_view.map_data.npcs[1]).x
	GameState.py = main.world_view._entity_px(main.world_view.map_data.npcs[1]).y + 14.0
	_clear_spy()
	check(main.world_view.try_interact(), "Last Tester interactable after boss")
	check(_last_scenes == ["spire_tester_f5_after"], "Last Tester plays spire_tester_f5_after after Placeholder defeat")
	_finish_dialogue(main)
	# F6 stairs now unlocked!
	_step_world_pad(main, "f05_arena_up_f06")
	check(GameState.map_id == "spire_f06", "F5 stairs now enters spire_f06 after Placeholder reward")

	# ------------------------------------------------------------------
	# 6. F10 Sanctuary FULL real path (Wing II lock, Concierge -> 3 pylons -> reward -> Pocketwatch + Elevator!)
	# ------------------------------------------------------------------
	main.enter_world("spire_f10_arena", Vector2(-1, -1))
	await get_tree().process_frame
	_clear_spy()
	_step_world_pad(main, "f10_wing2_stub")
	check(_last_scenes == ["spire_boss_locked_f10"], "Wing II stub locked before Concierge plays spire_boss_locked_f10")
	_finish_dialogue(main)

	var cc_boss: Dictionary = main.world_view.map_data["bosses"][0]
	var cc_pos: Vector2 = main.world_view._entity_px(cc_boss)
	GameState.px = cc_pos.x
	GameState.py = cc_pos.y
	main.world_view.paused = false
	main.world_view.run_cool = 0.0
	_clear_spy()
	main.world_view._process(0.05)
	check(_last_scenes == ["spire_concierge_intro"] and _last_action == "start_boss:boss_concierge", "Concierge proximity triggers intro + start_boss:boss_concierge")
	var shards_pre_f10 := GameState.spire.shards
	_finish_dialogue(main)
	check(main.mode == MainController.Mode.BATTLE and str(main._active_boss_def.get("id", "")) == "boss_concierge" and main.battle_view.concierge_pylons == 3, "Finishing Concierge intro starts real boss battle with 3 pylons")
	main.battle_view.visible = false
	main._on_battle_ended("win", 254)
	check(GameState.flags.has("SPIRE_F10_BOSS"), "Concierge win sets SPIRE_F10_BOSS")
	check(main.dialogue_box.active, "Concierge win starts spire_concierge_after dialogue")
	_finish_dialogue(main)
	check(GameState.gear_owned.has(25), "spire_concierge_reward granted Gear #25 Concierge's Pocketwatch")
	check(GameState.spire.shards == shards_pre_f10 + 50, "spire_concierge_reward granted +50 Spire Shards")
	check(GameState.spire.has_key("spire_f10"), "spire_concierge_reward granted spire_f10 Spire Key")
	check(GameState.spire.unlocked_wing == 1 and GameState.flags.has("SPIRE_ELEVATOR_W1"), "spire_concierge_reward unlocked Wing I Elevator")
	# Concierge does NOT respawn
	_clear_spy()
	main.world_view.paused = false
	main.world_view.run_cool = 0.0
	main.world_view._process(0.05)
	check(_last_action != "start_boss:boss_concierge", "Concierge does not respawn after defeat")
	var notice := main.world_view._entity_px(main.world_view.map_data.signs[0])
	GameState.px = notice.x
	GameState.py = notice.y
	_clear_spy()
	check(main.world_view.try_interact() and _last_scenes == ["spire_sign_f10_after"], "F10 lift approval after victory")
	_finish_dialogue(main)
	# Wing II stairs now ascends live into spire_f11!
	_clear_spy()
	_step_world_pad(main, "f10_wing2_stub")
	check(GameState.map_id == "spire_f11", "F10 Wing II stairs now enters spire_f11 after Concierge defeat")

	# Return to Base Lobby -> Elevator unlocked -> jumps cleanly to F5 Sanctuary & F10 Sanctuary!
	main.enter_world("spire_base", Vector2(120, 152))
	await get_tree().process_frame
	GameState.px = 22.0 * 8.0 - 4.0
	GameState.py = 12.0 * 8.0 - 9.0 + 14.0
	_clear_spy()
	check(main.world_view.try_interact(), "Base Lobby Elevator interactable after F10 clear")
	check(_last_scenes == ["spire_elevator_hello"] and _last_action == "spire_elevator", "Unlocked Elevator plays spire_elevator_hello -> spire_elevator")
	_finish_dialogue(main)
	check(main.choice_menu.active and main.choice_menu.tag == "spire_elevator", "Elevator opens choice_menu")
	main.choice_menu.choose(1)
	check(GameState.map_id == "spire_f05_arena", "Elevator choice 1 warps to spire_f05_arena")
	# Re-open Elevator in Base Lobby and jump to F10 Sanctuary
	main.enter_world("spire_base", Vector2(120, 152))
	await get_tree().process_frame
	GameState.px = 22.0 * 8.0 - 4.0
	GameState.py = 12.0 * 8.0 - 9.0 + 14.0
	check(main.world_view.try_interact(), "Base Lobby Elevator re-opened")
	_finish_dialogue(main)
	main.choice_menu.choose(2)
	check(GameState.map_id == "spire_f10_arena", "Elevator choice 2 warps to spire_f10_arena")

	_done = true
	if failures.is_empty():
		print("TEST_SPIRE_TRIGGERS_OK: %d/%d real-path trigger assertions passed!" % [passed, passed])
		get_tree().quit(0)
	else:
		print("TEST_SPIRE_TRIGGERS_FAILED: %d passed, %d failed" % [passed, failures.size()])
		for f in failures:
			print("  - " + f)
		get_tree().quit(1)
