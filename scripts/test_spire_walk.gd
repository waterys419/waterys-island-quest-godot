extends "res://scripts/test_spire_checkpoint.gd"
## Saved solver witnesses replayed by input, including the last action on the stairs.
var paths: Dictionary
func _ready() -> void:
	AudioManager._headless = true
	SettingsManager.battle_animation = "off"
	SettingsManager.attack_timing = "normal"
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.process_mode = Node.PROCESS_MODE_DISABLED
	w = main.world_view
	w.trigger_scenes.connect(func(s,a): events.append([s,a]))
	paths = JSON.parse_string(FileAccess.get_file_as_string("res://tests/archive_paths.json"))
	paths.merge(JSON.parse_string(FileAccess.get_file_as_string("res://tests/gearworks_paths.json")))
	party(15)
	await get_tree().process_frame
	await get_tree().process_frame
	for mid in paths:
		var sp: Array = DataStore.get_map(mid).spawn_px
		main.enter_world(mid, Vector2(sp[0],sp[1]))
		await puzzle(mid)
	print("SPIRE_WALK checks=",checks," failures=",failures)
	get_tree().quit(int(failures>0))

func tap(action: String, count: int) -> void:
	var mid := GameState.map_id
	var remaining := count
	Input.action_press(action)
	for i in count:
		w._process(2.0/112)
		remaining -= 1
		if w.gear_floor.remaining > 0 or GameState.map_id!=mid or main.battle_view.active or main.dialogue_box.active: break
	Input.action_release(action)
	for i in 120:
		if (not w.spire_room.sliding and w.gear_floor.remaining <= 0) or main.dialogue_box.active: break
		w._process(2.0/112)
	finish()
	await get_tree().process_frame
	w._process(0.017)
	finish()
	if main.battle_view.active:
		check(play(main.battle_view,true),"fight "+mid)
		finish()
		# A walk-on encounter can interrupt a free step before the cell center.
		if remaining > 0 and GameState.map_id == mid and w.gear_floor.remaining <= 0:
			await tap(action, remaining)
	await get_tree().process_frame

func puzzle(mid: String) -> void:
	var dest: String = w.map_data.pads[0].target
	var room := w.spire_room
	for action in paths[mid]:
		var parts = action.split(" ")
		match parts[0]:
			"move":
				await tap("move_"+parts[1],8)
			"shift":
				var target := ["past","present","future"].find(parts[1])
				await tap("era_shift" if (room.current_era()+1)%3==target else "era_shift_prev",1)
			_:
				await tap("confirm",1)
		if GameState.map_id!=mid: break
	check(GameState.map_id==dest,mid+" expected "+dest+" saw "+GameState.map_id+" cell "+str(room.hero_cell(w))+" key "+str(room.room_key_taken)+" era "+str(room.current_era()))
	print("Walk ",mid," -> ",GameState.map_id)
