extends Node
## Off-screen captures of weather and time of day (render with a real display driver; see out/weather/tools/render.sh).
## `-- --shots <dir>`: stills.  `-- --clip`: a ~27 s scripted sequence for --write-movie (fixed fps).

var main
var amb: AmbientLayer
var out := ""

func _ready() -> void:
	call_deferred("run")

func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func shot(label: String) -> void:
	if out.is_empty(): return
	print("state ", label, " tint=", amb.tint_color(), " active=", amb.active, " fog=", amb.fog_amount(), " wc=", amb.weather_counts(), " tintvis=", amb._tint.is_visible_in_tree())
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/" + label + ".png")
	print("shot ", label)

func scene(map_id: String, minutes: float, kind: String, spot: Vector2 = Vector2(-1, -1), level := 1.0) -> void:
	main.enter_world(map_id, spot)
	if main.dialogue_box.visible:    # e.g. the Sky Gulls intro on the beach: not part of the weather shots
		main.dialogue_box.active = false
		main.dialogue_box.visible = false
		main.world_view.paused = false
	GameState.face = 0
	amb.clock_override = minutes
	GameState.clock_min = minutes
	if kind == "":
		amb.weather.stop(true)
	else:
		amb.weather.start(kind, true)
		amb.weather.level = level
	show_cloud()
	amb.weather.rainbow = 0.0
	amb.weather.flash = 0.0
	amb.weather.next_flash = 2.5
	amb.weather.shooting = -1.0

func run() -> void:
	AudioManager._headless = true
	GameState.save_path = "user://capture_weather.json"
	SettingsManager.set_config_path("user://capture_weather.cfg")
	SettingsManager.reset_defaults()
	SettingsManager.art_style = "v2"
	SettingsManager.graphics_quality = "low" if "--low" in OS.get_cmdline_user_args() else "high"
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(2)
	GameState.new_game(0, false)
	GameState.join_waterys(3)
	GameState.flags["GULLS"] = true    # Sky Gulls already beaten: no boss intro over the beach shots (capture state only)
	amb = main.world_view.ambient
	var args := OS.get_cmdline_user_args()
	if "--clouds" in args:
		await clouds_clip()
	elif "--clip" in args:
		await clip()
	else:
		var i := args.find("--shots")
		out = args[i + 1] if i >= 0 else "user://"
		DirAccess.make_dir_recursive_absolute(out)
		await stills()
	get_tree().quit()

func settle(n := 90) -> void:
	# let clouds, particles and fades run on real frames
	await frames(n)

func stills() -> void:
	var town := Vector2(120, 150)
	for spec in [
		["1-turtle-town-day", "town_a", 600.0, "", town],
		["1-turtle-town-dusk", "town_a", 1115.0, "", town],
		["1-turtle-town-night", "town_a", 1300.0, "", town],
		["1-turtle-town-rain", "town_a", 640.0, "rain", town],
		["2-mossback-woods-dawn-fog", "forest_b", 375.0, "fog", Vector2(-1, -1)],
		["2-mossback-woods-leaves", "forest_b", 900.0, "leaves", Vector2(-1, -1)],
		["2-mossback-woods-night", "forest_b", 1320.0, "", Vector2(-1, -1)],
		["3-snackwreck-beach-storm", "coast_g", 800.0, "storm", Vector2(-1, -1)],
		["3-snackwreck-beach-mist", "coast_g", 420.0, "mist", Vector2(-1, -1)],
		["3-snackwreck-beach-night", "coast_g", 1350.0, "", Vector2(-1, -1)],
		["4-present-island-day", "ow_present", 660.0, "", Vector2(-1, -1)],
		["4-present-island-night", "ow_present", 1380.0, "", Vector2(-1, -1)],
		["4-present-island-rain", "ow_present", 760.0, "rain", Vector2(-1, -1)],
		["5-future-town-snow-night", "frozen_town", 1280.0, "snow", Vector2(-1, -1)],
		["5-past-village-dusk", "village_a", 1120.0, "", Vector2(-1, -1)],
	]:
		var only := OS.get_cmdline_user_args().find("--only")
		if only >= 0 and not str(spec[0]).begins_with(OS.get_cmdline_user_args()[only + 1]): continue
		await scene(spec[1], spec[2], spec[3], spec[4])
		await settle()
		await shot(spec[0])
	# a rainbow after rain
	await scene("town_a", 700.0, "", town)
	amb.weather.rainbow = 1.0
	amb.weather.rainbow_left = 40.0
	await settle(30)
	await shot("1-turtle-town-rainbow")

func clip() -> void:
	# 1. cloud bodies drifting over the island (6 s)
	await scene("ow_present", 640.0, "")
	await frames(180)
	# 2. rolling fog in Mossback Woods at dawn (6 s)
	await scene("forest_b", 380.0, "fog")
	await frames(180)
	# 3. rain over Turtle Town, clouds overhead (6 s)
	await scene("town_a", 650.0, "rain", Vector2(120, 150))
	await frames(180)
	# 4. dusk -> night in Turtle Town: windows light up (9 s, 17:20 -> 21:00)
	await scene("town_a", 1040.0, "", Vector2(120, 150))
	for i in 270:
		amb.clock_override = 1040.0 + 220.0 * float(i) / 269.0
		GameState.clock_min = amb.clock_override
		await get_tree().process_frame


func show_cloud() -> void:
	## Put up to two cloud bodies in view, clear of the hero and the place labels (as they would drift by in play).
	if amb.clouds.is_empty(): return
	amb._sample_camera()
	var placed := 0
	var used: Array = []
	for gy in [8, 60, 120, 20, 150]:
		for gx in [20, 250, 130, 60, 200, 300]:
			if placed >= mini(2, amb.clouds.size()): return
			var c: Dictionary = amb.clouds[placed]
			var cand := Vector2(gx, gy)
			c["s"] = cand
			var r := amb.cloud_rect(c)
			var clash := false
			for u in used: if r.grow(8).intersects(u): clash = true
			if not clash and amb.cloud_clear_target(c) >= 1.0:
				c["fade"] = 1.0
				used.append(r)
				placed += 1


func clouds_clip() -> void:
	## 20 s on the world map at midday: the hero walks east then back so the camera pans; clouds drift in two layers,
	## shadows stay under their clouds, and clouds only leave/re-enter fully off screen.
	await scene("ow_present", 720.0, "")
	for i in 250: amb.step(0.1)    # let the sky settle into its natural spread
	main.world_view.paused = true  # no map events while the capture moves the hero; the sky keeps running
	var start := Vector2(GameState.px, GameState.py)
	var w0 := amb.cloud_wraps
	for i in 600:
		var k := float(i) / 599.0
		GameState.px = start.x + sin(k * PI) * 150.0
		GameState.py = start.y + sin(k * TAU) * 25.0
		GameState.face = 3 if k < 0.5 else 2
		main.world_view._update_camera()
		await get_tree().process_frame
	print("cloud re-entries during the clip: ", amb.cloud_wraps - w0, " on screen now: ", amb.clouds_on_screen())
