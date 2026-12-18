extends Node
## Off-screen captures for the clouds v3 pass (render with a real display driver, software GL).
## `-- --shots <dir>`: stills, day and dusk, plus weather stills.  `-- --clip`: 20 s, three maps (day, dusk), for
## --write-movie at a fixed fps.  The same script runs on the old and new art, so the shots line up for a side-by-side.

var main
var amb: AmbientLayer
var out := ""

func _ready() -> void:
	call_deferred("run")

func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func shot(label: String) -> void:
	if out.is_empty() or DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/" + label + ".png")
	print("shot ", label)

func scene(map_id: String, minutes: float, kind: String, spot := Vector2(-1, -1), level := 1.0, place := true) -> void:
	main.enter_world(map_id, spot)
	if main.dialogue_box.visible:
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
	amb.weather.rainbow = 0.0
	amb.weather.flash = 0.0
	amb.weather.next_flash = 2.5
	amb.weather.shooting = -1.0
	if place:
		place_clouds()
	else:
		for i in 250: amb.step(0.1)    # the natural sky: let it settle into its usual spread
		var vis := amb.clouds.filter(func(c): return Rect2(c.s, amb.cloud_size(c)).intersects(Rect2(Vector2.ZERO, AmbientLayer.VIEW)))
		print("sky ", map_id, ": ", vis.size(), " on screen, ", vis.filter(func(c): return amb.cloud_clear_target(c) < 1.0).size(), " thinned over hero/labels")

func place_clouds() -> void:
	## Fixed, repeatable sky for before/after: up to four puffs and two wisps on a set search grid, each put on the
	## first spot clear of the hero, the place labels and the other placed clouds (as they would drift by in play).
	amb._sample_camera()
	var cands: Array = []
	for gy in [-6, 130, 60, 150, 20, 100]:
		for gx in [-10, 250, 120, 40, 290, 180]:
			cands.append(Vector2(gx, gy))
	var used: Array = []
	var want := ["puff", "puff", "puff", "puff", "wisp", "wisp"]
	var k := 0
	for i in amb.clouds.size():
		var c: Dictionary = amb.clouds[i]
		c["s"] = Vector2(-2000, -2000)          # by default waits off screen
		if k >= want.size(): continue
		c["layer"] = want[k]
		c["shape"] = k % 3 + (1 if want[k] == "wisp" else 0)
		c["scale"] = 1.2 if c["layer"] == "puff" else 0.85
		c["parallax"] = AmbientLayer.WISP_PARALLAX if c["layer"] == "wisp" else AmbientLayer.CLOUD_PARALLAX
		for cand in cands:
			c["s"] = cand
			var r: Rect2 = amb.cloud_rect(c)
			var clash := false
			for u in used: if r.grow(-24).intersects(u): clash = true
			if not clash and amb.cloud_clear_target(c) >= 1.0:
				c["fade"] = 1.0
				used.append(r.grow(-24))
				k += 1
				break
			c["s"] = Vector2(-2000, -2000)


func run() -> void:
	AudioManager._headless = true
	GameState.save_path = "user://capture_clouds3.json"
	SettingsManager.set_config_path("user://capture_clouds3.cfg")
	SettingsManager.reset_defaults()
	SettingsManager.art_style = "v2"
	SettingsManager.graphics_quality = "high"
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(2)
	GameState.new_game(0, false)
	GameState.join_waterys(3)
	GameState.flags["GULLS"] = true
	amb = main.world_view.ambient
	var args := OS.get_cmdline_user_args()
	if "--edgegrid" in args:
		out = args[args.find("--edgegrid") + 1]
		DirAccess.make_dir_recursive_absolute(out)
		await edge_grid()
	elif "--clip" in args:
		await clip()
	else:
		var i := args.find("--shots")
		out = args[i + 1] if i >= 0 else "user://"
		DirAccess.make_dir_recursive_absolute(out)
		await stills()
	get_tree().quit()

const TOWN := Vector2(120, 150)
const SHOTS := [
	["1-world-map-day", "ow_present", 660.0, ""],
	["1-world-map-dusk", "ow_present", 1110.0, ""],
	["2-turtle-town-day", "town_a", 600.0, ""],
	["2-turtle-town-dusk", "town_a", 1115.0, ""],
	["3-snackwreck-beach-day", "coast_g", 760.0, ""],
	["3-snackwreck-beach-dusk", "coast_g", 1110.0, ""],
	["4-world-map-night", "ow_present", 1380.0, ""],
	["5-turtle-town-rain", "town_a", 640.0, "rain"],
	["5-snackwreck-beach-storm", "coast_g", 800.0, "storm"],
	["5-mossback-woods-fog", "forest_b", 375.0, "fog"],
]

func stills() -> void:
	var only := OS.get_cmdline_user_args().find("--only")
	for spec in SHOTS:
		if only >= 0 and not str(spec[0]).begins_with(OS.get_cmdline_user_args()[only + 1]): continue
		await scene(spec[1], spec[2], spec[3], TOWN if spec[1] == "town_a" else Vector2(-1, -1))
		main.world_view.paused = true
		amb.manual_camera = false
		await frames(40)
		place_clouds()
		await frames(2)
		var edges: bool = "--edges" in OS.get_cmdline_user_args() and amb.get("_cloud_sky") != null
		if edges:
			amb.set_process(false)       # freeze the layer so both frames match except for the clouds
			await frames(2)
		await shot(spec[0])
		if edges:
			# the same frame without the cloud passes, plus every drawn cell / shadow rect in screen px, so a script can
			# check that nothing changes along the cell borders (no square)
			var rects: Array = []
			for c in amb.clouds:
				var r := Rect2(amb.cloud_screen_pos(c) * 2.0, amb.cloud_size(c) * 2.0)
				rects.append([r.position.x, r.position.y, r.size.x, r.size.y, 0])
				rects.append([r.position.x + AmbientLayer.SHADOW_OFFSET.x * 2.0, r.position.y + AmbientLayer.SHADOW_OFFSET.y * 2.0, r.size.x, r.size.y, 1])
			amb._cloud_sky.visible = false
			amb._cloud_ground.visible = false
			await shot(spec[0] + "-noclouds")
			amb._cloud_sky.visible = true
			amb._cloud_ground.visible = true
			amb.set_process(true)
			var f := FileAccess.open(out + "/" + spec[0] + "-rects.json", FileAccess.WRITE)
			f.store_string(JSON.stringify(rects))
			f.close()
		if str(spec[0]).ends_with("storm"):
			amb.weather.flash = 1.0
			await frames(3)
			await shot(spec[0] + "-flash")
		main.world_view.paused = false

func clip() -> void:
	## 20 s at 30 fps = 600 frames: world map day (7 s, camera pans), Turtle Town dusk (6.5 s), beach day -> rain (6.5 s).
	await scene("ow_present", 700.0, "", Vector2(-1, -1), 1.0, false)
	main.world_view.paused = true
	var start := Vector2(GameState.px, GameState.py)
	for i in 210:
		var k := float(i) / 209.0
		GameState.px = start.x + sin(k * PI) * 90.0
		GameState.face = 3 if k < 0.5 else 2
		main.world_view._update_camera()
		await get_tree().process_frame
	main.world_view.paused = false
	await scene("town_a", 1110.0, "", TOWN, 1.0, false)
	await frames(195)
	await scene("coast_g", 760.0, "", Vector2(-1, -1), 1.0, false)
	await frames(60)
	amb.weather.start("rain", true)
	amb.weather.level = 1.0
	await frames(135)


class _Grid extends Node2D:
	## Every cloud / wisp / shadow cell, through the layer's own region lookup and linear filtering, on flat grounds.
	var amb: AmbientLayer
	var ground := Color.BLACK
	var zoom := 2.0
	var cells: Array = []        # filled with [layer, shape, shadow, scale, screen rect]
	func _draw() -> void:
		draw_rect(Rect2(0, 0, 4000, 4000), ground)
		cells.clear()
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(zoom, zoom))
		var y := 4.0
		for spec in [["puff", AmbientLayer.PUFF_SHAPES, false], ["wisp", AmbientLayer.WISP_SHAPES, false], ["puff", AmbientLayer.PUFF_SHAPES, true], ["wisp", AmbientLayer.WISP_SHAPES, true]]:
			var x := 4.0
			for k in int(spec[1]):
				var sc: float = [0.85, 1.17, 1.4][k % 3]
				var c := {"layer": spec[0], "shape": k, "scale": sc}
				var tex: Texture2D = amb._tex_shadows if spec[2] else (amb._tex_wisps if spec[0] == "wisp" else amb._tex_clouds)
				var r := Rect2(Vector2(x, y), AmbientLayer.CLOUD_CELL * sc)
				draw_texture_rect_region(tex, r, amb._cloud_src(c, spec[2]), Color(1, 1, 1, 1))
				cells.append([r.position.x * zoom, r.position.y * zoom, r.size.x * zoom, r.size.y * zoom])
				x += r.size.x + 7.3
			y += AmbientLayer.CLOUD_CELL.y * 1.4 + 5.1


func edge_grid() -> void:
	main.queue_free()
	await frames(2)
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var g := _Grid.new()
	g.amb = amb if is_instance_valid(amb) else null
	if g.amb == null:
		g.amb = AmbientLayer.new()
		add_child(g.amb)
	g.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	layer.add_child(g)
	get_window().size = Vector2i(1280, 720)
	get_viewport().get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for zoom in [1.0, 2.0, 3.0]:
		for gc in [["grass", Color8(84, 140, 60)], ["sand", Color8(214, 180, 110)], ["water", Color8(22, 96, 110)], ["snow", Color8(236, 240, 246)]]:
			g.zoom = zoom
			g.ground = gc[1]
			g.queue_redraw()
			await frames(3)
			await RenderingServer.frame_post_draw
			var label := "grid-%s-%dx" % [gc[0], int(zoom)]
			get_viewport().get_texture().get_image().save_png(out + "/" + label + ".png")
			var f := FileAccess.open(out + "/" + label + ".json", FileAccess.WRITE)
			f.store_string(JSON.stringify({"ground": [gc[1].r8, gc[1].g8, gc[1].b8], "cells": g.cells}))
			f.close()
			print("grid ", label, " cells ", g.cells.size())
