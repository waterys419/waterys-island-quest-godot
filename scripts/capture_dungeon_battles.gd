extends Node
const OUT := "/home/waterys/tbots-dev/out/qgodot-battle-bg-dec08/screenshots"
func _ready() -> void:
	call_deferred("capture")

func capture() -> void:
	AudioManager._headless = true
	GameState.save_path = "user://battle_bg_capture_save.json"
	SettingsManager.set_config_path("user://battle_bg_capture_settings.cfg")
	SettingsManager.reset_defaults()
	SettingsManager.art_style = "v2"
	SettingsManager.graphics_quality = "low"
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	GameState.new_game(0)
	GameState.join_waterys()
	for map_key in ["cave_d", "cave_d_b2", "cave_d_b3", "cave_d_b4", "shrine_f", "shrine_f_b2", "shrine_f_b3", "shrine_f_b4", "mine_e", "mine_b2", "mine_b3", "mine_depths"]:
		main.enter_world(map_key, Vector2(64, 64))
		var family := AssetStore.get_battle_dungeon_family(map_key)
		var foes := ["shade", "wisp"] if family == "shrine" else (["bat"] if family == "cave" else ["mole"])
		main._on_start_battle(foes[0], 254, Vector2.ZERO, foes)
		main.battle_view.set_process(false)
		main.battle_view.anim_t = 0
		await frame(map_key)
		# Exercise the indoor fallback with the dedicated texture unavailable.
		if map_key in ["cave_d_b2", "shrine_f_b2", "mine_b2"]:
			var path := "res://assets/art_v2/battle/" + family + "-background.png"
			var original: Texture2D = AssetStore._sheets[path]
			AssetStore._sheets[path] = null
			await frame(map_key + "-fallback")
			AssetStore._sheets[path] = original
	print("DUNGEON_BATTLES_RENDER_OK")
	get_tree().quit()

func frame(label: String) -> void:
	for i in range(4): await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	assert(img != null and not img.is_empty())
	assert(img.save_png(OUT + "/" + label + ".png") == OK)
	print("FRAME_OK ", label)
