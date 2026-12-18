extends Node
## Comprehensive Phase 1 verification suite for The Endless Spire (Wing I, Floors 1-10).
## Tests:
##   1. Hard rules (zero weapons for Waterys/Gamersnacks, Rest/Save ONLY on F5/F10/Lobby, hub 5th pad)
##   2. Solver conformance & walkability for all 14 Wing I puzzle rooms (replaying *.solution.txt)
##   3. Exact causal persistence, seed growth, ice sliding (blocks never slide), era-lock & reset safety
##   4. Boss simulations across 20 seeds: Clockwork Concierge (0/20 mash vs puzzle win), Placeholder mimic, Pocketwatch Turn-1 skip
##   5. Save/Load round-trip on F5 & F10 sanctuaries, Wing I Elevator unlock & Shard Exchange Spire Buckle.

const Art = preload("res://scripts/spire_draw.gd")
const PUZZLES_DIR := "res://data/spire/wing1"

var failures: Array[String] = []
var passed: int = 0
var _frames: int = 0
var _done: bool = false


func _ready() -> void:
	call_deferred("_run")


func _process(_delta: float) -> void:
	_frames += 1
	if not _done and _frames > 1800:
		push_error("TEST_SPIRE_WATCHDOG: exceeded 1800 frames, aborting.")
		get_tree().quit(2)


func check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failures.append(msg)
		push_error("SPIRE_FAIL: " + msg)


func _canon(v: Variant) -> Variant:
	if typeof(v) == TYPE_FLOAT:
		return int(round(v))
	if typeof(v) == TYPE_ARRAY:
		var out: Array = []
		for item in v:
			out.append(_canon(item))
		return out
	if typeof(v) == TYPE_DICTIONARY:
		var out := {}
		var ks: Array = v.keys()
		ks.sort()
		for k in ks:
			out[k] = _canon(v[k])
		return out
	return v


func _parse_solution_actions(sol_path: String) -> Array[String]:
	var out: Array[String] = []
	var f := FileAccess.open(sol_path, FileAccess.READ)
	if f == null and OS.has_environment("SPIRE_SOLUTIONS_DIR"):
		# Exported packs leave out .txt fixtures: a packed-exe run points this at the source's data/spire/wing1.
		f = FileAccess.open(OS.get_environment("SPIRE_SOLUTIONS_DIR").path_join(sol_path.get_file()), FileAccess.READ)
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


func _setup_party(level: int) -> void:
	GameState.new_game(0, false)
	GameState.hero_class = 0
	GameState.waterys_joined = true
	GameState.gamersnacks_joined = true
	GameState.party_ids = [0, 1, 2]
	GameState.lv = level
	if not GameState.member_state.has(1):
		GameState.member_state[1] = {"lv": level, "xp": 0, "hp": 1, "en": 1}
	else:
		GameState.member_state[1]["lv"] = level
	if not GameState.member_state.has(2):
		GameState.member_state[2] = {"lv": level, "xp": 0, "hp": 1, "en": 1}
	else:
		GameState.member_state[2]["lv"] = level
	GameState.flags["PORTAL"] = true
	GameState.flags["ERA_LENS"] = true
	# Equip solid mid/late gear (no weapons for Waterys/Gamersnacks!)
	GameState.give_gear(0)
	GameState.equip_gear(0, "weapon", 0)
	GameState.give_gear(1)
	GameState.equip_gear(0, "robes", 1)
	GameState.give_gear(26)
	GameState.equip_gear(1, "robes", 26)
	GameState.give_gear(27)
	GameState.equip_gear(2, "ring_1", 27)
	GameState.inv[10] = 6  # Hot Cocoa
	GameState.inv[11] = 4  # Thermos Soup
	GameState.inv[12] = 3  # Reboot Kit
	GameState.heal_all()


func _sim_battle(enemy_key: String, seed_val: int, use_puzzle_strategy: bool, level: int) -> Dictionary:
	seed(seed_val)
	_setup_party(level)
	var bv: BattleView = load("res://scripts/battle_view.gd").new()
	add_child(bv)
	bv.visible = true
	bv.begin_battle_group([enemy_key], 254, "sim_" + enemy_key)
	var turns := 0
	var max_turns := 35
	var max_dmg_while_pylons := 0
	var outcome := "timeout"

	while bv.active and turns < max_turns:
		turns += 1
		bv.concierge_shifted_this_turn = false
		# Party round
		for mid in bv.party_ids:
			if not GameState.member_alive(mid) or bv._all_foes_dead():
				continue
			bv.actor_mid = mid
			var f0: Dictionary = bv.foes[0]
			var hp_pct := float(GameState.member_hp(mid)) / maxf(1.0, float(GameState.member_max_hp(mid)))
			# Heal if anyone is below 48% HP
			var low_ally := -1
			var lowest_pct := 0.48
			for aid in bv.party_ids:
				if GameState.member_alive(aid):
					var ap := float(GameState.member_hp(aid)) / maxf(1.0, float(GameState.member_max_hp(aid)))
					if ap < lowest_pct:
						lowest_pct = ap
						low_ally = aid
			if low_ally >= 0 and int(GameState.inv.get(10, 0)) > 0:
				GameState.consume_item(10)
				bv._heal_hp(low_ally, 55)
				continue
			elif low_ally >= 0 and int(GameState.inv.get(11, 0)) > 0:
				GameState.consume_item(11)
				for aid in bv.party_ids:
					if GameState.member_alive(aid):
						bv._heal_hp(aid, 45)
				continue

			# Clockwork Concierge puzzle strategy: shift to Past once per turn while pylons > 0!
			if use_puzzle_strategy and enemy_key == "clockwork_concierge" and bv.concierge_pylons > 0 and bv.concierge_era != 0 and not bv.concierge_shifted_this_turn:
				bv.try_concierge_era_shift()

			var before_hp := int(f0["hp"])
			var pylons_before := bv.concierge_pylons
			var spow := 24 if mid == 0 else (20 if mid == 1 else 18)
			var magic := (mid == 1)
			bv._attack_multiplier = 1.0
			var res := bv._damage_foe(0, spow, magic, "neutral", false, {})
			if pylons_before > 0 and enemy_key == "clockwork_concierge":
				max_dmg_while_pylons = maxi(max_dmg_while_pylons, before_hp - int(f0["hp"]))
			if bv._all_foes_dead():
				outcome = "win"
				break
		if outcome == "win":
			break
		# Enemy round
		bv.b_turn += 1
		var f0: Dictionary = bv.foes[0]
		var beh := int(f0.get("behaviour", 0))
		var phase3 := bv.b_turn % 3
		if beh == 21:
			if bv.concierge_era == 0 and bv.concierge_pylons > 0:
				bv.concierge_era = 1
				_sim_enemy_hit(bv, f0, 2)
			elif phase3 == 1 and bv.concierge_pylons > 0:
				pass  # telegraph
			elif phase3 == 2:
				_sim_enemy_party_hit(bv, f0, 4)
			else:
				_sim_enemy_hit(bv, f0, 3)
		elif beh == 20:
			if phase3 == 1:
				_sim_enemy_party_hit(bv, f0, 2)
			else:
				_sim_enemy_hit(bv, f0, 3)
		if bv._all_party_down():
			outcome = "lose"
			break

	var final_pylons := bv.concierge_pylons
	var final_hp := int(bv.foes[0]["hp"]) if not bv.foes.is_empty() else 0
	bv.queue_free()
	return {
		"outcome": outcome,
		"turns": turns,
		"max_dmg_while_pylons": max_dmg_while_pylons,
		"pylons_left": final_pylons,
		"boss_hp": final_hp,
	}


func _sim_enemy_hit(bv: BattleView, f: Dictionary, bonus: int) -> void:
	var alive: Array[int] = []
	for mid in bv.party_ids:
		if GameState.member_alive(mid):
			alive.append(mid)
	if alive.is_empty():
		return
	var tgt: int = alive[randi() % alive.size()]
	var atk := int(f.get("atk", 12)) + bonus
	var defv := GameState.member_def(tgt)
	var dmg := maxi(2, atk - int(defv / 2) + (randi() % 5))
	GameState.member_set_hp(tgt, maxi(0, GameState.member_hp(tgt) - dmg))


func _sim_enemy_party_hit(bv: BattleView, f: Dictionary, bonus: int) -> void:
	for mid in bv.party_ids:
		if GameState.member_alive(mid):
			var atk := int(f.get("atk", 12)) + bonus
			var defv := GameState.member_def(mid)
			var dmg := maxi(2, int((atk - int(defv / 2)) * 0.75) + (randi() % 4))
			GameState.member_set_hp(mid, maxi(0, GameState.member_hp(mid) - dmg))


func _run() -> void:
	print("=== TEST_SPIRE: Phase 1 Wing I Verification ===")

	# ------------------------------------------------------------------
	# 1. Hard rules & data checks
	# ------------------------------------------------------------------
	for gid in DataStore.gear.keys():
		var g: Dictionary = DataStore.gear[gid]
		var who := str(g.get("owner", g.get("who", "")))
		var slot := str(g.get("slot", ""))
		if who in ["Waterys", "Gamersnacks"]:
			check(slot != "weapon", "Hard rule: %s gear '%s' must NOT be a weapon (slot=%s)" % [who, str(g.get("name", "")), slot])
	check(DataStore.gear.has(25) and str(DataStore.gear[25].get("name", "")) == "Concierge's Pocketwatch", "Gear #25 Concierge's Pocketwatch loaded")
	check(DataStore.gear.has(26) and str(DataStore.gear[26].get("set", "")) == "spire", "Gear #26 Spire Mantle loaded with spire set")
	check(DataStore.gear.has(27) and str(DataStore.gear[27].get("set", "")) == "spire", "Gear #27 Spire Buckle loaded with spire set")

	# Spire 2pc set bonus (+15 Max HP)
	GameState.new_game(0, false)
	GameState.waterys_joined = true
	GameState.gamersnacks_joined = true
	var base_w_hp := GameState.member_max_hp(1)
	var base_g_hp := GameState.member_max_hp(2)
	GameState.give_gear(26)
	GameState.equip_gear(1, "robes", 26)
	GameState.give_gear(27)
	GameState.equip_gear(2, "ring_1", 27)
	check(GameState.spire_set_pieces_equipped() == 2, "Spire 2pc equipped count == 2")
	check(GameState.member_max_hp(1) == base_w_hp + 15, "Spire 2pc grants +15 Max HP to Waterys")
	check(GameState.member_max_hp(2) == base_g_hp + 15, "Spire 2pc grants +15 Max HP to Gamersnacks")

	# Hub 5th pad check + 4 original pads intact
	var hub: Dictionary = DataStore.get_map("portal_hub")
	var pad_ids: Array[String] = []
	for p in hub.get("pads", []):
		pad_ids.append(str(p.get("id", "")))
	for req in ["portal_exit_pad", "portal_pad_past", "portal_pad_present", "portal_pad_future", "portal_pad_spire"]:
		check(req in pad_ids, "portal_hub has pad '%s'" % req)

	# All 17 Spire maps present & Rest/Save crystals ONLY on spire_base, spire_f05_arena, spire_f10_arena
	var all_spire_maps := [
		"spire_base", "spire_f01", "spire_f02", "spire_f03", "spire_f03_r2",
		"spire_f04", "spire_f05", "spire_f05_arena", "spire_f06", "spire_f06_r2",
		"spire_f07", "spire_f07_r2", "spire_f08", "spire_f09", "spire_f09_r2",
		"spire_f10", "spire_f10_arena",
	]
	for mid in all_spire_maps:
		var md: Dictionary = DataStore.get_map(mid)
		check(not md.is_empty(), "Map loaded: %s" % mid)
		var has_crystal := false
		for npc in md.get("npcs", []):
			if str(npc.get("interaction", "")) == "crystal":
				has_crystal = true
		var has_brazier := md.has("brazier_tile")
		if mid in ["spire_base", "spire_f05_arena", "spire_f10_arena"]:
			check(has_crystal, "%s has Save Crystal" % mid)
			if mid != "spire_base":
				check(has_brazier, "%s has Rest Brazier" % mid)
		else:
			check(not has_crystal and not has_brazier, "No Save/Rest on puzzle floor %s" % mid)

	# ------------------------------------------------------------------
	# 2. WorldView Hub 5th pad & ALL 14 rooms walkability + solver replay
	# ------------------------------------------------------------------
	var wv: WorldView = load("res://scripts/world_view.gd").new()
	add_child(wv)

	# Hub 5th pad locked before PORTAL, works after PORTAL
	GameState.new_game(0, false)
	wv.load_map("portal_hub", Vector2(124, 24))
	check(GameState.map_id == "portal_hub", "Loaded portal_hub")
	GameState.flags["PORTAL"] = true
	wv.load_map("spire_base", Vector2(120, 168))
	check(GameState.map_id == "spire_base", "Entered spire_base via 5th pad target")
	check(not wv._solid_tile(wv.feet_tile_x(), wv.feet_tile_y()), "spire_base spawn walkable")

	var room_map_pairs := [
		["f01_r1", "spire_f01", true, "spire_f01"],
		["f02_r1", "spire_f02", true, "spire_f02"],
		["f03_r1", "spire_f03", false, ""],
		["f03_r2", "spire_f03_r2", true, "spire_f03"],
		["f04_r1", "spire_f04", true, "spire_f04"],
		["f05_r1", "spire_f05", false, ""],
		["f06_r1", "spire_f06", false, ""],
		["f06_r2", "spire_f06_r2", true, "spire_f06"],
		["f07_r1", "spire_f07", true, "spire_f07"],
		["f07_r2", "spire_f07_r2", false, ""],
		["f08_r1", "spire_f08", true, "spire_f08"],
		["f09_r1", "spire_f09", false, ""],
		["f09_r2", "spire_f09_r2", true, "spire_f09"],
		["f10_r1", "spire_f10", false, ""],
	]

	for entry in room_map_pairs:
		var rid: String = entry[0]
		var mid: String = entry[1]
		var awards_fk: bool = entry[2]
		var fk_id: String = entry[3]

		GameState.new_game(0, false)
		if rid not in ["f01_r1", "f02_r1", "f03_r1"]:
			GameState.flags["ERA_LENS"] = true
		var md: Dictionary = DataStore.get_map(mid)
		var sp: Array = md.get("spawn_px", [16, 43])
		wv.load_map(mid, Vector2(float(sp[0]), float(sp[1])))
		var sr: SpireRoom = wv.spire_room
		check(sr.has_puzzle, "%s loaded FORMAT v1 puzzle" % mid)
		check(sr.hero_cell(wv) == sr.entry_at, "%s spawn aligns with entry_at %s (got %s)" % [mid, str(sr.entry_at), str(sr.hero_cell(wv))])
		check(not wv._solid_tile(wv.feet_tile_x(), wv.feet_tile_y()), "%s entry tile is walkable" % mid)

		if not sr.seeds.is_empty():
			var lock := Art.seed_lock(sr, SpireRoom.ERA_PAST)
			check(lock.is_empty() == (rid != "f06_r2"), "Only seed locks get lamps: " + rid)
			for bed in sr.seeds:
				var near: Vector2i = bed.at + Vector2i.LEFT
				check(Art.seed_prompt(sr,near,0,lock) == "[%s] Plant" % InputPrompts.confirm_glyph(), "Plant beside " + bed.id)
				check(Art.seed_prompt(sr,near,1,Art.seed_lock(sr,1)) == "Plant in the Past", "No false Present action")
			check(Art.seed_prompt(sr,sr.entry_at,0,lock).is_empty(), "No distant prompt")

		# Replay exact solver shortest solution from puzzles/<rid>.solution.txt!
		var actions := _parse_solution_actions("%s/%s.solution.txt" % [PUZZLES_DIR, rid])
		check(not actions.is_empty(), "%s parsed %d solver actions" % [rid, actions.size()])
		var hc: Vector2i = sr.entry_at
		var all_ok := true
		var reached_goal := false
		for i in range(actions.size()):
			var act := actions[i]
			var res := sr.apply_action(act, hc)
			if not bool(res.get("ok", false)):
				all_ok = false
				push_error("SPIRE_REPLAY_FAIL: %s step %d '%s' from %s era=%d" % [rid, i + 1, act, str(hc), sr.current_era()])
				break
			hc = res["hero"]
			if bool(res.get("goal", false)):
				reached_goal = true
		check(all_ok, "%s: all %d solver steps legal in SpireRoom" % [rid, actions.size()])
		check(reached_goal, "%s: reaches solver goal state at stairs %s" % [rid, str(sr.stairs_at)])
		check(sr.room_key_taken, "%s: room key collected" % rid)
		if rid == "f03_r1":
			check(GameState.flags.has("ERA_LENS"), "f03_r1 awards ERA_LENS flag")
		if awards_fk:
			check(GameState.spire.has_key(fk_id), "%s awards floor Spire Key '%s'" % [rid, fk_id])
		else:
			check(GameState.spire.keys.is_empty(), "%s connector/approach does NOT grant premature floor key" % rid)

	# Verify sanctuary arenas load & spawn walkable
	for smid in ["spire_f05_arena", "spire_f10_arena"]:
		GameState.new_game(0, false)
		wv.load_map(smid, Vector2(32, 60))
		check(not wv._solid_tile(wv.feet_tile_x(), wv.feet_tile_y()), "%s spawn walkable" % smid)

	# ------------------------------------------------------------------
	# 3. Causal persistence, seed growth, ice rules, era-lock & reset safety
	# ------------------------------------------------------------------
	# 3a. Era-locked refusal on F1
	GameState.new_game(0, false)
	GameState.flags["ERA_LENS"] = true
	wv.load_map("spire_f01", Vector2(-1, -1))
	check(not wv.spire_room.try_era_shift(wv, 0), "F1 era_locked refuses Era Shift even with ERA_LENS")

	# 3b. Forward-only causal persistence on F9_r1 (Future push does NOT alter Past!)
	GameState.new_game(0, false)
	GameState.flags["ERA_LENS"] = true
	wv.load_map("spire_f09", Vector2(-1, -1))
	var sr9: SpireRoom = wv.spire_room
	var hc9 := sr9.entry_at
	# Shift to Future, approach the rail from the west and push east
	check(bool(sr9.apply_action("shift future", hc9)["ok"]), "f09_r1 shift future")
	for step_act in ["move up", "move up", "move right", "move right", "move right", "move right"]:
		var r9 := sr9.apply_action(step_act, hc9)
		check(bool(r9["ok"]), "f09_r1 future step: " + step_act)
		hc9 = r9["hero"]
	check(sr9.blocks[0]["pos"][2] == sr9.plates[0].at, "f09_r1 Future push moved Future block to plate")
	check(sr9.blocks[0]["pos"][0] == sr9.blocks[0].init, "f09_r1 Future push did NOT alter Past block")
	# Reset restores Future block to its start
	sr9.reset_room(wv)
	check(sr9.blocks[0]["pos"][2] == sr9.blocks[0].init, "f09_r1 reset restores block timeline")

	# 3c. Seed lifecycle on F6_r2 (Past seedling -> Present solid trunk + root bridge -> Future passable stump)
	GameState.new_game(0, false)
	GameState.flags["ERA_LENS"] = true
	wv.load_map("spire_f06_r2", Vector2(-1, -1))
	var sr6: SpireRoom = wv.spire_room
	var hc6 := sr6.entry_at
	for direction in ["right", "right", "down", "down", "down"]:
		var step := sr6.apply_action("move " + direction, hc6)
		check(step.ok, "walk from gallery to seed bed")
		if not step.ok: break
		hc6 = step.hero
	check(bool(sr6.apply_action("shift past", hc6)["ok"]), "f06_r2 shift past")
	check(bool(sr6.apply_action("plant roots", hc6)["ok"]), "f06_r2 plant roots in Past")
	check(sr6.terrain_at(sr6.seeds[0].at, SpireRoom.ERA_PAST) == ".", "Seedling passable in Past")
	check(sr6.terrain_at(sr6.seeds[0].at, SpireRoom.ERA_PRESENT) == "#", "Grown tree solid in Present")
	check(sr6.terrain_at(sr6.seeds[0].bridge[0], SpireRoom.ERA_PRESENT) == ".", "Root bridge walkable in Present")
	check(sr6.terrain_at(sr6.seeds[0].at, SpireRoom.ERA_FUTURE) == ".", "Stump passable in Future")
	check(sr6.terrain_at(sr6.seeds[0].bridge[0], SpireRoom.ERA_FUTURE) == "o", "Root bridge gone in Future")

	var lock := Art.seed_lock(sr6, SpireRoom.ERA_FUTURE)
	if not lock.is_empty():
		var east := Vector2i(19,10)
		check(lock.plant.id == "oak" and lock.lever.id == "future_release", "Lamp targets")
		check(Art.seed_prompt(sr6,east,2,lock) == "Sealed: needs the oak and the Future switch", "Both missing")
		for planted in [false,true]:
			for pulled in [false,true]:
				lock.plant.planted = planted
				lock.lever.timeline[2] = pulled
				var lamps := Art.seed_lock(sr6,2)
				check(lamps.grown == planted and lamps.on == pulled, "Independent lamps")
				var hint := Art.seed_prompt(sr6,east,2,lamps)
				check(hint.is_empty() == sr6.eval_cond(lock.door.open_when,east,2), "No seal prompt when open")
				check(("oak" in hint) != planted and ("switch" in hint) != pulled, "Only missing requirements")
		check(not Art.seed_lock(sr6,1).on, "Future switch stays off in Present")
		check(Art.seed_prompt(sr6,Vector2i(16,10),1,Art.seed_lock(sr6,1)) == "Sealed: needs the Future switch", "Explain the grown oak from its west side")

	# 3d. Optional F7_r2 bonus chest claim + reset non-duplication!
	GameState.new_game(0, false)
	GameState.flags["ERA_LENS"] = true
	wv.load_map("spire_f07_r2", Vector2(-1, -1))
	var sr7b: SpireRoom = wv.spire_room
	var hc7 := sr7b.entry_at
	for act in _parse_solution_actions(PUZZLES_DIR + "/f07_r2.chest-solution.txt"):
		var r7 := sr7b.apply_action(act, hc7)
		check(bool(r7["ok"]), "f07_r2 bonus step '%s' ok" % act)
		hc7 = r7["hero"]
	var cp_px := sr7b.cell_center_px(hc7)
	var chest_tile: Vector2i = sr7b.chests[0]["at"] * sr7b.cell_scale
	GameState.px = cp_px.x
	GameState.py = cp_px.y
	var shards_before := GameState.spire.shards
	var cres := sr7b.try_interact(wv, chest_tile, false)
	check(bool(cres.get("handled", false)), "f07_bonus chest opened via interact")
	check(GameState.spire.shards == shards_before + 40, "f07_bonus awarded +40 Spire Shards")
	for act in _parse_solution_actions(PUZZLES_DIR + "/f07_r2.return-solution.txt"):
		var step := sr7b.apply_action(act, hc7)
		check(bool(step["ok"]), "bonus return " + act)
		hc7 = step["hero"]
	check(sr7b.is_goal_cell(hc7), "can leave after collecting bonus")
	# Reset room and confirm chest CANNOT be re-farmed!
	sr7b.reset_room(wv)
	check(GameState.spire.shards == shards_before + 40, "Reset preserved earned Spire Shards")
	GameState.px = cp_px.x
	GameState.py = cp_px.y
	sr7b.try_interact(wv, chest_tile, false)
	check(GameState.spire.shards == shards_before + 40, "Reset did NOT allow duplicating f07_bonus chest!")

	# 3e. FORMAT v1 Ice rule: player slides across I, pushed block moves exactly 1 tile on I (never slides!)
	var ice_room := SpireRoom.new()
	ice_room.load_from_format_dict({
		"version": 1, "id": "ice_unit", "era_locked": true,
		"eras": {
			"past":    ["########", "#.IIII.#", "#......#", "########"],
			"present": ["########", "#.IIII.#", "#......#", "########"],
			"future":  ["########", "#.IIII.#", "#......#", "########"],
		},
		"entry": {"at": [1, 1], "era": "future", "lens": false},
		"blocks": [{"id": "b1", "at": [2, 1], "born": "past"}],
		"key": {"at": [4, 1]},
		"stairs": {"at": [6, 1]},
	})
	var ir1 := ice_room.apply_action("move right", Vector2i(1, 1))
	check(bool(ir1["ok"]), "Ice push step legal")
	check(ice_room.blocks[0]["pos"][2] == Vector2i(3, 1), "Pushed block moves 1 tile on ice (does NOT slide!)")
	check(ir1["hero"] == Vector2i(2, 1), "Player stops before pushed block on ice")
	# Move player around below block to [1,2]->[1,1] with block pushed off row -> test slide
	var ir_slide_room := SpireRoom.new()
	ir_slide_room.load_from_format_dict({
		"version": 1, "id": "ice_slide_unit", "era_locked": true,
		"eras": {
			"past":    ["########", "#.IIII.#", "########"],
			"present": ["########", "#.IIII.#", "########"],
			"future":  ["########", "#.IIII.#", "########"],
		},
		"entry": {"at": [1, 1], "era": "future", "lens": false},
		"key": {"at": [4, 1]},
		"stairs": {"at": [6, 1]},
	})
	var ir2 := ir_slide_room.apply_action("move right", Vector2i(1, 1))
	check(bool(ir2["ok"]) and ir2["hero"] == Vector2i(6, 1) and bool(ir2["goal"]), "Player slides across ice, collects key, and reaches goal in 1 action")

	# 3f. Beavis's official solver/conformance-fixtures.json (10 cases, 48 transitions!)
	var fix_path := "/home/waterys/tbots-dev/out/endless-spire/solver/conformance-fixtures.json"
	var fix_f := FileAccess.open(fix_path, FileAccess.READ)
	check(fix_f != null, "Opened solver/conformance-fixtures.json")
	if fix_f != null:
		var fix_data: Variant = JSON.parse_string(fix_f.get_as_text())
		fix_f.close()
		var cases: Array = fix_data.get("cases", [])
		check(cases.size() == 10, "Conformance fixtures has 10 cases (got %d)" % cases.size())
		var total_tr := 0
		for c in cases:
			var cname := str(c.get("name", ""))
			GameState.new_game(0, false)
			var cr := SpireRoom.new()
			cr.load_from_format_dict(c["room"])
			var chc := cr.entry_at
			check(JSON.stringify(_canon(cr.describe_state(chc))) == JSON.stringify(_canon(c["initial"])), "Conformance '%s' initial state matches solver" % cname)
			for ti in range(c["trace"].size()):
				total_tr += 1
				var tr: Dictionary = c["trace"][ti]
				var act := str(tr["action"])
				var want_acc := bool(tr["accepted"])
				var want_goal := bool(tr["goal"])
				var res := cr.apply_action(act, chc)
				var got_acc := bool(res["ok"])
				check(got_acc == want_acc, "Conformance '%s'[%d] '%s' accepted=%s (want %s)" % [cname, ti, act, str(got_acc), str(want_acc)])
				if got_acc:
					chc = res["hero"]
				var got_desc := JSON.stringify(_canon(cr.describe_state(chc)))
				var want_desc := JSON.stringify(_canon(tr["after"]))
				check(got_desc == want_desc, "Conformance '%s'[%d] '%s' state matches solver\n  got:  %s\n  want: %s" % [cname, ti, act, got_desc, want_desc])
				var want_lit: Array[String] = []
				for lr in tr.get("lit_receivers", []):
					want_lit.append(str(lr))
				want_lit.sort()
				check(cr.lit_receiver_ids(chc) == want_lit, "Conformance '%s'[%d] lit_receivers match" % [cname, ti])
				check(cr.is_goal_cell(chc, cr.current_era()) == want_goal, "Conformance '%s'[%d] goal=%s" % [cname, ti, str(want_goal)])
		check(total_tr == 48, "Replayed all 48 conformance transitions (got %d)" % total_tr)

	# 3g. Astra's official solver/conformance-v2.json (5 cases, 43 transitions!)
	var fix2_path := "/home/waterys/tbots-dev/out/endless-spire/solver/conformance-v2.json"
	var fix2_f := FileAccess.open(fix2_path, FileAccess.READ)
	check(fix2_f != null, "Opened solver/conformance-v2.json")
	if fix2_f != null:
		var fix2_data: Variant = JSON.parse_string(fix2_f.get_as_text())
		fix2_f.close()
		var cases2: Array = fix2_data.get("cases", [])
		check(cases2.size() == 5, "Conformance v2 fixtures has 5 cases (got %d)" % cases2.size())
		var total_tr2 := 0
		for c in cases2:
			var cname := str(c.get("name", ""))
			GameState.new_game(0, false)
			var cr := SpireRoom.new()
			cr.load_from_format_dict(c["room"])
			var chc := cr.entry_at
			check(JSON.stringify(_canon(cr.describe_state(chc))) == JSON.stringify(_canon(c["initial"])), "Conformance-v2 '%s' initial state matches solver" % cname)
			for ti in range(c["trace"].size()):
				total_tr2 += 1
				var tr: Dictionary = c["trace"][ti]
				var act := str(tr["action"])
				var want_acc := bool(tr["accepted"])
				var want_goal := bool(tr["goal"])
				var res := cr.apply_action(act, chc)
				var got_acc := bool(res["ok"])
				check(got_acc == want_acc, "Conformance-v2 '%s'[%d] '%s' accepted=%s (want %s)" % [cname, ti, act, str(got_acc), str(want_acc)])
				if got_acc:
					chc = res["hero"]
				var got_desc := JSON.stringify(_canon(cr.describe_state(chc)))
				var want_desc := JSON.stringify(_canon(tr["after"]))
				check(got_desc == want_desc, "Conformance-v2 '%s'[%d] '%s' state matches solver\n  got:  %s\n  want: %s" % [cname, ti, act, got_desc, want_desc])
				var want_lit: Array[String] = []
				for lr in tr.get("lit_receivers", []):
					want_lit.append(str(lr))
				want_lit.sort()
				check(cr.lit_receiver_ids(chc) == want_lit, "Conformance-v2 '%s'[%d] lit_receivers match" % [cname, ti])
				check(cr.is_goal_cell(chc, cr.current_era()) == want_goal, "Conformance-v2 '%s'[%d] goal=%s" % [cname, ti, str(want_goal)])
		check(total_tr2 == 43, "Replayed all 43 conformance-v2 transitions (got %d)" % total_tr2)

	wv.queue_free()

	# ------------------------------------------------------------------
	# 4. Boss Simulations (20 seeds Concierge mash vs puzzle + 10 seeds Placeholder + Pocketwatch)
	# ------------------------------------------------------------------
	var mash_wins := 0
	var mash_dmg_peak := 0
	for s in range(20):
		var r := _sim_battle("clockwork_concierge", 1000 + s, false, 14)
		if r["outcome"] == "win":
			mash_wins += 1
		mash_dmg_peak = maxi(mash_dmg_peak, int(r["max_dmg_while_pylons"]))
	check(mash_wins == 0, "Clockwork Concierge mash-only wins == 0/20 (got %d/20)" % mash_wins)
	check(mash_dmg_peak == 0, "Clockwork Concierge deals 0 damage while pylons remain (peak=%d)" % mash_dmg_peak)

	var puzzle_wins := 0
	for s in range(20):
		var r := _sim_battle("clockwork_concierge", 2000 + s, true, 14)
		if r["outcome"] == "win":
			puzzle_wins += 1
	check(puzzle_wins >= 18, "Clockwork Concierge puzzle-playing Lv14 party wins >= 18/20 (got %d/20)" % puzzle_wins)

	# Placeholder copies last_enemy & is beatable
	GameState.new_game(0, false)
	GameState.spire.record_defeated_enemy("snowstorm_intern")
	check(GameState.spire.last_enemy == "snowstorm_intern", "Placeholder tracks last_enemy = snowstorm_intern")
	GameState.spire.record_defeated_enemy("the_placeholder")
	check(GameState.spire.last_enemy == "snowstorm_intern", "Placeholder does not overwrite last_enemy with itself")
	var ph_wins := 0
	for s in range(10):
		var r := _sim_battle("the_placeholder", 3000 + s, false, 10)
		if r["outcome"] == "win":
			ph_wins += 1
	check(ph_wins == 10, "The Placeholder Lv10 party wins == 10/10 (got %d/10)" % ph_wins)

	# Concierge's Pocketwatch Turn-1 preemptive free round
	_setup_party(14)
	GameState.give_gear(25)
	GameState.equip_gear(0, "trinket_1", 25)
	check(GameState.has_pocketwatch_equipped(), "Concierge's Pocketwatch detected as equipped")
	var bv_pw: BattleView = load("res://scripts/battle_view.gd").new()
	add_child(bv_pw)
	bv_pw.begin_battle_group(["mossling"], 0, "")
	check(bv_pw.pocketwatch_free_round == true, "Pocketwatch activates free Turn-1 round")
	var hp_pre := GameState.member_hp(0)
	bv_pw._start_enemy_phase()
	check(bv_pw.pocketwatch_free_round == false, "Pocketwatch consumes Turn-1 trigger")
	check(GameState.member_hp(0) == hp_pre, "Pocketwatch skips Turn-1 enemy attack (0 damage taken)")
	bv_pw.queue_free()

	# ------------------------------------------------------------------
	# 5. Save/Load round-trip on F5 & F10 Sanctuaries + Elevator unlock
	#    (Uses isolated /tmp path so real saves are NEVER touched!)
	# ------------------------------------------------------------------
	var tmp_save := "/tmp/spire_phase1_test_save.json"
	GameState.save_path = tmp_save
	GameState.new_game(0, false)
	GameState.map_id = "spire_f05_arena"
	GameState.flags["PORTAL"] = true
	GameState.flags["ERA_LENS"] = true
	GameState.flags["SPIRE_F5_BOSS"] = true
	GameState.spire.era = SpireState.ERA_PAST
	GameState.spire.grant_key("spire_f01")
	GameState.spire.grant_key("spire_f05")
	GameState.spire.add_shards(65)
	GameState.spire.record_defeated_enemy("snowstorm_intern")
	GameState.spire.set_room_state("spire_f05", {"blocks": {"crate": [[4, 2], [4, 2], [4, 2]]}, "room_key_taken": true})
	check(GameState.save_game(), "Saved game on F5 Sanctuary")

	GameState.new_game(0, false)
	check(GameState.load_game(), "Reloaded F5 Sanctuary save")
	check(GameState.map_id == "spire_f05_arena", "F5 save restored map_id")
	check(GameState.spire.era == SpireState.ERA_PAST, "F5 save restored era=Past")
	check(GameState.spire.has_key("spire_f01") and GameState.spire.has_key("spire_f05"), "F5 save restored keys")
	check(GameState.spire.shards == 65, "F5 save restored shards=65")
	check(GameState.spire.last_enemy == "snowstorm_intern", "F5 save restored last_enemy")
	check(GameState.flags.has("ERA_LENS") and GameState.flags.has("SPIRE_F5_BOSS"), "F5 save restored flags")
	check(GameState.spire.get_room_state("spire_f05").get("room_key_taken", false) == true, "F5 save restored room timeline")

	# F10 Sanctuary clear + save/load + Wing I Elevator unlock
	GameState.map_id = "spire_f10_arena"
	GameState.flags["SPIRE_F10_BOSS"] = true
	GameState.flags["SPIRE_ELEVATOR_W1"] = true
	GameState.spire.unlocked_wing = 1
	GameState.spire.grant_key("spire_f10")
	GameState.give_gear(25)
	check(GameState.save_game(), "Saved game on F10 Sanctuary")
	GameState.new_game(0, false)
	check(GameState.load_game(), "Reloaded F10 Sanctuary save")
	check(GameState.map_id == "spire_f10_arena", "F10 save restored map_id")
	check(GameState.spire.unlocked_wing == 1 and GameState.flags.has("SPIRE_ELEVATOR_W1"), "F10 save restored Wing I Elevator unlock")
	check(GameState.spire.has_key("spire_f10"), "F10 save restored F10 Spire Key")
	check(GameState.gear_owned.has(25), "F10 save restored Concierge's Pocketwatch")
	if FileAccess.file_exists(tmp_save):
		DirAccess.remove_absolute(tmp_save)

	_done = true
	if failures.is_empty():
		print("TEST_SPIRE_OK: %d/%d assertions passed! (Concierge mash=%d/20, puzzle=%d/20, Placeholder=%d/10)" % [passed, passed, mash_wins, puzzle_wins, ph_wins])
		get_tree().quit(0)
	else:
		print("TEST_SPIRE_FAILED: %d passed, %d failed" % [passed, failures.size()])
		for f in failures:
			print("  - " + f)
		get_tree().quit(1)
