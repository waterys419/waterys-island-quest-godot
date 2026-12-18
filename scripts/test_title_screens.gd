extends Node
var fired:Array=[]
var checks:=0
func check(ok:bool,note:String)->void:
	checks+=1
	if not ok:push_error(note);get_tree().quit(1)
func _ready()->void:call_deferred("run")
# The live title draws on Main's 2x UI layer. Its night layout may extend
# up to 112 source pixels of trim, split between the two reflected edges.
func check_cover(t: TitleScreen, canvas: Rect2) -> void:
	var art := t.background_rect
	var scale_x := art.size.x / t.background.get_width()
	var left := maxf(0.0, art.position.x)
	var right := maxf(0.0, canvas.end.x - art.end.x)
	var allowance := 112.0 * scale_x if t.variant == "night" else 0.0
	check(left + right <= allowance + 0.001, "Trim stays within the title crop budget")
	var covered := art
	if t.variant == "night":
		for edge in [art.position.x, art.end.x]:
			if edge > 0.0 and edge < canvas.end.x:
				var reflected := Rect2(Vector2(2.0 * edge - art.end.x, art.position.y), art.size)
				covered = covered.merge(reflected)
	check(covered.grow(0.001).encloses(canvas), "Painting and reflected trim cover the canvas")

func check_rendered_edges() -> void:
	# A rectangle calculation alone cannot detect a missing reflected draw.
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	for x in [0, image.get_width() - 1]:
		var colors := {}
		for y in range(image.get_height() / 4, image.get_height() * 3 / 4):
			colors[image.get_pixel(x, y).to_rgba32()] = true
		check(colors.size() > 8, "Painted detail reaches the outer edge at x=%d" % x)

func run()->void:
	GameState.save_path = "user://title-fixture-%s-%s.json" % [OS.get_process_id(),Time.get_ticks_usec()]
	var old_aspect := get_window().content_scale_aspect
	var old_stretch := get_window().content_scale_stretch
	var layer := CanvasLayer.new()
	layer.scale = Vector2(2, 2)
	add_child(layer)
	var t := TitleScreen.new()
	layer.add_child(t)
	t.new_game_requested.connect(func():fired.append("NEW GAME"));t.continue_requested.connect(func():fired.append("CONTINUE"));t.settings_requested.connect(func():fired.append("SETTINGS"));t.debug_room_requested.connect(func():fired.append("DEBUG ROOM"))
	check(t._opts==["NEW GAME","SETTINGS","DEBUG ROOM"],"No-save Continue absent")
	var fx = t._ambient
	check(fx.mouse_filter == Control.MOUSE_FILTER_IGNORE,"Ambient layer passes input through")
	check(fx.get_index() < t._menu_box.get_index() and fx.get_index() < t._preview_button.get_index(),"Effects behind controls")
	check(fx.PERIOD == 60.0 and fx.STEP == 1.0/24.0, "One-minute cycle at capped cadence")
	for i in range(fx.FLOCK.size()):
		var prev: Vector2 = fx.bird_position(i,0.0)
		var resets := 0
		var passes := 0
		for tick in range(1,1441):
			var p: Vector2 = fx.bird_position(i,tick/24.0)
			if absf(p.x-prev.x)>384:
				resets += 1
				check(minf(p.x,prev.x)<-8 and maxf(p.x,prev.x)>392,"Reset entirely beyond both edges")
			else:
				check(p.distance_to(prev)<1.3,"No visible jump in flight")
				if (prev.x<192) != (p.x<192): passes += 1
			prev = p
		check(resets==1 and passes==1,"Each flight crosses the sky once")
		check(prev.is_equal_approx(fx.bird_position(i,0.0)),"Flight path matches across wrap")
	fx.elapsed = fx.PERIOD - fx.STEP/2
	fx._process(fx.STEP)
	check(is_equal_approx(fx.elapsed,fx.STEP/2),"Rollover preserves excess time")
	var start: float = fx.elapsed
	await get_tree().create_timer(0.15).timeout
	check(fx.elapsed > start,"Live animation clock advances")
	check(get_window().content_scale_aspect == Window.CONTENT_SCALE_ASPECT_EXPAND and get_window().content_scale_stretch == Window.CONTENT_SCALE_STRETCH_FRACTIONAL, "Title uses expanded fractional scaling")
	t.hide()
	check(get_window().content_scale_aspect == old_aspect and get_window().content_scale_stretch == old_stretch, "Gameplay scaling restored")
	var paused: float = fx.elapsed
	await get_tree().process_frame
	check(not fx.is_processing() and fx.elapsed == paused,"No background processing in gameplay")
	t.show()
	check(fx.is_processing(),"Animation resumes on reentry")
	for hour in range(24):
		t.choose_clock(hour);check(t.variant==("day" if hour>=6 and hour<18 else "night"),"Local clock boundary")
		check(fx.daylight == (t.variant == "day"), "Clock chooses the matching effect set")
		var chosen:String=t.variant;t.toggle_preview();check(t.variant!=chosen,"Manual override")
		check(fx.daylight == (t.variant == "day"), "Preview swaps effect set immediately")
		t.refresh();check(t.variant!=chosen,"Ordinary refresh keeps session preview")
		await get_tree().process_frame
		var canvas := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size / layer.scale)
		check(canvas.encloses(t._preview_button.get_rect()),"Actual toggle bounds")
		check(t._preview_button.size==Vector2(48,14),"No Button theme growth")
		check(canvas.encloses(t._menu_box.get_rect()),"Actual menu bounds")
		for label in t._opt_labels:
			if label.visible:check(Rect2(Vector2.ZERO,t._menu_box.size).encloses(label.get_rect()),"Menu labels enclosed")
		check_cover(t, canvas)
		check(is_equal_approx(fx.scale.x, fx.scale.y), "Effects scale uniformly")
		if DisplayServer.get_name() != "headless" and hour in [0, 6]:
			await check_rendered_edges()
		check(is_equal_approx(t.background_rect.size.aspect(),t.background.get_size().aspect()),"Cover retains painting proportions")
	GameState.new_game(0);t.refresh();check(t._opts==["NEW GAME","CONTINUE","SETTINGS","DEBUG ROOM"],"Save exposes Continue")
	check(t._opt_labels.size()==3,"Title keeps three visible rows")
	t._sel=0;t._top=0;t._update_labels();check(t.visible_options()==["NEW GAME","CONTINUE","SETTINGS"],"Top window")
	t._sel=3;t._update_labels();check(t.visible_options()==["CONTINUE","SETTINGS","DEBUG ROOM"] and t._opt_labels[2].text==">DEBUG ROOM","Fourth option scrolls into view")
	t._sel=0;t._update_labels();check(t.visible_options()[0]=="NEW GAME" and t._opt_labels[0].text==">NEW GAME","Scrolls back up")
	for option in t._opts:t.select_option_by_name(option)
	check(fired==["NEW GAME","CONTINUE","SETTINGS","DEBUG ROOM"],"Existing signals unchanged")
	t.choose_clock(5);t.toggle_preview();t.choose_clock(5);check(t.variant=="night","New entry restores automatic selection")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameState.save_path))
	t.free();print("TITLE_SCREENS_OK checks=%d"%checks);get_tree().quit()
