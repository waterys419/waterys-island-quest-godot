extends Node
## Real-path verification suite for Endless Spire v3 Workstreams B (Water Levels) & D (Tidebinder Twins).
## Drives real MainController, WorldView, SpireRoom, BattleView, and BattleStage (no simulated flags!).

var passed: int = 0
var failures: Array[String] = []
var _frames: int = 0
var _done: bool = false


func _ready() -> void:
	call_deferred("_run")


func _process(_delta: float) -> void:
	_frames += 1
	if not _done and _frames > 2400:
		push_error("TEST_SPIRE_V3_BD_WATCHDOG: exceeded 2400 frames")
		get_tree().quit(2)


func check(ok: bool, msg: String) -> void:
	if ok:
		passed += 1
	else:
		failures.append(msg)
		push_error("SPIRE_V3_BD_FAIL: " + msg)


func _setup_party(level: int) -> void:
	GameState.new_game(0, false)
	GameState.hero_class = 0
	GameState.waterys_joined = true
	GameState.gamersnacks_joined = true
	GameState.party_ids = [0, 1, 2]
	GameState.lv = level
	GameState.member_state[1] = {"lv": level, "xp": 0, "hp": 1, "en": 1}
	GameState.member_state[2] = {"lv": level, "xp": 0, "hp": 1, "en": 1}
	GameState.flags["PORTAL"] = true
	GameState.flags["ERA_LENS"] = true
	GameState.give_gear(0)
	GameState.equip_gear(0, "weapon", 0)
	GameState.give_gear(1)
	GameState.equip_gear(0, "robes", 1)
	GameState.give_gear(26)
	GameState.equip_gear(1, "robes", 26)
	GameState.give_gear(27)
	GameState.equip_gear(2, "ring_1", 27)
	GameState.give_gear(29)
	GameState.equip_gear(2, "shoes", 29)
	GameState.inv[10] = 6
	GameState.inv[11] = 5
	GameState.inv[12] = 3
	GameState.heal_all()


func _sim_real_tidebinder(seed_val: int, smart: bool, level: int) -> Dictionary:
	seed(seed_val)
	_setup_party(level)
	var bv: BattleView = load("res://scripts/battle_view.gd").new()
	add_child(bv)
	bv.visible = true
	bv.begin_battle_group(["tidebinder"], 254, "sim_tidebinder_v3")
	var turns := 0
	var max_turns := 35
	var outcome := "timeout"

	while bv.active and turns < max_turns:
		turns += 1
		bv.tidebinder_shifted_this_turn = false
		bv.guard_by.clear()
		for mid in bv.party_ids:
			if not GameState.member_alive(mid) or bv._all_foes_dead():
				continue
			bv.actor_mid = mid
			var low_ally := -1
			var lowest_pct := 0.50 if smart else 0.20
			for aid in bv.party_ids:
				if GameState.member_alive(aid):
					var ap := float(GameState.member_hp(aid)) / maxf(1.0, float(GameState.member_max_hp(aid)))
					if ap < lowest_pct:
						lowest_pct = ap
						low_ally = aid
			if smart and low_ally >= 0 and int(GameState.inv.get(10, 0)) > 0:
				GameState.consume_item(10)
				bv._heal_hp(low_ally, 65)
				continue
			elif smart and low_ally >= 0 and int(GameState.inv.get(11, 0)) > 0:
				GameState.consume_item(11)
				for aid in bv.party_ids:
					if GameState.member_alive(aid):
						bv._heal_hp(aid, 50)
				continue

			if smart:
				var unfaced: int = bv.tidebinder_future_tide if bv.tidebinder_era == 0 else bv.tidebinder_past_tide
				if (unfaced >= 60 or bv.tidebinder_frost_shield > 0) and not bv.tidebinder_shifted_this_turn:
					bv.try_tidebinder_era_shift()

			var spow := 26 if mid == 0 else (22 if mid == 1 else 20)
			bv._attack_multiplier = 1.0
			bv._damage_foe(0, spow, mid == 1, "lightning" if mid == 0 else "neutral", false, {})
			if bv._all_foes_dead():
				outcome = "win"
				break
		if outcome == "win":
			break

		# Real BattleView enemy turn (behaviour 23) + real _end_round()!
		bv._pattern_enemy_act(bv.foes[0], 23)
		bv._end_round()
		if bv._all_party_down():
			outcome = "lose"
			break

	var final_hp := int(bv.foes[0]["hp"]) if not bv.foes.is_empty() else 0
	bv.queue_free()
	return {"outcome": outcome, "turns": turns, "boss_hp": final_hp}


func _run() -> void:
	print("=== TEST_SPIRE_V3_BD: Water Levels (B) + Tidebinder Twins (D) ===")
	AudioManager._headless = true
	var main: MainController = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame

	GameState.new_game(0, false)
	GameState.flags["PORTAL"] = true
	GameState.flags["ERA_LENS"] = true
	GameState.flags["SPIRE_F10_BOSS"] = true

	# ==================================================================
	# PART B: WATER LEVELS MAKE SENSE (WING II)
	# ==================================================================
	check(SpireRoom.water_level_name(0) == "LOW" and SpireRoom.water_level_name(1) == "MID" and SpireRoom.water_level_name(2) == "HIGH",
		"Water level names map 0/1/2 -> LOW/MID/HIGH")

	# 1. Always-visible WATER LEVEL HUD active on ALL Archive puzzle floors (F11..F20)
	var archive_floors := ["spire_f11", "spire_f12", "spire_f13", "spire_f14", "spire_f15",
		"spire_f16", "spire_f17", "spire_f17_r2", "spire_f18", "spire_f19", "spire_f20"]
	for fid in archive_floors:
		main.enter_world(fid, Vector2(-1, -1))
		await get_tree().process_frame
		check(main.world_view.spire_room.has_water_mechanics(), "%s exposes always-visible WATER LEVEL HUD gauge" % fid)

	# 2. First water floor (F11): tutorial signs (3 plain-word steps) + animated drain + concrete toast
	main.enter_world("spire_f11", Vector2(-1, -1))
	await get_tree().process_frame
	var f11_scene: Array = DataStore.get_scene("spire_sign_f11_drain")
	check(f11_scene.size() == 3, "F11 first sign teaches 3 clear one-idea-at-a-time tutorial pages (got %d)" % f11_scene.size())
	var f11_txt := JSON.stringify(f11_scene)
	check(f11_txt.find("LOW") >= 0 and f11_txt.find("MID") >= 0 and f11_txt.find("WATER LEVEL") >= 0 and f11_txt.find("float") >= 0,
		"F11 tutorial explains valve -> WATER LEVEL gauge -> walkable & floats in plain words")

	var sr: SpireRoom = main.world_view.spire_room
	check(sr.toast_text.contains("Confirm") and sr.toast_text.contains("across eras"), "F11 teaches the valve at entry")
	check(sr.water_level == 1 and is_equal_approx(sr.visual_water_level, 1.0), "F11 starts at MID (visual 1.0)")
	var vp: Vector2 = sr.cell_center_px(sr.valves[0].at)
	GameState.px = vp.x
	GameState.py = vp.y
	var res := sr.try_interact(main.world_view, sr.valves[0].at * 2)
	check(bool(res.get("handled", false)) and sr.water_level == 0, "F11 valve lowers water from MID (1) to LOW (0)")
	check(sr.water_anim_t > 0.0 and sr.water_anim_dir == -1, "Turning F11 valve starts lowering water animation")
	check(sr.toast_text.find("Water lowered to LOW") >= 0 and sr.toast_text.find("shelves are dry") >= 0,
		"F11 valve toast explains what changed (got: %s)" % sr.toast_text)
	var before_vis := sr.visual_water_level
	sr.tick(0.20)
	check(sr.visual_water_level < before_vis and sr.visual_water_level > 0.0,
		"Water animation smoothly lowers visual_water_level (%.2f -> %.2f)" % [before_vis, sr.visual_water_level])
	for _k in range(10):
		sr.tick(0.10)
	check(is_equal_approx(sr.visual_water_level, 0.0) and sr.water_anim_t == 0.0, "Water animation settles cleanly at LOW (0.0)")

	# 3. F14 uses one sign and shows the change through the rafts themselves.
	main.enter_world("spire_f14", Vector2(-1, -1))
	await get_tree().process_frame
	sr = main.world_view.spire_room
	var f14_vp := sr.cell_center_px(sr.valves[0].at)
	GameState.px = f14_vp.x
	GameState.py = f14_vp.y
	sr.try_interact(main.world_view, sr.valves[0].at * 2)
	check(sr.water_level == 1 and sr.water_anim_dir == 1 and sr.water_anim_t > 0.0, "F14 valve animates rising water to MID")
	check(sr.toast_text.is_empty(), "F14 raises the rafts without a popup")
	f14_vp = sr.cell_center_px(sr.valves[1].at)
	GameState.px = f14_vp.x
	GameState.py = f14_vp.y
	sr.try_interact(main.world_view, sr.valves[1].at * 2)
	check(sr.water_level == 0 and sr.water_anim_dir == -1 and sr.toast_text.is_empty(), "F14 lowers the rafts without a popup")
	var signs: Array = main.world_view.map_data.signs
	check(signs.size() == 1 and signs[0].id == "sign_f14_ferry", "F14 has only the ferry sign")
	var ferry := DataStore.get_scene("spire_sign_f14_ferry")
	check(ferry.size() == 1 and ferry[0].lines.size() <= 2, "F14 has at most two lines")
	check(DataStore.get_scene("spire_sign_f14_island").is_empty(), "F14 route walkthrough removed")

	# 4. F15 Floats floor: LOW powers the lamp without draining the books
	main.enter_world("spire_f15", Vector2(-1, -1))
	await get_tree().process_frame
	sr = main.world_view.spire_room
	var f15_vp := sr.cell_center_px(sr.valves[0].at)
	GameState.px = f15_vp.x
	GameState.py = f15_vp.y
	sr.try_interact(main.world_view, sr.valves[0].at * 2)
	check(sr.water_level == 0 and sr.toast_text.contains("LOW") and sr.toast_text.contains("Future lamp") and sr.toast_text.contains("mirror"),
		"F15 valve toast explains where to aim the lamp (got: %s)" % sr.toast_text)

	GameState.spire.era = SpireRoom.ERA_FUTURE
	var mirror: Vector2i = sr.mirrors[0].at
	var approach := sr.cell_center_px(mirror + Vector2i.LEFT)
	GameState.px = approach.x
	GameState.py = approach.y
	check(sr.compute_light().is_empty(), "F15 lamp initially misses receiver")
	sr.try_interact(main.world_view, mirror * 2)
	check(sr.compute_light().has(0) and sr.toast_text.contains("drawer"), "F15 mirror directs light into the drawer receiver")
	main.enter_world("spire_f17", Vector2(-1,-1))
	check(sr.toast_text.contains("Past") and not sr.toast_text.contains("drawer"), "F17 teaches the raft on entry")
	check(sr.describe_water_change(0,1).contains("Past"), "F17 identifies the era of the aligned crossing")

	# 5. F16 Stepped basins: HIGH -> MID -> LOW toasts distinguish upper shelves vs dry floor
	main.enter_world("spire_f16", Vector2(-1, -1))
	await get_tree().process_frame
	sr = main.world_view.spire_room
	check(sr.water_level == 2, "F16 starts at HIGH (2)")
	var f16_v1 := sr.cell_center_px(sr.valves[0].at)
	GameState.px = f16_v1.x
	GameState.py = f16_v1.y
	sr.try_interact(main.world_view, sr.valves[0].at * 2)
	check(sr.water_level == 1 and sr.toast_text.find("Water lowered to MID") >= 0 and sr.toast_text.find("upper shelves") >= 0,
		"F16 HIGH->MID toast names upper shelves draining (got: %s)" % sr.toast_text)

	# 6. Every water floor sign uses plain language (no raw "levels 2, 1, and 0")
	for sc_id in ["spire_sign_f11_drain", "spire_sign_f11_stacks", "spire_sign_f12_books",
			"spire_sign_f13_ice", "spire_sign_f14_ferry",
			"spire_sign_f15_quiet", "spire_sign_f16_tiers", "spire_sign_f17_raft",
			"spire_sign_f17_bonus", "spire_sign_f18_crate", "spire_sign_f19_exam", "spire_sign_f20_twin"]:
		var sc := DataStore.get_scene(sc_id)
		var txt := JSON.stringify(sc)
		check(not sc.is_empty() and txt.find("levels 2, 1, and 0") < 0, "Sign %s exists and uses plain water wording" % sc_id)

	# ==================================================================
	# PART D: TIDEBINDER TWINS (BOTH BODIES, TAKING TURNS, DISTINCT MOVES)
	# ==================================================================
	_setup_party(18)
	var bv: BattleView = main.battle_view
	var stage: BattleStage = main.battle_stage
	main.mode = MainController.Mode.BATTLE
	main.world_view.visible = false
	bv.visible = true
	stage.visible = true
	bv.begin_battle_group(["tidebinder"], 254, "boss_tidebinder")
	await get_tree().process_frame

	# 1. Start of battle: Past Twin is 100% opaque & targetable; Future Twin is 35% ghostly & untargetable
	check(bv.is_tidebinder_battle(), "Tidebinder battle detected")
	check(bv.get_tidebinder_active_twin() == "past", "Battle opens on Past Twin's turn")
	check(bv.is_tidebinder_twin_targetable("past") and not bv.is_tidebinder_twin_targetable("future"),
		"Only visible Past Twin is targetable; ghostly Future Twin is not")
	check(is_equal_approx(bv.get_tidebinder_twin_alpha("past"), 1.0) and is_equal_approx(bv.get_tidebinder_twin_alpha("future"), 0.35),
		"Past Twin opaque (1.0) and Future Twin ghostly (~0.35) at battle start")

	# Target menu & target arrow check (strictly 1 targetable entry, points over Past Twin left body!)
	bv._begin_target("foe", 0, -1)
	check(bv.target_ids.size() == 1, "Only 1 targetable foe entry in Tidebinder target menu")
	var audit_past := bv.get_layout_audit()
	check(bool(audit_past.get("ok", false)), "Tidebinder target menu layout audit clean: %s" % str(audit_past.get("reason", "")))
	var arrow_past := stage.get_target_arrow_rect()
	check(absf(arrow_past.get_center().x - BattleStage.TIDEBINDER_PAST_FOOT.x) < 2.0,
		"Target arrow sits above Past Twin body (x=%.1f vs %.1f)" % [arrow_past.get_center().x, BattleStage.TIDEBINDER_PAST_FOOT.x])

	# 2. Turn 1 (Past Twin acts -> Tidal Slam + Soaked, ghostly Future Twin builds to 60% SHIFT warning!)
	bv._pattern_enemy_act(bv.foes[0], 23)
	check(bv.tidebinder_last_move == "Past Twin: Tidal Slam", "Turn 1 uses Past Twin's Tidal Slam (got: %s)" % bv.tidebinder_last_move)
	check(bv.tidebinder_future_tide == 60 and bv.tidebinder_past_tide == 0, "Turn 1 charges ghostly Future Twin to 60%% SHIFT warning (got %d%%)" % bv.tidebinder_future_tide)

	# 3. Era Shift brings Future Twin forward (100% solid, targetable) & fades Past Twin to 35% ghostly!
	bv.tidebinder_shifted_this_turn = false
	check(bv.try_tidebinder_era_shift() and bv.get_tidebinder_active_twin() == "future" and bv.tidebinder_future_tide == 0,
		"Era Shift forces Future Twin solid and resets Future Tide surge to 0%")
	check(bv.is_tidebinder_twin_targetable("future") and not bv.is_tidebinder_twin_targetable("past"),
		"On Future Twin's turn, ONLY Future Twin is targetable")
	# Step animation so blend transitions smoothly from 0.0 -> 1.0
	for _f in range(10):
		bv._process(0.05)
	check(is_equal_approx(bv.get_tidebinder_twin_alpha("future"), 1.0) and is_equal_approx(bv.get_tidebinder_twin_alpha("past"), 0.35),
		"Future Twin fades IN to 1.0 and Past Twin fades OUT to 0.35")
	bv._begin_target("foe", 0, -1)
	var arrow_future := stage.get_target_arrow_rect()
	check(absf(arrow_future.get_center().x - BattleStage.TIDEBINDER_FUTURE_FOOT.x) < 2.0,
		"Target arrow moves right onto Future Twin body (x=%.1f vs %.1f)" % [arrow_future.get_center().x, BattleStage.TIDEBINDER_FUTURE_FOOT.x])
	check(arrow_future.position.x > arrow_past.position.x + 80.0, "Past and Future twin bodies occupy distinct left/right positions")

	# 4. Turn 2 (Future Twin acts -> Freezing Spray, ghostly Past Twin builds to 60%!)
	bv._pattern_enemy_act(bv.foes[0], 23)
	check(bv.tidebinder_last_move == "Future Twin: Freezing Spray", "Turn 2 uses Future Twin's distinct Freezing Spray (got: %s)" % bv.tidebinder_last_move)
	check(bv.tidebinder_past_tide == 60, "Turn 2 charges ghostly Past Twin to 60%% SHIFT warning (got %d%%)" % bv.tidebinder_past_tide)

	# 5. Era Shift back to Past Twin -> Eroding Undertow (2nd distinct Past move)!
	bv.tidebinder_shifted_this_turn = false
	check(bv.try_tidebinder_era_shift() and bv.get_tidebinder_active_twin() == "past" and bv.tidebinder_past_tide == 0,
		"Era Shift brings Past Twin solid and breaks Past Tide surge to 0%")
	bv._pattern_enemy_act(bv.foes[0], 23)
	check(bv.tidebinder_last_move == "Past Twin: Eroding Undertow", "Past Twin uses 2nd distinct move Eroding Undertow (got: %s)" % bv.tidebinder_last_move)

	# 6. Era Shift to Future Twin -> Glacial Barrier (2nd distinct Future move + Ice Shield)!
	bv.tidebinder_shifted_this_turn = false
	check(bv.try_tidebinder_era_shift() and bv.get_tidebinder_active_twin() == "future" and bv.tidebinder_future_tide == 0,
		"Era Shift brings Future Twin solid and resets Future Tide to 0%")
	bv._pattern_enemy_act(bv.foes[0], 23)
	check(bv.tidebinder_last_move == "Future Twin: Glacial Barrier" and bv.tidebinder_frost_shield == 1,
		"Future Twin uses Glacial Barrier and raises Ice Shield (got: %s, shield=%d)" % [bv.tidebinder_last_move, bv.tidebinder_frost_shield])

	# 7. Verify Glacial Barrier reduces non-lightning damage and is shattered by Lightning!
	bv.actor_mid = 0
	bv._attack_multiplier = 1.0
	var hp_before := int(bv.foes[0]["hp"])
	var res_phys := bv._damage_foe(0, 26, false, "neutral", false, {})
	check(bv.tidebinder_frost_shield == 1 and int(res_phys["dmg"]) > 0, "Neutral hit does not shatter Glacial Barrier")
	bv.foes[0]["hp"] = hp_before
	var res_lit := bv._damage_foe(0, 26, false, "lightning", false, {})
	check(bv.tidebinder_frost_shield == 0 and int(res_lit["dmg"]) > int(res_phys["dmg"]),
		"Lightning shatters Glacial Barrier and hits harder (%d vs %d)" % [int(res_lit["dmg"]), int(res_phys["dmg"])])

	# 8. If player ignores 60% SHIFT warning, ghostly twin bursts solid with Twin Tide Surge!
	check(bv.tidebinder_past_tide == 60, "Ghostly Past Twin primed at 60%% before ignored turn")
	bv._pattern_enemy_act(bv.foes[0], 23)
	check(bv.tidebinder_last_move == "Past Twin: Twin Tide Surge" and bv.get_tidebinder_active_twin() == "past",
		"Ignored ghostly Past Twin bursts solid on Twin Tide Surge (got: %s, twin=%s)" % [bv.tidebinder_last_move, bv.get_tidebinder_active_twin()])
	check(bv.tidebinder_past_tide == 0 and bv.tidebinder_future_tide == 60,
		"After Surge takeover, active twin is 0%% and newly ghostly twin is primed at 60%%")

	# 6. 20-seed real-engine Tidebinder balance check (calling real _pattern_enemy_act + _end_round!)
	var mash_wins := 0
	var smart_wins := 0
	for s in range(20):
		if _sim_real_tidebinder(8000 + s, false, 18)["outcome"] == "win":
			mash_wins += 1
		if _sim_real_tidebinder(9000 + s, true, 18)["outcome"] == "win":
			smart_wins += 1
	check(mash_wins == 0, "Real Tidebinder twins mash-only (ignoring Era Shift) wins == 0/20 (got %d/20)" % mash_wins)
	check(smart_wins >= 18, "Real Tidebinder twins Era-Shifting Lv18 party wins >= 18/20 (got %d/20)" % smart_wins)

	_done = true
	if failures.is_empty():
		print("TEST_SPIRE_V3_BD_OK: %d/%d assertions passed! (Real Tidebinder mash=%d/20 shift=%d/20)" % [passed, passed, mash_wins, smart_wins])
		get_tree().quit(0)
	else:
		print("TEST_SPIRE_V3_BD_FAILED: %d passed, %d failed" % [passed, failures.size()])
		for f in failures:
			print("  - " + f)
		get_tree().quit(1)
