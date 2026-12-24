extends Node

var main: MainController
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


func tap(key := KEY_ENTER) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
		await get_tree().process_frame
		await get_tree().process_frame


func talk() -> void:
	for i in 40:
		if not main.dialogue_box.active: return
		await tap(KEY_Z)
	check(false, "Dialogue stuck")


func story(label: String) -> void:
	var player := AudioManager._title_player
	print(label, " song=", AudioManager.get_current_song(), " playing=", player.playing,
		" pos=", player.get_playback_position(), " dB=", player.volume_db)
	check(AudioManager.get_current_song() == "intro" and player.playing and not AudioManager._music_player.playing, label)


func _ready() -> void:
	call_deferred("run")


func run() -> void:
	GameState.save_path = "user://island_music_%d.json" % Time.get_ticks_usec()
	AudioManager._headless = false
	main = preload("res://scenes/main.tscn").instantiate()
	add_child(main)
	var world := main.world_view
	var player := AudioManager._title_player
	await get_tree().create_timer(1.1).timeout
	check(main.title_screen.visible and player.playing, "Title")
	await tap()
	check(main.slot_menu.visible, "New Game slot")
	await tap()
	check(main.class_select.visible, "Class selection")
	await get_tree().create_timer(0.9).timeout
	await tap()
	story("Class confirmed")
	check(world.secret.phase == "wake" and world.secret.surf.playing, "Washed ashore")
	var playback := player.get_stream_playback()
	await get_tree().create_timer(3.8).timeout
	story("Before wake")
	var position := player.get_playback_position()
	await get_tree().create_timer(1.5).timeout
	check(main.dialogue_box.active and world.secret.phase == "ask", "Waterys speaks")
	story("After wake")
	check(player.get_playback_position() > position and player.volume_db > -30, "Audible advancing track")
	await talk()
	check(main.hero_name_entry.visible, "Name entry")
	story("Naming")
	await tap()
	check(main.dialogue_box.active and world.paused, "Meeting Waterys")
	story("Join")
	await talk()
	await get_tree().create_timer(1.7).timeout
	check(not world.paused and not main.dialogue_box.active, "First control")
	var start_y := GameState.py
	await tap(KEY_UP)
	check(GameState.py < start_y, "Walk on the shore")
	story("Walking")
	check(player.playing and playback == player.get_stream_playback(), "No restart on naming or first control")
	await tap(KEY_ESCAPE)
	check(main.start_menu.active, "Pause")
	story("Menu")
	await tap(KEY_ESCAPE)
	for room in ["secret_home", "secret_loft", "secret_island"]:
		world.load_map(room, Vector2(-1,-1))
		story(room)
		check(player.playing and playback == player.get_stream_playback(), "Same recording across rooms")
	main._return_to_title()
	await tap(KEY_DOWN)
	await tap()
	check(main.slot_menu.visible and main.slot_menu.purpose == SaveSlots.Purpose.LOAD, "Continue")
	await tap()
	await get_tree().create_timer(1.7).timeout
	story("Continue")
	# The slot confirmation can also inspect the nearby raft on the load frame.
	if main.dialogue_box.active:
		print("Continue interaction: ", main.dialogue_box._full_text)
		await talk()
	check(GameState.map_id == "secret_island" and not world.paused, "Island save restored")
	var battle := main.battle_view
	for retry in [true, false]:
		var resume := player.get_playback_position()
		GameState.py = 350
		world.check_world_events()
		check(battle.active and AudioManager.get_current_song() == "battle", "Crab music")
		await get_tree().create_timer(1.7).timeout
		check(not player.playing and AudioManager._music_player.playing, "Battle takes over")
		if retry:
			battle._lose_battle()
			battle.step_confirm()
		else:
			for i in 120:
				if not battle.active: break
				match battle.bstate:
					"timing": battle.advance_attack_timing(1.4)
					"menu": battle.choose_menu_index(0)
					_: battle.step_confirm()
			check(GameState.flags.has("ISLE_CRABS"), "Crabs defeated")
		await get_tree().create_timer(1.7).timeout
		story("Retry" if retry else "Victory")
		check(player.get_playback_position() > resume, "Resumes past the interrupted position")
		await talk()
	world.secret.ask(main)
	await tap()
	check(world.secret.phase == "row", "Board boat")
	story("Rowing")
	world.secret.tick(world, world.secret.CROSSING + 0.1)
	check(GameState.map_id == "coast_g" and AudioManager.get_current_song() == "field", "Arrival")
	check(player.playing and AudioManager._music_player.playing, "Crossfade")
	await get_tree().create_timer(1.7).timeout
	check(not player.playing and AudioManager._music_player.playing, "Only coast music")
	AudioManager.stop_music()
	AudioManager.stop_effects()
	playback = null
	main.queue_free()
	await get_tree().create_timer(0.4).timeout
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameState.save_path))
	print("ISLAND_MUSIC checks=", checks, " failures=", failures)
	get_tree().quit(int(failures > 0))
