class_name BattleView
extends Control
## SNES-faithful turn-based battle right on the field (Chrono Trigger style).
## Party battles: every living ally picks an action, then every foe acts. Supports up to
## three foes, ally/foe targeting, Sunder, shell buffs, Guard, items, run, XP/gold/levels.

signal battle_started
signal battle_ended(outcome: String, slot: int) # "win", "run", "lose"

const UltimateCharge = preload("res://scripts/ultimate_charge.gd")
var ultimate_ledger = UltimateCharge.new()
const UltimateEffects = preload("res://scripts/ultimate_effects.gd")
var ultimate_protection := 0.0
var ultimate_protection_rounds := 0
var ultimate_last_result: Dictionary = {}

const KingBat = preload("res://scripts/king_bat.gd")
const CombatRules = preload("res://scripts/combat_rules.gd")
const Windup = preload("res://scripts/battle_windup.gd")
const MossBattle = preload("res://scripts/mossback_battle.gd")

const AttackTiming = preload("res://scripts/attack_timing.gd")
const AttackTimingPrompt = preload("res://scripts/attack_timing_prompt.gd")
var _crit_random := RandomNumberGenerator.new()
var _qte_random := RandomNumberGenerator.new()
var _last_qte_button := -1
var attack_timing: RefCounted
var _timing_prompt: Control
var _timed_skill: Dictionary = {}
var _timed_target := -1
var _attack_multiplier := 1.0
var _attack_grade := ""
var _timing_last_usec := 0
var _timing_input_blocked := false
var _timing_resolved_frame := -1
var _focus_paused := false

var _weakness_badges: Control

const GUARD_CODE := 23
const ITEM_CODE := 100
const RUN_CODE := 101
const ULTIMATE_CODE := 102
const ERA_SHIFT_CODE := 103
const TIDE_SURGE_HEAL := 240
const SKILLS_CODE := -10
const MAGIC_CODE := -11
const CATEGORY_NAMES := {SKILLS_CODE:"Skills", MAGIC_CODE:"Magic"}
var menu_layer := 0
var _cursors := {}
var _return_state := "menu"

var active: bool = false
var party_ids: Array[int] = [0]
var foes: Array[Dictionary] = []
var enemy_slot: int = 255 # 255 = quest Mossling, 254 = story boss
var _item_icons: Array[TextureRect] = []
var active_boss_id: String = ""
var exec_phase_two: bool = false
var pocketwatch_free_round: bool = false
const Gearworks = preload("res://scripts/gearworks.gd")
var workshop := Gearworks.new()
var concierge_pylons: int = 0
var concierge_era: int = 1 # 0=Past (pylons unbuilt/vulnerable), 1=Present (pylons spinning/immune)
var concierge_shifted_this_turn: bool = false
var librarian_noise: int = 0 # 0..5 (Overdue Librarian F15: unguarded damage raises Noise, Guard lowers it)
var tidebinder_era: int = 0 # 0=Past Twin active/visible, 2=Future Twin active/visible (F20 Warden)
var tidebinder_past_tide: int = 0 # 0..100
var tidebinder_future_tide: int = 0 # 0..100
var tidebinder_shifted_this_turn: bool = false
var tidebinder_past_acts: int = 0
var tidebinder_future_acts: int = 0
var tidebinder_frost_shield: int = 0
var tidebinder_vis_blend: float = 0.0 # 0.0=Past solid / Future 35%, 1.0=Future solid / Past 35%
var tidebinder_pending_swap: bool = false
var tidebinder_last_move: String = ""
var ailment_by: Dictionary = {} # member_id -> String ("silenced", "soaked", etc.)
var shawl_cleansed_count: int = 0
var no_run: bool = false
var force_classic := false # the Debug Room practice arena draws classic sprites without touching the saved art style
var b_turn: int = 0

# Legacy single-foe mirrors (kept for BattleStage/smoke and for the primary visual).
var enemy_key: String = "mossling"
var enemy_name: String = "Soggy Mossling"
var enemy_hp: int = 14
var enemy_max_hp: int = 14
var enemy_atk: int = 4
var enemy_def: int = 0
var enemy_xp: int = 5
var enemy_gold: int = 3
var enemy_drop: int = 0
var enemy_drop_gear: int = -1
var enemy_drop_pct: int = 0
var enemy_weak: int = 0

# Per-member battle buffs, keyed by member id.
var guard_by: Dictionary = {}
var pep_by: Dictionary = {}
var shell_by: Dictionary = {}
var shell_turns_by: Dictionary = {}
var sanctuary_turns: int = 0
var counter_by: Dictionary = {}
var ritual_by: Dictionary = {}

# State machine: "msg", "menu", "target", "items", "win", "lose", "run"
var bstate: String = "msg"
var b_after: String = "menu"
var menu_list: Array[int] = []
var menu_sel: int = 0
var item_ids: Array[int] = []
var item_sel: int = 0
var target_mode: String = "foe" # "foe" or "ally"
var target_ids: Array[int] = []
var target_sel: int = 0
var pending_code: int = 0
var pending_item: int = -1
var actor_mid: int = 0
var turn_pos: int = 0
var enemy_turn_pos: int = 0
var win_step: int = 0
var _victory_card: Control
var drop_item_won: int = 0
var drop_gear_won: int = -1

var msg1: String = ""
var msg2: String = ""
var anim_t: float = 0.0
const BattleMotion = preload("res://scripts/battle_motion.gd")
var motion: BattleMotion
var spring_rain: BattleMotion
var _last_summon_slot: int = -1
var enemy_flash: float = 0.0
var hero_flash: float = 0.0
var enemy_draw_pos: Vector2 = Vector2(236, 84)
var hero_draw_pos: Vector2 = Vector2(132, 84)

# Legacy globals used by very old callers/tests; mirrored from the current actor.
var guard_mode: int = 0
var pep_active: bool = false
var shell_kind: int = 0
var shell_turns: int = 0

const MENU_COLS := 2
const MENU_VISIBLE_ROWS := 3
const MENU_VISIBLE_SLOTS := 6

const UltimateSliver = preload("res://scripts/ultimate_sliver.gd")
var _ultimate_meters: Array[Control] = []
var _ultimate_pending: Array[Control] = []
const UltimateSliverLabel = preload("res://scripts/ultimate_sliver_label.gd")
var _ultimate_labels: Array[Control] = []
var _ultimate_stats: Array[Control] = []
const CommandLabel = preload("res://scripts/battle_command_label.gd")
var _ultimate_caption: CommandLabel

const STRIP := Rect2(6,180,372,32)
const COMMANDS := Rect2(230,119,148,57)
const CLASSIC_TRIO_COMMANDS := Rect2(230,124,148,55)
const LIST := Rect2(10,125,364,51)
const ITEM_LIST := Rect2(10,124,364,55)
var _item_help: UltimateSliverLabel
var _party_panel: Panel
var _heading: CommandLabel
var _panel: Panel
var _party_lbl: Label
const BossPose = preload("res://scripts/boss_pose.gd")
const MOONPAW = preload("res://scripts/moonpaw.gd")
const CLASSIC_FOE_POS: Array[Vector2] = [Vector2(248,84),Vector2(292,70),Vector2(334,98)]
var _enemy_bars := preload("res://scripts/enemy_hp_bars.gd").new()
var _content_lbl: Label
var _opt_labels: Array[CommandLabel] = []
var _scroll_up_lbl: CommandLabel
var _scroll_dn_lbl: CommandLabel
var _menu_scroll_row: int = 0
var _item_scroll_row: int = 0


func _ready() -> void:
	_qte_random.randomize()
	_crit_random.randomize()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	_weakness_badges = preload("res://scripts/weakness_badges.gd").new()
	_weakness_badges.battle = self
	add_child(_enemy_bars)
	_enemy_bars.add_child(_weakness_badges)

	var frame := StyleBoxFlat.new()
	frame.bg_color = Color("091d2c")
	frame.border_color = Color("679997")
	frame.set_border_width_all(1)
	frame.set_corner_radius_all(4)
	_party_panel = Panel.new()
	_party_panel.position = STRIP.position
	_party_panel.size = STRIP.size
	_party_panel.add_theme_stylebox_override("panel",frame)
	add_child(_party_panel)
	_panel = Panel.new()
	_panel.add_theme_stylebox_override("panel",frame)
	add_child(_panel)
	_heading = CommandLabel.new()
	_heading.banner = true
	_heading.position = Vector2(4,2)
	_heading.size = Vector2(140,12)
	_panel.add_child(_heading)
	_item_help = UltimateSliverLabel.new()
	_item_help.position = Vector2(12, 42)
	_item_help.size = Vector2(340, 12)
	_item_help.visible = false
	_panel.add_child(_item_help)

	_party_lbl = UiTheme.make_label("", 8, UiTheme.COL_GOLD)
	_party_lbl.position = Vector2(8, 3)
	_party_lbl.size = Vector2(188, 37)
	_party_lbl.add_theme_constant_override("line_spacing", 0)
	_party_lbl.clip_text = true
	_party_panel.add_child(_party_lbl)

	_content_lbl = UiTheme.make_label("", 8, UiTheme.COL_TEXT)
	_content_lbl.position = Vector2(8,4)
	_content_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content_lbl.add_theme_constant_override("line_spacing", 1)
	_panel.add_child(_content_lbl)

	for i in range(MENU_VISIBLE_SLOTS):
		var lbl := CommandLabel.new()
		var row := i / MENU_COLS
		var col := i % MENU_COLS
		lbl.position = Vector2(12 + col * 168, 3 + row * 16)
		lbl.size = Vector2(162, 13)
		_panel.add_child(lbl)
		_opt_labels.append(lbl)
		_item_icons.append(UiTheme.make_inventory_icon(_panel,Vector2(12+col*168,3+row*16)))

	_scroll_up_lbl = CommandLabel.new()
	_scroll_up_lbl.text = "^"
	_scroll_up_lbl.position = Vector2(348, 3)
	_scroll_up_lbl.size = Vector2(10, 13)
	_scroll_up_lbl.visible = false
	_panel.add_child(_scroll_up_lbl)

	_scroll_dn_lbl = CommandLabel.new()
	_scroll_dn_lbl.text = "v"
	_scroll_dn_lbl.position = Vector2(348, 35)
	_scroll_dn_lbl.size = Vector2(10, 13)
	_scroll_dn_lbl.visible = false
	_panel.add_child(_scroll_dn_lbl)
	for i in range(3):
		var stats := preload("res://scripts/battle_status_row.gd").new()
		_party_panel.add_child(stats)
		_ultimate_stats.append(stats)
		var label := UltimateSliverLabel.new()
		label.size=Vector2(40,12)
		_party_panel.add_child(label)
		_ultimate_labels.append(label)
		var pending := UltimateSliver.new()
		pending.size=Vector2(20,3)
		pending.background_color=Color("#081627")
		pending.fill_color=Color("#7798b8")
		_party_panel.add_child(pending)
		_ultimate_pending.append(pending)
		var meter := UltimateSliver.new()
		meter.size=pending.size
		meter.fill_color=UiTheme.COL_GOLD
		_party_panel.add_child(meter)
		_ultimate_meters.append(meter)
	_ultimate_caption=CommandLabel.new()
	_ultimate_caption.position=Vector2(12,35);_ultimate_caption.size=Vector2(334,13)
	_panel.add_child(_ultimate_caption)



func begin_battle(key: String, slot: int) -> void:
	begin_battle_group([key], slot)


func begin_battle_group(keys: Array, slot: int, boss_id: String = "") -> void:
	motion = null
	spring_rain = null
	attack_timing = null
	_attack_multiplier = 1.0
	_attack_grade = ""
	_timing_input_blocked = false
	if is_instance_valid(_timing_prompt): _timing_prompt.hide()
	_enemy_bars.entries.clear()
	foes.clear()
	active_boss_id = boss_id
	exec_phase_two = false
	var keys_use: Array = keys.duplicate()
	if keys_use.is_empty():
		keys_use = ["mossling"]
	pocketwatch_free_round = GameState.has_pocketwatch_equipped()
	concierge_pylons = 3 if ("clockwork_concierge" in keys_use) else 0
	concierge_era = 1
	concierge_shifted_this_turn = false
	librarian_noise = 0
	tidebinder_era = 0
	tidebinder_past_tide = 0
	tidebinder_future_tide = 0
	tidebinder_shifted_this_turn = false
	tidebinder_past_acts = 0
	tidebinder_future_acts = 0
	tidebinder_frost_shield = 0
	tidebinder_vis_blend = 0.0
	tidebinder_pending_swap = false
	tidebinder_last_move = ""
	ailment_by.clear()
	shawl_cleansed_count = 0
	b_turn = 0
	const Patrol = preload("res://scripts/spire_encounters.gd")
	var location := DataStore.get_map(GameState.map_id)
	var spire_floor := int(location.get("spire_floor", 0))
	var patrol := false
	if spire_floor > 0 and spire_floor <= 30 and spire_floor % 5 != 0 and boss_id.is_empty():
		for pack in location.get("foes", []):
			if int(pack.slot) == slot and pack.group == keys_use:
				patrol = true
				break
	var counts: Dictionary = {}
	for k in keys_use:
		var ks := str(k)
		counts[ks] = int(counts.get(ks, 0)) + 1
	var seen: Dictionary = {}
	# Direct starts can lack a map encounter ID. Check the authored boss flag
	# before special fights (e.g. the island crab) apply local escape rules.
	var boss_music := not boss_id.is_empty()
	for k in keys_use:
		var ks := str(k)
		var edata := DataStore.get_enemy(ks)
		boss_music = boss_music or bool(edata.get("no_run", false))
		if patrol and Patrol.NAMES.has(ks) and not edata.is_empty():
			edata = Patrol.variant(edata, ks, spire_floor, keys_use.size())
		if GameState.map_id == "secret_island" and ks == "crab":
			edata = edata.duplicate()
			edata.merge({"hp":6,"atk":2,"def":0,"no_run":true,"drop_pct":0},true)
		if edata.is_empty():
			edata = DataStore.get_enemy("mossling")
			ks = "mossling"
		var label := str(edata.get("name", "Foe"))
		if int(counts.get(ks, 1)) > 1:
			var idx := int(seen.get(ks, 0))
			seen[ks] = idx + 1
			label += " " + char(65 + idx)
		var starting_hp := EnemyHealth.starting_hp(edata)
		foes.append({
			"key": ks,
			"name": label,
			"hp": starting_hp,
			"max_hp": starting_hp,
			"phase_max_hp": starting_hp,
			"atk": int(edata.get("atk", 4)),
			"def": int(edata.get("def", 0)),
			"xp": int(edata.get("xp", 5)),
			"gold": int(edata.get("gold", 3)),
			"drop_item": int(edata.get("drop_item", 0)),
			"drop_gear": int(edata.get("drop_gear", -1)),
			"drop_pct": int(edata.get("drop_pct", 0)),
			"behaviour": int(edata.get("behaviour", 0)),
			"big": int(edata.get("big", 0)),
			"no_run": bool(edata.get("no_run", false)),
			"weak": 0,
		"weakness_revealed": false,
			"sunder_user": -1,
			"sunder_turns": 0,
			"flash": 0.0
		})
	_sync_primary_foe()

	enemy_slot = slot
	no_run = (slot == 255 or not boss_id.is_empty())
	for f in foes:
		if bool(f.get("no_run", false)):
			no_run = true
	party_ids = GameState.active_party_ids()
	if party_ids.is_empty():
		party_ids = [0]
	var entered: Array = []
	for mid in party_ids:
		if GameState.member_alive(mid): entered.append(mid)
	workshop = Gearworks.new()
	workshop.begin(keys_use, party_ids)
	if workshop.phase > 0:
		workshop.phase_changed.connect(AudioManager.fade_boss_phase)
	ultimate_ledger.begin(GameState.ultimate_charge,entered,GameState.debug_epoch,GameState.god_mode)
	guard_by.clear()
	pep_by.clear()
	shell_by.clear()
	shell_turns_by.clear()
	counter_by.clear()
	ritual_by.clear()
	sanctuary_turns = 0
	ultimate_protection=0.0
	ultimate_protection_rounds=0
	ultimate_last_result.clear()
	win_step = 0
	_cursors.clear()
	menu_layer = 0
	_return_state = "menu"
	if is_instance_valid(_victory_card):_victory_card.hide()
	drop_item_won = 0
	drop_gear_won = -1
	enemy_flash = 0.0
	hero_flash = 0.0
	anim_t = 0.0
	active = true
	visible = true
	turn_pos = 0
	enemy_turn_pos = 0
	bstate = "msg"
	# A filmed entrance can already have started the track. Keep its beat.
	if not boss_music or AudioManager.get_current_song() != "final_boss":
		AudioManager.play_music("final_boss" if boss_music else "battle")
	AudioManager.play_sfx("hit")
	Windup.arm(self)
	_show_msg(_foe_intro(), "", "begin_party")
	battle_started.emit()


func _foe_intro() -> String:
	if foes.size() == 1:
		return "%s blocks the way!" % str(foes[0].get("name", "Foe"))
	return "%d foes block the way!" % foes.size()


func _sync_primary_foe() -> void:
	if foes.is_empty():
		return
	var f: Dictionary = foes[0]
	enemy_key = str(f.get("key", "mossling"))
	enemy_name = str(f.get("name", "Foe"))
	enemy_hp = int(f.get("hp", 0))
	enemy_max_hp = int(f.get("max_hp", 1))
	enemy_atk = int(f.get("atk", 4))
	enemy_def = int(f.get("def", 0))
	enemy_xp = int(f.get("xp", 0))
	enemy_gold = int(f.get("gold", 0))
	enemy_drop = int(f.get("drop_item", 0))
	enemy_drop_gear = int(f.get("drop_gear", -1))
	enemy_drop_pct = int(f.get("drop_pct", 0))
	enemy_weak = int(f.get("weak", 0))


func _actor_name() -> String:
	return GameState.member_name(actor_mid)


func _actor_hp() -> int:
	return GameState.member_hp(actor_mid)


func _category_entries(layer: int) -> Array[int]:
	var entries: Array[int] = []
	var category := str(CATEGORY_NAMES[layer]).to_lower()
	if ultimate_ability().get("menu_category") == category:
		entries.append(ULTIMATE_CODE)
	for sid in GameState.member_learned_skills(actor_mid):
		if sid == GUARD_CODE or sid == int(ultimate_ability().base_skill):
			continue
		if DataStore.get_skill(sid).get("menu_category", "skills") == category:
			entries.append(sid)
	return entries


func is_concierge_battle() -> bool:
	for f in foes:
		if str(f.get("key", "")) == "clockwork_concierge" and int(f.get("hp", 0)) > 0:
			return true
	return false


func is_librarian_battle() -> bool:
	for f in foes:
		if str(f.get("key", "")) == "overdue_librarian" and int(f.get("hp", 0)) > 0:
			return true
	return false


func is_tidebinder_battle() -> bool:
	for f in foes:
		if str(f.get("key", "")) == "tidebinder" and int(f.get("hp", 0)) > 0:
			return true
	return false


func get_tidebinder_active_twin() -> String:
	return "past" if tidebinder_era == 0 else "future"


func is_tidebinder_twin_targetable(twin: String) -> bool:
	return is_tidebinder_battle() and twin == get_tidebinder_active_twin()


func get_tidebinder_twin_alpha(twin: String) -> float:
	var b := clampf(tidebinder_vis_blend, 0.0, 1.0)
	if twin == "past":
		return lerpf(1.0, 0.35, b)
	return lerpf(0.35, 1.0, b)


func tidebinder_active_display_name() -> String:
	return "Past Twin" if tidebinder_era == 0 else "Future Twin"


func has_battle_era_shift() -> bool:
	return is_concierge_battle() or is_tidebinder_battle()


func try_battle_era_shift() -> bool:
	if is_concierge_battle():
		return try_concierge_era_shift()
	if is_tidebinder_battle():
		return try_tidebinder_era_shift()
	return false


func try_tidebinder_era_shift() -> bool:
	if not is_tidebinder_battle():
		return false
	if tidebinder_shifted_this_turn:
		AudioManager.play_sfx("cancel")
		_show_msg("Era Lens is cooling down!", "Once per turn as a free action.", "menu")
		return false
	tidebinder_shifted_this_turn = true
	tidebinder_pending_swap = false
	var broke_shield := tidebinder_frost_shield > 0
	tidebinder_frost_shield = 0
	if tidebinder_era == 0:
		tidebinder_era = 2
		tidebinder_future_tide = 0
		tidebinder_past_tide = maxi(0, tidebinder_past_tide - 25)
		AudioManager.play_battle("future")
		_show_msg("Era Lens -> FUTURE TWIN!", ("Future surge & Ice Shield broken! Strike!" if broke_shield else "Future Twin is now solid (0% surge)!"), "menu")
	else:
		tidebinder_era = 0
		tidebinder_past_tide = 0
		tidebinder_future_tide = maxi(0, tidebinder_future_tide - 25)
		AudioManager.play_battle("past")
		_show_msg("Era Lens -> PAST TWIN!", ("Past surge & Ice Shield broken! Strike!" if broke_shield else "Past Twin is now solid (0% surge)!"), "menu")
	return true


func try_concierge_era_shift() -> bool:
	if not is_concierge_battle():
		return false
	if concierge_shifted_this_turn:
		AudioManager.play_sfx("cancel")
		_show_msg("Era Lens is cooling down!", "Once per turn as a free action.", "menu")
		return false
	concierge_shifted_this_turn = true
	concierge_era = 0 if concierge_era != 0 else 1
	# DESIGN §4: shifting mid-fight heals the Concierge a little (shifting is a resource!)
	for f in foes:
		if str(f.get("key", "")) == "clockwork_concierge" and int(f.get("hp", 0)) > 0:
			f["hp"] = mini(int(f.get("max_hp", 1)), int(f.get("hp", 0)) + 35)
			_sync_primary_foe()
	AudioManager.play_battle("shift")
	if concierge_era == 0:
		_show_msg("Era Lens -> PAST! (+35 HP to boss)", "Unbuilt Gear-Pylons exposed! Strike!", "menu")
	else:
		_show_msg("Era Lens -> PRESENT! (+35 HP)", "The clockwork chimes back.", "menu")
	return true


func _build_menu() -> void:
	menu_layer = 0
	_return_state = "menu"
	_menu_scroll_row = 0
	menu_sel = 0
	var last_code := ERA_SHIFT_CODE if has_battle_era_shift() else RUN_CODE
	menu_list.assign([int(ultimate_ability().base_skill), SKILLS_CODE, MAGIC_CODE, ITEM_CODE, GUARD_CODE, last_code])


func _remember_selection() -> void:
	if bstate == "items" and not item_ids.is_empty():
		_cursors[Vector2i(actor_mid, ITEM_CODE)] = [item_ids[item_sel], _item_scroll_row]
	elif bstate == "menu" and menu_layer != 0:
		_cursors[Vector2i(actor_mid, menu_layer)] = [menu_list[menu_sel], _menu_scroll_row]


func _unavailable(code: int) -> String:
	if CATEGORY_NAMES.has(code):
		return "No abilities learned" if _category_entries(code).is_empty() else ""
	if code == ULTIMATE_CODE:
		if ultimate_ledger.spent.has(actor_mid): return "Used"
		return "" if ultimate_ledger.can_spend(actor_mid) else "Charging"
	if code == ERA_SHIFT_CODE:
		if is_concierge_battle():
			return "Used" if concierge_shifted_this_turn else ""
		if is_tidebinder_battle():
			return "Used" if tidebinder_shifted_this_turn else ""
		return ""
	if code in [GUARD_CODE, ITEM_CODE, RUN_CODE]: return ""
	var sk := GameState.skill_for_member(actor_mid, code)
	if sk.has("hp_cost") and int(sk.hp_cost) >= GameState.member_hp(actor_mid): return "Low HP"
	if workshop.cost(actor_mid, sk) > GameState.member_en(actor_mid): return "Low EN"
	if sk.get("target") == "fallen" and not party_ids.any(func(mid): return not GameState.member_alive(mid)):
		return "Nobody down"
	return ""


func _cost_text(sk: Dictionary) -> String:
	if sk.has("hp_cost"): return "%d HP" % int(sk.hp_cost)
	return "%d EN" % workshop.cost(actor_mid, sk)


func _show_detail(code: int) -> void:
	var category := str(CATEGORY_NAMES[menu_layer])
	if code == ULTIMATE_CODE:
		var ability := ultimate_ability()
		_ultimate_caption.set_entry(ability.name, str(ability.target).capitalize() + "    0 EN", false, false, true, category)
		return
	var sk := GameState.skill_for_member(actor_mid, code)
	var target := str(sk.get("target", {1:"ally",2:"self",4:"ally",5:"party",7:"all",8:"self",10:"party",11:"party"}.get(int(sk.kind),"foe")))
	var element := CombatRules.element(sk.get("element","neutral"))
	var hint := _unavailable(code)
	if hint.is_empty():
		hint = (element.capitalize()+" " if element!="neutral" else "") + target.capitalize()
	_ultimate_caption.set_entry(sk.name, "%s    %s" % [hint, _cost_text(sk)], false, false, true, category)


func _show_msg(a: String, b: String, after: String) -> void:
	msg1 = a
	msg2 = b
	b_after = after
	bstate = "msg"
	_refresh_ui()


func _show_menu() -> void:
	bstate = "menu"
	_build_menu()
	menu_sel = 0
	_sync_actor_legacy()
	_refresh_ui()


func _sync_actor_legacy() -> void:
	guard_mode = int(guard_by.get(actor_mid, 0))
	pep_active = bool(pep_by.get(actor_mid, false))
	shell_kind = int(shell_by.get(actor_mid, 0))
	shell_turns = int(shell_turns_by.get(actor_mid, 0))


func _layout_message() -> void:
	var font := UiTheme.get_pixel_font()
	var lines := PackedStringArray()
	var width := 224.0
	for line in _content_lbl.text.split("\n"):
		var current := ""
		for word in line.split(" "):
			var next := word if current.is_empty() else current+" "+word
			if font.get_string_size(next,HORIZONTAL_ALIGNMENT_LEFT,-1,8).x>348 and not current.is_empty():
				lines.append(current)
				current=word
			else:
				current=next
		lines.append(current)
	for line in lines:
		width=maxf(width,font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,8).x+16)
	_content_lbl.text="\n".join(lines)
	# Two long message strings can each wrap to a second line.
	var padding := 2 if lines.size() >= 4 else 4
	var spacing := 0 if lines.size() >= 4 else 1
	_content_lbl.add_theme_constant_override("line_spacing",spacing)
	_content_lbl.position.y = padding
	_content_lbl.size = Vector2(width-16,12*lines.size()+spacing*(lines.size()-1))
	_panel.size = _content_lbl.size+Vector2(16,2*padding)
	_panel.position=Vector2(floorf((384-width)/2),176-_panel.size.y)


func _refresh_ui() -> void:
	_weakness_badges.queue_redraw()
	_panel.visible = bstate not in ["timing","win"]
	_party_panel.visible = _panel.visible
	_enemy_bars.visible = _panel.visible
	var root := bstate=="menu" and menu_layer==0
	_heading.visible = root
	var bounds := COMMANDS if root else LIST
	_item_help.visible = bstate == "items" and not item_ids.is_empty()
	if _item_help.visible:
		bounds = ITEM_LIST
		_item_help.text = DataStore.get_item(item_ids[item_sel]).desc
	# The third classic sprite reaches y=124 at the bottom of its bob.
	if root and not modern_art() and foes.size() >= 3:
		bounds = CLASSIC_TRIO_COMMANDS
	_panel.size = bounds.size
	_panel.position = bounds.position
	var plines: Array[String] = []
	for mid in party_ids:
		var alive := GameState.member_alive(mid)
		var mark := ">" if mid == actor_mid and (bstate == "menu" or bstate == "target" or bstate == "items") else " "
		var hp_txt := "DOWN" if not alive else "%d/%d" % [GameState.member_hp(mid), GameState.member_max_hp(mid)]
		if party_ids.size() <= 2:
			plines.append("%s%-7s %s E%d" % [mark, GameState.member_name(mid).left(7), hp_txt, GameState.member_en(mid)])
		elif plines.size() < 3:
			plines.append("%s%-7s %s" % [mark, GameState.member_name(mid).left(7), hp_txt])
	_party_lbl.text = "\n".join(plines)
	_party_lbl.visible=false
	_refresh_ultimate_ui()

	_enemy_bars.refresh(self)
	var is_list := (bstate == "menu" or bstate == "items" or bstate == "target")
	_content_lbl.visible = not is_list
	_scroll_up_lbl.visible = false
	_scroll_dn_lbl.visible = false
	_scroll_dn_lbl.position.y = 29 if _item_help.visible else 35
	for i in range(MENU_VISIBLE_SLOTS):
		_opt_labels[i].visible = false
		var col := i%MENU_COLS
		var row := i/MENU_COLS
		# Keep all six choices and align their icons above the item help.
		var row_y := 1 + row * 14 if _item_help.visible else 3 + row * 16
		_opt_labels[i].position = Vector2(4+col*71,15+row*13) if root else Vector2(12+col*168,row_y)
		_item_icons[i].position.y = row_y
		_opt_labels[i].size=Vector2(69,12) if root else Vector2(162,13)
		_item_icons[i].visible=false

	if bstate == "menu":
		var rows_visible := 3 if menu_layer == 0 else 2
		var total_rows := (menu_list.size() + MENU_COLS - 1) / MENU_COLS
		var sel_row := menu_sel / MENU_COLS
		if sel_row < _menu_scroll_row:
			_menu_scroll_row = sel_row
		elif sel_row >= _menu_scroll_row + rows_visible:
			_menu_scroll_row = sel_row - rows_visible + 1
		_menu_scroll_row = clampi(_menu_scroll_row, 0, maxi(0, total_rows - rows_visible))
		_scroll_up_lbl.visible = _menu_scroll_row > 0
		_scroll_dn_lbl.visible = (_menu_scroll_row + rows_visible) < total_rows
		for slot in range(rows_visible * MENU_COLS):
			var idx := _menu_scroll_row * MENU_COLS + slot
			if idx >= menu_list.size():
				continue
			var code := menu_list[idx]
			var txt := ""
			var hint := ""
			if CATEGORY_NAMES.has(code):
				txt = CATEGORY_NAMES[code]
				if _category_entries(code).is_empty(): hint = "None"
				elif ultimate_ledger.can_spend(actor_mid) and ULTIMATE_CODE in _category_entries(code): hint = "ULT Ready"
			elif code == ULTIMATE_CODE:
				txt = "ULT READY" if ultimate_ledger.can_spend(actor_mid) else ("ULT USED" if ultimate_ledger.spent.has(actor_mid) else "ULT %d/%d"%[int(ultimate_ledger.bank.get(actor_mid,0)),int(UltimateCharge.data.charge.maximum)])
			elif code == ITEM_CODE:
				txt = "Items"
			elif code == ERA_SHIFT_CODE:
				txt = "Era Shift"
				if is_tidebinder_battle():
					hint = "Used" if tidebinder_shifted_this_turn else ("To Future" if tidebinder_era == 0 else "To Past")
				else:
					hint = "Used" if concierge_shifted_this_turn else ("To Past" if concierge_era != 0 else "To Present")
			elif code == RUN_CODE:
				txt = "Run"
			elif code == GUARD_CODE:
				txt = "Guard"
			else:
				var sk := GameState.skill_for_member(actor_mid,code)
				txt = "Attack" if menu_layer == 0 else str(sk.name)
				if menu_layer == 0:
					hint = str(sk.name)
				else:
					hint = _cost_text(sk)
			var disabled := not _unavailable(code).is_empty() or (code==RUN_CODE and no_run)
			if root:
				if idx==menu_sel:
					if hint.is_empty():
						hint = {SKILLS_CODE:"Abilities", MAGIC_CODE:"Spells", ITEM_CODE:"Use an item", GUARD_CODE:"Reduce damage", RUN_CODE:"Locked" if no_run else "Escape"}.get(code,"")
					_heading.set_entry(_actor_name(),hint,true)
				hint=""
			_opt_labels[slot].visible = true
			_opt_labels[slot].set_entry(txt, hint, idx == menu_sel, disabled, menu_layer == 0)
	elif bstate == "items":
		if item_ids.is_empty():
			_content_lbl.visible = true
			_content_lbl.text = "The bag is empty."
		else:
			var total_rows := (item_ids.size() + MENU_COLS - 1) / MENU_COLS
			var sel_row := item_sel / MENU_COLS
			if sel_row < _item_scroll_row:
				_item_scroll_row = sel_row
			elif sel_row >= _item_scroll_row + MENU_VISIBLE_ROWS:
				_item_scroll_row = sel_row - MENU_VISIBLE_ROWS + 1
			_item_scroll_row = clampi(_item_scroll_row, 0, maxi(0, total_rows - MENU_VISIBLE_ROWS))
			_scroll_up_lbl.visible = _item_scroll_row > 0
			_scroll_dn_lbl.visible = (_item_scroll_row + MENU_VISIBLE_ROWS) < total_rows
			for slot in range(MENU_VISIBLE_SLOTS):
				var idx := _item_scroll_row * MENU_COLS + slot
				if idx >= item_ids.size():
					continue
				var iid := item_ids[idx]
				var icon_tex := AssetStore.get_inventory_icon(iid)
				_item_icons[slot].texture=icon_tex
				_item_icons[slot].visible=icon_tex!=null
				if icon_tex!=null:
					_opt_labels[slot].position.x+=14
					_opt_labels[slot].size.x-=14
				var it := DataStore.get_item(iid)
				_opt_labels[slot].visible = true
				_opt_labels[slot].set_entry(it.name, str(GameState.inv[iid]), idx == item_sel, false, false, "", true)
	elif bstate == "target":
		# Crisp 1-column spacious target list (row 0 = prompt hint, rows 1..3 = up to 3 foes/allies, or 2-col if >3)
		for idx in range(mini(target_ids.size(), MENU_VISIBLE_SLOTS)):
			var slot := (idx * MENU_COLS) if target_ids.size() <= MENU_VISIBLE_ROWS else idx
			var mark := ""
			var label_txt := ""
			if target_mode == "foe":
				var f: Dictionary = foes[target_ids[idx]]
				if str(f.get("key", "")) == "tidebinder":
					label_txt = "%s%s (Visible)  HP %d" % [mark, tidebinder_active_display_name(), int(f.get("hp", 0))]
				else:
					label_txt = "%s%s  HP %d" % [mark, str(f.get("name", "Foe")), int(f.get("hp", 0))]
			elif target_ids[idx] == MossBattle.GIANT:
				var gf: Dictionary = foes[MossBattle.giant_index(self)]
				label_txt = "%sOld Mossback  (calm %d/%d)" % [mark, int(gf.get("calm", 0)), MossBattle.CALM_TO_WAKE]
			else:
				var mid := target_ids[idx]
				var hp := GameState.member_hp(mid)
				var hp_s := "DOWN" if hp <= 0 else "%d/%d" % [hp, GameState.member_max_hp(mid)]
				label_txt = "%s%s  HP %s" % [mark, GameState.member_name(mid), hp_s]
			_opt_labels[slot].visible = true
			if target_ids.size() <= MENU_VISIBLE_ROWS: _opt_labels[slot].size.x = 334
			_opt_labels[slot].set_entry(label_txt, "", idx == target_sel)
	else:
		_content_lbl.text = msg1 if msg2.is_empty() else (msg1 + "\n" + msg2)
	if _content_lbl.visible and _panel.visible: _layout_message()
	queue_redraw()


func get_layout_audit() -> Dictionary:
	## Smoke-test helper verifying font bounds and spacing.
	## Check the compact grid and expanded lists against their own row spacing.
	var ok := true
	var reason := ""
	var rects: Array[Rect2] = []
	var panel_rect := Rect2(Vector2.ZERO, _panel.size)
	for lbl in _opt_labels:
		if not lbl.visible:
			continue
		var end_x := 0.0
		for part in lbl.runs():
			var bounds := lbl.run_rect(part)
			if not Rect2(Vector2.ZERO,lbl.size).encloses(bounds) or bounds.position.x < end_x:
				ok = false
				reason = "Clipped command: " + lbl.text
			end_x = bounds.end.x
		var r := lbl.get_rect()
		if not panel_rect.encloses(r):
			ok = false
			reason = "overflow:%s in %s" % [str(r), str(panel_rect)]
		var gap := 0.5 if _heading.visible else (1.0 if _item_help.visible else 1.5)
		var padded := r.grow_individual(0.0,gap,0.0,gap)
		for prev in rects:
			if prev.intersects(padded):
				ok = false
				reason = "squeeze:%s vs %s" % [str(prev), str(r)]
		rects.append(r)
	return {
		"ok": ok,
		"reason": reason,
		"visible_slots": rects.size(),
		"total_choices": menu_list.size() if bstate == "menu" else (item_ids.size() if bstate == "items" else target_ids.size()),
		"scroll_down": _scroll_dn_lbl.visible,
		"scroll_up": _scroll_up_lbl.visible,
	}


func choose_menu_index(idx: int) -> void:
	if bstate != "menu" or idx < 0 or idx >= menu_list.size():
		return
	menu_sel = clampi(idx, 0, menu_list.size() - 1)
	_activate_menu()


func move_target_cursor(delta: int) -> void:
	if bstate != "target" or target_ids.is_empty():
		return
	target_sel = posmod(target_sel + delta, target_ids.size())
	AudioManager.play_sfx("move")
	_refresh_ui()


func get_active_target_info() -> Dictionary:
	## Single source of truth for the live stage target arrow (foes, bosses, and allies for heals/items).
	if not active or bstate != "target" or target_ids.is_empty():
		return {"active": false, "mode": "", "slot_index": -1, "target_id": -1}
	var idx := clampi(target_sel, 0, target_ids.size() - 1)
	var tid: int = target_ids[idx]
	if target_mode == "foe":
		if tid < 0 or tid >= foes.size() or int(foes[tid].get("hp", 0)) <= 0:
			return {"active": false, "mode": "foe", "slot_index": -1, "target_id": tid}
		return {"active": true, "mode": "foe", "slot_index": tid, "target_id": tid}
	if tid == MossBattle.GIANT:
		var gi := MossBattle.giant_index(self)
		return {"active": gi >= 0, "mode": "foe", "slot_index": gi, "target_id": tid}
	var slot_idx := party_ids.find(tid)
	if slot_idx < 0:
		return {"active": false, "mode": "ally", "slot_index": -1, "target_id": tid}
	return {"active": true, "mode": "ally", "slot_index": slot_idx, "target_id": tid}


func target_has_floating_arrow() -> bool:
	for row in _enemy_bars.entries.values():
		if row.selected and not row.boss: return true
	return false


func boss_body(slot: int, classic: bool, era := -1) -> Rect2:
	if slot<0 or slot>=foes.size() or not BossPose.applies(foes[slot]): return Rect2()
	return BossPose.body(foes[slot],classic,tidebinder_era if era<0 else era)


const MOSS_FEET := [Vector2(466,210), Vector2(594,184), Vector2(704,222)]


func moss_regular(slot: int) -> bool:
	if slot < 0 or slot >= foes.size() or not GameState.map_id.begins_with("mossback_f"):
		return false
	return foes[slot].key in ["elder_mossling", "elder_sprout", "moss_tortlet", "shell_mite",
		"sap_slime", "sap_droplet", "cold_spike_drone", "heart_crawler", "cold_spike"]


# Match the visible feet even when the recoil frame is shorter than idle.
func stage_body(slot: int, hit := false) -> Rect2:
	if not moss_regular(slot): return boss_body(slot, false)
	var key: String = foes[slot].key
	var frame := BattleStage.foe_frame(key, hit, 0)
	if frame == null: return Rect2()
	var factor := 2.0
	if key == "cold_spike" and slot > 0 and BossPose.applies(foes[0]):
		# Both spikes must fit beside the giant, even after a weakness scan.
		factor = 1.5
	var height := roundf(BossPose.ink(frame).size.y * factor)
	var foot := foe_foot(slot, false)
	return Rect2(foot - Vector2(0, height), Vector2(0, height))


func foe_foot(slot: int, classic: bool) -> Vector2:
	var body := boss_body(slot,classic)
	if body.size.y>0: return body.end
	if not classic and moss_regular(slot):
		if BossPose.applies(foes[0]):
			return Vector2(630,184) if slot == 1 else Vector2(722,222)
		# Reserve the third lane for a droplet before the slime splits.
		return MOSS_FEET[slot]
	# Stagger escorts vertically so a wide boss cannot hide their tags.
	if slot>0 and not foes.is_empty() and BossPose.applies(foes[0]):
		return Vector2(694,138) if slot==1 else Vector2(712,224)
	if classic: return CLASSIC_FOE_POS[slot]*2+Vector2(20,40)
	return BattleStage.FOE_FEET[slot]


func foe_point(slot: int, classic: bool, attacking: bool) -> Vector2:
	var hit := slot >= 0 and slot < foes.size() and float(foes[slot].get("flash",0)) > 0
	var body := boss_body(slot,true) if classic else stage_body(slot,hit)
	if body.size.y>0: return body.get_center()*0.5
	return foe_foot(slot,classic)*0.5-Vector2(0,10 if classic else (18 if attacking else 16))


func get_classic_target_arrow_rect() -> Rect2:
	## Computes the 16x16 Classic stage target arrow rect directly above the active target sprite.
	var info := get_active_target_info()
	if not bool(info["active"]):
		return Rect2()
	var slot_idx := int(info["slot_index"])
	var arrow_bob := roundf(sin(anim_t * 8.0) * 2.0)
	if str(info["mode"]) == "foe":
		if slot_idx<0 or slot_idx>=foes.size(): return Rect2()
		var body := boss_body(slot_idx,true)
		if body.size.y>0:
			var arrow := BossPose.arrow(body,arrow_bob*2)
			return Rect2(arrow.position/2,arrow.size/2)
		return Rect2(foe_foot(slot_idx,true)/2+Vector2(-8,-38+arrow_bob),Vector2(16,16))
	var slots: Array[Vector2] = [Vector2(76, 84), Vector2(124, 88), Vector2(168, 82)]
	if slot_idx < 0 or slot_idx >= slots.size():
		return Rect2()
	var posv: Vector2 = slots[slot_idx]
	return Rect2(posv.x, maxf(2.0, posv.y - 34.0 + arrow_bob), 16.0, 16.0)


func _activate_menu() -> void:
	var code := menu_list[menu_sel]
	_return_state = "menu"
	if CATEGORY_NAMES.has(code):
		var entries := _category_entries(code)
		if entries.is_empty():
			_show_msg("No abilities learned", "", "menu")
			return
		menu_layer = code
		menu_list = entries
		var cursor: Array = _cursors.get(Vector2i(actor_mid, code), [entries[0], 0])
		menu_sel = maxi(0, entries.find(cursor[0]))
		_menu_scroll_row = int(cursor[1])
		AudioManager.play_sfx("confirm")
		_refresh_ui()
		return
	_remember_selection()
	if code == ITEM_CODE:
		item_ids.clear()
		var keys := GameState.inv.keys()
		keys.sort()
		for k in keys:
			if int(GameState.inv[k]) > 0:
				item_ids.append(int(k))
		if item_ids.is_empty():
			AudioManager.play_sfx("cancel")
			_show_msg("The bag is empty.", "", "menu")
			return
		var cursor: Array = _cursors.get(Vector2i(actor_mid, ITEM_CODE), [item_ids[0], 0])
		item_sel = maxi(0, item_ids.find(cursor[0]))
		_item_scroll_row = int(cursor[1])
		bstate = "items"
		AudioManager.play_sfx("confirm")
		_refresh_ui()
		return

	if code == ULTIMATE_CODE:
		if not ultimate_ledger.can_spend(actor_mid):
			_show_msg("Ultimate not ready.","Charge carries between battles.","menu")
			return
		if str(ultimate_ability().get("target",""))=="foe": _begin_target("foe",ULTIMATE_CODE,-1)
		else: _queue_ultimate(-1)
		return

	if code == ERA_SHIFT_CODE:
		try_battle_era_shift()
		return
	if code == RUN_CODE:
		if no_run:
			AudioManager.play_sfx("cancel")
			_show_msg("No running from this one!", "", "after_ally")
			return
		if randi() % 10 < 7:
			AudioManager.play_sfx("confirm")
			msg1 = "You got away!"
			msg2 = ""
			_settle_ultimate_charge(false)
			bstate = "run"
			_refresh_ui()
			return
		AudioManager.play_sfx("cancel")
		_show_msg("Couldn't get away!", "", "after_ally")
		return

	if code == GUARD_CODE:
		workshop.guard()
		guard_by[actor_mid] = 1
		Windup.guard(self)
		AudioManager.play_battle("skill_%d" % GUARD_CODE)
		if SettingsManager.battle_animation != "off": _start_motion(DataStore.get_skill(GUARD_CODE), actor_mid)
		_record_charge(true, false, true)
		var g_detail := "Half damage this round."
		if is_librarian_battle() and librarian_noise > 0:
			librarian_noise = maxi(0, librarian_noise - 2)
			g_detail = "Quiet stance! Noise calms to %d/5." % librarian_noise
		_show_msg("%s guards." % _actor_name(), g_detail, "after_ally")
		AudioManager.play_sfx("confirm")
		return

	var sk := GameState.skill_for_member(actor_mid,code)
	var cost := workshop.cost(actor_mid, sk)
	if GameState.member_en(actor_mid) < cost:
		AudioManager.play_sfx("cancel")
		_show_msg("Not enough EN!", "Pick something else.", "menu")
		return
	AudioManager.play_sfx("confirm")
	_begin_skill_action(sk)


func _begin_skill_action(sk: Dictionary) -> void:
	if sk.has("hp_cost") and int(sk.hp_cost) >= GameState.member_hp(actor_mid):
		_show_msg("Not enough HP!", "Keep at least 1 HP.", "menu")
		return
	var destination:=str(sk.get("target",""))
	if destination == "fallen" and not party_ids.any(func(mid): return not GameState.member_alive(mid)):
		_show_msg("Nobody is down right now.", "", "menu")
		return
	if destination in ["ally","fallen"]:
		_begin_target("ally",int(sk.id),-1,destination=="fallen")
		return
	if destination in ["party","self"]:
		_execute_skill(sk,actor_mid if destination=="self" else -1)
		return
	var kind := int(sk.get("kind", 0))
	if kind == 7 or kind == 5 or kind == 10 or kind == 11:
		_queue_skill(sk, -1)
		return
	if kind == 6 or kind == 12:
		_begin_target("foe", int(sk.get("id", 0)), -1)
		return
	if kind == 0 or kind == 3:
		_begin_target("foe", int(sk.get("id", 0)), -1)
		return
	if kind == 1 or kind == 4:
		_begin_target("ally", int(sk.get("id", 0)), -1)
		return
	# Shield Up / Smoke Puff / Guard-like self skills
	_execute_skill(sk, actor_mid)


func _begin_target(mode: String, code: int, item_id: int, fallen_only: bool = false) -> void:
	target_mode = mode
	pending_code = code
	pending_item = item_id
	target_ids.clear()
	if mode == "foe":
		for i in range(foes.size()):
			if int(foes[i].get("hp", 0)) > 0:
				target_ids.append(i)
		if target_ids.is_empty():
			_after_ally()
			return
	else:
		for mid in party_ids:
			if GameState.member_alive(mid)!=fallen_only:
				target_ids.append(mid)
		if not fallen_only and _heals_giant(code, item_id):
			target_ids.append(MossBattle.GIANT)
		if target_ids.is_empty():
			_after_ally()
			return
	target_sel = 0
	bstate = "target"
	AudioManager.play_sfx("move")
	_refresh_ui()


## Phase 3 of Old Mossback: single-target heals may go to the giant too.
func _heals_giant(code: int, item_id: int) -> bool:
	if MossBattle.giant_index(self) < 0:
		return false
	if item_id >= 0:
		return int(DataStore.get_item(item_id).get("kind", 0)) == 1
	return int(GameState.skill_for_member(actor_mid, code).get("kind", 0)) in [1, 8]


func _who(target: int) -> String:
	return "Old Mossback" if target == MossBattle.GIANT else GameState.member_name(target)


func _confirm_target() -> void:
	if target_ids.is_empty():
		return
	var target := target_ids[target_sel]
	AudioManager.play_sfx("confirm")
	if pending_item >= 0:
		_execute_item(pending_item, target)
		return
	if pending_code==ULTIMATE_CODE:
		_queue_ultimate(target)
		return
	var sk := GameState.skill_for_member(actor_mid,pending_code)
	_queue_skill(sk, target)


func _select_item() -> void:
	_return_state = "items"
	_remember_selection()
	if item_ids.is_empty():
		bstate = "menu"
		_refresh_ui()
		return
	var iid := item_ids[item_sel]
	var it := DataStore.get_item(iid)
	var kind := int(it.get("kind", 0))
	if kind == 6:
		_begin_target("foe", ITEM_CODE, iid)
		return
	if kind == 5:
		for mid in party_ids:
			if not GameState.member_alive(mid):
				_execute_item(iid, mid)
				return
		_show_msg("Nobody is down right now.", "", "menu")
		return
	if kind == 2:
		_execute_item(iid, -1)
		return
	if kind == 1 or kind == 3 or kind == 4:
		_begin_target("ally", ITEM_CODE, iid)
		return
	_execute_item(iid, actor_mid)


func _start_motion(move: Dictionary, target: int, role := "", item := false) -> void:
	var style := SettingsManager.battle_animation
	if style == "off": return
	var slot := party_ids.find(actor_mid)
	if slot < 0 or slot >= 3: return
	var recipients: Array[int] = []
	motion = BattleMotion.new(style, slot, recipients, move, role, item)
	var kind := int(move.get("kind", 0))
	if motion.hostile:
		if kind == 7 or move.get("target") == "all":
			for i in range(mini(3, foes.size())):
				if int(foes[i].hp) > 0: recipients.append(i)
		elif target >= 0 and target < mini(3, foes.size()):
			recipients.append(target)
	elif target < 0 or move.get("target") == "party":
		for i in range(mini(3, party_ids.size())):
			if GameState.member_alive(party_ids[i]) or (not item and kind == 10):
				recipients.append(i)
	else:
		var ally := party_ids.find(target)
		if ally >= 0 and ally < 3: recipients.append(ally)
	if recipients.is_empty():
		motion = null
	elif motion.spell_id == 25:
		# Weather outlives the message. Never hold the actor, turn or next cast.
		spring_rain = motion
		motion = null
	elif item:
		var texture := AssetStore.get_inventory_icon(int(move.id))
		if texture != null:
			motion.icon = texture.get_image()
			if motion.icon != null:
				motion.icon.convert(Image.FORMAT_RGBA8)
				motion.icon.resize(20, 20, Image.INTERPOLATE_NEAREST)


func _start_enemy_motion(move_id: String, foe_slot: int, target_slots: Array, hostile_move := true, was_dodged := false, enemy_key := "") -> void:
	var style := SettingsManager.battle_animation
	if style == "off": return
	if foe_slot < 0 or foe_slot >= mini(3, foes.size()): return
	var recipients: Array[int] = []
	for s in target_slots:
		var si := int(s)
		if si >= 0 and si < 3 and si not in recipients:
			recipients.append(si)
	if recipients.is_empty(): return
	motion = BattleMotion.for_enemy(style, foe_slot, recipients, move_id, hostile_move, was_dodged, enemy_key)
	var pose := stage_body(foe_slot) if modern_art() else boss_body(foe_slot,true)
	if pose.size.y>0:
		motion.headroom = maxf(0,(pose.position.y-BossPose.HUD_BOTTOM)*0.5)


func _living_party_slots() -> Array[int]:
	var slots_out: Array[int] = []
	for i in range(mini(3, party_ids.size())):
		if GameState.member_alive(party_ids[i]):
			slots_out.append(i)
	return slots_out


func _party_slot_array(mid: int) -> Array[int]:
	var out: Array[int] = []
	var idx := party_ids.find(mid)
	if idx >= 0 and idx < 3:
		out.append(idx)
	return out


func _summon_target_slots() -> Array[int]:
	var out: Array[int] = []
	if _last_summon_slot >= 0 and _last_summon_slot < 3:
		out.append(_last_summon_slot)
	else:
		out.append(enemy_turn_pos)
	return out


func _advance_motion(delta: float) -> void:
	if motion == null or _focus_paused: return
	advance_visual(motion, delta)
	if motion.phase >= 1: motion = null

func advance_visual(effect: BattleMotion, delta: float) -> void:
	var remaining := delta
	if effect.phase < 0:
		remaining += effect.phase * effect.windup
		effect.phase = minf(0.0, remaining / effect.windup)
	if remaining > 0: effect.phase += remaining / effect.recovery



func _queue_skill(sk: Dictionary, target: int) -> void:
	if int(sk.get("kind", 0)) not in [0, 3, 7]:
		_execute_skill(sk, target)
		return
	# Cost and targets commit once, when the timing closes. Menu time is unlimited.
	_timed_skill = sk.duplicate(true)
	_timed_target = target
	attack_timing = AttackTiming.new()
	attack_timing.ring_judged.connect(_on_qte_ring_judged)
	attack_timing.configure(2 if workshop.phase == 3 else 1 if GameState.map_id=="secret_island" else int(sk.get("qte_buttons", 1)), _last_qte_button, _qte_random)
	attack_timing.ultimate=bool(sk.get("ultimate",false))
	if attack_timing.ultimate:
		if SettingsManager.battle_animation != "off": _start_motion(ultimate_ability(), target, ultimate_role())
	else:
		_start_motion(sk, target)
	_last_qte_button = attack_timing.button
	attack_timing.mode = SettingsManager.attack_timing
	attack_timing.bonus_window = GameState.spire_timing_bonus()
	# Luck's former random mighty chance becomes the same explicit timing assist.
	if attack_timing.mode == "normal" and int(shell_by.get(actor_mid, 0)) == 9 and int(shell_turns_by.get(actor_mid, 0)) > 0:
		attack_timing.mode = "wide"
	attack_timing.set_paused(_focus_paused)
	_timing_last_usec = Time.get_ticks_usec()
	bstate = "timing"
	if not is_instance_valid(_timing_prompt):
		_timing_prompt = AttackTimingPrompt.new()
		add_child(_timing_prompt)
	_timing_prompt.critical_left=0.0
	_timing_prompt.flash_left=0.0
	_timing_prompt.timing = attack_timing
	_timing_prompt.show()
	msg1 = ""
	msg2 = ""
	_refresh_ui()


func advance_attack_timing(delta: float) -> void:
	if not active or bstate != "timing" or attack_timing == null: return
	attack_timing.advance(delta)
	_last_qte_button = attack_timing.button
	_timing_prompt.queue_redraw()
	# Read the final ring's deadline; animation never gates resolution or input.
	var previous_phase := motion.phase if motion != null else -1.0
	if motion != null and attack_timing.results.size() == attack_timing.count - 1 and attack_timing.gap_left <= 0:
		var deadline: float = AttackTiming.IMPACT
		if attack_timing.mode != "auto": deadline += attack_timing.good_window()
		motion.phase = clampf((attack_timing.elapsed - deadline) / motion.windup, -1.0, 0.0)
		if previous_phase <= -1.0 and motion.phase > -1.0 and not attack_timing.finished:
			var travel := "cast" if _timed_skill.get("magic", false) else "swing"
			AudioManager.play_battle("charge" if motion.ultimate else travel)
	if not attack_timing.finished: return
	if motion != null: motion.phase = 0.0
	_timing_prompt.hide()
	_attack_multiplier = attack_timing.multiplier()
	_attack_grade = attack_timing.summary()
	workshop.double_press = attack_timing.results.size() == 2 and attack_timing.results.all(func(g): return g in ["Good","Perfect"])
	_timing_input_blocked = true
	_timing_resolved_frame = Engine.get_process_frames()
	# Change state before executing so callbacks cannot resolve this command twice.
	bstate = "resolving"
	if bool(_timed_skill.get("ultimate",false)): _execute_ultimate(_timed_target,_attack_multiplier)
	else: _execute_skill(_timed_skill, _timed_target)
	_attack_multiplier = 1.0
	_attack_grade = ""
	workshop.double_press = false


func _on_qte_ring_judged(grade: String) -> void:
	if is_instance_valid(_timing_prompt): _timing_prompt.show_grade(grade)
	var key := AttackTiming.sound_key(grade, attack_timing.results, false, attack_timing.mode == "auto")
	if not key.is_empty(): AudioManager.play_sfx(key, AudioManager.perfect_step(attack_timing.results))


func _sync_attack_clock() -> void:
	var now := Time.get_ticks_usec()
	advance_attack_timing(float(now - _timing_last_usec) / 1000000.0)
	_timing_last_usec = now


func _notification(what: int) -> void:
	if what not in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_IN]: return
	var lost := what == NOTIFICATION_APPLICATION_FOCUS_OUT
	if lost == _focus_paused: return
	if lost and bstate == "timing": _sync_attack_clock()
	_focus_paused = lost
	if not active or bstate != "timing": return
	_timing_last_usec = Time.get_ticks_usec()
	attack_timing.set_paused(lost)
	# Give the player the entire unanswered ring back. Never reroll a button,
	# replay a judgement, or erase an earlier ring in a chain.
	if not lost and not attack_timing.used and attack_timing.gap_left <= 0:
		attack_timing.elapsed = 0.0
		if motion != null: motion.phase = -1.0
	_timing_prompt.queue_redraw()


func _input(event: InputEvent) -> void:
	if not active or bstate != "timing" or _focus_paused: return
	# Observe before consuming: viewport input visits child controls before autoloads.
	InputPrompts._input(event)
	_sync_attack_clock()
	if bstate != "timing": return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		# The click restoring focus arrives before the fresh ring is armed.
		if event.pressed: attack_timing.press()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey or event is InputEventJoypadButton:
		if not event.is_pressed() and not InputPrompts.any_qte_pressed(): attack_timing.release()
		elif event.is_pressed(): attack_timing.press_button(InputPrompts.qte_button(event),event.is_echo())
		get_viewport().set_input_as_handled()
	_timing_prompt.queue_redraw()



func _execute_skill(sk: Dictionary, target: int) -> void:
	sk=GameState.Leveling.effective(sk,GameState.member_role(actor_mid),GameState.member_lv(actor_mid))
	if sk.is_empty():return
	var destination:=str(sk.get("target",""))
	if destination in ["ally","fallen"] and target != MossBattle.GIANT and (target not in party_ids or GameState.member_alive(target)==(destination=="fallen")):
		_show_msg("No valid target.","","menu");return
	var before := _charge_snapshot()
	var real_crit := false
	var cost := workshop.cost(actor_mid, sk)
	if GameState.member_en(actor_mid) < cost:
		_show_msg("Not enough EN!", "", "menu")
		return
	var price := int(sk.get("hp_cost", 0))
	if price > 0:
		if GameState.member_hp(actor_mid) <= price:
			_show_msg("Not enough HP!", "Keep at least 1 HP.", "menu")
			return
		GameState.member_set_hp(actor_mid, GameState.member_hp(actor_mid) - price)
	GameState.member_set_en(actor_mid, GameState.member_en(actor_mid) - cost)
	if bstate != "resolving": _start_motion(sk, target)
	if sk.has("id"):
		AudioManager.play_battle("skill_%d" % int(sk.id))
	else:
		AudioManager.play_sfx("hit")
	var kind := int(sk.get("kind", 0))
	var spow := int(sk.get("pow", 0))
	var magic := bool(sk.get("magic", false))
	var title := "%s: %s!" % [_actor_name(), str(sk.get("name", ""))]
	var detail := ""

	match kind:
		12:
			detail = _reveal_weakness(target)
		0, 3, 7:
			var targets: Array[int] = []
			if kind == 7:
				for i in range(foes.size()):
					if int(foes[i].get("hp", 0)) > 0:
						targets.append(i)
			else:
				targets = [target]
			var critical := CombatRules.roll_crit(sk, _crit_random) if not targets.is_empty() else false
			var echo: bool = sk.get("element") == "shadow" and ritual_by.erase(actor_mid)
			var hits := int(sk.get("bites", targets.size())) * (2 if echo else 1)
			if echo: detail = " Echo!"
			var total := 0
			var pylon_msg := ""
			for hit in hits:
				if targets.is_empty(): break
				var ti: int = targets.pick_random() if sk.has("bites") else targets[hit % targets.size()]
				if not pylon_msg.is_empty() and foes[ti].key == "clockwork_concierge": continue
				var res := _damage_foe(ti, spow, magic, str(sk.get("element", "neutral")), critical,sk)
				total += int(res["dmg"])
				if bool(res.get("pylon_broken", false)):
					pylon_msg = " Pylon smashed! (%d left)" % int(res.get("pylons_left", 0)) if int(res.get("pylons_left", 0)) > 0 else " ALL PYLONS SHATTERED!"
				elif bool(res.get("pylon_blocked", false)):
					pylon_msg = " IMMUNE! Shift to Past!"
				if bool(res.get("weakness", false)) and not "Weak!" in detail: detail += " Weak!"
				if bool(res["killed"]):
					if sk.has("bites"): targets.erase(ti)
					detail += " Down!"
				elif int(res.dmg) > 0 and sk.has("control"):
					var foe: Dictionary = foes[ti]
					if not foe.get("no_run", false) and not foe.has("skip") and randf() < float(sk.chance):
						foe.skip = sk.control
						detail += " %s!" % sk.control
				elif kind == 3 or sk.has("weaken"):
					foes[ti]["weak"] = int(sk.get("weaken",2))
					if not "Sluggish!" in detail: detail += " Sluggish!"
			if total > 0 and sk.has("leech"):
				detail += " +%d HP" % _heal_hp(actor_mid, ceili(total * float(sk.leech)))
			if total > 0 and sk.has("drain"):
				var foe: Dictionary = foes[target]
				# Enemies have no casting meter. Give each one a finite siphon reserve.
				var reserve := int(foe.get("en", 8))
				var stolen := mini(reserve, mini(int(sk.drain) * (2 if echo else 1), GameState.member_max_en(actor_mid) - GameState.member_en(actor_mid)))
				foe.en = reserve - stolen
				GameState.member_set_en(actor_mid, GameState.member_en(actor_mid) + stolen)
				detail += " +%d EN" % stolen
			detail = (pylon_msg.strip_edges() if not pylon_msg.is_empty() else ("%d damage!" % total)) + detail
			real_crit = critical and total > 0
			if critical and total > 0:
				detail = "Critical! " + detail
				_show_critical_art()
				AudioManager.play_sfx(AttackTiming.sound_key("", [], true, false, true))
		1, 8:
			var healed := _heal_hp(target, GameState.skill_healing(actor_mid,target,sk) if target != MossBattle.GIANT else int(sk.get("pow",0))+GameState.member_atk(actor_mid)/2)
			detail = "%d HP to %s.%s" % [healed, _who(target), MossBattle.heal_note(self, target)]
		2:
			guard_by[target if target in party_ids else actor_mid] = spow
			detail = "Vanishes in smoke!" if spow == 2 else "Braces for the next hit."
		4:
			pep_by[target] = true
			detail = "%s feels pumped!" % GameState.member_name(target)
		5:
			var healed := 0
			for mid in party_ids:
				if GameState.member_alive(mid):
					var before5 := GameState.member_hp(mid)
					_heal_hp(mid,GameState.skill_healing(actor_mid,mid,sk))
					healed += GameState.member_hp(mid) - before5
			detail = "The party recovers %d HP." % healed
		6:
			if target >= 0 and target < foes.size():
				foes[target]["sunder_user"] = actor_mid
				foes[target]["sunder_turns"] = 6
				detail = "%s must attack %s for 6 turns." % [foes[target]["name"], _actor_name()]
		9:
			guard_by[actor_mid] = 1
			detail = "Guards. Half damage."
		10:
			var revived := 0
			for mid in party_ids:
				var before10 := GameState.member_hp(mid)
				if before10 <= 0:
					revived += 1
				_heal_hp(mid,GameState.skill_healing(actor_mid,mid,sk))
			detail = "Spring rain heals all.%s" % (" %d revived!" % revived if revived > 0 else "")
		11:
			sanctuary_turns = 1
			detail = "A gentle ward covers the party."

		13:
			if sk.has("ritual"):
				ritual_by[actor_mid] = true
				detail = "Next attack summon strikes twice."
			elif sk.has("exchange"):
				var old := GameState.member_en(actor_mid)
				GameState.member_set_en(actor_mid, old + int(sk.exchange))
				detail = "-%d HP, +%d EN" % [price, GameState.member_en(actor_mid) - old]
			elif sk.has("ward_rounds"):
				detail="The party braces: -%d%% damage, %d rounds." % [roundi(float(sk.ward)*100.0), int(sk.ward_rounds)]
			else:
				detail="Support ready."
		14:
			if target in party_ids and not GameState.member_alive(target):
				GameState.member_set_hp(target,roundi(GameState.member_max_hp(target)*float(sk.get("heal_ratio",0.3))))
				detail="%s returns!"%GameState.member_name(target)
	_apply_level_extras(sk,target)
	_record_charge(_charge_changed(before),real_crit,kind in [2,9])
	if not _attack_grade.is_empty():
		detail = _attack_grade + "! " + detail
	_after_skill_message(title, detail)


func _damage_foe(fi: int, spow: int, magic: bool, element: String = "neutral", critical: bool = false, skill: Dictionary = {}) -> Dictionary:
	if fi < 0 or fi >= foes.size():
		return {"dmg": 0, "killed": false}
	var f: Dictionary = foes[fi]
	if int(f.get("hp", 0)) <= 0:
		return {"dmg": 0, "killed": false}
	# Clockwork Concierge puzzle rule (DESIGN §4):
	# Immune while gear-pylons turn in Present; in Past, attacking dismantles one unbuilt pylon!
	if str(f.get("key", "")) == "clockwork_concierge" and concierge_pylons > 0:
		f["flash"] = 0.25
		enemy_flash = 0.25
		if concierge_era == 0:
			concierge_pylons = maxi(0, concierge_pylons - 1)
			return {"dmg": 0, "killed": false, "pylon_broken": true, "pylons_left": concierge_pylons}
		return {"dmg": 0, "killed": false, "pylon_blocked": true}
	var weak_to: Variant = DataStore.get_enemy(str(f.get("key", ""))).get("weak_to", "neutral")
	var weakness := CombatRules.hits_weakness(element, weak_to) or CombatRules.hits_weakness(skill.get("secondary"), weak_to)
	var bonus:=float(skill.get("full_hp_bonus",1.0)) if int(f.hp)==int(f.max_hp) else 1.0
	if int(f.hp)*4<=int(f.max_hp):bonus*=float(skill.get("execute_bonus",1.0))
	bonus *= float(skill.get("hit_scale", 1.0))
	var dmg := CombatRules.ally_damage(spow, GameState.member_atk(actor_mid),
		int(int(f.get("def",0))*(1.0-float(skill.get("ignore_def",0.0)))), int(f.get("hp", 0)), magic,
		int(shell_by.get(actor_mid, 0)), int(shell_turns_by.get(actor_mid, 0)) > 0,
		bool(pep_by.get(actor_mid, false)), GameState.debug_damage, _attack_multiplier*bonus, weakness, critical)
	# Overdue Librarian (F15): high Noise (>= 3) wraps the Librarian in a Noise Shield (-65% damage taken)!
	if str(f.get("key", "")) == "overdue_librarian" and librarian_noise >= 3:
		dmg = maxi(1, int(round(float(dmg) * 0.35)))
	# Tidebinder Future Twin's Glacial Barrier: -30% non-lightning damage; Lightning shatters it!
	if str(f.get("key", "")) == "tidebinder" and tidebinder_frost_shield > 0:
		if CombatRules.element(element) == "lightning":
			tidebinder_frost_shield = 0
		else:
			dmg = maxi(1, int(round(float(dmg) * 0.70)))
	pep_by[actor_mid] = false
	dmg = MossBattle.adjust_damage(f, dmg, element)
	dmg = KingBat.limit_damage(f, workshop.damage(f, dmg, element, true))
	dmg = Windup.hit(self, f, dmg, int(skill.get("cost", 0)) > 0)
	f["hp"] = int(f.get("hp", 0)) - dmg
	f["flash"] = 0.25
	enemy_flash = 0.25
	_sync_primary_foe()
	return {"dmg": dmg, "killed": int(f.get("hp", 0)) <= 0, "weakness": weakness}


func _execute_item(iid: int, target: int) -> void:
	var before := _charge_snapshot()
	var it := DataStore.get_item(iid)
	if int(GameState.inv.get(iid, 0)) <= 0:
		_show_msg("The bag is empty.", "", "menu")
		return
	GameState.consume_item(iid)
	AudioManager.play_battle("item_%d" % iid)
	_start_motion(it, target, "", true)
	var kind := int(it.get("kind", 0))
	var amt := int(it.get("amt", 0))
	var title := "Used %s." % str(it.get("name", "Item"))
	var detail := ""
	if kind == 6:
		detail = _reveal_weakness(target)
	elif kind == 1 and (target >= 0 or target == MossBattle.GIANT):
		var healed := _heal_hp(target, amt)
		detail = "%d HP to %s.%s" % [healed, _who(target), MossBattle.heal_note(self, target)]
	elif kind == 2:
		var healed := 0
		for mid in party_ids:
			if GameState.member_alive(mid):
				healed += _heal_hp(mid, amt)
		detail = "Everyone recovers %d HP." % healed
	elif kind == 3 and target >= 0:
		GameState.member_set_en(target, GameState.member_en(target) + amt)
		detail = "%s gets %d EN." % [GameState.member_name(target), amt]
	elif kind == 5 and target >= 0:
		_heal_hp(target, amt)
		detail = "%s is back up!" % GameState.member_name(target)
	elif kind == 4 and target >= 0:
		shell_by[target] = iid
		shell_turns_by[target] = CombatRules.SHELL_TURNS
		detail = "The shell glows! (%d turns)" % CombatRules.SHELL_TURNS
	_record_charge(_charge_changed(before))
	_after_skill_message(title, detail)


func _after_skill_message(title: String, detail: String) -> void:
	_sync_primary_foe()
	if _begin_exec_transform(): return
	if _all_foes_dead():
		_advance_win()
		return
	_show_msg(title, detail, "after_ally")


func _start_round() -> void:
	concierge_shifted_this_turn = false
	tidebinder_shifted_this_turn = false
	turn_pos = 0
	_start_ally_turn()


# The gaze belongs to this fight's King Bat. It expires even if the
# target is down, and never takes away the last survivor's action.
func _consume_mesmerize(mid: int) -> bool:
	if foes.is_empty() or foes[0].get("charmed_mid", -1) != mid:
		return false
	var lord := foes[0]
	lord.erase("charmed_mid")
	if lord.hp <= 0 or lord.charm_round != b_turn:
		return false
	for ally in party_ids:
		if ally != mid and GameState.member_alive(ally):
			return true
	return false


func _start_ally_turn() -> void:
	var hp: Array = []
	for mid in party_ids: hp.append(GameState.member_hp(mid))
	turn_pos = CombatRules.next_living(hp, turn_pos)
	if turn_pos >= party_ids.size():
		if _all_party_down():
			_lose_battle()
		else:
			_start_enemy_phase()
		return
	actor_mid = party_ids[turn_pos]
	if _consume_mesmerize(actor_mid):
		_show_msg("%s: Mesmerized!" % GameState.member_name(actor_mid), "Misses one turn.", "after_ally")
		return
	# Tidebinder Shawl (Gear #28): Waterys cleanses one ailment at the start of her turn!
	if actor_mid == GameState.WATERYS_MEMBER and GameState.has_tidebinder_shawl_equipped() and not ailment_by.is_empty():
		var cleanse_id: int = GameState.WATERYS_MEMBER if ailment_by.has(GameState.WATERYS_MEMBER) else int(ailment_by.keys()[0])
		ailment_by.erase(cleanse_id)
		shawl_cleansed_count += 1
	_sync_actor_legacy()
	_show_menu()


# Show the reveal after the damage message, then resume exactly that turn.
func _reveal_king(resume: String) -> bool:
	for foe in foes:
		if not foe.get("vampire", false) or not foe.erase("reveal"): continue
		foe.name = "Vampire Lord"
		foe.flash = 0.0
		foe.swirl = KingBat.DURATION
		_sync_primary_foe()
		AudioManager.fade_boss_phase()
		AudioManager.play_battle("enemy_roost")
		_show_msg("King Bat is a vampire lord!", "A swirl of bats. A very fine cape.", resume)
		return true
	return false


func _after_ally() -> void:
	if _reveal_king("after_ally"): return
	if _begin_exec_transform(): return
	if _all_foes_dead():
		_advance_win()
		return
	if _all_party_down():
		_lose_battle()
		return
	if Windup.react(self): return
	turn_pos += 1
	_start_ally_turn()


func _start_enemy_phase() -> void:
	if pocketwatch_free_round:
		pocketwatch_free_round = false
		AudioManager.play_battle("pocketwatch")
		_show_msg("Concierge's Pocketwatch chimes!", "Party strikes first on Turn 1!", "begin_party")
		return
	enemy_turn_pos = 0
	_enemy_step()


func _enemy_step() -> void:
	if _all_party_down():
		_lose_battle()
		return
	var hp: Array = []
	for foe in foes: hp.append(int(foe.get("hp", 0)))
	enemy_turn_pos = CombatRules.next_living(hp, enemy_turn_pos)
	if enemy_turn_pos >= foes.size():
		_end_round()
		return
	var current: Dictionary = foes[enemy_turn_pos]
	if current.has("skip"):
		_show_msg("%s: %s!" % [current.name, current.skip], "Misses one turn.", "next_enemy")
		current.erase("skip")
		return
	_enemy_act()


func _summon_foe(ekey: String, little_bat := false) -> bool:
	## Exact SNES summon() (main.c:683-689): fills the first dead or empty foe slot up to 3 foes.
	var slot_idx := -1
	for i in range(3):
		if i >= foes.size() or int(foes[i].get("hp", 0)) <= 0:
			slot_idx = i
			break
	if slot_idx < 0:
		return false
	var edata := DataStore.get_enemy(ekey)
	if edata.is_empty():
		return false
	var starting_hp := EnemyHealth.starting_hp(edata, 12)
	var entry := {
		"key": ekey,
		"name": str(edata.get("name", "Foe")),
		"hp": starting_hp,
		"max_hp": starting_hp,
		"phase_max_hp": starting_hp,
		"atk": int(edata.get("atk", 4)),
		"def": int(edata.get("def", 0)),
		"xp": int(edata.get("xp", 5)),
		"gold": int(edata.get("gold", 3)),
		"drop_item": int(edata.get("drop_item", 0)),
		"drop_gear": int(edata.get("drop_gear", -1)),
		"drop_pct": int(edata.get("drop_pct", 0)),
		"behaviour": int(edata.get("behaviour", 0)),
		"big": int(edata.get("big", 0)),
		"no_run": bool(edata.get("no_run", false)),
		"weak": 0,
		"weakness_revealed": false,
		"sunder_user": -1,
		"sunder_turns": 0,
		"flash": 0.0
	}
	if little_bat:
		entry.name = "Little Bat"
		entry.hp = 4
		entry.max_hp = entry.hp
		entry.phase_max_hp = entry.hp
		entry.skip = "Flutters into place"
	if slot_idx < foes.size():
		foes[slot_idx] = entry
	else:
		foes.append(entry)
	_last_summon_slot = slot_idx
	return true


# Return actual HP lost, or -1 for a dodge. Multi-target moves consume one
# weakening charge per living target, in the same order as ordinary hits.
func _hurt_member(foe: Dictionary, mid: int, extra: int = 0) -> int:
	var hit := CombatRules.enemy_hit(int(foe.get("atk", 4)), extra,
		GameState.member_def(mid), int(foe.get("weak", 0)), int(shell_by.get(mid, 0)),
		int(shell_turns_by.get(mid, 0)) > 0, int(guard_by.get(mid, 0)), sanctuary_turns > 0, ultimate_protection if ultimate_protection_rounds>0 else 0.0)
	foe["weak"] = hit.weak
	if hit.damage<0:return -1
	var loss:=GameState.damage_member(mid,hit.damage)
	if loss > 0 and workshop.rescue(mid):
		AudioManager.play_battle("rescue")
	if loss>0 and GameState.member_alive(mid) and counter_by.has(mid):
		AudioManager.play_battle("counter")
		var counter := workshop.damage(foe, roundi(loss*float(counter_by[mid])), "neutral", false)
		foe.hp = maxi(0, int(foe.hp) - KingBat.limit_damage(foe, counter))
		counter_by.erase(mid)
	return loss


func _enemy_act() -> void:
	var f: Dictionary = foes[enemy_turn_pos]
	var beh := int(f.get("behaviour", 0))
	var fname := str(f.get("name", "Foe"))
	if f.get("key","") == "moonpaw":
		match b_turn % 4:
			0, 3:
				f["moonpaw_pose"] = "attack"
				_pattern_hit("enemy_attack", f, "Moonpaw: Pounce!", 4)
			1:
				f["moonpaw_pose"] = "inhale"
				_start_enemy_motion("enemy_inhale", enemy_turn_pos, [enemy_turn_pos], false, false, "moonpaw")
				AudioManager.play_battle("enemy_inhale")
				_show_msg("Moonpaw: Moonrise!", "The whole pond goes quiet...", "next_enemy")
			2:
				f["moonpaw_pose"] = "howl"
				var hit_slots := _living_party_slots()
				var total := 0
				for mid in party_ids:
					if not GameState.member_alive(mid):
						continue
					var tide_raw := maxi(int(f.get("atk", 18)) + 10, roundi(float(GameState.member_max_hp(mid)) * 1.20) + GameState.member_def(mid) / 2)
					var loss := _hurt_member(f, mid, tide_raw - int(f.get("atk", 18)))
					if loss >= 0:
						total += loss
				hero_flash = 0.28
				_start_enemy_motion("enemy_sonic_shriek", enemy_turn_pos, hit_slots, true, false, "moonpaw")
				AudioManager.play_battle("enemy_sonic_shriek")
				_show_msg("Moonpaw: High Tide Howl!", "%d damage to the party!" % total, "next_enemy")
		return
	if _pattern_enemy_act(f, beh):
		return
	if str(f.get("key","")) == "kingbat":
		var phase := b_turn % 4
		# Keep the warning/Guard pair even if he changes shape mid-cycle.
		if f.get("vampire", false):
			if phase == 0:
				f.lunging = true
				var target := _pick_enemy_target(f)
				# A gentler bite pays for the lost action. Guard still
				# reduces its damage even when it prevents the charm.
				var first_bite: bool = not f.has("charm_round")
				var can_charm: bool = first_bite and guard_by.get(target, 0) == 0 and sanctuary_turns == 0
				var loss := _hurt_member(f, target, -2 if first_bite else 1)
				var healed := mini(3, maxi(0, loss / 2)) if f.hp > 0 else 0
				f.hp = mini(int(f.max_hp), f.hp + healed)
				_sync_primary_foe()
				if loss > 0: hero_flash = 0.25
				_start_enemy_motion("enemy_velvet_bite", enemy_turn_pos, _party_slot_array(target), true, loss < 0, "kingbat")
				AudioManager.play_battle("enemy_drain" if loss >= 0 else "enemy_dodge")
				var who := GameState.member_name(target)
				var detail := who + " dodges!" if loss < 0 else "%d to %s. Drained %d HP." % [loss, who, healed]
				# The next party turn precedes the warning, never the Shriek.
				if can_charm and loss > 0 and f.hp > 0 and GameState.member_alive(target):
					f.charmed_mid = target
					f.charm_round = b_turn + 1
				_show_msg(fname + ": Velvet Bite!", detail, "next_enemy")
				return
			if phase == 3:
				f.cape = true
				_start_enemy_motion("enemy_cape_guard", enemy_turn_pos, [enemy_turn_pos], false, false, "kingbat")
				AudioManager.play_battle("enemy_shell_glow")
				# One replacement, never a second live escort. Allow a full
				# party turn before the newcomer can attack.
				var title := fname + ": Cape Guard!"
				var escorted := foes.any(func(foe): return foe.key == "bat" and foe.hp > 0)
				if not escorted and not f.has("called_bat") and _summon_foe("bat", true):
					f.called_bat = true
					title = "Cape Guard! A bat swoops in!"
					AudioManager.play_battle("enemy_roost")
				_show_msg(title, "Next hit loses up to 3 damage.", "next_enemy")
				return
		if phase == 1:
			_start_enemy_motion("enemy_inhale", enemy_turn_pos, [enemy_turn_pos], false, false, "kingbat")
			AudioManager.play_battle("enemy_inhale")
			_show_msg(fname + " draws a deep breath!", "Sonic Shriek next turn - Guard!", "next_enemy")
			return
		if phase == 2:
			var shriek_slots := _living_party_slots()
			var total := 0
			for mid in party_ids:
				if GameState.member_alive(mid):
					var braced := int(guard_by.get(mid,0)) == 1 or sanctuary_turns > 0
					total += maxi(0,_hurt_member(f,mid,-2 if braced else 10))
			_start_enemy_motion("enemy_sonic_shriek", enemy_turn_pos, shriek_slots, true, false, "kingbat")
			AudioManager.play_battle("enemy_sonic_shriek")
			_show_msg(fname + " unleashes Sonic Shriek!", "%d party damage. Guard muffles the blast." % total, "next_enemy")
			return
		if phase == 3:
			var helpers := 0
			for helper in foes:
				if str(helper.get("key",""))=="bat" and int(helper.get("hp",0))>0: helpers+=1
			if helpers<2 and _summon_foe("bat"):
				_start_enemy_motion("enemy_roost", enemy_turn_pos, _summon_target_slots(), false, false, "kingbat")
				AudioManager.play_battle("enemy_roost")
				_show_msg(fname + " calls the roost!", "A Grumpy Bat joins the fight.", "next_enemy")
				return
	# Exact SNES main.c:800: Gull Captain (beh 4) whistles for another Sky Gull every 3rd turn when a slot is free!
	if beh == 4 and (b_turn % 3) == 2 and _summon_foe("gull"):
		_start_enemy_motion("enemy_whistle", enemy_turn_pos, _summon_target_slots(), false, false, str(f.get("key", "")))
		AudioManager.play_battle("enemy_whistle")
		_show_msg("%s whistles!" % fname, "Another gull dives in.", "next_enemy")
		return
	# Exact SNES main.c:800: Shade Warden (beh 7) summons a Candle Wisp every 3rd turn when a slot is free!
	if beh == 7 and (b_turn % 3) == 2 and _summon_foe("wisp"):
		_start_enemy_motion("enemy_candle_wisp", enemy_turn_pos, _summon_target_slots(), false, false, str(f.get("key", "")))
		AudioManager.play_battle("enemy_candle_wisp")
		_show_msg("%s calls a wisp!" % fname, "A Candle Wisp floats in.", "next_enemy")
		return
	# Exact SNES main.c:693-711: Drill Foreman (beh 5) 4-turn boss pattern!
	var foreman_drill := false
	if beh == 5:
		var phase := b_turn & 3
		if phase == 1:
			_start_enemy_motion("enemy_wind_up", enemy_turn_pos, [enemy_turn_pos], false, false, str(f.get("key", "")))
			AudioManager.play_battle("enemy_wind_up")
			_show_msg("%s winds up!" % fname, "(Guard now!)", "next_enemy")
			return
		elif phase == 2:
			var drill_slots := _living_party_slots()
			var total_dmg := 0
			var hit_any := false
			for mid in party_ids:
				if not GameState.member_alive(mid):
					continue
				var loss := _hurt_member(f, mid, 3)
				if loss >= 0:
					total_dmg += loss
					hit_any = true
			if hit_any:
				hero_flash = 0.28
			_start_enemy_motion("enemy_mega_drill", enemy_turn_pos, drill_slots, true, not hit_any, str(f.get("key", "")))
			AudioManager.play_battle("enemy_mega_drill")
			_show_msg("MEGA DRILL!", "Hits everyone! (%d total)" % total_dmg, "next_enemy")
			return
		elif phase == 3 and _summon_foe("drone"):
			_start_enemy_motion("enemy_deploy_drone", enemy_turn_pos, _summon_target_slots(), false, false, str(f.get("key", "")))
			AudioManager.play_battle("enemy_deploy_drone")
			_show_msg("%s deploys a drone!" % fname, "A Frost Drone hovers in.", "next_enemy")
			return
		foreman_drill = true
	# Exact SNES main.c:802-803: Wisp (beh 3) heals an injured ally below 50% HP
	if beh == 3:
		for j in range(foes.size()):
			if j != enemy_turn_pos and int(foes[j].get("hp", 0)) > 0 and int(foes[j].get("hp", 0)) < int(foes[j].get("max_hp", 1)) / 2:
				foes[j]["hp"] = mini(int(foes[j].get("max_hp", 1)), int(foes[j].get("hp", 0)) + 10)
				_start_enemy_motion("enemy_heal_friend", enemy_turn_pos, [j], false, false, str(f.get("key", "")))
				AudioManager.play_battle("enemy_heal_friend")
				_show_msg("%s heals a friend!" % fname, "%s +10 HP." % str(foes[j].get("name", "Foe")), "next_enemy")
				return

	var target_mid := _pick_enemy_target(f)
	if target_mid < 0:
		_lose_battle()
		return
	if beh == 6 and randi() % 10 < 3:
		GameState.member_set_en(target_mid, maxi(0, GameState.member_en(target_mid) - 2))
		_start_enemy_motion("enemy_complaint", enemy_turn_pos, _party_slot_array(target_mid), true, false, str(f.get("key", "")))
		AudioManager.play_battle("enemy_complaint")
		_show_msg(fname + " files a complaint!", GameState.member_name(target_mid) + " loses 2 EN.", "next_enemy")
		return

	# Exact SNES main.c:805: Sky Gull (beh 1) has a 30% chance to snatch 2..5 gold!
	if beh == 1 and GameState.gold > 0 and (randi() % 10) < 3:
		var stolen := mini(GameState.gold, 2 + (randi() % 4))
		GameState.gold -= stolen
		_start_enemy_motion("enemy_snatch", enemy_turn_pos, _party_slot_array(target_mid), true, false, str(f.get("key", "")))
		AudioManager.play_battle("enemy_snatch")
		_show_msg("%s snatches gold!" % fname, "It took %d gold!" % stolen, "next_enemy")
		return

	var dmg := _hurt_member(f, target_mid, 4 if foreman_drill else 0)
	var fkey := str(f.get("key", ""))
	var atk_move := "enemy_drill" if foreman_drill else ("boss_kingbat_drain" if fkey == "kingbat" else ("enemy_drain" if beh in [2, 7] else "enemy_attack"))
	_start_enemy_motion(atk_move, enemy_turn_pos, _party_slot_array(target_mid), true, dmg < 0, fkey)
	if dmg < 0:
		AudioManager.play_battle("enemy_dodge")
		_show_msg("%s attacks!" % fname, "%s dodges!" % GameState.member_name(target_mid), "next_enemy")
		return
	if target_mid == 0:
		hero_flash = 0.25

	AudioManager.play_battle("enemy_drill" if foreman_drill else ("enemy_drain" if beh in [2, 7] else "enemy_attack"))
	var suffix := "." if GameState.member_hp(target_mid) > 0 else "! Down!"
	if (beh == 2 or beh == 7) and dmg > 0:
		f["hp"] = mini(int(f.get("max_hp", 1)), int(f.get("hp", 0)) + dmg / 2)
		suffix += " Drained!"
	var atk_title := ("%s uses Drill!" % fname) if foreman_drill else ("%s attacks!" % fname)
	_show_msg(atk_title, "%d to %s%s" % [dmg, GameState.member_name(target_mid), suffix], "next_enemy")


func _enemy_after() -> void:
	if _all_party_down():
		_lose_battle()
		return
	if _reveal_king("next_enemy"): return
	if _begin_exec_transform():return
	if _all_foes_dead():
		_advance_win()
		return
	enemy_turn_pos += 1
	if enemy_turn_pos >= foes.size():
		_end_round()
	else:
		_enemy_step()


func _end_round() -> void:
	b_turn += 1
	for mid in party_ids:
		var tick := CombatRules.round_member(GameState.member_alive(mid), GameState.member_en(mid),
			GameState.member_max_en(mid), int(shell_turns_by.get(mid, 0)))
		guard_by[mid] = tick.guard
		GameState.member_set_en(mid, tick.energy)
		shell_turns_by[mid] = tick.shell_turns
	ultimate_protection_rounds=maxi(0,ultimate_protection_rounds-1)
	if ultimate_protection_rounds==0: ultimate_protection=0.0
	if sanctuary_turns > 0:
		sanctuary_turns -= 1
	if is_tidebinder_battle() and tidebinder_pending_swap:
		tidebinder_pending_swap = false
		tidebinder_era = 2 if tidebinder_era == 0 else 0
	_start_round()


func _all_foes_dead() -> bool:
	for f in foes:
		if int(f.get("hp", 0)) > 0:
			return false
	return true


func _all_party_down() -> bool:
	for mid in party_ids:
		if GameState.member_alive(mid):
			return false
	return true


func _lose_battle() -> void:
	_settle_ultimate_charge(false)
	AudioManager.play_sfx("cancel")
	msg1 = "The party is worn out..."
	msg2 = "Confirm: retry from last save"
	bstate = "lose"
	_refresh_ui()


func _advance_win() -> void:
	if win_step>=2:return
	if win_step==0:
		win_step=1 # Mark before any reward callbacks: exactly one payout/card.
		_settle_ultimate_charge(true)
		var total_xp:=0;var total_gold:=0;var rewards:Dictionary={};var living:Array=[];var loot:Array=[]
		drop_item_won=0;drop_gear_won=-1
		for foe in foes:
			total_xp+=int(foe.get("xp",0));total_gold+=int(foe.get("gold",0))
			if randi()%100<int(foe.get("drop_pct",0)):
				var gear:=int(foe.get("drop_gear",-1));var item:=int(foe.get("drop_item",0))
				if gear>=0 and not GameState.gear_owned.has(gear):
					drop_gear_won=gear
				elif item>0 and int(GameState.inv.get(item,0))<9:
					drop_item_won=item
		if drop_gear_won>=0:
			GameState.give_gear(drop_gear_won);loot.append("Found "+str(DataStore.get_gear(drop_gear_won).get("name","Gear")))
		elif drop_item_won>0:
			GameState.give_item(drop_item_won,1);loot.append("Found "+str(DataStore.get_item(drop_item_won).get("name","Item")))
		GameState.gold=mini(9999,GameState.gold+total_gold)
		for mid in party_ids:
			if not GameState.member_alive(mid):continue
			living.append(mid)
			GameState.award_xp(mid,total_xp)
			if GameState.last_level_rewards.has(mid):rewards[mid]=GameState.last_level_rewards[mid].duplicate(true)
		GameState.revive_party_after_win() # Deliberately AFTER the living-XP check.
		if not is_instance_valid(_victory_card):
			_victory_card=preload("res://scripts/level_victory_card.gd").new();add_child(_victory_card)
		_victory_card.configure(total_xp,total_gold,rewards,party_ids,living,loot)
		msg1="Victory!";msg2="Got %d XP and %d gold."%[total_xp,total_gold]
		bstate="win"
		AudioManager.play_victory()
		_refresh_ui()
		return
	if is_instance_valid(_victory_card):
		if _victory_card.advance(): return
		_victory_card.hide()
	AudioManager.leave_victory()
	win_step=2
	# Done -> back to world
	if enemy_slot == 255:
		GameState.foe_down = true
	else:
		if enemy_key == "mimic":
			for chest in DataStore.get_map(GameState.map_id).get("chests", []):
				if chest.kind == "mimic" and int(chest.id) == enemy_slot:
					GameState.chests_open[enemy_slot] = true
					break
		GameState.foes_dead[enemy_slot] = true
		for foe in DataStore.get_map(GameState.map_id).get("foes",[]):
			if int(foe.get("slot",-1))==enemy_slot and foe.has("guard_flag"):
				GameState.flags[str(foe.guard_flag)] = true
	GameState.save_game()
	active = false
	visible = false
	battle_ended.emit("win", enemy_slot)


func step_confirm() -> void:
	if not active:
		return
	if bstate == "menu":
		_activate_menu()
	elif bstate == "items":
		_select_item()
	elif bstate == "target":
		_confirm_target()
	elif bstate == "msg":
		motion = null
		for foe in foes:
			foe.erase("moonpaw_pose")
			if not foe.get("vampire", false): continue
			foe.erase("swirl")
			foe.erase("lunging")
		match b_after:
			"exec_transform":
				_summon_foe("the_winter_root" if active_boss_id=="founder" else "frostbyte_ex")
				_sync_primary_foe()
				if active_boss_id=="founder": _show_msg("He leaps into the seed:","THE WINTER ROOT wakes!","after_ally")
				else: _show_msg("He climbs into the Q4", "Mech: FROSTBYTE EX!", "after_ally")
			"begin_party":
				_start_round()
			"menu":
				bstate = _return_state
				_refresh_ui()
			"after_ally":
				_after_ally()
			"next_enemy":
				_enemy_after()
			"round_end":
				_end_round()
			_:
				_show_menu()
	elif bstate == "win":
		_advance_win()
	elif bstate == "run":
		active = false
		visible = false
		battle_ended.emit("run", enemy_slot)
	elif bstate == "lose":
		active = false
		visible = false
		battle_ended.emit("lose", enemy_slot)


func _cancel_current() -> void:
	if bstate == "target" or (bstate == "msg" and b_after == "menu"):
		bstate = _return_state
	elif bstate == "items" or (bstate == "menu" and menu_layer != 0):
		_remember_selection()
		var origin := ITEM_CODE if bstate == "items" else menu_layer
		bstate = "menu"
		_build_menu()
		menu_sel = menu_list.find(origin)
	else:
		return
	AudioManager.play_sfx("cancel")
	_refresh_ui()


func _process(delta: float) -> void:
	if not active:
		return
	if bstate == "timing":
		if _focus_paused: return
		_sync_attack_clock()
		if not InputPrompts.any_qte_pressed(): attack_timing.release()
	elif motion != null:
		_advance_motion(delta)
	if spring_rain != null and not _focus_paused:
		advance_visual(spring_rain, delta)
		if spring_rain.phase >= 1 or SettingsManager.battle_animation == "off":
			spring_rain = null
	_enemy_bars.advance(delta)
	anim_t += delta
	if is_tidebinder_battle():
		var target_blend := 0.0 if tidebinder_era == 0 else 1.0
		tidebinder_vis_blend = move_toward(tidebinder_vis_blend, target_blend, delta * 4.5)
	if enemy_flash > 0.0:
		enemy_flash = maxf(0.0, enemy_flash - delta)
	if hero_flash > 0.0:
		hero_flash = maxf(0.0, hero_flash - delta)
	for f in foes:
		if f.has("swirl") and not _focus_paused:
			f.swirl = maxf(0.0, f.swirl - delta)
		if float(f.get("flash", 0.0)) > 0.0:
			f["flash"] = maxf(0.0, float(f["flash"]) - delta)
	queue_redraw()


func modern_art() -> bool:
	return not force_classic and SettingsManager.art_style == "v2" and AssetStore.has_art_v2


func _classic_boss_rect(tex: Texture2D, pose: Rect2, delta: Vector2) -> Rect2:
	var frame := BossPose.frame_rect(tex,pose)
	return Rect2(frame.position*0.5+delta,frame.size*0.5)


func moonpaw_pose(foe: Dictionary, is_hit: bool) -> String:
	if is_hit: return "hit"
	var posed := str(foe.get("moonpaw_pose", ""))
	if not posed.is_empty(): return posed
	if b_turn % 4 == 2 and bstate != "win": return "inhale"
	return "idle"


func _classic_foe_frame(key: String, hit: bool) -> Texture2D:
	if key == "moonpaw": return MOONPAW.battle_frame("hit" if hit else "idle")
	if DataStore.get_map(GameState.map_id).has("spire_floor"):
		return AssetStore.get_v2_battle_foe_frame(key, hit)
	return AssetStore.get_prop_sprite(key, int(anim_t * 4.0) % 2)


func _draw() -> void:
	if not active:
		return
	# When Modern Pixel v2 BattleStage is active on layer 0, BattleView only renders the crisp UI panel on UILayer!
	if modern_art():
		return
	# Subtle battle arena tint over the live classic field
	draw_rect(Rect2(0, 0, 384, 126), Color(0.04, 0.08, 0.14, 0.25))

	# Party on the left, facing right.
	var slots := [Vector2(76, 84), Vector2(124, 88), Vector2(168, 82)]
	var origin := Vector2.ZERO
	var ends := PackedVector2Array()
	if motion != null and motion.phase > -1:
		for i in range(3):
			var foe_target := foe_point(i,true,motion.from_foe)
			var ally_point: Vector2 = slots[i] + Vector2(8, 0)
			if motion.actor == i:
				origin = foe_target if motion.from_foe else ally_point
			ends.append(foe_target if motion.hostile != motion.from_foe else ally_point)
	for i in range(mini(party_ids.size(), 3)):
		var mid := party_ids[i]
		if not GameState.member_alive(mid):
			continue
		var flash: float = hero_flash if mid == 0 else 0.0
		if flash > 0.0 and int(anim_t * 24.0) % 2 == 0:
			continue
		var posv: Vector2 = slots[i]
		var ally_acting := not ends.is_empty() and not motion.from_foe and motion.actor == i
		var ally_hit := not ends.is_empty() and motion.from_foe and motion.hostile and not motion.dodged and motion.phase >= 0.0 and i in motion.targets
		if not ends.is_empty() and not motion.from_foe: posv += motion.party_offset(i)
		if ally_acting:
			posv += motion.offset(origin, ends[motion.targets[0]])
		if ally_hit:
			posv += motion.recoil(i)
		var fi := AssetStore.get_character_frame(GameState.member_role(mid), 3, int(anim_t * 3.0) % 2)
		if GameState.member_role(mid) == "warlock":
			fi.tex = AssetStore.warlock_battle_frame(motion.phase if ally_acting else -1.0)
		var acol := Color.WHITE.lerp(motion.tint, 0.42 * (1.0 - motion.phase)) if ally_hit else Color.WHITE
		draw_texture_rect(fi["tex"], Rect2(posv.x, posv.y - 16.0, 16.0, 32.0), false, acol)
	if GameState.dog_shown():
		var dtex := AssetStore.get_prop_sprite("dog", int(anim_t * 4.0) % 2)
		draw_texture_rect(dtex, Rect2(52, 90, 16, 16), false)

	# Foe groups on the right.
	for i in range(mini(foes.size(), 3)):
		var f: Dictionary = foes[i]
		if int(f.get("hp", 0)) <= 0:
			continue
		var is_hit := float(f.get("flash", 0.0)) > 0.0
		var foe_acting := not ends.is_empty() and motion.from_foe and motion.actor == i
		var shouting := not ends.is_empty() and not motion.from_foe and motion.spell_id == 6 and i in motion.targets
		if is_hit and not shouting and int(anim_t * 24.0) % 2 == 0:
			continue
		var bob := 2.0 if (int(anim_t * 4.0) % 2 == 1 and not is_hit) else 0.0
		var body := boss_body(i,true)
		if str(f.get("key", "")) == "tidebinder":
			var ptex := BattleStage.foe_frame("tidebinder", is_hit and tidebinder_era == 0,0)
			var ftex2 := BattleStage.foe_frame("tidebinder", is_hit and tidebinder_era == 2,2)
			var pa := get_tidebinder_twin_alpha("past")
			var fa := get_tidebinder_twin_alpha("future")
			var ppos := Vector2(0,bob if tidebinder_era==0 else 0.0)
			var fpos := Vector2(0,bob if tidebinder_era==2 else 0.0)
			if foe_acting:
				var aoff := motion.offset(origin, ends[motion.targets[0]])
				if tidebinder_era == 0: ppos += aoff
				else: fpos += aoff
			if shouting or (is_hit and not ends.is_empty() and not motion.from_foe):
				if tidebinder_era == 0: ppos += motion.recoil(i)
				else: fpos += motion.recoil(i)
			var pcol := Color(1.0, 0.85, 0.58, pa) if tidebinder_era != 0 else Color(1.0, 1.0, 1.0, pa)
			var fcol := Color(0.65, 0.88, 1.0, fa) if tidebinder_era != 2 else Color(1.0, 1.0, 1.0, fa)
			draw_texture_rect(ftex2, _classic_boss_rect(ftex2,boss_body(i,true,2),fpos), false, fcol)
			draw_texture_rect(ptex, _classic_boss_rect(ptex,boss_body(i,true,0),ppos), false, pcol)
			continue
		var human := bool(f.get("vampire", false)) and not f.has("reveal")
		var ftex: Texture2D
		if human: ftex = KingBat.frame(f,is_hit)
		elif f.get("key", "") == "moonpaw": ftex = MOONPAW.battle_frame(moonpaw_pose(f, is_hit))
		elif body.size.y>0: ftex = BattleStage.foe_frame(f.key,is_hit,tidebinder_era)
		else: ftex = _classic_foe_frame(str(f.get("key","mossling")),is_hit)
		var posv := Vector2(0,bob)
		var color := Color.WHITE
		if foe_acting:
			posv += motion.offset(origin, ends[motion.targets[0]])
			if motion.phase < 0.0:
				color = color.lerp(motion.tint, 0.25 * (1.0 + motion.phase))
		if not ends.is_empty() and not motion.from_foe and motion.hostile and i in motion.targets and (is_hit or motion.spell_id == 6):
			posv += motion.recoil(i)
			if motion.spell_id != 6: color = color.lerp(motion.tint, 0.4)
		var dest := _classic_boss_rect(ftex,body,posv) if body.size.y>0 else Rect2(foe_foot(i,true)/2-Vector2(10,20)+posv,Vector2(20,20))
		Windup.draw_foe(self, f, ftex, dest, color, anim_t, 0.5)
		if f.get("swirl", 0.0) > 0:
			KingBat.draw_swarm(self, body.get_center()/2+posv, body.size.y/2, f.swirl)
	if spring_rain != null:
		var allies := PackedVector2Array()
		for slot in slots:
			allies.append(slot + Vector2(8,0))
		spring_rain.draw(self, Vector2.ZERO, allies, 1.0)
	if not ends.is_empty(): motion.draw(self, origin, ends, 1.0)

	# Live animated target arrow over whoever is currently targeted on the Classic stage (foes, bosses, or allies!)
	var arrow_rect := get_classic_target_arrow_rect()
	if arrow_rect.size.x > 0.0 and not target_has_floating_arrow():
		var is_ally := (target_mode == "ally")
		var atex := AssetStore.get_battle_target_arrow_tex(is_ally, int(anim_t * 6.0) % 2)
		if atex != null:
			draw_texture_rect(atex, arrow_rect, false)


func handle_input() -> bool:
	if not active:
		return false
	if bstate == "timing": return true
	if _timing_input_blocked:
		if not InputPrompts.any_qte_pressed() and not Input.is_action_pressed("cancel") and Engine.get_process_frames() > _timing_resolved_frame:
			_timing_input_blocked = false
		return true
	if bstate == "win":
		if Input.is_action_just_pressed("confirm"): step_confirm()
		return true
	if bstate == "menu":
		if Input.is_action_just_pressed("cancel"):
			_cancel_current()
		elif Input.is_action_just_pressed("move_up") and menu_sel >= MENU_COLS:
			menu_sel -= MENU_COLS
			AudioManager.play_sfx("move")
			_refresh_ui()
		elif Input.is_action_just_pressed("move_down") and menu_sel + MENU_COLS < menu_list.size():
			menu_sel += MENU_COLS
			AudioManager.play_sfx("move")
			_refresh_ui()
		elif Input.is_action_just_pressed("move_left") and (menu_sel % MENU_COLS) > 0:
			menu_sel -= 1
			AudioManager.play_sfx("move")
			_refresh_ui()
		elif Input.is_action_just_pressed("move_right") and (menu_sel % MENU_COLS) + 1 < MENU_COLS and menu_sel + 1 < menu_list.size():
			menu_sel += 1
			AudioManager.play_sfx("move")
			_refresh_ui()
		elif Input.is_action_just_pressed("confirm"):
			step_confirm()
	elif bstate == "items":
		if Input.is_action_just_pressed("move_up") and item_sel >= MENU_COLS:
			item_sel -= MENU_COLS
			AudioManager.play_sfx("move")
			_refresh_ui()
		elif Input.is_action_just_pressed("move_down") and item_sel + MENU_COLS < item_ids.size():
			item_sel += MENU_COLS
			AudioManager.play_sfx("move")
			_refresh_ui()
		elif Input.is_action_just_pressed("move_left") and (item_sel % MENU_COLS) > 0:
			item_sel -= 1
			AudioManager.play_sfx("move")
			_refresh_ui()
		elif Input.is_action_just_pressed("move_right") and (item_sel % MENU_COLS) + 1 < MENU_COLS and item_sel + 1 < item_ids.size():
			item_sel += 1
			AudioManager.play_sfx("move")
			_refresh_ui()
		elif Input.is_action_just_pressed("cancel"):
			_cancel_current()
		elif Input.is_action_just_pressed("confirm"):
			step_confirm()
	elif bstate == "target":
		if Input.is_action_just_pressed("move_up") or Input.is_action_just_pressed("move_left"):
			move_target_cursor(-1)
		elif Input.is_action_just_pressed("move_down") or Input.is_action_just_pressed("move_right"):
			move_target_cursor(1)
		elif Input.is_action_just_pressed("cancel"):
			_cancel_current()
		elif Input.is_action_just_pressed("confirm"):
			step_confirm()
	else:
		if Input.is_action_just_pressed("confirm") or Input.is_action_just_pressed("cancel"):
			step_confirm()
	return true


# Source main.c enemyAct phases 6/7. Return false only for an ordinary attack.
func _pattern_enemy_act(f: Dictionary, beh: int) -> bool:
	if beh >= 60 and beh < 80:
		return MossBattle.act(self, f, beh)
	var name := str(f.get("name", "Foe"))
	var phase3 := b_turn % 3
	var phase4 := b_turn & 3
	match beh:
		31:
			if phase3 == 2: _pattern_party_hit("enemy_regression", f, "QA: Regression suite!", 0)
			else: _pattern_hit("enemy_cannot_reproduce", f, "QA: Cannot reproduce!", 3)
		32:
			if phase3 == 1: _pattern_party_hit("enemy_update", f, "Mandatory update!", 1)
			else: _pattern_hit("enemy_downtime", f, "Unscheduled downtime!", 3)
		8:
			if phase3 == 0:
				var mid := _pick_enemy_target(f)
				f["marked_member"] = mid
				_start_enemy_motion("enemy_scan", enemy_turn_pos, _party_slot_array(mid), true, false, str(f.get("key", "")))
				AudioManager.play_battle("enemy_scan")
				_show_msg(name + " scans...", GameState.member_name(mid) + " is locked on!", "next_enemy")
			elif phase3 == 1:
				var mid := int(f.get("marked_member", -1))
				if mid not in party_ids or not GameState.member_alive(mid):
					mid = _pick_enemy_target(f)
				f.erase("marked_member")
				_pattern_hit("enemy_laser", f, name + ": LASER!", 8, mid)
			elif not _pattern_summon("enemy_backup", "drone", name + ": backup!", "A Frost Drone flies in."):
				return false
		9:
			if phase4 == 1 and int(f.hp) < int(f.max_hp):
				f.hp = mini(int(f.max_hp), int(f.hp) + 30)
				_start_enemy_motion("enemy_buy_pass", enemy_turn_pos, [enemy_turn_pos], false, false, str(f.get("key", "")))
				AudioManager.play_battle("enemy_buy_pass")
				_show_msg(name + " buys a Pass!", "It heals 30 HP.", "next_enemy")
			elif phase4 == 2:
				_start_enemy_motion("enemy_finale_warning", enemy_turn_pos, [enemy_turn_pos], false, false, str(f.get("key", "")))
				AudioManager.play_battle("enemy_finale_warning")
				_show_msg(name + ": FINALE soon!", "(Guard now!)", "next_enemy")
			elif phase4 == 3:
				_pattern_party_hit("enemy_season_finale", f, name + ": SEASON FINALE!", 6)
			else:
				_pattern_hit("enemy_gift_slam", f, name + ": Gift Slam!", 2)
		10:
			if phase3 == 1:
				_pattern_party_hit("enemy_review", f, name + ": REVIEW TIME!", 0, 3, true)
			elif phase3 != 2 or not _pattern_summon("enemy_manager", "manager", name + " calls a manager!", "A Middle Manager joins."):
				_pattern_hit("enemy_cold_memo", f, name + ": Cold Memo!", 2, -1, true)
		11:
			if phase3 == 0:
				_pattern_hit("enemy_cost_cutting", f, name + ": Cost Cutting!", 3, -1, false, true)
			elif phase3 == 2:
				if not _pattern_summon("enemy_security", "secbot", name + ": Security!", "A Security Bot rolls in."):
					_pattern_party_hit("enemy_q3_freeze", f, name + ": Q3 FREEZE!", 0)
			else:
				return false
		12:
			if phase4 == 1:
				_start_enemy_motion("enemy_charge_up", enemy_turn_pos, [enemy_turn_pos], false, false, str(f.get("key", "")))
				AudioManager.play_battle("enemy_charge_up")
				_show_msg(name + " charges up!", "Q4 PROJECTION next! Guard!", "next_enemy")
			elif phase4 == 2:
				_pattern_party_hit("enemy_projection", f, name + ": Q4 PROJECTION!", 8)
			elif phase4 == 3:
				_pattern_hit("enemy_layoff_laser", f, name + ": Layoff Laser!", 4, _weakest_enemy_target(f))
			else:
				_pattern_hit("enemy_takeover", f, name + ": Takeover!", 5)
		13:
			if phase4 == 1:
				_start_enemy_motion("enemy_paw_ground", enemy_turn_pos, [enemy_turn_pos], false, false, str(f.get("key", "")))
				AudioManager.play_battle("enemy_paw_ground")
				_show_msg(name + " paws the ground!", "STAMPEDE next! Guard!", "next_enemy")
			elif phase4 == 2:
				_pattern_party_hit("enemy_stampede", f, name + ": STAMPEDE!", 7)
			elif phase4 != 3 or not _pattern_summon("enemy_roar", "thornling", name + " roars!", "A Frost Thornling sprouts."):
				_pattern_hit("enemy_gore", f, name + ": Gore!", 5)
		14:
			if phase4 == 0 and GameState.gold > 0:
				var loss := mini(GameState.gold, 5 + randi() % 6)
				GameState.gold -= loss
				_start_enemy_motion("enemy_audit", enemy_turn_pos, _living_party_slots(), true, false, str(f.get("key", "")))
				AudioManager.play_battle("enemy_audit")
				_show_msg(name + ": AUDIT!", "He takes %d gold as a fee!" % loss, "next_enemy")
			elif phase4 == 1:
				_start_enemy_motion("enemy_raise_anchor", enemy_turn_pos, [enemy_turn_pos], false, false, str(f.get("key", "")))
				AudioManager.play_battle("enemy_raise_anchor")
				_show_msg("Grudge raises the anchor!", "ANCHOR DROP next! Guard!", "next_enemy")
			elif phase4 == 2:
				_pattern_party_hit("enemy_anchor_drop", f, "Grudge: ANCHOR DROP!", 8)
			elif phase4 != 3 or not _pattern_summon("enemy_all_hands", "deckhand", "Grudge: All hands!", "A Deckhand runs in."):
				_pattern_hit("enemy_tusk_jab", f, "Grudge: Tusk Jab!", 6)
		15:
			if phase4 == 1:
				_start_enemy_motion("enemy_frost_breath", enemy_turn_pos, [enemy_turn_pos], false, false, str(f.get("key", "")))
				AudioManager.play_battle("enemy_frost_breath")
				_show_msg(name + " breathes in...", "FROST NOVA next! Guard!", "next_enemy")
			elif phase4 == 2:
				_pattern_party_hit("enemy_frost_nova", f, name + ": FROST NOVA!", 4, 2)
			elif phase4 != 3 or not _pattern_summon("enemy_rime_wisp", "rimewisp", name + " calls a wisp!", "A Rime Wisp floats in."):
				_pattern_hit("enemy_chill_touch", f, name + ": Chill Touch!", 1, -1, true)
		16:
			if phase3 == 0:
				_pattern_hit("enemy_fine_print", f, name + ": Fine Print!", 4, -1, false, true)
			elif phase3 == 1:
				if not _pattern_summon("enemy_hired", "deckhand", name + ": You're hired!", "A Deckhand runs in."):
					_pattern_hit("enemy_golden_pen", f, name + ": Golden Pen!", 8)
			else:
				_pattern_hit("enemy_hostile_takeover", f, name + ": HOSTILE TAKEOVER!", 6, _weakest_enemy_target(f))
		18:
			if phase3 == 0:
				var mid := _pick_enemy_target(f)
				f["marked_member"] = mid
				_start_enemy_motion("enemy_flag_audit", enemy_turn_pos, _party_slot_array(mid), true, false, str(f.get("key", "")))
				AudioManager.play_battle("enemy_flag_audit")
				_show_msg("UNAUTHORIZED FREE HEALING!", GameState.member_name(mid) + " is flagged for audit!", "next_enemy")
			elif phase3 == 1:
				var mid := int(f.get("marked_member", -1))
				if mid not in party_ids or not GameState.member_alive(mid):
					mid = _pick_enemy_target(f)
				f.erase("marked_member")
				_pattern_hit("enemy_frost_beam", f, name + ": FROST BEAM!", 6, mid)
			elif not _pattern_summon("enemy_audit_backup", "drone", name + ": AUDIT BACKUP!", "A Frost Drone hovers in."):
				_pattern_hit("enemy_cooling_pulse", f, name + ": Cooling Pulse!", 3)
		19:
			if phase4 == 1:
				_start_enemy_motion("enemy_shell_glow", enemy_turn_pos, [enemy_turn_pos], false, false, str(f.get("key", "")))
				AudioManager.play_battle("enemy_shell_glow")
				_show_msg("Cinderkeeper's shell glows!", "EMBER QUAKE next! Guard!", "next_enemy")
			elif phase4 == 2:
				_pattern_party_hit("enemy_ember_quake", f, "Cinderkeeper: EMBER QUAKE!", 7)
			elif phase4 != 3 or not _pattern_summon("enemy_wake_wisp", "rimewisp", "Cinderkeeper wakes a wisp!", "A Rime Wisp drifts in."):
				_pattern_hit("enemy_shell_slam", f, "Cinderkeeper: Shell Slam!", 5)
		20:
			if phase3 == 0:
				_pattern_hit("enemy_todo_attack", f, "Placeholder: Steel Punch!", 3)
			elif phase3 == 1:
				_pattern_party_hit("enemy_missing_texture", f, "Placeholder: MISSING TEXTURE!", 2)
			else:
				var mimic_nm := str(DataStore.get_enemy(GameState.spire.last_enemy).get("name", "Mossling"))
				_pattern_hit("enemy_copy", f, "Placeholder copies %s!" % mimic_nm, 4)
		21:
			# Clockwork Concierge (F10 Warden): pulls time back to Present after each Past turn while pylons remain
			if concierge_era == 0 and concierge_pylons > 0:
				concierge_era = 1
				_pattern_hit("enemy_rewind", f, "Concierge rewinds to PRESENT!", 2)
			elif phase3 == 1 and concierge_pylons > 0:
				_start_enemy_motion("enemy_pylons", enemy_turn_pos, [enemy_turn_pos], false, false, str(f.get("key", "")))
				AudioManager.play_battle("enemy_pylons")
				_show_msg("Gear-Pylons hum (%d active)!" % concierge_pylons, "Shift to PAST to smash one!", "next_enemy")
			elif phase3 == 2:
				_pattern_party_hit("enemy_grand_chime", f, "Concierge: GRAND CHIME!", 4)
			else:
				_pattern_hit("enemy_pendulum", f, "Concierge: Pendulum Swing!", 3)
		22:
			# The Overdue Librarian (F15 Mid-Boss): unguarded hits raise Noise (+2); Noise >= 3 grants Noise Shield + Overdue Rage!
			var unguarded_cnt := 0
			for mid in party_ids:
				if GameState.member_alive(mid) and int(guard_by.get(mid, 0)) != 1:
					unguarded_cnt += 1
			if librarian_noise >= 3:
				_pattern_party_hit("enemy_silence", f, "OVERDUE RAGE! SILENCE! (Noise %d/5)" % librarian_noise, 10 + librarian_noise * 4)
				if unguarded_cnt > 0:
					librarian_noise = mini(5, librarian_noise + 1)
			elif phase3 == 0:
				var tgt := _pick_enemy_target(f)
				var was_guarded := int(guard_by.get(tgt, 0)) == 1
				_pattern_hit("enemy_shush", f, "Librarian: SHUSH! (Noise %d/5)" % librarian_noise, librarian_noise * 3, tgt)
				if not was_guarded:
					librarian_noise = mini(5, librarian_noise + 2)
					if librarian_noise >= 2:
						ailment_by[tgt] = "silenced"
			elif phase3 == 1:
				_pattern_party_hit("enemy_whisper", f, "Whispering Ledger! Guard to hush!", librarian_noise * 3)
				if unguarded_cnt >= 2:
					librarian_noise = mini(5, librarian_noise + 2)
			else:
				var tgt2 := _pick_enemy_target(f)
				var was_g2 := int(guard_by.get(tgt2, 0)) == 1
				_pattern_hit("enemy_book_drop", f, "Librarian: Overdue Book Drop!", 3 + librarian_noise * 3, tgt2)
				if not was_g2:
					librarian_noise = mini(5, librarian_noise + 2)
		23:
			# Tidebinder, the Twin Tide (F20 Warden):
			# Past Twin & Future Twin take turns becoming solid (100% opaque, targetable) while the other fades
			# to ~35% ghostly and surges +60% Tide Meter (0 -> 60% SHIFT warning -> 100% SURGE takeover).
			# Each twin uses distinct moves!
			tidebinder_frost_shield = maxi(0, tidebinder_frost_shield - 1)
			var unfaced_tide := 0
			var unfaced_lbl := ""
			if tidebinder_era == 0:
				tidebinder_future_tide = mini(100, tidebinder_future_tide + 60)
				unfaced_tide = tidebinder_future_tide
				unfaced_lbl = "Future Twin"
			else:
				tidebinder_past_tide = mini(100, tidebinder_past_tide + 60)
				unfaced_tide = tidebinder_past_tide
				unfaced_lbl = "Past Twin"
			tidebinder_pending_swap = false
			if unfaced_tide >= 100:
				# Ghostly twin bursts into visibility to unleash Twin Tide Surge, pushing the other twin to 60%!
				if tidebinder_era == 0:
					tidebinder_era = 2
					tidebinder_future_tide = 0
					tidebinder_past_tide = 60
				else:
					tidebinder_era = 0
					tidebinder_past_tide = 0
					tidebinder_future_tide = 60
				tidebinder_last_move = "%s: Twin Tide Surge" % unfaced_lbl
				f.hp = mini(int(f.max_hp), int(f.hp) + TIDE_SURGE_HEAL)
				_sync_primary_foe()
				_pattern_party_hit("enemy_twin_surge", f, "%s: TWIN TIDE SURGE! (+%d HP)" % [unfaced_lbl, TIDE_SURGE_HEAL], 8)
			elif tidebinder_era == 0:
				# Past Twin's turn: heavy water slams & debuffs (Soaked + EN drain)
				var move_idx := tidebinder_past_acts % 2
				tidebinder_past_acts += 1
				var heal_amt := 38 if unfaced_tide >= 60 else 20
				f.hp = mini(int(f.max_hp), int(f.hp) + heal_amt)
				_sync_primary_foe()
				var tgt := _pick_enemy_target(f)
				if tgt >= 0:
					ailment_by[tgt] = "soaked"
				var warn := " (%s %d%% - SHIFT!)" % [unfaced_lbl, unfaced_tide] if unfaced_tide >= 60 else ""
				if move_idx == 0:
					tidebinder_last_move = "Past Twin: Tidal Slam"
					_pattern_hit("enemy_tidal_slam", f, "Past Twin: Tidal Slam!%s" % warn, 4, tgt, false, false, " Soaked! +%d HP" % heal_amt)
				else:
					tidebinder_last_move = "Past Twin: Eroding Undertow"
					if tgt >= 0:
						GameState.member_set_en(tgt, maxi(0, GameState.member_en(tgt) - 2))
					_pattern_hit("enemy_undertow", f, "Past Twin: Eroding Undertow!%s" % warn, 2, tgt, false, false, " -2 EN & Soaked! +%d HP" % heal_amt)
			else:
				# Future Twin's turn: Freezing Spray (party chill) & Glacial Barrier (frost shield)
				var move_idx := tidebinder_future_acts % 2
				tidebinder_future_acts += 1
				var heal_amt := 38 if unfaced_tide >= 60 else 20
				f.hp = mini(int(f.max_hp), int(f.hp) + heal_amt)
				_sync_primary_foe()
				var warn := " (%s %d%% - SHIFT!)" % [unfaced_lbl, unfaced_tide] if unfaced_tide >= 60 else ""
				if move_idx == 0:
					tidebinder_last_move = "Future Twin: Freezing Spray"
					_pattern_party_hit("enemy_freezing_spray", f, "Future Twin: Freezing Spray! (+%d HP)%s" % [heal_amt, warn], 1)
				else:
					tidebinder_last_move = "Future Twin: Glacial Barrier"
					tidebinder_frost_shield = 1
					var tgt2 := _pick_enemy_target(f)
					_pattern_hit("enemy_glacial_barrier", f, "Future Twin: Glacial Barrier!%s" % warn, 2, tgt2, false, false, " Ice Shield! +%d HP" % heal_amt)
		17:
			if phase4 == 1:
				_start_enemy_motion("enemy_seed_glow", enemy_turn_pos, [enemy_turn_pos], false, false, str(f.get("key", "")))
				AudioManager.play_battle("enemy_seed_glow")
				_show_msg(name + " glows white!", "ETERNAL WINTER next! Guard!", "next_enemy")
			elif phase4 == 2:
				_pattern_party_hit("enemy_eternal_winter", f, "ETERNAL WINTER!", 8)
			elif phase4 == 3:
				f.hp = mini(int(f.max_hp), int(f.hp) + 30)
				_pattern_hit("enemy_thaw_theft", f, name + ": Thaw Theft!", 4, -1, false, false, " +30 HP")
			else:
				_pattern_hit("enemy_root_lash", f, name + ": Root Lash!", 6, -1, true, false, "", false)
		_:
			return false
	return true


func _pick_enemy_target(f: Dictionary) -> int:
	if int(f.get("sunder_turns", 0)) > 0:
		f.sunder_turns = int(f.sunder_turns) - 1
		var mid := int(f.get("sunder_user", -1))
		if mid in party_ids and GameState.member_alive(mid):
			return mid
	var living: Array[int] = []
	for mid in party_ids:
		if GameState.member_alive(mid):
			living.append(mid)
	return living[randi() % living.size()] if not living.is_empty() else -1


func _weakest_enemy_target(f: Dictionary) -> int:
	# Source consumes pickTarget/Sunder before overriding it with lowest absolute HP.
	var target := _pick_enemy_target(f)
	var hp := 999
	for mid in party_ids:
		if GameState.member_alive(mid) and GameState.member_hp(mid) < hp:
			hp = GameState.member_hp(mid)
			target = mid
	return target


func _pattern_summon(sound: String, key: String, title: String, detail: String) -> bool:
	if not _summon_foe(key):
		return false
	var caster_key := str(foes[enemy_turn_pos].get("key", "")) if enemy_turn_pos >= 0 and enemy_turn_pos < foes.size() else ""
	_start_enemy_motion(sound, enemy_turn_pos, _summon_target_slots(), false, false, caster_key)
	AudioManager.play_battle(sound)
	_show_msg(title, detail, "next_enemy")
	return true


func _pattern_hit(sound: String, f: Dictionary, title: String, extra: int, target: int = -1, drain: bool = false, cut_shell: bool = false, suffix: String = "", show_drain: bool = true) -> void:
	if target < 0:
		target = _pick_enemy_target(f)
	var loss := _hurt_member(f, target, extra)
	var detail := GameState.member_name(target) + " dodges!" if loss < 0 else "%d to %s%s" % [loss, GameState.member_name(target), "." if GameState.member_alive(target) else "! Down!"]
	if drain and loss > 0:
		f.hp = mini(int(f.max_hp), int(f.hp) + loss / 2)
		if show_drain:
			detail += " Drained!"
	if cut_shell:
		var had_shell := false
		for mid in party_ids:
			had_shell = had_shell or int(shell_turns_by.get(mid, 0)) > 0
			shell_turns_by[mid] = 0
		if had_shell:
			detail += " Shell cut!"
	if loss >= 0:
		hero_flash = 0.28
	_start_enemy_motion(sound, enemy_turn_pos, _party_slot_array(target), true, loss < 0, str(f.get("key", "")))
	AudioManager.play_battle(sound if loss >= 0 else "enemy_dodge")
	_show_msg(title, detail + suffix, "next_enemy")


func _pattern_party_hit(sound: String, f: Dictionary, title: String, extra: int, en_loss: int = 0, review: bool = false, suffix: String = "") -> void:
	var hit_slots := _living_party_slots()
	var total := 0
	for mid in party_ids:
		if not GameState.member_alive(mid):
			continue
		if en_loss > 0:
			GameState.member_set_en(mid, maxi(0, GameState.member_en(mid) - en_loss))
		var loss := _hurt_member(f, mid, extra)
		if loss >= 0:
			# Source REVIEW's displayed tally is half loss+1, but actual damage is full hurt().
			total += loss / 2 + 1 if review else loss
	var detail := "%d damage to the party!" % total
	if review:
		detail = "Everyone -3 EN, %d dmg." % total
	elif en_loss > 0:
		detail = "%d dmg, everyone -2 EN." % total
	hero_flash = 0.28
	_start_enemy_motion(sound, enemy_turn_pos, hit_slots, true, false, str(f.get("key", "")))
	AudioManager.play_battle(sound)
	_show_msg(title, detail + suffix, "next_enemy")


func _begin_exec_transform() -> bool:
	# Source main.c:871-880: transform body slot0 once, before awarding victory,
	# even while security adds survive. Keep the same battle and party resources.
	if active_boss_id not in ["exec","founder"] or exec_phase_two or foes.is_empty() or _all_party_down(): return false
	if str(foes[0].key)!=("founder_frost" if active_boss_id=="founder" else "vp_frostbyte") or int(foes[0].hp)>0: return false
	exec_phase_two=true
	AudioManager.fade_boss_phase()
	var tx_sound := "enemy_winter_root" if active_boss_id == "founder" else "enemy_frostbyte_ex"
	_start_enemy_motion(tx_sound, 0, [0], false, false, str(foes[0].get("key", "")))
	AudioManager.play_battle(tx_sound)
	if active_boss_id=="founder": _show_msg("Founder Frost: You can't","cancel a CONTRACT!","exec_transform")
	else: _show_msg("VP Frostbyte: Fine. Let's", "take this OFFLINE!", "exec_transform")
	return true


func _heal_hp(target: int, amount: int) -> int:
	var eff_amount := amount
	if actor_mid == GameState.WATERYS_MEMBER and GameState.has_tidebinder_shawl_equipped():
		eff_amount = int(round(float(amount) * 1.20))
	if workshop.phase == 2:
		foes[0].hp = mini(int(foes[0].max_hp),int(foes[0].hp)+eff_amount)
		_sync_primary_foe()
		return 0
	if target == MossBattle.GIANT:
		return MossBattle.heal_giant(self, eff_amount)
	var before := GameState.member_hp(target)
	GameState.member_set_hp(target, CombatRules.healing_hp(before, GameState.member_max_hp(target),
		eff_amount, int(shell_by.get(target, 0)) == 5 and int(shell_turns_by.get(target, 0)) > 0))
	return GameState.member_hp(target) - before

func revealed_weakness(fi: int) -> String:
	if fi < 0 or fi >= foes.size() or not bool(foes[fi].get("weakness_revealed", false)): return ""
	return CombatRules.element(DataStore.get_enemy(str(foes[fi].get("key", ""))).get("weak_to", "neutral"))

func _reveal_weakness(fi: int) -> String:
	if fi < 0 or fi >= foes.size() or int(foes[fi].get("hp", 0)) <= 0: return "No target."
	foes[fi]["weakness_revealed"] = true
	var element := revealed_weakness(fi)
	return "No elemental weakness." if element == "neutral" else "Weak to " + element.capitalize() + "."


func _record_charge(useful: bool, critical: bool = false, guard: bool = false) -> void:
	if GameState.god_mode or GameState.debug_epoch != ultimate_ledger.debug_epoch:
		ultimate_ledger.assisted=true
	var perfects := 0
	if attack_timing != null and attack_timing.finished and not _attack_grade.is_empty():
		perfects=attack_timing.results.count("Perfect")
	ultimate_ledger.record(actor_mid,"%d:%d"%[b_turn,actor_mid],useful,perfects,critical,guard)

func _settle_ultimate_charge(victory: bool) -> void:
	# Debug rollback owns the saved state if its epoch changed; never overwrite it.
	var bank: Dictionary=ultimate_ledger.finish(victory,GameState.debug_epoch,GameState.god_mode)
	if not GameState.god_mode and GameState.debug_epoch==ultimate_ledger.debug_epoch:
		GameState.ultimate_charge=bank

func _charge_snapshot() -> Dictionary:
	var hp: Array=[];var energy: Array=[];var enemies: Array=[]
	for mid in party_ids:
		hp.append(GameState.member_hp(mid));energy.append(GameState.member_en(mid))
	for f in foes:
		enemies.append([int(f.hp),int(f.get("weak",0)),bool(f.get("weakness_revealed",false)),int(f.get("sunder_turns",0)),int(f.get("sunder_user",-1))])
	return {"hp":hp,"en":energy,"foes":enemies,"guard":guard_by.duplicate(),"pep":pep_by.duplicate(),"shell":shell_by.duplicate(),"shell_turns":shell_turns_by.duplicate(),"sanctuary":sanctuary_turns,"ward":ultimate_protection_rounds,"ritual":ritual_by.duplicate(),"counter":counter_by.duplicate()}

func _charge_changed(before: Dictionary) -> bool:
	var after := _charge_snapshot()
	for i in range(party_ids.size()):
		if after.hp[i]>before.hp[i] or after.en[i]>before.en[i]: return true
	for key in ["foes","guard","pep","shell","shell_turns","sanctuary","ward","ritual","counter"]:
		if before[key]!=after[key]: return true
	return false


func ultimate_role() -> String:
	return GameState.member_role(actor_mid)

func ultimate_ability() -> Dictionary:
	return UltimateCharge.data.abilities.get(ultimate_role(), {})

func _execute_ultimate(target: int, timing: float = 1.0) -> bool:
	var ability := ultimate_ability()
	if ability.is_empty() or not GameState.member_alive(actor_mid) or not ultimate_ledger.can_spend(actor_mid):
		_show_msg("Ultimate not ready.","", "menu")
		return false
	var targets: Array[int]=[]
	if str(ability.target)=="foe":
		if target>=0 and target<foes.size() and int(foes[target].hp)>0: targets.append(target)
	elif str(ability.target)=="all":
		for i in range(foes.size()):
			if int(foes[i].hp)>0: targets.append(i)
	if str(ability.target)!="party" and targets.is_empty():
		_show_msg("No target.","Ultimate kept.","menu")
		return false
	if not ultimate_ledger.spend(actor_mid): return false
	if ultimate_role() == "warlock" and ritual_by.erase(actor_mid):
		# Split the boosted total after applying the existing per-phase boss cap.
		ability = ability.duplicate()
		ability.power *= 2
		ability.strikes = 2
	if not GameState.god_mode and GameState.debug_epoch==ultimate_ledger.debug_epoch:
		GameState.ultimate_charge=ultimate_ledger.bank.duplicate()
	ultimate_last_result={"damage":0,"healed":0,"energy":0,"strikes":[],"weakness":false}
	var basic: Dictionary=DataStore.get_skill(int(ability.base_skill))
	var shell := int(shell_by.get(actor_mid,0))
	var shell_bonus := CombatRules.SHELL_POWER if int(shell_turns_by.get(actor_mid,0))>0 and ((shell==4 and bool(basic.get("magic",false))) or (shell==6 and not bool(basic.get("magic",false)))) else 0
	for ti in targets:
		var foe: Dictionary=foes[ti]
		var definition: Dictionary=DataStore.get_enemy(str(foe.key))
		var weak := CombatRules.hits_weakness(ability.element,definition.get("weak_to","neutral"))
		var phase_max := int(foe.get("phase_max_hp",foe.max_hp)) if bool(foe.get("no_run",false)) else 0
		var amount := UltimateEffects.damage(int(basic.get("pow",0)),GameState.member_atk(actor_mid),int(foe.def),float(ability.power),timing,weak,shell_bonus,bool(pep_by.get(actor_mid,false)),GameState.debug_damage,int(foe.hp),phase_max,float(UltimateCharge.data.boss_cap),int(foe.get("hp_floor",definition.get("hp_floor",0))))
		amount = KingBat.limit_damage(foe, workshop.damage(foe, amount, str(ability.element), true))
		amount = Windup.hit(self, foe, amount, true)
		var hits := UltimateEffects.strikes(amount,int(ability.get("strikes",1)))
		for hit in hits: foe.hp=int(foe.hp)-hit
		ultimate_last_result.damage+=amount
		ultimate_last_result.strikes.append(hits)
		ultimate_last_result.weakness=bool(ultimate_last_result.weakness) or weak
		if int(foe.hp)>0 and not "weak" in definition.get("status_immunities",[]):
			foe.weak=maxi(int(foe.get("weak",0)),int(ability.get("weaken_turns",0)))
		foe.flash=0.25
	if not targets.is_empty(): pep_by[actor_mid]=false
	for mid in party_ids:
		if not GameState.member_alive(mid): continue
		var old_hp := GameState.member_hp(mid)
		var old_en := GameState.member_en(mid)
		var amount_healed := roundi(GameState.member_max_hp(mid)*UltimateEffects.heal_fraction(ability,timing))
		if workshop.phase == 2: _heal_hp(mid, amount_healed)
		else: GameState.member_set_hp(mid,old_hp+amount_healed)
		if mid!=actor_mid:
			GameState.member_set_en(mid,old_en+roundi(GameState.member_max_en(mid)*float(ability.get("energy_others",0.0))))
		ultimate_last_result.healed+=GameState.member_hp(mid)-old_hp
		ultimate_last_result.energy+=GameState.member_en(mid)-old_en
	ultimate_protection=maxf(ultimate_protection,float(ability.get("protection",0.0)))
	ultimate_protection_rounds=maxi(ultimate_protection_rounds,int(ability.get("protection_rounds",0)))
	enemy_flash=0.25
	var detail := "%d damage / %d HP restored"%[ultimate_last_result.damage,ultimate_last_result.healed]
	if int(ability.get("strikes",1))>1: detail="%d strikes: %d damage"%[int(ability.strikes),ultimate_last_result.damage]
	if int(ultimate_last_result.energy)>0: detail="%d damage / +%d party EN"%[ultimate_last_result.damage,ultimate_last_result.energy]
	if bool(ultimate_last_result.weakness): detail+=" Weak!"
	AudioManager.play_battle("ultimate_" + ultimate_role())
	_after_skill_message(str(ability.name),detail)
	return true


func _queue_ultimate(target: int) -> void:
	if not ultimate_ledger.can_spend(actor_mid):
		_show_menu()
		return
	_queue_skill({"kind":0,"ultimate":true,"qte_buttons":int(UltimateCharge.data.rings)},target)

func _refresh_ultimate_ui() -> void:
	for i in range(3):
		var shown := i<party_ids.size()
		_ultimate_stats[i].visible=shown
		_ultimate_labels[i].visible=shown;_ultimate_meters[i].visible=shown;_ultimate_pending[i].visible=shown
		if not shown: continue
		var mid := party_ids[i]
		var charge := int(ultimate_ledger.bank.get(mid,0))
		var pending := int(ultimate_ledger.pending.get(mid,0))
		_ultimate_meters[i].max_value=int(UltimateCharge.data.charge.maximum)
		_ultimate_pending[i].max_value=int(UltimateCharge.data.charge.maximum)
		_ultimate_meters[i].value=charge
		_ultimate_pending[i].value=charge+pending
		_ultimate_labels[i].text="READY" if ultimate_ledger.can_spend(mid) else ("+%d"%pending if pending>0 else "")
		var card := _ultimate_stats[i]
		var stride := int(STRIP.size.x-3)/party_ids.size()
		card.position=Vector2(3+i*stride,3)
		card.size=Vector2(stride-2,26)
		var label := _ultimate_labels[i]
		var meter := _ultimate_meters[i]
		meter.visible = not ultimate_ledger.can_spend(mid)
		meter.position = card.position + Vector2(card.size.x-meter.size.x-4,6)
		# Reserve only the space occupied by the visible charge indicators.
		var right := card.get_rect().end.x
		var name_end := meter.position.x if meter.visible else right
		if not label.text.is_empty():
			var pixel_width := UiTheme.get_pixel_font().get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,8).x
			var hd_width := CommandLabel.SERIF.get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,9).x
			label.size.x = maxf(pixel_width,hd_width)
			label.position = Vector2(name_end-label.size.x-2,card.position.y)
			name_end = label.position.x
		_ultimate_pending[i].visible=meter.visible
		_ultimate_pending[i].position=meter.position
		_ultimate_pending[i].size=meter.size
		var acting := mid == actor_mid and bstate in ["menu","items","target"]
		card.configure(mid,acting,int(right-name_end)+1)
	_ultimate_caption.visible = bstate == "menu" and menu_layer != 0
	if _ultimate_caption.visible:
		_show_detail(menu_list[menu_sel])
	_remember_selection()

func _show_critical_art() -> void:
	if not is_instance_valid(_timing_prompt):
		_timing_prompt=AttackTimingPrompt.new();add_child(_timing_prompt)
	_timing_prompt.show_critical()


func _apply_level_extras(skill: Dictionary, target: int) -> void:
	if skill.has("ward"):
		ultimate_protection=maxf(ultimate_protection,float(skill.ward));ultimate_protection_rounds=maxi(int(skill.get("ward_rounds",1)),ultimate_protection_rounds)
	if skill.has("counter"):counter_by[actor_mid]=float(skill.counter)
	if skill.has("energy_ratio"):
		for mid in party_ids:
			if GameState.member_alive(mid) and (str(skill.get("target",""))=="party" or mid==actor_mid):
				GameState.member_set_en(mid,GameState.member_en(mid)+roundi(GameState.member_max_en(mid)*float(skill.energy_ratio)))
	if skill.has("self_heal_ratio"):
		_heal_hp(actor_mid,roundi(GameState.member_max_hp(actor_mid)*float(skill.self_heal_ratio)))
