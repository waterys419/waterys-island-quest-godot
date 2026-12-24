extends Node
## A boss reward must not depend on finishing the talk after the battle.
## Closing the game during that talk used to lose it for good (and the
## floor key on the fifth Spire floor, which also locked the stairs up).
var failures: Array[String] = []

func check(ok: bool, note: String) -> void:
	if not ok:
		failures.append(note)
		push_error("BOSS_REWARDS: " + note)

func _ready() -> void:
	call_deferred("run")

func reward_state() -> Dictionary:
	return {"keys": GameState.spire.keys.duplicate(), "gear": GameState.gear_owned.keys(), "shards": GameState.spire.shards,
		"lift": GameState.flags.has("SPIRE_ELEVATOR_W1"), "wing": GameState.spire.unlocked_wing}

func run() -> void:
	AudioManager._headless = true
	SettingsManager.battle_animation = "off"
	GameState.save_path = "user://boss_rewards_%d.json" % OS.get_process_id()
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	var cases := [
		["spire_f05_arena", "boss_placeholder", "spire_placeholder_reward", 26, 25, "spire_f05"],
		["spire_f10_arena", "boss_concierge", "spire_concierge_reward", 25, 50, "spire_f10"],
		["mossback_f3", "borer", "moss:borer", 35, 0, ""],
	]
	for case in cases:
		GameState.new_game(0, false)
		GameState.join_waterys(12)
		main.enter_world(case[0], Vector2(-1, -1))
		await get_tree().process_frame
		main._begin_boss_from_map(case[1])
		main.battle_view.visible = false
		main.battle_view.active = false
		main._on_battle_ended("win", 254)
		# The after-battle talk is on screen. The player closes the game here.
		check(GameState.load_slot(1), "%s: the victory save loads" % case[1])
		check(GameState.gear_owned.has(case[3]), "%s: gear %d kept after closing during the talk" % [case[1], case[3]])
		check(GameState.spire.shards == case[4], "%s: %d shards kept (got %d)" % [case[1], case[4], GameState.spire.shards])
		if not str(case[5]).is_empty():
			check(GameState.spire.has_key(case[5]), "%s: floor key %s kept" % [case[1], case[5]])
		# Finishing the talk afterwards never pays a second time.
		var before := reward_state()
		main._on_dialogue_finished(case[2])
		check(reward_state() == before, "%s: the talk does not pay twice" % case[1])
	# The stairs above the fifth floor open after a restart mid-talk.
	GameState.new_game(0, false)
	main.enter_world("spire_f05_arena", Vector2(-1, -1))
	await get_tree().process_frame
	main._begin_boss_from_map("boss_placeholder")
	main.battle_view.visible = false
	main.battle_view.active = false
	main._on_battle_ended("win", 254)
	GameState.load_slot(1)
	main.enter_world("spire_f05_arena", Vector2(-1, -1))
	await get_tree().process_frame
	var w = main.world_view
	var locked := []
	w.trigger_scenes.connect(func(scenes, _action): locked.append(scenes))
	for pad in w.map_data.pads:
		if pad.id == "f05_arena_up_f06":
			var r: Rect2 = w._pad_rect_px(pad)
			GameState.px = r.position.x - 4.0
			GameState.py = r.position.y - 10.0
			w._latched_pads.clear()
			w.check_world_events()
	check(locked.is_empty() and GameState.map_id == "spire_f06", "stairs to floor 6 open (map %s, scenes %s)" % [GameState.map_id, str(locked)])
	# Saves made during an older talk (flag set, reward missing) are repaired on load.
	GameState.new_game(0, false)
	GameState.flags["SPIRE_F5_BOSS"] = true
	GameState.flags["MOSS_BORER"] = true
	var payload: Dictionary = GameState._save_payload()
	payload.spire.keys = {}
	GameState._apply_save_payload(payload)
	check(GameState.spire.has_key("spire_f05") and GameState.gear_owned.has(26) and GameState.gear_owned.has(35), "old stuck save is repaired on load")
	for f in failures: print("FAIL ", f)
	print("BOSS_REWARDS %s failures=%d" % ["OK" if failures.is_empty() else "FAILED", failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)
