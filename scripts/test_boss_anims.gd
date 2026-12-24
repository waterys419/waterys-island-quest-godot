extends Node
## Regression test for boss attack/spell animations.
## Verifies every boss move triggers a valid BattleMotion animation, moves the
## boss sprite, draws non-blank animated frames, recoils hit allies, respects
## battle_animation ("off"/"quick"/"heavy"), and never blocks input or Guard/QTE.

var checks := 0
var failures := 0
var battle: BattleView


func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("BOSS_ANIMS_FAIL: " + note)


func _reset_party() -> void:
	GameState.new_game(0, false)
	GameState.lv = 20
	GameState.hp = GameState.max_hp()
	GameState.en = GameState.max_en()
	GameState.gold = 200
	GameState.join_waterys(20)
	GameState.join_gamersnacks(20)
	GameState.heal_all()


func _run_boss_turn(boss_key: String, turn: int, extra_keys: Array = [], setup: Callable = Callable()) -> void:
	_reset_party()
	var keys: Array = [boss_key]
	for k in extra_keys:
		keys.append(k)
	battle.begin_battle_group(keys, 254, boss_key)
	battle.step_confirm()
	if setup.is_valid():
		setup.call(battle)
	battle.enemy_turn_pos = 0
	battle.b_turn = turn
	battle.motion = null
	seed(42)
	battle._enemy_act()


func _verify_motion(label: String, expect_hostile: bool) -> void:
	var m = battle.motion
	check(m != null, label + ": missing BattleMotion")
	if m == null:
		return
	check(m.from_foe, label + ": motion must originate from foe")
	check(not m.enemy_anim.is_empty(), label + ": missing enemy_anim id")
	check(m.hostile == expect_hostile, label + ": hostile mismatch (%s != %s)" % [str(m.hostile), str(expect_hostile)])
	check(not m.targets.is_empty(), label + ": empty targets")

	var origin := Vector2(248, 84)
	var ends := PackedVector2Array([Vector2(95, 78), Vector2(135, 84), Vector2(68, 84)]) if m.hostile else PackedVector2Array([Vector2(248, 84), Vector2(292, 70), Vector2(324, 96)])
	var hashes := {}
	var max_offset := 0.0
	var had_recoil := false
	for phase in [-0.72, -0.35, -0.04, 0.14, 0.48, 0.82]:
		m.phase = phase
		m.render(origin, ends)
		check(m.pixels.get_used_rect().has_area(), "%s: blank pixels at phase %.2f (%s)" % [label, phase, m.enemy_anim])
		hashes[hash(m.pixels.get_data())] = true
		var off := m.offset(origin, ends[m.targets[0]])
		max_offset = maxf(max_offset, off.length())
		if m.hostile and not m.dodged and phase > 0.0 and phase < 0.6:
			if m.recoil(m.targets[0]).x < 0.0:
				had_recoil = true
	check(hashes.size() >= 4, "%s: static animation (%s)" % [label, m.enemy_anim])
	check(max_offset >= 2.0, "%s: boss sprite did not move (%s)" % [label, m.enemy_anim])
	if expect_hostile and not m.dodged:
		check(had_recoil, "%s: hit ally did not recoil (%s)" % [label, m.enemy_anim])


func _ready() -> void:
	AudioManager._headless = true
	GameState.save_path = "user://boss-anims-test.json"
	SettingsManager.battle_animation = "quick"
	battle = BattleView.new()
	add_child(battle)
	battle.set_process(false)

	# 1. Spire F5 The Placeholder (the exact boss Waterys flagged!)
	for turn in [0, 1, 2]:
		GameState.spire.last_enemy = "ice_wolf"
		_run_boss_turn("the_placeholder", turn)
		_verify_motion("the_placeholder t%d" % turn, true)

	# 2. Vampire King Bat & bat form
	_run_boss_turn("kingbat", 0)
	_verify_motion("kingbat drain", true)
	_run_boss_turn("kingbat", 1)
	_verify_motion("kingbat inhale", false)
	_run_boss_turn("kingbat", 2)
	_verify_motion("kingbat sonic_shriek", true)
	_run_boss_turn("kingbat", 3)
	_verify_motion("kingbat roost", false)
	_run_boss_turn("kingbat", 0, [], func(b): b.foes[0].vampire = true)
	_verify_motion("kingbat vampire velvet_bite", true)
	check(battle.KingBat.frame(battle.foes[0], false).region.position.x == 80, "Vampire bite keeps Pose.BITE")
	_run_boss_turn("kingbat", 3, [], func(b): b.foes[0].vampire = true)
	_verify_motion("kingbat vampire cape_guard", false)

	# 3. Gull Captain, Drill Foreman, Shade Warden
	_run_boss_turn("captain", 0)
	_verify_motion("captain attack", true)
	_run_boss_turn("captain", 2)
	_verify_motion("captain whistle", false)

	_run_boss_turn("foreman", 0)
	_verify_motion("foreman drill", true)
	_run_boss_turn("foreman", 1)
	_verify_motion("foreman wind_up", false)
	_run_boss_turn("foreman", 2)
	_verify_motion("foreman mega_drill", true)
	_run_boss_turn("foreman", 3)
	_verify_motion("foreman deploy_drone", false)

	_run_boss_turn("warden", 0)
	_verify_motion("warden drain", true)
	_run_boss_turn("warden", 2)
	_verify_motion("warden candle_wisp", false)

	# 4. Frost Overseer, Season Golem, HR Shade, VP Frostbyte, Frostbyte EX
	_run_boss_turn("frost_overseer", 0)
	_verify_motion("frost_overseer scan", true)
	_run_boss_turn("frost_overseer", 1, [], func(b): b.foes[0].marked_member = 0)
	_verify_motion("frost_overseer laser", true)
	_run_boss_turn("frost_overseer", 2)
	_verify_motion("frost_overseer backup", false)

	_run_boss_turn("season_golem", 0)
	_verify_motion("season_golem gift_slam", true)
	_run_boss_turn("season_golem", 1, [], func(b): b.foes[0].hp = 20)
	_verify_motion("season_golem buy_pass", false)
	_run_boss_turn("season_golem", 2)
	_verify_motion("season_golem finale_warning", false)
	_run_boss_turn("season_golem", 3)
	_verify_motion("season_golem season_finale", true)

	_run_boss_turn("hr_shade", 0)
	_verify_motion("hr_shade cold_memo", true)
	_run_boss_turn("hr_shade", 1)
	_verify_motion("hr_shade review", true)
	_run_boss_turn("hr_shade", 2)
	_verify_motion("hr_shade manager", false)

	_run_boss_turn("vp_frostbyte", 0)
	_verify_motion("vp_frostbyte cost_cutting", true)
	_run_boss_turn("vp_frostbyte", 1)
	_verify_motion("vp_frostbyte attack", true)
	_run_boss_turn("vp_frostbyte", 2)
	_verify_motion("vp_frostbyte security", false)
	_run_boss_turn("vp_frostbyte", 2, ["secbot", "secbot"])
	_verify_motion("vp_frostbyte q3_freeze", true)

	_run_boss_turn("frostbyte_ex", 0)
	_verify_motion("frostbyte_ex takeover", true)
	_run_boss_turn("frostbyte_ex", 1)
	_verify_motion("frostbyte_ex charge_up", false)
	_run_boss_turn("frostbyte_ex", 2)
	_verify_motion("frostbyte_ex projection", true)
	_run_boss_turn("frostbyte_ex", 3)
	_verify_motion("frostbyte_ex layoff_laser", true)

	# 5. Thornhorn, First Mate Grudge, Frost Wraith, Founder Frost, Winter Root
	_run_boss_turn("thornhorn", 0)
	_verify_motion("thornhorn gore", true)
	_run_boss_turn("thornhorn", 1)
	_verify_motion("thornhorn paw_ground", false)
	_run_boss_turn("thornhorn", 2)
	_verify_motion("thornhorn stampede", true)
	_run_boss_turn("thornhorn", 3)
	_verify_motion("thornhorn roar", false)

	_run_boss_turn("first_mate_grudge", 0)
	_verify_motion("grudge audit", true)
	_run_boss_turn("first_mate_grudge", 1)
	_verify_motion("grudge raise_anchor", false)
	_run_boss_turn("first_mate_grudge", 2)
	_verify_motion("grudge anchor_drop", true)
	_run_boss_turn("first_mate_grudge", 3)
	_verify_motion("grudge all_hands", false)
	_run_boss_turn("first_mate_grudge", 3, ["deckhand", "deckhand"])
	_verify_motion("grudge tusk_jab", true)

	_run_boss_turn("frost_wraith", 0)
	_verify_motion("frost_wraith chill_touch", true)
	_run_boss_turn("frost_wraith", 1)
	_verify_motion("frost_wraith frost_breath", false)
	_run_boss_turn("frost_wraith", 2)
	_verify_motion("frost_wraith frost_nova", true)
	_run_boss_turn("frost_wraith", 3)
	_verify_motion("frost_wraith rime_wisp", false)

	_run_boss_turn("founder_frost", 0)
	_verify_motion("founder_frost fine_print", true)
	_run_boss_turn("founder_frost", 1)
	_verify_motion("founder_frost hired", false)
	_run_boss_turn("founder_frost", 1, ["deckhand", "deckhand"])
	_verify_motion("founder_frost golden_pen", true)
	_run_boss_turn("founder_frost", 2)
	_verify_motion("founder_frost hostile_takeover", true)

	_run_boss_turn("the_winter_root", 0)
	_verify_motion("winter_root root_lash", true)
	_run_boss_turn("the_winter_root", 1)
	_verify_motion("winter_root seed_glow", false)
	_run_boss_turn("the_winter_root", 2)
	_verify_motion("winter_root eternal_winter", true)
	_run_boss_turn("the_winter_root", 3)
	_verify_motion("winter_root thaw_theft", true)

	# 6. Frost Scout, Cinderkeeper
	_run_boss_turn("frost_scout", 0)
	_verify_motion("frost_scout flag_audit", true)
	_run_boss_turn("frost_scout", 1, [], func(b): b.foes[0].marked_member = 0)
	_verify_motion("frost_scout frost_beam", true)
	_run_boss_turn("frost_scout", 2)
	_verify_motion("frost_scout audit_backup", false)
	_run_boss_turn("frost_scout", 2, ["drone", "drone"])
	_verify_motion("frost_scout cooling_pulse", true)

	_run_boss_turn("cinderkeeper", 0)
	_verify_motion("cinderkeeper shell_slam", true)
	_run_boss_turn("cinderkeeper", 1)
	_verify_motion("cinderkeeper shell_glow", false)
	_run_boss_turn("cinderkeeper", 2)
	_verify_motion("cinderkeeper ember_quake", true)
	_run_boss_turn("cinderkeeper", 3)
	_verify_motion("cinderkeeper wake_wisp", false)

	# 7. Spire F10 Clockwork Concierge, F15 Overdue Librarian, F20 Tidebinder
	_run_boss_turn("clockwork_concierge", 0)
	_verify_motion("concierge pendulum", true)
	_run_boss_turn("clockwork_concierge", 1, [], func(b): b.concierge_pylons = 2)
	_verify_motion("concierge pylons", false)
	_run_boss_turn("clockwork_concierge", 2)
	_verify_motion("concierge grand_chime", true)
	_run_boss_turn("clockwork_concierge", 0, [], func(b): b.concierge_era = 0; b.concierge_pylons = 2)
	_verify_motion("concierge rewind", true)

	_run_boss_turn("overdue_librarian", 0, [], func(b): b.librarian_noise = 0)
	_verify_motion("librarian shush", true)
	_run_boss_turn("overdue_librarian", 1, [], func(b): b.librarian_noise = 0)
	_verify_motion("librarian whisper", true)
	_run_boss_turn("overdue_librarian", 2, [], func(b): b.librarian_noise = 0)
	_verify_motion("librarian book_drop", true)
	_run_boss_turn("overdue_librarian", 0, [], func(b): b.librarian_noise = 3)
	_verify_motion("librarian silence", true)

	_run_boss_turn("tidebinder", 0, [], func(b): b.tidebinder_era = 0; b.tidebinder_past_acts = 0; b.tidebinder_future_tide = 0)
	_verify_motion("tidebinder tidal_slam", true)
	_run_boss_turn("tidebinder", 0, [], func(b): b.tidebinder_era = 0; b.tidebinder_past_acts = 1; b.tidebinder_future_tide = 0)
	_verify_motion("tidebinder undertow", true)
	_run_boss_turn("tidebinder", 0, [], func(b): b.tidebinder_era = 2; b.tidebinder_future_acts = 0; b.tidebinder_past_tide = 0)
	_verify_motion("tidebinder freezing_spray", true)
	_run_boss_turn("tidebinder", 0, [], func(b): b.tidebinder_era = 2; b.tidebinder_future_acts = 1; b.tidebinder_past_tide = 0)
	_verify_motion("tidebinder glacial_barrier", true)
	_run_boss_turn("tidebinder", 0, [], func(b): b.tidebinder_era = 0; b.tidebinder_future_tide = 60)
	_verify_motion("tidebinder twin_surge", true)

	# 8. Spire F25 Quality Assurance & F30 The Patch Notes
	_run_boss_turn("quality_assurance", 0)
	_verify_motion("qa cannot_reproduce", true)
	_run_boss_turn("quality_assurance", 2)
	_verify_motion("qa regression", true)

	_run_boss_turn("the_patch_notes", 0)
	_verify_motion("patch_notes downtime", true)
	_run_boss_turn("the_patch_notes", 1)
	_verify_motion("patch_notes update", true)

	# 8b. Phase-2 boss transforms (VP Frostbyte -> Frostbyte EX, Founder Frost -> Winter Root)
	_reset_party()
	battle.begin_battle_group(["vp_frostbyte"], 254, "exec")
	battle.step_confirm()
	battle.foes[0].hp = 0
	battle.motion = null
	check(battle._begin_exec_transform(), "vp_frostbyte triggers phase 2 transform")
	_verify_motion("vp_frostbyte transform", false)

	_reset_party()
	battle.begin_battle_group(["founder_frost"], 254, "founder")
	battle.step_confirm()
	battle.foes[0].hp = 0
	battle.motion = null
	check(battle._begin_exec_transform(), "founder_frost triggers phase 2 transform")
	_verify_motion("founder_frost transform", false)

	# 8c. Dodged boss attack skips ally recoil but still animates boss + dodge swoosh
	_reset_party()
	battle.begin_battle_group(["the_placeholder"], 254, "the_placeholder")
	battle.step_confirm()
	battle._start_enemy_motion("enemy_todo_attack", 0, [0], true, true, "the_placeholder")
	_verify_motion("the_placeholder dodged", true)
	battle.motion.phase = 0.25
	check(battle.motion.recoil(0) == Vector2.ZERO, "dodged attack causes zero ally recoil")

	_run_boss_turn("shell_borer", 0)
	_verify_motion("Borer scan", true)
	_run_boss_turn("shell_borer", 1, [], func(b): b.foes[0].drill_ready = true)
	_verify_motion("Borer drill", true)
	_run_boss_turn("old_mossback", 0)
	_verify_motion("Mossback breath", false)
	_run_boss_turn("old_mossback", 1, [], func(b): b.foes[0].breath = true)
	_verify_motion("Mossback gust", true)
	_run_boss_turn("old_mossback", 2, [], func(b): b.foes[0].hp = 540)
	_verify_motion("Mossback spikes", false)
	check(battle.motion.targets == [1, 2], "Both Cold Spikes receive summon effects")

	# 8d. Every boss in DataStore has explicit animation mapping
	var boss_count := 0
	for ekey in DataStore.enemies.keys():
		if bool(DataStore.enemies[ekey].get("no_run", false)):
			boss_count += 1
	check(boss_count == 25, "all 25 bosses accounted for (got %d)" % boss_count)

	# 8e. All 34 regular enemies: basic attacks + special behaviors (heal_friend, complaint, snatch, drain)
	var reg_keys: Array[String] = []
	for ekey in DataStore.enemies.keys():
		if not bool(DataStore.enemies[ekey].get("no_run", false)):
			reg_keys.append(str(ekey))
	reg_keys.sort()
	check(reg_keys.size() == 34, "all 34 regular enemies accounted for (got %d)" % reg_keys.size())
	var EnemyArt = preload("res://scripts/enemy_art.gd")
	for ekey in reg_keys:
		check(EnemyArt.has_regular_attack(ekey), "regular enemy has explicit anim mapping: " + ekey)
		# Trigger regular attack (with gold=0 so beh 1 won't snatch, solo so beh 3 won't heal)
		var got_attack := false
		for s in range(1, 20):
			_reset_party()
			GameState.gold = 0
			battle.begin_battle_group([ekey], 254, "")
			battle.step_confirm()
			battle.enemy_turn_pos = 0
			battle.b_turn = 0
			battle.motion = null
			seed(s)
			battle._enemy_act()
			if not ("files a complaint" in battle.msg1):
				got_attack = true
				break
		check(got_attack, ekey + ": failed to roll basic attack")
		_verify_motion("regular " + ekey + " attack", true)

	# Special beh 3: heal friend (non-hostile targeting injured ally in slot 1)
	_run_boss_turn("wisp", 0, ["bat"], func(b): b.foes[1].hp = 1)
	check("heals a friend" in battle.msg1, "wisp triggers heal_friend")
	_verify_motion("regular wisp heal_friend", false)

	# Special beh 6: files a complaint (hostile EN drain)
	var got_complaint := false
	for s in range(1, 30):
		_reset_party()
		battle.begin_battle_group(["manager"], 254, "")
		battle.step_confirm()
		battle.enemy_turn_pos = 0
		battle.motion = null
		seed(s)
		battle._enemy_act()
		if "files a complaint" in battle.msg1:
			got_complaint = true
			break
	check(got_complaint, "manager triggers complaint")
	_verify_motion("regular manager complaint", true)

	# Special beh 1: snatches gold (hostile gold steal)
	var got_snatch := false
	for s in range(1, 30):
		_reset_party()
		GameState.gold = 200
		battle.begin_battle_group(["gull"], 254, "")
		battle.step_confirm()
		battle.enemy_turn_pos = 0
		battle.motion = null
		seed(s)
		battle._enemy_act()
		if "snatches gold" in battle.msg1:
			got_snatch = true
			break
	check(got_snatch, "gull triggers snatch")
	_verify_motion("regular gull snatch", true)

	# Special beh 2: drain attack
	_run_boss_turn("shade", 0)
	_verify_motion("regular shade drain", true)

	# 9. Settings ("off" vs "quick" vs "heavy") and non-blocking confirm
	SettingsManager.battle_animation = "heavy"
	_run_boss_turn("the_placeholder", 1)
	var heavy_dur := battle.motion.windup + battle.motion.recovery if battle.motion != null else 0.0
	SettingsManager.battle_animation = "quick"
	_run_boss_turn("the_placeholder", 1)
	var quick_dur := battle.motion.windup + battle.motion.recovery if battle.motion != null else 0.0
	check(heavy_dur > quick_dur and quick_dur > 0.0, "heavy slower than quick")
	# Confirm immediately dismisses motion and advances turn without blocking.
	battle.step_confirm()
	check(battle.motion == null and battle.bstate == "menu", "confirm never blocked by enemy motion")

	SettingsManager.battle_animation = "off"
	_run_boss_turn("the_placeholder", 1)
	check(battle.motion == null, "off setting disables enemy motion")

	print("BOSS_ANIMS checks=", checks, " failures=", failures)
	get_tree().quit(1 if failures > 0 else 0)
