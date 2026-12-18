extends Node

const OUT := "/home/waterys/tbots-dev/out/qgodot-hero-name-dec08/screenshots"
var failures: Array[String] = []
var frames: Array = []

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error("HERO_NAME_FAIL: " + message)

func _ready() -> void:
	call_deferred("run")

func shot(label: String) -> void:
	for i in range(4):
		await get_tree().process_frame
	if not "--capture" in OS.get_cmdline_user_args():
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	check(img != null and not img.is_empty(), "Image exists")
	check(img.save_png(OUT + "/" + label + ".png") == OK, "Save screenshot")
	frames.append(label + ".png")

func run() -> void:
	AudioManager._headless = true
	GameState.save_path = "user://hero_name_test_save.json"
	SettingsManager.set_config_path("user://hero_name_test_settings.cfg")
	SettingsManager.reset_defaults()
	SettingsManager.graphics_quality = "low"
	SettingsManager.art_style = "v2"
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	GameState.new_game(0)
	check(EnemyHealth.REGULAR_MULTIPLIER == 1.0 and EnemyHealth.BOSS_MULTIPLIER == 1.0, "HP defaults remain unchanged")
	check(EnemyHealth.starting_hp({"hp": 11}, 14, 2.0, 3.0) == 22, "Regular HP uses only regular multiplier")
	check(EnemyHealth.starting_hp({"hp": 11, "no_run": true}, 14, 2.0, 3.0) == 33, "Boss HP uses only boss multiplier")
	var original_enemies := DataStore.enemies.duplicate(true)
	for key in DataStore.enemies:
		var definition: Dictionary = DataStore.enemies[key]
		main.battle_view.begin_battle_group([key], 254)
		check(main.battle_view.foes[0].hp == definition.hp and main.battle_view.foes[0].max_hp == definition.hp, "Default initial HP: " + key)
		main.battle_view.foes.clear()
		check(main.battle_view._summon_foe(key), "Summon exists: " + key)
		check(main.battle_view.foes[0].hp == definition.hp and main.battle_view.foes[0].max_hp == definition.hp, "Default summon/phase HP: " + key)
		for stat in ["atk", "def", "xp", "gold"]:
			check(main.battle_view.foes[0][stat] == definition[stat], "Unchanged enemy stat: " + key + "/" + stat)
	for map_key in DataStore.maps:
		for boss in DataStore.maps[map_key].get("bosses", []):
			check(DataStore.get_enemy(str(boss.enemy)).get("no_run", false), "Boss classification: " + str(boss.enemy))
	check(DataStore.get_enemy("frostbyte_ex").no_run and DataStore.get_enemy("the_winter_root").no_run, "Transformed bodies use boss multiplier")
	check(DataStore.enemies == original_enemies, "No data mutation or compounded scaling")
	main.battle_view.active = false
	main.battle_view.visible = false
	var original_save := FileAccess.get_file_as_string(GameState.save_path)
	main._on_new_game_requested()
	main._on_class_chosen(1)
	main.world_view.secret.tick(main.world_view, 5.0)
	while main.dialogue_box.active: main.dialogue_box.advance()
	check(main.mode == MainController.Mode.NAME_ENTRY and main.hero_name_entry.visible, "Class select opens naming")
	check(FileAccess.get_file_as_string(GameState.save_path) == original_save, "Opening naming does not overwrite saved game")
	await shot("01-new-hero")
	main._on_hero_name_cancelled()
	check(main.mode == MainController.Mode.CLASS_SELECT, "Cancel returns to class picker")
	check(FileAccess.get_file_as_string(GameState.save_path) == original_save, "Cancel preserves prior save")
	main._on_class_chosen(1)
	main.world_view.secret.tick(main.world_view, 5.0)
	while main.dialogue_box.active: main.dialogue_box.advance()
	main.hero_name_entry.entry.text = "WWWWWWW"
	main.hero_name_entry.submit()
	while main.dialogue_box.active: main.dialogue_box.advance()
	check(main.mode == MainController.Mode.WORLD, "Confirm enters world")
	check(GameState.hero_name() == "WWWWWWW", "Full maximum-width name")
	GameState.custom_hero_name = "wrong"
	check(GameState.load_game() and GameState.hero_name() == "WWWWWWW", "Name survives disk save/load")
	var named_payload := GameState._save_payload().duplicate(true)
	var legacy := named_payload.duplicate(true)
	legacy.erase("hero_name")
	GameState._apply_save_payload(legacy)
	check(GameState.hero_name() == "WARRIOR", "Old save uses class label, not previous name")
	GameState._apply_save_payload(named_payload)
	var invalid := named_payload.duplicate(true)
	invalid.hero_name = "漢字\nWWWWWWWWW[bad]"
	GameState._apply_save_payload(invalid)
	check(GameState.hero_name() == "WWWWWWW", "Loaded malformed name is bounded and font safe")
	invalid.hero_name = 99
	GameState._apply_save_payload(invalid)
	check(GameState.hero_name() == "WARRIOR", "Non-string name safely falls back")
	GameState._apply_save_payload(named_payload)
	check(GameState.member_name(1) == "Waterys" and GameState.member_name(2) == "Gamersnacks", "Companions unchanged")
	main._on_open_start_menu()
	await shot("02-start-menu")
	main.start_menu.select_main_by_name("Rename")
	check(main.hero_name_entry.visible and main.world_view.paused, "Rename pauses world")
	main.hero_name_entry.entry.text = "bad🙂"
	main.hero_name_entry.submit()
	check(main.hero_name_entry.visible and GameState.hero_name() == "WWWWWWW", "Invalid characters refused without mutation")
	await shot("03-invalid-name")
	main.hero_name_entry.entry.text = "Zax W"
	# Letter action bindings must not drive the world/menu while text entry owns input.
	Input.action_press("cancel")
	Input.action_press("confirm")
	await get_tree().process_frame
	check(main.hero_name_entry.visible and GameState.hero_name() == "WWWWWWW", "X/Z/Space action state does not close or submit naming")
	Input.action_release("cancel")
	Input.action_release("confirm")
	main._on_hero_name_cancelled()
	check(GameState.hero_name() == "WWWWWWW" and main.start_menu.active, "Cancel rename retains name and returns to menu")
	main.start_menu.select_main_by_name("Rename")
	main.hero_name_entry.entry.text = "O'Neil"
	await shot("04-rename")
	main.hero_name_entry.submit()
	check(GameState.hero_name() == "O'Neil", "Rename accepts supported punctuation")
	check(main.start_menu.active, "Rename returns to start menu")
	main.start_menu.select_main_by_name("Rename")
	main.hero_name_entry.entry.text = "   "
	main.hero_name_entry.submit()
	check(GameState.hero_name() == "WARRIOR", "Blank restores class word")
	main.start_menu.select_main_by_name("Rename")
	main.hero_name_entry.entry.text = "WWWWWWW"
	main.hero_name_entry.submit()
	main.start_menu.close_menu()
	main._on_world_dynamic("You", ["I am ready for Shellstone Ruins."], "")
	main.dialogue_box.advance()
	check(main.dialogue_box._speaker_lbl.text == "WWWWWWW", "Hero dialogue speaker renamed")
	await shot("05-dialogue")
	main.dialogue_box.visible = false
	main.dialogue_box.active = false
	GameState.join_waterys()
	main._on_start_battle("bat", 254, Vector2.ZERO, ["bat"])
	main.battle_view.set_process(false)
	var font := UiTheme.get_pixel_font()
	check("WWWWWWW" in main.battle_view._party_lbl.text, "Battle row displays full name")
	for line in main.battle_view._party_lbl.text.split("\n"):
		check(font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x <= 188, "Battle row fits: " + line)
	await shot("06-battle")
	if "--capture" in OS.get_cmdline_user_args():
		var file := FileAccess.open(OUT + "/manifest.json", FileAccess.WRITE)
		file.store_string(JSON.stringify(frames, "  "))
		if failures.is_empty():
			print("HERO_NAME_RENDER_OK: ", frames.size(), " frames")
	if failures.is_empty():
		print("HERO_NAME_OK: naming, saves, companions, input ownership, layout; all enemy spawns/summons and neutral HP multipliers")
	get_tree().quit(0 if failures.is_empty() else 1)
