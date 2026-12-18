extends Node
## Captures TRUE native 1920x1080 screenshots of Turtle Town, Mossback Woods (closed & open gate),
## layered HD-2D Battle screen, and all 4 Hero Classes in Turtle Town!

const OUT_DIR := "/home/waterys/tbots-dev/research/waterys-quest-godot/reports/shots"
const MOCKUP_PATH := "/home/waterys/tbots-dev/research/waterys-quest-godot/art-mockups/mockup-2-pixel-modern.png"


func _ready() -> void:
	call_deferred("_capture_all")


func _wait_frames(n: int = 3) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _save_native_shot(filename: String) -> Image:
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		push_error("CaptureShots: empty viewport image for " + filename)
		return null
	var path := OUT_DIR.path_join(filename)
	var err := img.save_png(path)
	if err != OK:
		push_error("CaptureShots: failed to save %s (err %d)" % [path, err])
	else:
		print("SHOT_OK (%dx%d): %s" % [img.get_width(), img.get_height(), path])
	return img


func _save_classes_grid(imgs: Array, filename: String) -> void:
	var half_w := 960
	var half_h := 540
	var out := Image.create(half_w * 3 + 8, half_h * 2 + 4, false, Image.FORMAT_RGBA8)
	out.fill(Color("#111622"))
	for i in imgs.size():
		var im: Image = imgs[i]
		if im == null:
			continue
		var c := im.duplicate() as Image
		c.resize(half_w, half_h, Image.INTERPOLATE_BILINEAR)
		if c.get_format() != Image.FORMAT_RGBA8:
			c.convert(Image.FORMAT_RGBA8)
		out.blit_rect(c, Rect2i(0, 0, half_w, half_h), Vector2i((i%3)*(half_w+4),(i/3)*(half_h+4)))
	var path := OUT_DIR.path_join(filename)
	out.save_png(path)
	print("CLASSES_GRID_OK: " + path)


func _capture_all() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)

	var tmp_save := "user://capture_shots_save.json"
	var tmp_cfg := "user://capture_shots_settings.cfg"
	if FileAccess.file_exists(tmp_save):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_save))
	if FileAccess.file_exists(tmp_cfg):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_cfg))
	GameState.save_path = tmp_save
	SettingsManager.set_config_path(tmp_cfg)
	SettingsManager.reset_defaults()
	SettingsManager.resolution_index = 4 # 1920x1080
	SettingsManager.window_mode = "windowed"
	SettingsManager.scaling_mode = "fit"
	SettingsManager.pixel_filter = "sharp"
	SettingsManager.graphics_quality = "high"
	SettingsManager.art_style = "v2"
	SettingsManager.apply_all()

	var packed: PackedScene = load("res://scenes/main.tscn")
	var main: MainController = packed.instantiate()
	add_child(main)
	await _wait_frames(4)

	# 1. All starting classes in Turtle Town at native 1920x1080
	main._on_new_game_requested()
	var class_imgs: Array = []
	for cid in DataStore.classes.size():
		main._on_class_chosen(cid)
		GameState.qstate = 1
		GameState.px = 120.0
		GameState.py = 188.0
		GameState.face = 0
		GameState.reset_trail()
		for i in range(12):
			GameState.push_trail(Vector2(102.0 + i * 1.5, 188.0))
		main.world_view.anim_t = 1.2
		main.world_view.moving = false
		main.world_view._update_camera()
		main.world_view.queue_redraw()
		await _wait_frames(2)
		main.lighting_layer.set_deterministic_time(1.2, main.world_view.last_portal_screen_pos, "town")
		await _wait_frames(2)
		var cim := await _save_native_shot("10_class_%s.png" % DataStore.get_class_data(cid).key)
		class_imgs.append(cim)
		if cid == 1:
			await _save_native_shot("02_town_a_v2_high.png")
	_save_classes_grid(class_imgs, "10_classes_town.png")

	# 2. Mossback Woods (Mossback Woods) — Closed Vine Gate in continuous dividing wall + Cooler Dappled Grove Lighting
	main._on_class_chosen(1) # Warrior
	GameState.qstate = 1
	main.enter_world("forest_b", Vector2(96.0, 76.0))
	GameState.face = 3
	GameState.gate_open = false
	GameState.reset_trail()
	for i in range(12):
		GameState.push_trail(Vector2(78.0 + i * 1.5, 76.0))
	main.world_view.anim_t = 1.2
	main.world_view._update_camera()
	main.world_view.queue_redraw()
	await _wait_frames(2)
	main.lighting_layer.set_deterministic_time(1.2, main.world_view.last_portal_screen_pos, "grove")
	await _wait_frames(2)
	await _save_native_shot("03_forest_gate.png")

	# 3. Mossback Woods — Opened Stone Archway + Continuous Road + Quest Mossling waiting ahead!
	GameState.gate_open = true
	GameState.foe_down = false
	GameState.px = 124.0
	GameState.py = 76.0
	GameState.face = 3
	GameState.reset_trail()
	for i in range(12):
		GameState.push_trail(Vector2(106.0 + i * 1.5, 76.0))
	main.world_view._update_camera()
	main.world_view.queue_redraw()
	await _wait_frames(2)
	main.lighting_layer.set_deterministic_time(1.2, main.world_view.last_portal_screen_pos, "grove")
	await _wait_frames(2)
	await _save_native_shot("03b_forest_gate_open.png")

	# 4. Layered HD-2D Mossback Woods Battle Screen (Warrior + Coldmountain vs Soggy Mossling + crisp pixel UI)
	main._on_start_battle("mossling", 255, Vector2(218.0, 100.0))
	main.battle_view.step_confirm() # advance opening message to show crisp 2-col skill menu!
	await _wait_frames(2)
	main.lighting_layer.set_deterministic_time(1.2, Vector2.ZERO, "battle")
	await _wait_frames(2)
	await _save_native_shot("09_battle.png")

	# 5. Shellstone Ruins Field (warm torch/sun HD-2D lighting, feathered sand drifts, pillars, arches, brazier, bat/crab, Deified, Drazkul)
	main.battle_view.active = false
	main.battle_view.visible = false
	main.battle_stage.visible = false
	GameState.qstate = 2
	GameState.coat = 0
	main.enter_world("ruins_c", Vector2(104.0, 96.0))
	GameState.face = 3
	GameState.reset_trail()
	for i in range(12):
		GameState.push_trail(Vector2(86.0 + i * 1.5, 96.0))
	main.world_view.anim_t = 1.2
	main.world_view._update_camera()
	main.world_view.queue_redraw()
	await _wait_frames(2)
	main.lighting_layer.set_deterministic_time(1.2, main.world_view.last_portal_screen_pos, "ruins")
	await _wait_frames(2)
	await _save_native_shot("11_ruins_field.png")

	# 6. Shellstone Ruins — Deified (Sunder teacher) on open floor [10, 21] with crisp dialogue
	GameState.px = 76.0
	GameState.py = 148.0
	GameState.face = 0
	GameState.reset_trail()
	for i in range(12):
		GameState.push_trail(Vector2(60.0 + i * 1.3, 148.0))
	main.world_view._update_camera()
	main.world_view.try_interact()
	await _wait_frames(2)
	main.dialogue_box.advance() # reveal full Deified line cleanly
	main.world_view.queue_redraw()
	await _wait_frames(2)
	main.lighting_layer.set_deterministic_time(1.2, main.world_view.last_portal_screen_pos, "ruins")
	await _wait_frames(2)
	await _save_native_shot("12_ruins_deified.png")
	while main.dialogue_box.active:
		main.dialogue_box.advance()
	main.world_view.paused = false

	# 7. Shellstone Ruins — Finale scene with two-headed Drazkul & Coldmountain on east sand courtyard!
	GameState.qstate = 2
	GameState.px = 166.0
	GameState.py = 88.0
	GameState.face = 3
	GameState.reset_trail()
	for i in range(12):
		GameState.push_trail(Vector2(150.0 + i * 1.3, 88.0))
	main.world_view._update_camera()
	main.world_view.paused = true
	main.dialogue_box.start_scenes(["finale"], "")
	# Advance to Coldmountain / Drazkul lines ("Yeah. See? Draz is here.")
	for _s in range(6):
		main.dialogue_box.advance()
	main.world_view.queue_redraw()
	await _wait_frames(2)
	main.lighting_layer.set_deterministic_time(1.2, main.world_view.last_portal_screen_pos, "ruins")
	await _wait_frames(2)
	await _save_native_shot("13_ruins_finale.png")
	while main.dialogue_box.active:
		main.dialogue_box.advance()
	main.world_view.paused = false

	# 8. Shellstone Ruins — Party Battle with 3 Foes (Warrior + Sunder = 8 choices + Waterys + Sunset Gold Coldmountain vs 2 Bats + Crab!)
	GameState.flags["SUNDER"] = true
	GameState.flags["MEND_W"] = true
	GameState.flags["KIND_W"] = true
	GameState.flags["RECORDS"] = true
	GameState.flags["HRSHADE"] = true
	GameState.flags["WRAITH"] = true
	GameState.join_waterys()
	GameState.coat = 2 # Sunset Gold coat!
	GameState.qstate = 4
	main._on_start_battle("bat", 10, Vector2(218.0, 100.0), ["bat", "crab", "bat"])
	main.battle_view.step_confirm() # show Warrior 8-choice battle menu & crisp 3-foe HP list
	await _wait_frames(2)
	main.lighting_layer.set_deterministic_time(1.2, Vector2.ZERO, "ruins_battle")
	await _wait_frames(2)
	await _save_native_shot("14_ruins_party_battle_3foes.png")

	# 8b. Waterys 10-skill scrollable battle menu check + 6-item list check
	main.battle_view.actor_mid = GameState.WATERYS_MEMBER
	main.battle_view.bstate = "menu"
	main.battle_view._build_menu()
	main.battle_view.menu_sel = 0
	main.battle_view._refresh_ui()
	await _wait_frames(2)
	main.lighting_layer.set_deterministic_time(1.2, Vector2.ZERO, "ruins_battle")
	await _wait_frames(2)
	await _save_native_shot("14b_battle_waterys_10skills.png")

	for iid in range(1, 7):
		GameState.give_item(iid, 2)
	main.battle_view.choose_menu_index(main.battle_view.menu_list.find(BattleView.ITEM_CODE))
	await _wait_frames(2)
	main.lighting_layer.set_deterministic_time(1.2, Vector2.ZERO, "ruins_battle")
	await _wait_frames(2)
	await _save_native_shot("14c_battle_items.png")

	main.battle_view.bstate = "menu"
	main.battle_view._refresh_ui()
	main.battle_view.choose_menu_index(0) # Holy Splash -> 3-foe target list
	await _wait_frames(2)
	main.lighting_layer.set_deterministic_time(1.2, Vector2.ZERO, "ruins_battle")
	await _wait_frames(2)
	await _save_native_shot("14d_battle_targets.png")

	# 8c. Also verify 2560x1440 battle menu rendering inside the SAME single window run
	main.battle_view.bstate = "menu"
	main.battle_view._refresh_ui()
	DisplayServer.window_set_size(Vector2i(2560, 1440))
	await _wait_frames(4)
	main.lighting_layer.set_deterministic_time(1.2, Vector2.ZERO, "ruins_battle")
	await _wait_frames(2)
	await _save_native_shot("14e_battle_1440p.png")
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	await _wait_frames(3)

	# 9. Coat Picker in Turtle Town (showing live Coldmountain Sunset Gold coat preview!)
	main.battle_view.active = false
	main.battle_view.visible = false
	main.battle_stage.visible = false
	GameState.qstate = 3
	GameState.coat = 2
	main.enter_world("town_a", Vector2(104.0, 96.0))
	GameState.face = 1
	main._open_coat_picker()
	main.world_view._update_camera()
	main.world_view.queue_redraw()
	await _wait_frames(2)
	main.lighting_layer.set_deterministic_time(1.2, main.world_view.last_portal_screen_pos, "town")
	await _wait_frames(2)
	await _save_native_shot("15_coat_picker.png")

	if FileAccess.file_exists(tmp_save):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_save))
	if FileAccess.file_exists(tmp_cfg):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_cfg))
	get_tree().quit(0)
