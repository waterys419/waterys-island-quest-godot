extends Node

var main: MainController
var failures := 0
var checks := 0
const RETURN := "Return to Main Menu"

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func tap(action: String, pad := false) -> void:
	for event in InputMap.action_get_events(action):
		if (pad and event is InputEventJoypadButton) or (not pad and event is InputEventKey):
			for pressed in [true, false]:
				var e := event.duplicate()
				e.pressed = pressed
				Input.parse_input_event(e)
				await get_tree().process_frame
				await get_tree().process_frame
			return
	check(false, "Missing binding for " + action)

func check_title() -> void:
	check(main.mode == main.Mode.TITLE and main.title_screen.visible, "Title screen")
	check(not main.start_menu.active and not main.settings_menu.active and not main.choice_menu.active, "No modal")
	check(not main.world_view.visible and not main.world_view.in_battle and not main.battle_view.active, "World suspended")
	check(AudioManager.get_current_song() == "title", "Title music")
	if main.discord_presence and main.discord_presence.client:
		main.discord_presence._update_activity()
		check(main.discord_presence.client._wanted_activity.details == "Main Menu", "Menu activity")

func _ready() -> void:
	call_deferred("run")

func run() -> void:
	AudioManager._headless = true
	GameState.save_path = "user://return_title_%d.json" % Time.get_ticks_usec()
	main = preload("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	check_title()
	main.title_screen.select_option_by_name("SETTINGS")
	check(not main.settings_menu._row_keys.has("return_title"), "No return action at title")
	main.settings_menu.step_cancel()
	GameState.new_game(1, false)
	main.enter_world("town_a", Vector2(-1,-1))
	await tap("menu")
	await tap("move_right")
	await tap("move_down")
	await tap("move_down")
	var menu := main.start_menu
	check(menu.active and menu.main_label(menu._sel) == RETURN, "Keyboard navigation")
	for i in range(menu._main_labels.size()):
		var label := menu._main_labels[i]
		var edge := menu._main_labels[i+menu.MAIN_ROWS].position.x if i+menu.MAIN_ROWS < menu._main_labels.size() else 308.0
		check(label.position.x + label.get_minimum_size().x <= edge, "Label fits: " + label.text)
	await tap("confirm")
	var prompt := main.choice_menu
	check(prompt.active and prompt.options == ["Yes", "No"] and prompt.selected == 1, "Default No")
	check(prompt.title.text == "Return to the title screen?\nUnsaved progress will be lost.", "Warning")
	check(prompt.title.get_minimum_size().x <= 232 and prompt.title.get_minimum_size().y <= 28, "Prompt fits")
	await tap("confirm")
	check(menu.active and main.world_view.paused and main.mode == main.Mode.WORLD, "No keeps pause")
	await tap("confirm", true)
	await tap("move_up", true)
	await tap("cancel", true)
	check(menu.active and menu.main_label(menu._sel) == RETURN, "Controller cancel restores row")
	await tap("confirm", true)
	check(prompt.active and prompt.selected == 1, "Controller prompt resets")
	await tap("move_up", true)
	await tap("confirm", true)
	check_title()
	check(not GameState.has_any_save(), "No autosave on return")

	# Leave an unsaved puzzle and load the earlier sanctuary through the slot UI.
	GameState.new_game(2, false)
	main.enter_world("spire_f10_arena", Vector2(-1,-1))
	GameState.spire.add_shards(7)
	check(GameState.save_to_slot(2), "Checkpoint")
	var digest := FileAccess.get_sha256(GameState.slot_path(2))
	main.enter_world("spire_f24", Vector2(-1,-1))
	GameState.spire.add_shards(9)
	main._on_open_start_menu()
	menu.select_main_by_name("Settings")
	var settings := main.settings_menu
	settings.select_row_by_key("return_title")
	settings.step_confirm()
	check(prompt.active and prompt.selected == 1, "Settings default No")
	prompt.choose(-1)
	check(settings.active and settings._row_keys[settings._sel] == "return_title", "Settings cancel")
	settings.step_confirm()
	prompt.choose(0)
	check_title()
	check(GameState.spire.shards == 0 and main.world_view.spire_room.floor_num != 24, "Clear active puzzle")
	main.title_screen.select_option_by_name("CONTINUE")
	check(main.slot_menu.visible and main.slot_menu.selected == 2, "Continue slot")
	main.slot_menu.accept()
	check(main.mode == main.Mode.WORLD and GameState.map_id == "spire_f10_arena" and GameState.spire.shards == 7, "Saved Spire progress")
	if main.discord_presence and main.discord_presence.client:
		check(main.discord_presence.client._wanted_activity.details == DataStore.get_map(GameState.map_id).name, "Field presence restored")

	GameState.set_debug_option("invincible", true)
	main._on_open_start_menu()
	menu.select_main_by_name("Debug Room")
	for i in range(300):
		if not main.debug_room.busy(): break
		await get_tree().process_frame
	check(GameState.debug_room_active, "Entered Debug Room")
	main._on_open_start_menu()
	menu.select_main_by_name(RETURN)
	prompt.choose(0)
	check_title()
	check(not GameState.debug_room_active and not main.debug_room.active and not GameState.god_mode, "Clear debug flags")
	check(GameState.active_slot == 2, "Debug snapshot keeps slot 2 selected")
	check(FileAccess.get_sha256(GameState.slot_path(2)) == digest and not FileAccess.file_exists(GameState.slot_path(1)), "No save changes")
	main.title_screen.select_option_by_name("CONTINUE")
	main.slot_menu.accept()
	check(GameState.map_id == "spire_f10_arena" and not GameState.debug_invincible, "Load after Debug Room")
	# The hidden island surf loops independently of the music player.
	main.enter_world("secret_island", Vector2(224,396))
	var surf: AudioStreamPlayer = main.world_view.secret.surf
	main._on_open_start_menu()
	menu.select_main_by_name(RETURN)
	if DisplayServer.get_name() == "headless":
		AudioManager._headless = false
		surf.play()
		AudioManager.play_battle("skill_25")
		AudioManager.play_sfx("qte_good")
		AudioManager._headless = true
		check(surf.playing and AudioManager._battle_players[0].playing, "Dummy audio started")
	prompt.choose(0)
	check_title()
	check(not surf.playing and AudioManager._battle_players.all(func(v): return not v.playing)
		and AudioManager._qte_players.all(func(v): return not v.playing), "Stop surf, effects and timing cues")
	await get_tree().create_timer(0.4).timeout
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameState.slot_path(2)))
	print("RETURN_TITLE checks=", checks, " failures=", failures)
	get_tree().quit(int(failures > 0))
