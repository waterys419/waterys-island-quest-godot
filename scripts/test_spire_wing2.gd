extends Node
## Comprehensive REAL-PATH verification suite for Endless Spire Wing II ("The Drowned Archive", F11–F20).
## Tests:
##   1. Hard rules (zero weapons for Waterys/Gamersnacks, Rest/Save ONLY on F15 & F20 arenas)
##   2. All 11 Wing II rooms: walkability + full step-by-step replay of puzzles/wing2/*.solution.txt
##   3. Optional f17_r2 bonus chest (+50 Shards) + reset non-duplication
##   4. All 17 Wing II signs via real WorldView.try_interact() (zero shadowing / unreachable signs)
##   5. REAL-PATH F15 Sanctuary (Overdue Librarian + Last Tester F15 + Brazier + F16 unlock + no respawn)
##   6. REAL-PATH F20 Sanctuary (Tidebinder + Tidebinder Shawl + Cat Bed trophy + Wing II Elevator + no respawn)
##   7. Boss simulations across 20 seeds each: Librarian (mash vs quiet Guard), Tidebinder (0/20 mash vs shift win)
##   8. Tidebinder Shawl (+20% Waterys heal & turn-start ailment cleanse) + Save/Load on F15 & F20 (incl. water_level/timers).

const PUZZLES_W2 := "res://tests/wing2"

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
		push_error("TEST_SPIRE_WING2_WATCHDOG: exceeded 2400 frames")
		get_tree().quit(2)


func check(ok: bool, msg: String) -> void:
	if ok:
		passed += 1
	else:
		failures.append(msg)
		push_error("WING2_FAIL: " + msg)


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


func _parse_solution_actions(sol_path: String) -> Array[String]:
	var out: Array[String] = []
	var f := FileAccess.open(sol_path, FileAccess.READ)
	if f == null and OS.has_environment("SPIRE_W2_SOLUTIONS_DIR"):
		# Exported packs leave out .txt fixtures: a packed-exe run points this at the source's tests/wing2.
		f = FileAccess.open(OS.get_environment("SPIRE_W2_SOLUTIONS_DIR").path_join(sol_path.get_file()), FileAccess.READ)
	if f == null:
		return out
	var txt := f.get_as_text()
	f.close()
	var re := RegEx.new()
	re.compile("^\\s*\\d+\\.\\s+(.+)$")
	for line in txt.split("\n"):
		var m := re.search(line.strip_edges())
		if m != null:
			out.append(m.get_string(1).strip_edges())
	return out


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


func _sim_wing2_boss(enemy_key: String, seed_val: int, smart: bool, level: int) -> Dictionary:
	seed(seed_val)
	_setup_party(level)
	var bv: BattleView = load("res://scripts/battle_view.gd").new()
	add_child(bv)
	bv.visible = true
	bv.begin_battle_group([enemy_key], 254, "sim_" + enemy_key)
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
			# Smart healing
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

			# Boss-specific smart puzzle play
			if enemy_key == "overdue_librarian" and smart:
				# Quiet play: Gamersnacks Guards whenever Noise >= 1 or on warning turn to hush Noise by -2!
				if mid == 2 and (bv.librarian_noise >= 1 or (bv.b_turn % 3) == 0):
					bv.guard_by[mid] = 1
					if bv.librarian_noise > 0:
						bv.librarian_noise = maxi(0, bv.librarian_noise - 2)
					continue
			elif enemy_key == "tidebinder" and smart:
				var unfaced: int = bv.tidebinder_future_tide if bv.tidebinder_era == 0 else bv.tidebinder_past_tide
				if unfaced >= 60 and not bv.tidebinder_shifted_this_turn:
					bv.try_tidebinder_era_shift()

			var spow := 26 if mid == 0 else (22 if mid == 1 else 20)
			bv._attack_multiplier = 1.0
			bv._damage_foe(0, spow, mid == 1, "lightning" if (enemy_key == "tidebinder" and mid == 0) else ("fire" if (enemy_key == "overdue_librarian" and mid == 1) else "neutral"), false, {})
			if bv._all_foes_dead():
				outcome = "win"
				break
		if outcome == "win":
			break

		# Enemy round matching battle_view.gd behaviour 22 & 23
		bv.b_turn += 1
		var f0: Dictionary = bv.foes[0]
		var phase3 := bv.b_turn % 3
		if enemy_key == "overdue_librarian":
			var ung := 0
			for mid in bv.party_ids:
				if GameState.member_alive(mid) and int(bv.guard_by.get(mid, 0)) != 1:
					ung += 1
			if bv.librarian_noise >= 3:
				_sim_party_hit(bv, f0, 10 + bv.librarian_noise * 4)
				if ung > 0:
					bv.librarian_noise = mini(5, bv.librarian_noise + 1)
			elif phase3 == 0:
				var tgt := _sim_single_hit(bv, f0, bv.librarian_noise * 3)
				if tgt >= 0 and int(bv.guard_by.get(tgt, 0)) != 1:
					bv.librarian_noise = mini(5, bv.librarian_noise + 2)
			elif phase3 == 1:
				_sim_party_hit(bv, f0, bv.librarian_noise * 3)
				if ung >= 2:
					bv.librarian_noise = mini(5, bv.librarian_noise + 2)
			else:
				var tgt2 := _sim_single_hit(bv, f0, 3 + bv.librarian_noise * 3)
				if tgt2 >= 0 and int(bv.guard_by.get(tgt2, 0)) != 1:
					bv.librarian_noise = mini(5, bv.librarian_noise + 2)
		elif enemy_key == "tidebinder":
			var unfaced := 0
			if bv.tidebinder_era == 0:
				bv.tidebinder_future_tide = mini(100, bv.tidebinder_future_tide + 35)
				unfaced = bv.tidebinder_future_tide
			else:
				bv.tidebinder_past_tide = mini(100, bv.tidebinder_past_tide + 35)
				unfaced = bv.tidebinder_past_tide
			if unfaced >= 100:
				f0["hp"] = mini(int(f0["max_hp"]), int(f0["hp"]) + BattleView.TIDE_SURGE_HEAL)
				_sim_party_hit(bv, f0, 8)
			elif unfaced >= 60:
				f0["hp"] = mini(int(f0["max_hp"]), int(f0["hp"]) + 38)
				_sim_single_hit(bv, f0, 3)
			else:
				f0["hp"] = mini(int(f0["max_hp"]), int(f0["hp"]) + 20)
				_sim_single_hit(bv, f0, 2)
		if bv._all_party_down():
			outcome = "lose"
			break

	var final_hp := int(bv.foes[0]["hp"]) if not bv.foes.is_empty() else 0
	bv.queue_free()
	return {"outcome": outcome, "turns": turns, "boss_hp": final_hp}


func _sim_single_hit(bv: BattleView, f: Dictionary, bonus: int) -> int:
	var alive: Array[int] = []
	for mid in bv.party_ids:
		if GameState.member_alive(mid):
			alive.append(mid)
	if alive.is_empty():
		return -1
	var tgt: int = alive[randi() % alive.size()]
	var atk := int(f.get("atk", 16)) + bonus
	var defv := GameState.member_def(tgt)
	var dmg := maxi(2, atk - int(defv / 2) + (randi() % 5))
	if int(bv.guard_by.get(tgt, 0)) == 1:
		dmg = maxi(1, int(dmg / 2))
	GameState.member_set_hp(tgt, maxi(0, GameState.member_hp(tgt) - dmg))
	return tgt


func _sim_party_hit(bv: BattleView, f: Dictionary, bonus: int) -> void:
	for mid in bv.party_ids:
		if GameState.member_alive(mid):
			var atk := int(f.get("atk", 16)) + bonus
			var defv := GameState.member_def(mid)
			var dmg := maxi(2, int((atk - int(defv / 2)) * 0.78) + (randi() % 4))
			if int(bv.guard_by.get(mid, 0)) == 1:
				dmg = maxi(1, int(dmg / 2))
			GameState.member_set_hp(mid, maxi(0, GameState.member_hp(mid) - dmg))


func _run() -> void:
	print("=== TEST_SPIRE_WING2: The Drowned Archive (F11–F20) ===")
	AudioManager._headless = true

	# 1. Hard rules: zero weapons for Waterys/Gamersnacks, Rest/Save ONLY on F15/F20 arenas
	for gid in DataStore.gear.keys():
		var g: Dictionary = DataStore.gear[gid]
		var who := str(g.get("owner", ""))
		if who in ["Waterys", "Gamersnacks"]:
			check(str(g.get("slot", "")) != "weapon", "No weapon for %s: %s" % [who, str(g.get("name", ""))])
	check(DataStore.gear.has(28) and str(DataStore.gear[28]["slot"]) == "robes" and str(DataStore.gear[28]["owner"]) == "Waterys", "Gear #28 Tidebinder Shawl is Waterys robe")
	check(DataStore.gear.has(29) and str(DataStore.gear[29]["slot"]) == "shoes" and str(DataStore.gear[29].get("set", "")) == "spire", "Gear #29 Spire Slippers is Spire Set shoes")

	var w2_maps := [
		"spire_f11", "spire_f12", "spire_f13", "spire_f14", "spire_f15", "spire_f15_arena",
		"spire_f16", "spire_f17", "spire_f17_r2", "spire_f18", "spire_f19", "spire_f20", "spire_f20_arena",
	]
	for mid in w2_maps:
		var md: Dictionary = DataStore.get_map(mid)
		check(not md.is_empty(), "Wing II map loaded: %s" % mid)
		var has_crystal := false
		for npc in md.get("npcs", []):
			if str(npc.get("interaction", "")) == "crystal":
				has_crystal = true
		var has_brazier := md.has("brazier_tile")
		if mid in ["spire_f15_arena", "spire_f20_arena"]:
			check(has_crystal and has_brazier, "%s has Save Crystal & Rest Brazier" % mid)
		else:
			check(not has_crystal and not has_brazier, "No Save/Rest on Wing II puzzle floor %s" % mid)

	var main: MainController = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.world_view.trigger_scenes.connect(_on_spy_scenes)

	# 2. All 11 Wing II puzzle rooms: walkability + exact solver replay!
	var room_pairs := [
		["f11_r1", "spire_f11", true, "spire_f11"],
		["f12_r1", "spire_f12", true, "spire_f12"],
		["f13_r1", "spire_f13", true, "spire_f13"],
		["f14_r1", "spire_f14", true, "spire_f14"],
		["f15_r1", "spire_f15", false, ""],
		["f16_r1", "spire_f16", true, "spire_f16"],
		["f17_r1", "spire_f17", true, "spire_f17"],
		["f17_r2", "spire_f17_r2", false, ""],
		["f18_r1", "spire_f18", true, "spire_f18"],
		["f19_r1", "spire_f19", true, "spire_f19"],
		["f20_r1", "spire_f20", false, ""],
	]
	for entry in room_pairs:
		var rid: String = entry[0]
		var mid: String = entry[1]
		var awards_fk: bool = entry[2]
		var fk_id: String = entry[3]
		GameState.new_game(0, false)
		GameState.flags["PORTAL"] = true
		GameState.flags["ERA_LENS"] = true
		var md: Dictionary = DataStore.get_map(mid)
		var sp: Array = md.get("spawn_px", [16, 43])
		main.enter_world(mid, Vector2(float(sp[0]), float(sp[1])))
		await get_tree().process_frame
		var sr: SpireRoom = main.world_view.spire_room
		check(sr.has_puzzle and sr.is_v2, "%s loaded FORMAT-v2 puzzle" % mid)
		check(sr.hero_cell(main.world_view) == sr.entry_at, "%s spawn aligns with entry_at" % mid)
		check(not main.world_view._solid_tile(main.world_view.feet_tile_x(), main.world_view.feet_tile_y()), "%s entry tile walkable" % mid)
		var actions := _parse_solution_actions("%s/%s.solution.txt" % [PUZZLES_W2, rid])
		check(not actions.is_empty(), "%s parsed %d solver actions" % [rid, actions.size()])
		var hc := sr.entry_at
		var all_ok := true
		var reached_goal := false
		for i in range(actions.size()):
			var res := sr.apply_action(actions[i], hc)
			if not bool(res.get("ok", false)):
				all_ok = false
				push_error("W2_REPLAY_FAIL: %s step %d '%s'" % [rid, i + 1, actions[i]])
				break
			hc = res["hero"]
			if bool(res.get("goal", false)):
				reached_goal = true
		check(all_ok and reached_goal, "%s replayed all %d solver steps to goal" % [rid, actions.size()])
		if awards_fk:
			check(GameState.spire.has_key(fk_id), "%s awarded floor key %s" % [rid, fk_id])
		else:
			check(GameState.spire.keys.is_empty(), "%s did NOT award premature floor key" % rid)

	# 3. Optional f17_r2 bonus chest (+50 Shards) + reset non-duplication!
	GameState.new_game(0, false)
	GameState.flags["ERA_LENS"] = true
	main.enter_world("spire_f17_r2", Vector2(-1, -1))
	await get_tree().process_frame
	var sr17: SpireRoom = main.world_view.spire_room
	var hc17 := sr17.entry_at
	var bonus: Array = JSON.parse_string(FileAccess.get_file_as_string(PUZZLES_W2 + "/bonus_path.json"))
	check(not bonus.is_empty(), "f17_r2 solver witness to optional chest")
	for act in bonus:
		var r17 := sr17.apply_action(act, hc17)
		check(bool(r17["ok"]), "f17_r2 bonus step '%s'" % act)
		hc17 = r17["hero"]
	var bp17 := sr17.cell_center_px(hc17)
	GameState.px = bp17.x
	GameState.py = bp17.y
	var sh_pre := GameState.spire.shards
	var c17 := sr17.try_interact(main.world_view, sr17.chests[0].at * 2, false)
	check(bool(c17.get("handled", false)) and GameState.spire.shards == sh_pre + 50, "f17_bonus awarded +50 Spire Shards")
	sr17.reset_room(main.world_view)
	GameState.px = bp17.x
	GameState.py = bp17.y
	sr17.try_interact(main.world_view, sr17.chests[0].at * 2, false)
	check(GameState.spire.shards == sh_pre + 50, "f17_bonus cannot be duplicated after reset")

	# 4. ALL 17 Wing II signs via REAL WorldView.try_interact()!
	var signs_ok := 0
	for mid in w2_maps:
		var md: Dictionary = DataStore.get_map(mid)
		var sp0: Array = md.get("spawn_px", [32, 60])
		main.enter_world(mid, Vector2(float(sp0[0]), float(sp0[1])))
		await get_tree().process_frame
		for sg in md.get("signs", []):
			var expected_scene := str(sg.get("scene", ""))
			var sp := Vector2(float(sg["px"][0]), float(sg["px"][1])) if sg.has("px") else Vector2(float(sg["tile"][0]) * 8.0, float(sg["tile"][1]) * 8.0)
			var stand := _nearest_walkable_for_sign(main.world_view, sp)
			GameState.px = stand.x
			GameState.py = stand.y
			GameState.face = 1
			main.world_view.paused = false
			_clear_spy()
			var ok_i := main.world_view.try_interact()
			check(ok_i and _last_scenes == [expected_scene] and main.dialogue_box.active, "Wing II sign %s.%s triggered %s (got ok=%s scenes=%s)" % [mid, str(sg["id"]), expected_scene, str(ok_i), str(_last_scenes)])
			_finish_dialogue(main)
			signs_ok += 1
	check(signs_ok == 17, "Verified all 17 Wing II signs via real try_interact (got %d)" % signs_ok)

	# 5. REAL-PATH F15 Sanctuary (Overdue Librarian + Last Tester F15 + Brazier + F16 unlock + no respawn)
	GameState.new_game(0, false)
	GameState.flags["PORTAL"] = true
	GameState.flags["ERA_LENS"] = true
	GameState.waterys_joined = true
	GameState.gamersnacks_joined = true
	main.enter_world("spire_f15_arena", Vector2(-1, -1))
	await get_tree().process_frame
	_clear_spy()
	_step_world_pad(main, "f15_arena_up_f16")
	check(_last_scenes == ["spire_boss_locked_f15"] and GameState.map_id == "spire_f15_arena", "F15 stairs locked by Librarian plays spire_boss_locked_f15")
	_finish_dialogue(main)
	# Last Tester F15 before boss
	GameState.px = main.world_view._entity_px(main.world_view.map_data.npcs[1]).x
	GameState.py = main.world_view._entity_px(main.world_view.map_data.npcs[1]).y + 14.0
	_clear_spy()
	check(main.world_view.try_interact() and _last_scenes == ["spire_tester_f15_intro"] and GameState.flags.has("SPIRE_TESTER_F15"), "Last Tester F15 plays intro")
	_finish_dialogue(main)
	# Rest Brazier heals
	GameState.member_set_hp(0, 4)
	GameState.px = main.world_view.spire_room.brazier_tile.x * 8 - 4
	GameState.py = main.world_view.spire_room.brazier_tile.y * 8 - 9
	_clear_spy()
	check(main.world_view.try_interact() and _last_scenes == ["spire_brazier_rest"] and GameState.member_hp(0) == GameState.member_max_hp(0), "F15 Brazier heals full HP")
	_finish_dialogue(main)
	# Librarian proximity -> intro -> real BattleView -> win -> after -> reward -> F16 unlock -> no respawn
	var lb: Dictionary = main.world_view.map_data["bosses"][0]
	var lb_pos: Vector2 = main.world_view._entity_px(lb)
	GameState.px = lb_pos.x
	GameState.py = lb_pos.y
	main.world_view.paused = false
	main.world_view.run_cool = 0.0
	_clear_spy()
	main.world_view._process(0.05)
	check(_last_scenes == ["spire_librarian_intro"] and _last_action == "start_boss:boss_librarian", "Librarian proximity triggers intro + start_boss:boss_librarian")
	var sh_f15 := GameState.spire.shards
	_finish_dialogue(main)
	check(main.mode == MainController.Mode.BATTLE and str(main._active_boss_def.get("id", "")) == "boss_librarian", "Librarian intro launches real boss BattleView")
	main.battle_view.visible = false
	main._on_battle_ended("win", 254)
	check(GameState.flags.has("SPIRE_F15_BOSS") and main.dialogue_box.active, "Librarian win sets SPIRE_F15_BOSS and starts after_scene")
	_finish_dialogue(main)
	check(GameState.gear_owned.has(29) and GameState.spire.shards == sh_f15 + 40 and GameState.spire.has_key("spire_f15"), "spire_librarian_reward granted Spire Slippers #29, +40 Shards, spire_f15 key")
	_clear_spy()
	main.world_view.paused = false
	main.world_view.run_cool = 0.0
	main.world_view._process(0.05)
	check(_last_action != "start_boss:boss_librarian", "Librarian does NOT respawn after defeat")
	GameState.px = main.world_view._entity_px(main.world_view.map_data.npcs[1]).x
	GameState.py = main.world_view._entity_px(main.world_view.map_data.npcs[1]).y + 14.0
	_clear_spy()
	check(main.world_view.try_interact() and _last_scenes == ["spire_tester_f15_after"], "Last Tester F15 plays after-boss line")
	_finish_dialogue(main)
	_step_world_pad(main, "f15_arena_up_f16")
	check(GameState.map_id == "spire_f16", "F15 stairs enters spire_f16 after Librarian defeat")

	# 6. REAL-PATH F20 Sanctuary (Tidebinder + Tidebinder Shawl + Cat Bed + Elevator W2 + no respawn)
	GameState.flags["SPIRE_F10_BOSS"] = true
	main.enter_world("spire_f20_arena", Vector2(-1, -1))
	await get_tree().process_frame
	_clear_spy()
	_step_world_pad(main, "f20_up_f21")
	check(_last_scenes == ["spire_boss_locked_f20"], "F20 Wing III stairs locked before Tidebinder plays spire_boss_locked_f20")
	_finish_dialogue(main)
	var tb: Dictionary = main.world_view.map_data["bosses"][0]
	var tb_pos: Vector2 = main.world_view._entity_px(tb)
	GameState.px = tb_pos.x
	GameState.py = tb_pos.y
	main.world_view.paused = false
	main.world_view.run_cool = 0.0
	_clear_spy()
	main.world_view._process(0.05)
	check(_last_scenes == ["spire_tidebinder_intro"] and _last_action == "start_boss:boss_tidebinder", "Tidebinder proximity triggers intro + start_boss:boss_tidebinder")
	var sh_f20 := GameState.spire.shards
	_finish_dialogue(main)
	check(main.mode == MainController.Mode.BATTLE and str(main._active_boss_def.get("id", "")) == "boss_tidebinder" and main.battle_view.tidebinder_era == 0, "Tidebinder intro launches real boss BattleView in Past Tide")
	main.battle_view.visible = false
	main._on_battle_ended("win", 254)
	check(GameState.flags.has("SPIRE_F20_BOSS") and main.dialogue_box.active, "Tidebinder win sets SPIRE_F20_BOSS and starts after_scene")
	_finish_dialogue(main)
	check(GameState.gear_owned.has(28) and GameState.flags.has("SPIRE_TROPHY_CATBED") and GameState.flags.has("SPIRE_ELEVATOR_W2") and GameState.spire.unlocked_wing >= 2 and GameState.spire.shards == sh_f20 + 75 and GameState.spire.has_key("spire_f20"), "spire_tidebinder_reward granted Shawl #28, Cat Bed trophy, Wing II Elevator, +75 Shards, spire_f20 key")
	_clear_spy()
	main.world_view.paused = false
	main.world_view.run_cool = 0.0
	main.world_view._process(0.05)
	check(_last_action != "start_boss:boss_tidebinder", "Tidebinder does NOT respawn after defeat")
	var notice := main.world_view._entity_px(main.world_view.map_data.signs[0])
	GameState.px = notice.x
	GameState.py = notice.y
	_clear_spy()
	check(main.world_view.try_interact() and _last_scenes == ["spire_sign_f20_after"], "F20 lift approval after victory")
	_finish_dialogue(main)
	_step_world_pad(main, "f20_up_f21")
	check(GameState.map_id == "spire_f21", "Tidebinder opens the Gearworks")
	# Base Lobby Elevator stop 3 -> warps directly to spire_f20_arena!
	main.enter_world("spire_base", Vector2(120, 152))
	await get_tree().process_frame
	GameState.px = 22.0 * 8.0 - 4.0
	GameState.py = 12.0 * 8.0 - 9.0 + 14.0
	check(main.world_view.try_interact(), "Base Lobby Elevator opens after Wing II clear")
	_finish_dialogue(main)
	check(main.choice_menu.active and main.choice_menu.options.size() == 4, "Base Lobby Elevator stays strictly 4 rows")
	main.choice_menu.choose(3)
	check(GameState.map_id == "spire_f20_arena", "Base Lobby Elevator stop 4 warps to spire_f20_arena after Wing II clear")

	# 7. Boss Puzzle Simulations (20 seeds each)
	var lib_mash := 0
	var lib_smart := 0
	for s in range(20):
		if _sim_wing2_boss("overdue_librarian", 4000 + s, false, 15)["outcome"] == "win":
			lib_mash += 1
		if _sim_wing2_boss("overdue_librarian", 5000 + s, true, 15)["outcome"] == "win":
			lib_smart += 1
	check(lib_mash <= 4, "Overdue Librarian mash-only wins <= 4/20 (got %d/20)" % lib_mash)
	check(lib_smart >= 18, "Overdue Librarian quiet/Guard Lv15 wins >= 18/20 (got %d/20)" % lib_smart)

	var tb_mash := 0
	var tb_smart := 0
	for s in range(20):
		if _sim_wing2_boss("tidebinder", 6000 + s, false, 18)["outcome"] == "win":
			tb_mash += 1
		if _sim_wing2_boss("tidebinder", 7000 + s, true, 18)["outcome"] == "win":
			tb_smart += 1
	check(tb_mash == 0, "Tidebinder mash-only (ignoring Era Shift) wins == 0/20 (got %d/20)" % tb_mash)
	check(tb_smart >= 18, "Tidebinder Era-Shifting Lv18 party wins >= 18/20 (got %d/20)" % tb_smart)

	# 8. Tidebinder Shawl (#28): +20% Waterys heal & turn-start ailment cleanse!
	_setup_party(16)
	var bv_sh: BattleView = load("res://scripts/battle_view.gd").new()
	add_child(bv_sh)
	bv_sh.begin_battle_group(["mossling"], 0, "")
	bv_sh.actor_mid = GameState.WATERYS_MEMBER
	GameState.member_set_hp(0, 10)
	var heal_no_shawl := bv_sh._heal_hp(0, 50)
	GameState.give_gear(28)
	GameState.equip_gear(1, "robes", 28)
	check(GameState.has_tidebinder_shawl_equipped(), "Tidebinder Shawl detected on Waterys")
	GameState.member_set_hp(0, 10)
	var heal_with_shawl := bv_sh._heal_hp(0, 50)
	check(heal_with_shawl == int(round(float(heal_no_shawl) * 1.20)), "Tidebinder Shawl boosts Waterys heal +20%% (%d -> %d)" % [heal_no_shawl, heal_with_shawl])
	bv_sh.ailment_by[1] = "soaked"
	bv_sh.turn_pos = 1
	bv_sh._start_ally_turn()
	check(not bv_sh.ailment_by.has(1) and bv_sh.shawl_cleansed_count == 1, "Tidebinder Shawl cleanses ailment on Waterys turn start")
	bv_sh.queue_free()

	# 9. Save/Load round-trip on F15 & F20 Sanctuaries (preserving v2 water_level + timers + Cat Bed!)
	var tmp_save := "/tmp/spire_wing2_test_save.json"
	GameState.save_path = tmp_save
	GameState.new_game(0, false)
	GameState.map_id = "spire_f15_arena"
	GameState.flags["SPIRE_F15_BOSS"] = true
	GameState.spire.grant_key("spire_f15")
	GameState.spire.set_room_state("spire_f16", {"water_level": 1, "timers": {}, "room_key_taken": false})
	check(GameState.save_game(), "Saved F15 Sanctuary")
	GameState.new_game(0, false)
	check(GameState.load_game() and GameState.map_id == "spire_f15_arena" and GameState.flags.has("SPIRE_F15_BOSS") and int(GameState.spire.get_room_state("spire_f16").get("water_level", -1)) == 1, "F15 save restored map, flag & v2 water_level")

	GameState.map_id = "spire_f20_arena"
	GameState.flags["SPIRE_F20_BOSS"] = true
	GameState.flags["SPIRE_ELEVATOR_W2"] = true
	GameState.flags["SPIRE_TROPHY_CATBED"] = true
	GameState.spire.unlocked_wing = 2
	GameState.spire.grant_key("spire_f20")
	GameState.give_gear(28)
	check(GameState.save_game(), "Saved F20 Sanctuary")
	GameState.new_game(0, false)
	check(GameState.load_game() and GameState.map_id == "spire_f20_arena" and GameState.spire.unlocked_wing == 2 and GameState.flags.has("SPIRE_TROPHY_CATBED") and GameState.gear_owned.has(28), "F20 save restored Wing II clear, Cat Bed trophy & Tidebinder Shawl")
	if FileAccess.file_exists(tmp_save):
		DirAccess.remove_absolute(tmp_save)

	_done = true
	if failures.is_empty():
		print("TEST_SPIRE_WING2_OK: %d/%d assertions passed! (Librarian mash=%d/20 quiet=%d/20, Tidebinder mash=%d/20 shift=%d/20)" % [passed, passed, lib_mash, lib_smart, tb_mash, tb_smart])
		get_tree().quit(0)
	else:
		print("TEST_SPIRE_WING2_FAILED: %d passed, %d failed" % [passed, failures.size()])
		for f in failures:
			print("  - " + f)
		get_tree().quit(1)
