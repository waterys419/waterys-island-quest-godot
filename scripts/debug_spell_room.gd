extends BattleView
## Practice battle. Standalone (scenes/debug_spell_room.tscn launched from Godot): its own process, no world, F10 quits.
## Embedded (`embedded = true` before it enters the tree; the in-game Debug Room, scripts/debug_room.gd): main owns
## the snapshot/restore and the save guard, F10 / Run / beating the bag end the battle with `battle_ended`.
const BAG_HP := 100000
var ult_roles := {}
var solo := true
var selected_mid := 0
var selected_class := 0
var embedded := false
var mode_label: Label
var help_label: Label

func _ready() -> void:
	if embedded:
		force_classic = true # in-game: never change (and risk saving) the player's art style
	else:
		SettingsManager.art_style = "classic" # This process only, no settings write.
	super()
	mode_label = get_node_or_null("../Mode")
	help_label = get_node_or_null("../Help")
	_foe_lbl.position.y = -82 # Leave two lines for the debug keys.
	if embedded:
		return # debug_room.gd calls start_class() when the party touches the dummy.
	# new_game itself autosaves. Enable the existing save guard FIRST.
	GameState.set_debug_option("infinite_en", true)
	start_class(0)

func start_class(id: int) -> void:
	selected_class = id
	ult_roles.clear()
	GameState.new_game(id)
	# Even infinite EN is capped. Level 3 covers Spring Rain (8) on every role.
	GameState.lv = 3
	GameState.join_waterys(3)
	GameState.join_gamersnacks(3)
	if selected_mid == GameState.WARLOCK_MEMBER:
		GameState.recruit_warlock()
	GameState.heal_all()
	for mid in GameState.active_party_ids():
		GameState.known_level_skills[mid] = DataStore.skills.keys()
		GameState.ultimate_charge[mid] = int(UltimateCharge.data.charge.maximum)
		ult_roles[mid] = GameState.member_role(mid)
	actor_mid = selected_mid if solo else 0
	begin_battle("mossling", -1)
	# GameState always includes the hero; solo membership is battle-local.
	if solo: party_ids = [selected_mid]
	if mode_label: mode_label.text = "%s: %s (F8 = %s)" % [
		"SOLO" if solo else "FULL PARTY",
		GameState.member_role(0).capitalize() if selected_mid == 0 else GameState.member_name(selected_mid),
		"full party" if solo else "solo"]
	# Only mutate the battle-local instance. Reuse the existing sprite and effects.
	foes[0].merge({"name":"Practice Bag", "hp":BAG_HP, "max_hp":BAG_HP,
		"phase_max_hp":BAG_HP, "xp":0, "gold":0, "drop_pct":0}, true)
	no_run = not embedded # In the Debug Room, Run is a way back to the room.
	_sync_primary_foe()
	_start_round()

func _unavailable(code: int) -> String:
	if solo and code >= 0 and DataStore.get_skill(code).get("target", "") in ["ally", "fallen"]:
		return "needs Full party (F8)"
	return super(code)

func _begin_skill_action(sk: Dictionary) -> void:
	if solo and sk.get("target", "") in ["ally", "fallen"]:
		_show_msg("needs Full party (F8)", "", "menu")
		return
	super(sk)

func ultimate_role() -> String:
	return ult_roles.get(actor_mid, super())

func _category_entries(layer: int) -> Array[int]:
	var entries := super(layer)
	# The normal menu hides basic attacks belonging to other classes.
	if layer == SKILLS_CODE:
		for sid in DataStore.skills:
			if DataStore.get_skill(sid).get("menu_category") == "attack" and sid != int(ultimate_ability().base_skill):
				entries.append(sid)
	return entries

func _start_ally_turn() -> void:
	ultimate_ledger.spent.clear()
	for mid in party_ids:
		ultimate_ledger.bank[mid] = int(UltimateCharge.data.charge.maximum)
	super()

func _enemy_act() -> void:
	var bag: Dictionary = foes[0]
	var mid := _pick_enemy_target(bag)
	# Fixed damage bypasses dodge, guard, shields, weakness and mitigation.
	AudioManager.play_battle("enemy_practice_tap")
	var loss := GameState.damage_member(mid, 1)
	if counter_by.has(mid):
		AudioManager.play_battle("counter")
		bag.hp = maxi(0, int(bag.hp) - roundi(loss * float(counter_by[mid])))
		counter_by.erase(mid)
	_sync_primary_foe()
	_show_msg("Practice Bag taps", "%s for %d HP." % [GameState.member_name(mid), loss], "next_enemy")

func _end_round() -> void:
	for mid in party_ids:
		if GameState.member_hp(mid) in range(1,10):
			GameState.member_set_hp(mid, GameState.member_max_hp(mid))
	super()

func _advance_win() -> void:
	if embedded:
		_leave("win")
		return
	foes[0].hp = BAG_HP
	_sync_primary_foe()
	_show_msg("Practice Bag refilled.", "", "begin_party")

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo: return
	if event.keycode == KEY_F10:
		if embedded:
			if active: _leave("run")
			return
		get_tree().quit()
		return
	if not active: return
	if bstate != "menu": return
	match event.keycode:
		KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F9:
			if event.shift_pressed and event.keycode in [KEY_F1, KEY_F2, KEY_F3]:
				selected_mid = 1 + event.keycode - KEY_F1
				solo = true
				start_class(selected_class)
			else:
				selected_mid = 0
				start_class(GameState.WARLOCK_CLASS if event.keycode == KEY_F9 else event.keycode - KEY_F1)
		KEY_F8:
			solo = not solo
			start_class(selected_class)
		KEY_F5:
			GameState.heal_all()
			_refresh_ui()
		KEY_F6:
			if solo:
				_show_msg("needs Full party (F8)", "", "menu")
				return
			GameState.member_set_hp(party_ids[(turn_pos + 1) % party_ids.size()], 0)
			_refresh_ui()
		KEY_F7:
			var roles: Array = UltimateCharge.data.abilities.keys()
			ult_roles[actor_mid] = roles[(roles.find(ult_roles[actor_mid]) + 1) % roles.size()]
			_show_menu()

func _leave(outcome: String) -> void:
	_settle_ultimate_charge(false)
	active = false
	visible = false
	if help_label: help_label.visible = false
	if mode_label: mode_label.text = ""
	battle_ended.emit(outcome, -1)

func _process(delta: float) -> void:
	super(delta)
	if not active:
		return
	handle_input()
	if not help_label: return
	help_label.visible = bstate != "timing"
	help_label.text = "F1 Mage  F2 Warrior  F3 Rogue  F4 Priest  F9 Warlock | F10 %s\nShift+F1 W / F2 G / F3 Morrow | F5 Heal  F6 Down  F7 %s" % [
		"Room" if embedded else "Quit", ultimate_ability().name]

func _draw() -> void:
	# Bare arena with the game's classic combat sprites, regardless of world theme.
	draw_rect(Rect2(0, 0, 384, 216), Color("101c2b"))
	super()
