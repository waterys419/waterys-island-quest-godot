extends Node

var failures := 0
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("SAVE_SLOTS_FAIL " + message)

func write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()

func digest(slot: int) -> String:
	return FileAccess.get_sha256(GameState.slot_path(slot))

func tap(event: InputEvent) -> void:
	for pressed in [true, false]:
		event.pressed = pressed
		Input.parse_input_event(event.duplicate())
		await get_tree().process_frame
		await get_tree().process_frame

func _ready() -> void:
	call_deferred("run")

func run() -> void:
	AudioManager._headless = true
	for i in range(1, 4):
		check(GameState.slot_path(i) == "user://waterys_quest_save_%d.json" % i, "default filename")
	var prefix := "user://slot_test_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var legacy := prefix + "_old.json"
	GameState.save_path = prefix + ".json"
	SettingsManager.set_config_path(prefix + ".cfg")
	check(GameState.migrate_legacy_save(legacy) and not GameState.has_any_save(), "no save invented")
	GameState.new_game(1, false)
	GameState.custom_hero_name = "River"
	GameState.lv = 4
	var old := GameState._save_payload()
	old.erase("play_seconds")
	write(legacy, JSON.stringify(old))
	var original := FileAccess.get_sha256(legacy)
	check(GameState.migrate_legacy_save(legacy) and digest(1) == original, "exact copy")
	check(GameState.slot_summary(2).is_empty() and GameState.slot_summary(3).is_empty(), "only slot one")
	var info := GameState.slot_summary(1)
	check(info.get("name") == "River" and info.get("level") == 4, "hero and level")
	check(info.get("area") == DataStore.get_map(GameState.map_id).name and info.get("date", "").length() == 10 and info.get("time") == "", "area, date and absent time")
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	var picker: SaveSlots = main.slot_menu
	main.title_screen.select_option_by_name("CONTINUE")
	check(picker.visible and picker.selected == 1, "continue picker")
	var key := InputEventKey.new()
	key.keycode = KEY_DOWN
	await tap(key)
	check(picker.selected == 2, "keyboard down")
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_DPAD_DOWN
	await tap(pad)
	check(picker.selected == 3, "controller down")
	pad.button_index = JOY_BUTTON_A
	await tap(pad)
	check(picker._question.text == "Empty slot", "controller confirm")
	check(picker.visible and picker.selected == 3 and GameState.active_slot == 1 and main.title_screen.visible, "empty cannot load")
	pad.button_index = JOY_BUTTON_B
	await tap(pad)
	check(not picker.visible and main.title_screen.visible, "controller cancel")
	main.title_screen.select_option_by_name("NEW GAME")
	check(picker.visible and picker.selected == 2, "first empty")
	picker.move(-1)
	picker.accept()
	check(picker.confirming and not picker.overwrite and not main.class_select.visible, "default No")
	picker.accept()
	check(picker.visible and not picker.confirming and digest(1) == original, "No returns to slots")
	picker.accept()
	picker.move(1)
	picker.accept()
	check(main.class_select.visible and digest(1) == original, "Yes defers write")
	main._on_class_chosen(2)
	main.world_view.secret.tick(main.world_view, 5.0)
	while main.dialogue_box.active: main.dialogue_box.advance()
	main._on_hero_name_cancelled()
	main.class_select.cancelled.emit()
	check(digest(1) == original and main.title_screen.visible, "cancel name and class")
	main.title_screen.select_option_by_name("NEW GAME")
	picker.accept()
	main._on_class_chosen(2)
	main.world_view.secret.tick(main.world_view, 5.0)
	while main.dialogue_box.active: main.dialogue_box.advance()
	main._on_hero_name_submitted("Astra")
	while main.dialogue_box.active: main.dialogue_box.advance()
	check(GameState.active_slot == 2 and GameState.slot_summary(2).get("name") == "Astra", "new slot two")
	GameState.play_seconds = 3723.0
	main._on_travel_destination_chosen(GameState.map_id, Vector2(GameState.px, GameState.py))
	check(GameState.slot_summary(2).get("time") == "01:02" and digest(1) == original, "travel autosave")
	var second := digest(2)
	main._on_open_start_menu()
	main.start_menu.select_main_by_name("Save")
	check(picker.visible and picker.selected == 2, "manual defaults to active")
	picker.back()
	check(main.start_menu.visible and GameState.active_slot == 2, "cancel returns to menu")
	GameState.custom_hero_name = "Ash"
	main.start_menu.select_main_by_name("Save")
	picker.move(1)
	picker.accept()
	check(GameState.active_slot == 3 and GameState.slot_summary(3).get("name") == "Ash", "manual selects slot three")
	var third := digest(3)
	main._show_title()
	main.title_screen.select_option_by_name("CONTINUE")
	picker.move(1)
	picker.accept()
	check(GameState.active_slot == 1 and GameState.custom_hero_name == "River" and GameState.play_seconds == 0, "continue first")
	GameState.gold += 9
	check(GameState.save_game() and digest(1) != original and digest(2) == second and digest(3) == third, "independent autosave")
	var first := digest(1)
	check(GameState.migrate_legacy_save(legacy) and digest(1) == first and FileAccess.get_sha256(legacy) == original, "migration never replaces either file")
	check(GameState.load_slot(2) and GameState.play_seconds == 3723 and GameState.custom_hero_name == "Astra", "restore elapsed")
	main._on_open_start_menu()
	main.start_menu.select_main_by_name("Save")
	picker.move(1)
	picker.accept()
	check(picker.confirming and not picker.overwrite and digest(3) == third and GameState.active_slot == 2, "manual confirm")
	picker.move(1)
	picker.accept()
	check(GameState.active_slot == 3 and GameState.slot_summary(3).get("name") == "Astra" and digest(2) == second, "manual Yes")
	var saved := digest(3)
	GameState.set_god_mode(true)
	check(not GameState.save_to_slot(1) and GameState.active_slot == 3 and digest(1) == first, "debug blocks retarget")
	GameState.set_god_mode(false)
	check(digest(3) == saved, "debug leaves file alone")
	write(GameState.slot_path(1), "{")
	check(not GameState.load_slot(1) and GameState.slot_summary(1).get("invalid", false), "broken JSON")
	check(not GameState.save_to_slot(4) and not GameState.load_slot(0) and GameState.active_slot == 3, "bad slot preserves selection")
	for path in [GameState.slot_path(1), GameState.slot_path(3), legacy]:
		DirAccess.remove_absolute(path)
	GameState.active_slot = 1
	main._show_title()
	main.title_screen.select_option_by_name("CONTINUE")
	check(picker.visible and picker.selected == 2, "slot two alone is discoverable")
	DirAccess.remove_absolute(GameState.slot_path(2))
	if failures == 0:
		print("SAVE_SLOTS_OK ", checks)
	get_tree().quit(int(failures > 0))
