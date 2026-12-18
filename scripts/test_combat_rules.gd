extends Node
const EnemyHealth = preload("res://scripts/enemy_health.gd")
## Pins TODAY'S production rules, not the proposed combat rework.
## Run headless with isolated XDG directories (see step-one report).
var failures: Array[String] = []
var checks := 0
var b: BattleView
var endings: Array = []
var normal_seed := 0
var mighty_seed := 0
var data_before: Dictionary

func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures.append(note)
		push_error("COMBAT_RULES: " + note)

func _ready() -> void:
	call_deferred("run")

# Seed selection uses RNG draws only, never a combat result. Assertions below
# have literal expected damage, not a second implementation of the formula.
func roll_seed(modulus: int, first: int, second_mod: int = 0, second: int = 0) -> int:
	for candidate in range(100000):
		seed(candidate)
		var a := randi() % modulus
		var c := randi() % second_mod if second_mod > 0 else 0
		if a == first and c == second: return candidate
	check(false, "No deterministic RNG fixture found")
	return 0

func fresh(keys: Array = ["mossling"], allies: int = 1, boss: String = "") -> void:
	GameState.debug_invincible = false
	GameState.debug_damage = 1
	GameState.debug_infinite_en = false
	GameState.god_mode = false
	GameState.new_game(0)
	if allies >= 2: GameState.join_waterys(1)
	if allies >= 3: GameState.join_gamersnacks(1)
	GameState.heal_all()
	endings.clear()
	seed(731)
	b.begin_battle_group(keys, 7, boss)
	b.step_confirm()

func sturdy_foe() -> void:
	b.foes[0].hp = 200
	b.foes[0].max_hp = 200
	b.foes[0].def = 2
	b.foes[0].atk = 10

func menu(code: int) -> void:
	b.menu_sel = b.menu_list.find(code)
	check(b.menu_sel >= 0, "Menu contains command %d" % code)
	if b.menu_sel >= 0: b.step_confirm()

func run() -> void:
	# Pin the non-crit baseline; dedicated crit fixtures cover chance/damage.
	for skill in DataStore.skills.values():
		if int(skill.get("kind",0)) in [0,3,7]: skill["crit_chance"] = 0.0
	AudioManager._headless = true
	GameState.save_path = "user://combat-rules-%d.json" % OS.get_process_id()
	if FileAccess.file_exists(GameState.save_path):
		push_error("Refusing to overwrite an existing test save")
		get_tree().quit(2)
		return
	data_before = {"enemies": DataStore.enemies.duplicate(true), "skills": DataStore.skills.duplicate(true), "items": DataStore.items.duplicate(true)}
	b = load("res://scripts/battle_view.gd").new()
	add_child(b)
	b.set_process(false)
	b.battle_ended.connect(func(result, slot): endings.append([result, slot]))
	normal_seed = roll_seed(3, 1, 16, 1)
	mighty_seed = roll_seed(3, 1, 16, 0)
	test_turn_order()
	test_skills_and_costs()
	test_enemy_damage_and_defence()
	test_healing_and_items()
	test_escape()
	test_death_and_victory()
	test_transformations()
	test_hp_scaling()
	check(DataStore.enemies == data_before.enemies and DataStore.skills == data_before.skills and DataStore.items == data_before.items, "Production data unchanged by runtime fixtures")
	b.active = false
	b.free()
	# Remove only the save created by this process, never a normal save/cache.
	if FileAccess.file_exists(GameState.save_path):
		check(DirAccess.remove_absolute(ProjectSettings.globalize_path(GameState.save_path)) == OK, "Own test save removed")
	print("COMBAT_RULES_OK checks=%d" % checks if failures.is_empty() else "COMBAT_RULES_FAILED checks=%d failures=%s" % [checks, str(failures)])
	get_tree().quit(0 if failures.is_empty() else 1)

func test_turn_order() -> void:
	fresh(["mossling", "sprout", "bat"], 3)
	b.foes[1].hp = 0
	GameState.member_set_hp(1, 0)
	check(b.actor_mid == 0 and b.bstate == "menu", "Hero acts first")
	menu(b.GUARD_CODE)
	b.step_confirm()
	check(b.actor_mid == 2 and b.bstate == "menu", "Next living ally acts; fallen ally skipped")
	check(GameState.hp == 23 and GameState.member_hp(2) == 38, "Foes cannot act between allies")
	menu(b.GUARD_CODE)
	seed(128)
	b.step_confirm()
	check(b.enemy_turn_pos == 0 and b.msg1 == "Soggy Mossling attacks!", "Enemy slot zero acts after allies")
	check(b.b_after == "next_enemy", "Enemy action awaits acknowledgement")
	b.step_confirm()
	check(b.enemy_turn_pos == 2 and b.msg1 == "Grumpy Bat attacks!", "Next living foe acts by slot, skipping corpse")
	b.step_confirm()
	check(b.b_turn == 1 and b.actor_mid == 0 and b.bstate == "menu", "Round returns to hero after foes")
	check(b.guard_by.get(0, -1) == 0 and b.guard_by.get(2, -1) == 0, "Round end clears Guard")

func test_skills_and_costs() -> void:
	fresh()
	sturdy_foe()
	seed(normal_seed)
	menu(0)
	check(b.bstate == "target", "Single-target skill requests a target")
	b.step_confirm()
	b.advance_attack_timing(1.1) # No press: baseline damage after the new attack cue.
	check(b.foes[0].hp == 192 and GameState.en == 12, "Spark: 6 power + 3 attack + 1 roll - 2 defence = 8; zero cost")
	check(b.bstate == "msg" and b.b_after == "after_ally", "Skill resolves before advancing")
	seed(normal_seed)
	b._execute_skill(DataStore.get_skill(1), 0)
	check(b.foes[0].hp == 186 and GameState.en == 10, "Frost Nip deals 6 and costs 2 EN")
	check(b.foes[0].weak == 2, "Frost Nip leaves two weakening charges")
	GameState.en = 1
	var before := int(b.foes[0].hp)
	b._execute_skill(DataStore.get_skill(1), 0)
	check(GameState.en == 1 and b.foes[0].hp == before and b.b_after == "menu", "Insufficient EN neither spends nor attacks")
	b._end_round()
	check(GameState.en == 2, "Exactly one EN per round")
	GameState.en = GameState.max_en()
	b._end_round()
	check(GameState.en == 12, "Round EN capped at maximum")
	fresh(["mossling"], 2)
	GameState.member_set_hp(1, 0)
	GameState.member_set_en(1, 0)
	b._end_round()
	check(GameState.member_en(1) == 0, "Fallen ally gains no round EN")
	fresh()
	sturdy_foe()
	seed(mighty_seed)
	check(b._damage_foe(0, 6, true).dmg == 8, "Former mighty RNG seed now deals normal damage without earned timing")
	b.pep_by[0] = true
	seed(normal_seed)
	check(b._damage_foe(0, 6, true).dmg == 13 and not b.pep_by[0], "Pep adds half once before defence")
	seed(normal_seed)
	check(b._damage_foe(0, 6, true).dmg == 8, "Pep consumed")
	for shell in [4, 6]:
		b.shell_by[0] = shell
		b.shell_turns_by[0] = 4
		seed(normal_seed)
		check(b._damage_foe(0, 6, shell == 4).dmg == 12, "Matching shell adds four: %d" % shell)
		seed(normal_seed)
		check(b._damage_foe(0, 6, shell != 4).dmg == 8, "Shell excludes opposite damage type: %d" % shell)
	b.shell_turns_by[0] = 0
	b.foes[0].def = 999
	seed(normal_seed)
	check(b._damage_foe(0, 0, false).dmg == 1, "Ally damage minimum one")
	b.foes[0].hp = 2
	b.foes[0].def = 0
	seed(normal_seed)
	var lethal: Dictionary = b._damage_foe(0, 100, false)
	check(lethal.dmg == 2 and lethal.killed and b.foes[0].hp == 0, "Overkill returns actual HP loss and death")
	check(b._damage_foe(0, 100, false).dmg == 0, "Dead foe cannot take damage twice")
	fresh(["mossling", "sprout", "bat"])
	for f in b.foes:
		f.hp = 100
		f.max_hp = 100
	b.foes[1].hp = 0
	seed(456)
	b._execute_skill(DataStore.get_skill(3), -1)
	check(b.foes[0].hp < 100 and b.foes[1].hp == 0 and b.foes[2].hp < 100 and GameState.en == 7, "Big Fizz hits living foes for one EN cost")

func test_enemy_damage_and_defence() -> void:
	fresh()
	sturdy_foe()
	seed(normal_seed)
	check(b._hurt_member(b.foes[0], 0) == 11 and GameState.hp == 12, "Enemy attack 10 + roll 1, mage defence 1/2 truncates")
	GameState.heal_all()
	menu(b.GUARD_CODE)
	check(b.guard_by[0] == 1, "Guard menu activates protection")
	seed(normal_seed)
	check(b._hurt_member(b.foes[0], 0) == 6, "Guard halves odd damage upward: 11 -> 6")
	GameState.heal_all()
	seed(normal_seed)
	check(b._hurt_member(b.foes[0], 0) == 6, "Guard lasts all hits in round")
	b.guard_by[0] = 0
	b.foes[0].weak = 2
	GameState.heal_all()
	seed(normal_seed)
	check(b._hurt_member(b.foes[0], 0) == 5 and b.foes[0].weak == 1, "Weakening halves downward, consumes charge")
	seed(normal_seed)
	check(b._hurt_member(b.foes[0], 0) == 5 and b.foes[0].weak == 0, "Second weakening charge expires")
	GameState.heal_all()
	b.shell_by[0] = 7
	b.shell_turns_by[0] = 4
	seed(normal_seed)
	check(b._hurt_member(b.foes[0], 0) == 8, "Stamina Shell subtracts three")
	b.guard_by[0] = 2
	var before := GameState.hp
	seed(normal_seed)
	check(b._hurt_member(b.foes[0], 0) == -1 and GameState.hp == before, "Smoke dodge loses no HP")
	b.guard_by[0] = 0
	b.shell_turns_by[0] = 0
	b.sanctuary_turns = 1
	GameState.heal_all()
	seed(normal_seed)
	check(b._hurt_member(b.foes[0], 0) == 6, "Sanctuary halves damage")
	b.guard_by[0] = 1
	GameState.heal_all()
	seed(normal_seed)
	check(b._hurt_member(b.foes[0], 0) == 6, "TODAY Guard and Sanctuary do not stack")
	b.sanctuary_turns = 0
	b.guard_by[0] = 0
	b.foes[0].atk = 0
	seed(roll_seed(3, 0))
	check(b._hurt_member(b.foes[0], 0) == 1, "Enemy damage minimum one")
	fresh(["shade"])
	b.foes[0].hp = 1
	GameState.hp = 2
	seed(normal_seed)
	b._pattern_hit("enemy_drain", b.foes[0], "fixture drain", 100, 0, true)
	check(GameState.hp == 0 and b.foes[0].hp == 2, "Drain heals half actual HP lost, not overkill")
	fresh(["mossling"], 3)
	b.actor_mid = 2
	b._execute_skill(DataStore.get_skill(22), 0)
	check(GameState.member_en(2) == 5, "Sunder costs one EN")
	for i in range(6):
		check(b._pick_enemy_target(b.foes[0]) == 2, "Sunder forces caster on pick %d" % i)
	check(b.foes[0].sunder_turns == 0, "Sunder expires after six target picks")

func test_healing_and_items() -> void:
	fresh(["mossling"], 3)
	GameState.hp = 1
	b._execute_skill(DataStore.get_skill(2), 0)
	check(GameState.hp == 14 and GameState.en == 9, "Warm Tea heals 13, costs 3")
	GameState.hp = 22
	b._execute_skill(DataStore.get_skill(2), 0)
	check(GameState.hp == 23, "Healing caps at max HP")
	GameState.member_set_hp(1, 0)
	b._begin_target("ally", 2, -1)
	check(b.target_ids == [0, 2], "Ordinary healing excludes fallen targets")
	b.actor_mid = 1
	GameState.member_set_hp(1, 1)
	GameState.member_set_hp(2, 0)
	b._execute_skill(DataStore.get_skill(19), -1)
	check(GameState.member_hp(1) == 12 and GameState.member_hp(2) == 0, "Kind Light heals living allies without revival")
	b._execute_skill(DataStore.get_skill(25), -1)
	check(GameState.member_hp(2) == 17 and GameState.member_en(1) == 0, "Spring Rain revives for 17 and costs 8")
	fresh(["mossling"], 3)
	GameState.inv = {1: 2, 2: 1, 3: 1, 5: 1, 12: 1}
	GameState.hp = 1
	b._execute_item(1, 0)
	check(GameState.hp == 23 and GameState.inv[1] == 1, "Sea Brew restores up to 25 HP, consumes one")
	GameState.member_set_hp(1, 0)
	GameState.member_set_hp(2, 1)
	b.shell_by[2] = 5
	b.shell_turns_by[2] = 4
	b._execute_item(2, -1)
	check(GameState.member_hp(1) == 0 and GameState.member_hp(2) == 27, "Basket skips fallen allies; Spirit Shell adds six")
	GameState.en = 1
	b._execute_item(3, 0)
	check(GameState.en == 11, "Fizzy Pop restores ten EN")
	GameState.member_set_hp(2, 0)
	b.item_ids.assign([12])
	b.item_sel = 0
	b._select_item()
	check(GameState.member_hp(1) == 24 and GameState.member_hp(2) == 0, "Reboot Kit revives first fallen ally, capped at max")
	GameState.inv[12] = 1
	GameState.heal_all()
	b._select_item()
	check(GameState.inv[12] == 1 and b.b_after == "menu", "Revive item with no corpse is not consumed")
	b._execute_item(5, 0)
	check(b.shell_by[0] == 5 and b.shell_turns_by[0] == 4, "Shell item lasts four rounds")
	GameState.hp = 1
	check(b._heal_hp(0, 3) == 9 and GameState.hp == 10, "Spirit Shell adds six to single healing")
	for i in range(4): b._end_round()
	check(b.shell_turns_by[0] == 0, "Shell expires after four round ends")
	GameState.hp = 1
	check(b._heal_hp(0, 3) == 3, "Expired shell has no bonus")
	GameState.inv[1] = 0
	b._execute_item(1, 0)
	check(GameState.hp == 4 and GameState.inv[1] == 0, "Empty item stack cannot heal or go negative")

func test_escape() -> void:
	var escapes := 0
	# Exhaust all roll buckets: exact 70% boundary, not statistical tolerance.
	for bucket in range(10):
		fresh()
		seed(roll_seed(10, bucket))
		menu(b.RUN_CODE)
		var success := b.bstate == "run"
		check(success == (bucket < 7), "Run bucket %d" % bucket)
		if success:
			escapes += 1
			b.step_confirm()
			check(endings == [["run", 7]] and not b.active, "Escape emits run once")
		else:
			check(b.b_after == "after_ally", "Failed escape spends turn")
	check(escapes == 7, "Exactly seven escape buckets succeed")
	for boss in ["kingbat", "warden"]:
		fresh([boss], 1, boss)
		seed(roll_seed(10, 0))
		menu(b.RUN_CODE)
		check(b.bstate == "msg" and b.msg1 == "No running from this one!" and b.b_after == "after_ally", "Boss escape forbidden: " + boss)
	fresh()
	b.begin_battle("mossling", 255)
	b.step_confirm()
	menu(b.RUN_CODE)
	check(b.no_run and b.bstate != "run", "Quest Mossling also forbids escape")

func test_death_and_victory() -> void:
	fresh(["mossling", "sprout"], 2)
	GameState.member_set_hp(1, 0)
	for f in b.foes:
		f.hp = 0
		f.drop_pct = 0
	b._after_ally()
	check(b.bstate == "win" and GameState.gold == 16, "Last foe death presents the EXP page")
	b.step_confirm()
	check(GameState.gold == 16 and GameState.xp == 10, "Victory sums enemy XP/gold once")
	check(GameState.member_xp(1) == 0 and GameState.member_hp(1) == 1, "Fallen ally gets no XP, revives at one HP")
	b.step_confirm()
	check(endings == [["win", 7]] and not b.active and GameState.foes_dead.get(7, false), "Victory saves defeated slot and emits win")
	b.step_confirm()
	check(GameState.gold == 16 and GameState.xp == 10 and endings.size() == 1, "Extra confirm cannot duplicate rewards")
	fresh()
	b.foes[0].hp = 0
	b.foes[0].drop_pct = 100
	b.foes[0].drop_item = 1
	b.foes[0].drop_gear = -1
	b._after_ally()
	b.step_confirm()
	b.step_confirm()
	check(GameState.inv[1] == 3, "Guaranteed item drop awarded after rewards")
	b.step_confirm()
	check(endings == [["win", 7]], "Drop screen ends battle once")
	fresh()
	GameState.hp = 1
	b.foes[0].atk = 100
	b._start_enemy_phase()
	check(GameState.hp == 0 and b.bstate == "msg", "Lethal hit clamps HP to zero")
	b.step_confirm()
	check(b.bstate == "lose", "Wipe enters loss screen")
	b.step_confirm()
	check(endings == [["lose", 7]] and GameState.gold == 10 and GameState.xp == 0, "Loss emits lose without rewards")

func test_transformations() -> void:
	for spec in [["exec", "vp_frostbyte", "frostbyte_ex", 480], ["founder", "founder_frost", "the_winter_root", 620]]:
		fresh([spec[1], "secbot"], 2, spec[0])
		GameState.en = 4
		GameState.hp = 7
		b.foes[0].hp = 1
		b._after_ally()
		check(not b.exec_phase_two, "No transform while first body lives: " + spec[0])
		b.foes[0].hp = 0
		b._after_ally()
		check(b.exec_phase_two and b.b_after == "exec_transform" and b.bstate == "msg", "Death queues transform before victory: " + spec[0])
		b.step_confirm()
		check(b.foes[0].key == spec[2] and b.foes[0].hp == spec[3] and b.foes[0].max_hp == spec[3], "Second body replaces boss slot at 1x HP: " + spec[0])
		check(b.foes.size() == 2 and b.foes[1].key == "secbot" and b.foes[1].hp == 56, "Living add survives: " + spec[0])
		check(GameState.en == 4 and GameState.hp == 7 and GameState.gold == 10, "Party resources preserved, no premature reward: " + spec[0])
		b.foes[0].hp = 0
		b._after_ally()
		check(b.bstate != "win" and b.b_after != "exec_transform", "No repeated transform, add blocks victory: " + spec[0])
		b.foes[1].hp = 0
		b._after_ally()
		check(b.bstate == "win", "Both bodies/adds defeated unlock victory: " + spec[0])
	fresh(["vp_frostbyte"], 1, "exec")
	GameState.hp = 0
	b.foes[0].hp = 0
	check(not b._begin_exec_transform(), "Wiped party cannot transform boss")

func test_hp_scaling() -> void:
	check(EnemyHealth.REGULAR_MULTIPLIER == 1.0 and EnemyHealth.BOSS_MULTIPLIER == 1.0, "TODAY both HP multipliers are 1x")
	for key in DataStore.enemies:
		fresh([key])
		var expected := int(data_before.enemies[key].hp)
		check(b.foes[0].hp == expected and b.foes[0].max_hp == expected, "Unscaled encounter HP: " + str(key))
		b.foes.clear()
		check(b._summon_foe(key) and b.foes[0].hp == expected and b.foes[0].max_hp == expected, "Unscaled summon/form HP: " + str(key))
	fresh(["kingbat", "bat", "bat"], 1, "kingbat")
	check(not b._summon_foe("bat") and b.foes.size() == 3, "Summons capped at three slots")
	b.foes[1].hp = 0
	check(b._summon_foe("bat") and b.foes[1].hp == 11 and b.foes.size() == 3, "Summon reuses first dead slot at base HP")
