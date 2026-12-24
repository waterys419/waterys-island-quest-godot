extends Node
## In-game Debug Room ("debug client"): a plain room with a practice dummy, reachable from the pause menu
## ("Debug Room" / "Leave Room") and the title screen ("DEBUG ROOM").
##
## Isolation contract:
## - On entry every GameState script variable is snapshotted (deep copies), the Spire state object is swapped for a
##   copy, and the world view's per-map runtime objects (gear-floor follower, secret island) are swapped out. The
##   original map is never reloaded: on exit it is only re-bound, so field foes, Spire room/timers, the trail and
##   latched pads are exactly as they were.
## - GameState.debug_room_active blocks every save (manual saves say "Can't save in the Debug Room", autosaves
##   write nothing), and the settings menu's debug options are disabled inside.
## - Practice fights (scripts/debug_spell_room.gd, embedded) may rewrite the party freely: each fight ends by
##   putting the room's party back, and leaving restores the snapshot. No XP, gold, drops or flags survive.

const ROOM := "debug_room"
const PracticeScene := preload("res://scenes/debug_spell_room.tscn")

var main # MainController
var fx: PortalFx
var active := false
var from_title := false
var fighting := false
var practice: CanvasLayer
var battle # DebugSpellRoom (BattleView)
var _snap: Dictionary = {}
var _room_state: Dictionary = {}
var _real_spire
var _view: Dictionary = {}
var _fight_saved: Dictionary = {}
var dummy_pop := 0.0 # seconds left of the dummy's respawn pop (read by debug_room_draw.gd)


func _ready() -> void:
	fx = PortalFx.new()
	fx.name = "PortalFx"
	main.ui_layer.add_child(fx)


func busy() -> bool:
	return fx.playing()


func _process(delta: float) -> void:
	dummy_pop = maxf(0.0, dummy_pop - delta)


# ---------------------------------------------------------------- enter / leave

func menu_request() -> void:
	if active:
		leave()
	else:
		enter(false)


func enter(title := false) -> void:
	if active or busy():
		return
	from_title = title
	main.world_view.paused = true
	_take_snapshot()
	active = true
	GameState.debug_room_active = true # before anything below could autosave
	if from_title:
		# Throwaway default party; the title's GameState is restored on leaving.
		GameState.new_game(0, false)
		GameState.join_waterys(1)
		GameState.join_gamersnacks(1)
		GameState.heal_all()
	_play_fx(_arrive)


func leave() -> void:
	if not active or busy() or fighting:
		return
	main.world_view.paused = true
	main.start_menu.visible = false
	main.start_menu.active = false
	_play_fx(_depart)


func _play_fx(at_midpoint: Callable) -> void:
	fx.play()
	await fx.midpoint
	at_midpoint.call()
	await fx.finished
	if main.mode == main.Mode.WORLD and not main.dialogue_box.visible:
		main.world_view.paused = false


func _arrive() -> void:
	var w = main.world_view
	_view = {"title_elapsed": w.floor_title.elapsed, "spire_room": w.spire_room, "lens": w.lens, "gear_floor": w.gear_floor, "secret": w.secret, "moss": w.moss, "latched": w._latched_pads.duplicate(true),
		"run_cool": w.run_cool, "mine_checked": w._mine_checked, "surf": is_instance_valid(w.secret.surf) and w.secret.surf.playing}
	if is_instance_valid(w.secret.surf):
		w.secret.surf.stop()
	w.spire_room = SpireRoom.new()
	w.lens = preload("res://scripts/horizon_lens.gd").new()
	w.gear_floor = preload("res://scripts/gearworks_floor.gd").new()
	w.secret = preload("res://scripts/secret_island.gd").new()
	w.moss = preload("res://scripts/mossback.gd").new()
	w.run_cool = 0.0
	if from_title:
		main.title_screen.visible = false
	main.enter_world(ROOM, _room_px("spawn_px"))
	w.paused = true # until the swirl closes
	_room_state = _room_payload()


# Release the sandbox without resuming the previous map or its audio.
func abandon_session() -> void:
	if active:
		_restore_session()
		_view.clear()
		from_title = false


func _restore_session() -> void:
	_restore_snapshot()
	_room_state.clear()
	_fight_saved.clear()
	active = false
	GameState.debug_room_active = false
	var w = main.world_view
	w.spire_room = _view.spire_room
	w.lens = _view.lens
	w.gear_floor = _view.gear_floor
	w.secret = _view.secret
	w.moss = _view.moss


func _depart() -> void:
	_restore_session()
	var w = main.world_view
	if from_title:
		_view.clear()
		main._show_title()
		return
	main.mode = main.Mode.WORLD
	w.visible = true
	w.in_battle = false
	w.rebind_after_debug_room(GameState.map_id)
	w.floor_title.elapsed = _view.title_elapsed
	w._latched_pads = _view.latched
	w.run_cool = _view.run_cool
	w._mine_checked = _view.mine_checked
	if _view.surf and is_instance_valid(w.secret.surf):
		w.secret.surf.play()
	AudioManager.play_music(str(w.map_data.get("song", "town")))
	_view.clear()


func _room_px(key: String) -> Vector2:
	var p: Array = DataStore.get_map(ROOM).get(key, [124, 118])
	return Vector2(float(p[0]), float(p[1]))


# ---------------------------------------------------------------- snapshot

func _script_vars() -> Array[String]:
	var names: Array[String] = []
	for prop in GameState.get_property_list():
		if not (int(prop.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var n := str(prop.name)
		# save_path is derived from _first_path and active_slot. Assigning it
		# would remap the selected slot to slot 1 while restoring the snapshot.
		if n in ["spire", "debug_room_active", "save_path"] or GameState.get(n) is Object:
			continue
		names.append(n)
	return names


func _copy(v: Variant) -> Variant:
	return v.duplicate(true) if (v is Array or v is Dictionary) else v


func _take_snapshot() -> void:
	_snap.clear()
	for n in _script_vars():
		_snap[n] = _copy(GameState.get(n))
	# The room gets a copy of the Spire state; the real object is put back untouched.
	_real_spire = GameState.spire
	var room_spire = GameState.SpireStateScript.new()
	room_spire.deserialize(_real_spire.serialize())
	GameState.spire = room_spire


func _restore_snapshot() -> void:
	for n in _snap:
		GameState.set(n, _copy(_snap[n]))
	if _real_spire != null:
		GameState.spire = _real_spire
	_real_spire = null
	_snap.clear()


func snapshot_value(n: String) -> Variant:
	return _snap.get(n)


func _room_payload() -> Dictionary:
	var d: Dictionary = {}
	for n in _script_vars():
		d[n] = _copy(GameState.get(n))
	return d


# ---------------------------------------------------------------- practice fights

func on_world_action(action: String) -> void:
	if not active or busy():
		return
	match action:
		"fight": start_fight()
		"leave": leave()


func start_fight() -> void:
	if fighting or not active:
		return
	fighting = true
	var w = main.world_view
	_room_state = _room_payload()
	_fight_saved = {"god": GameState.god_mode, "en": GameState.debug_infinite_en,
		"dmg": GameState.debug_damage, "inv": GameState.debug_invincible}
	GameState.god_mode = true            # ultimate ledger and play clock treat the fight as debug
	GameState.debug_infinite_en = true
	GameState.debug_damage = 1
	GameState.debug_invincible = false
	w.in_battle = true
	w.paused = true
	main.mode = main.Mode.BATTLE
	AudioManager.play_sfx("confirm")
	if practice == null:
		practice = PracticeScene.instantiate()
		practice.layer = 3
		battle = practice.get_node("Battle")
		battle.embedded = true
		battle.selected_class = int(_snap.get("hero_class", 0))
		battle.battle_ended.connect(_on_fight_ended)
		if main.discord_presence:
			battle.battle_ended.connect(main.discord_presence.end_battle)
		main.add_child(practice)
	practice.visible = true
	battle.help_label.visible = true
	if GameState.warlock_joined():
		battle.selected_mid = GameState.WARLOCK_MEMBER
		battle.solo = true
	battle.start_class(battle.selected_class)
	if main.discord_presence: main.discord_presence.start_battle(battle, true)
	AudioManager.play_music("battle")


func _on_fight_ended(_outcome: String, _slot: int) -> void:
	if not fighting:
		return
	fighting = false
	practice.visible = false
	GameState.god_mode = _fight_saved.god
	GameState.debug_infinite_en = _fight_saved.en
	GameState.debug_damage = _fight_saved.dmg
	GameState.debug_invincible = _fight_saved.inv
	# Back to the room's party (real stats, or the throwaway title party) standing next to the dummy.
	for n in _room_state:
		GameState.set(n, _copy(_room_state[n]))
	var w = main.world_view
	var back := _room_px("return_px")
	GameState.map_id = ROOM
	GameState.px = back.x
	GameState.py = back.y
	GameState.face = int(DataStore.get_map(ROOM).get("return_face", 3))
	GameState.reset_trail()
	GameState.foes_dead.clear()
	w.gear_floor.regroup()
	w._latch_overlapping_pads()
	w.in_battle = false
	main.mode = main.Mode.WORLD
	dummy_pop = 0.6
	AudioManager.play_music(str(w.map_data.get("song", "dungeon")))
	main.dialogue_box.start_dynamic("", ["The Practice Dummy pops back up."], "")
	w.paused = true


# A second warp restarts with the same party, never the rewards of the last test.
func start_spire_test(mid: String, era: int) -> void:
	if not active or busy() or fighting: return
	var data := DataStore.get_map(mid)
	if not mid.begins_with("spire_f") or not data.has("spire_floor"): return
	var baseline := _room_state if from_title else _snap
	for key in baseline:
		GameState.set(key, _copy(baseline[key]))
	GameState.spire.reset()
	for key in GameState.flags.keys():
		if str(key).begins_with("SPIRE_"): GameState.flags.erase(key)
	GameState.flags.erase("HORIZON_LENS")
	for flag in ["FOREMAN", "PORTAL", "PAST_ARRIVED", "FUT_ARRIVED", "ERA_LENS"]:
		GameState.flags[flag] = true
	if from_title:
		_prepare_test_party(int(data.spire_floor))
	var w = main.world_view
	w.run_cool = 0.0
	main.enter_world(mid, Vector2(-1, -1))
	var room: SpireRoom = w.spire_room
	if not room.era_locked and era != room.current_era():
		room.try_era_shift(w, era)
	# Losing before the first sanctuary must never load a real slot.
	GameState.checkpoint_spire_test()


# Tour of the Mossback Woods from any save. Everything below touches only the sandbox: leaving (Leave Test, or
# walking out of the woods) restores the snapshot, so no Mossback flag ever reaches the real game.
func start_moss_test(floor_no: int) -> void:
	if not active or busy() or fighting: return
	var mid := "mossback_f%d" % floor_no
	if DataStore.get_map(mid).is_empty(): return
	var baseline := _room_state if from_title else _snap
	for key in baseline:
		GameState.set(key, _copy(baseline[key]))
	# A fresh dungeon, with the floors before this one done. MOSS_MET is a villager, not the woods.
	for key in GameState.flags.keys():
		if (str(key).begins_with("MOSS_") and key != "MOSS_MET") or key == "SHELL_WARD": GameState.flags.erase(key)
	for n in range(1, 6):
		var id := "mossback_f%d" % n
		GameState.explored.erase(id)
		for chest in DataStore.get_map(id).get("chests", []): GameState.chests_open.erase(int(chest.id))
	var done: Array = ["FOUNDER", "MOSS_OPEN"]
	if floor_no > 1: done.append("MOSS_INSIDE")
	if floor_no > 3: done.append_array(["MOSS_DRUMS", "MOSS_BORER", "MOSS_BORER_GEAR"])
	if floor_no > 4: done.append_array(["MOSS_ROOTDOOR", "MOSS_VENT_A", "MOSS_VENT_B", "MOSS_PIT", "MOSS_SEED_0", "MOSS_SEED_1", "MOSS_SEED_2"])
	for flag in done: GameState.flags[flag] = true
	_prepare_moss_party(17 + floor_no)
	GameState.moss_test = true
	main.world_view.run_cool = 0.0
	main.enter_world(mid, Vector2(-1, -1))
	GameState.checkpoint_spire_test() # Losing a fight retries from here, never from a real slot.


# The woods open the final act (levels 18-22): raise whoever is lower, and fill gaps with the gear of that stretch.
func _prepare_moss_party(level: int) -> void:
	GameState.lv = maxi(GameState.lv, level)
	if not GameState.waterys_joined: GameState.join_waterys(level)
	if not GameState.gamersnacks_joined: GameState.join_gamersnacks(level)
	for mid in GameState.active_party_ids():
		if mid != 0:
			GameState.member_state[mid].lv = maxi(int(GameState.member_state[mid].lv), level)
	for gid in [16, 17, 22, 18, 19, 20, 21]: GameState.give_gear(gid) # equips itself only where it is better
	for row in [[13, 5], [15, 5], [12, 3]]:
		GameState.inv[row[0]] = maxi(int(GameState.inv.get(row[0], 0)), row[1])
	GameState.heal_all()


func _prepare_test_party(floor_no: int) -> void:
	# Match the parties used to test each five-floor stretch and its boss.
	var level: int = [10, 14, 15, 18, 22, 26][(floor_no - 1) / 5]
	GameState.lv = level
	GameState.join_waterys(level)
	GameState.join_gamersnacks(level)
	if GameState.warlock_joined():
		GameState.member_state[GameState.WARLOCK_MEMBER].lv = level
	for row in [[0,0,"weapon"], [1,0,"robes"], [26,1,"robes"], [27,2,"ring_1"]]:
		GameState.give_gear(row[0])
		GameState.equip_gear(row[1], row[2], row[0])
	GameState.heal_all()


func handle_save_request() -> bool:
	if not active:
		return false
	var message := "Mossback tests never save." if GameState.moss_test else "Spire tests never save." if GameState.in_spire_test() else "Can't save in the Debug Room."
	main._on_menu_dialogue("", [message], true)
	return true
