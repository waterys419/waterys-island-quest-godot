extends Node
# Ambient layer (clouds, cloud shadows, bird flocks, gulls, butterflies, water glints/foam) on outdoor maps.
# Checks: config covers every outdoor map and nothing else; spawns per config; clouds wrap; flocks pass and recycle;
# the "Ambient effects" setting turns it off and on; it never changes collision or takes input; it stays cheap.
var fails := 0
var checks := 0

const OUTDOOR := ["ow_present", "ow_past", "ow_future", "town_a", "village_a", "forest_b", "old_forest", "coast_g", "past_cove",
	"secret_island", "ruins_c", "past_shrine", "frozen_town", "frozen_forest", "frozen_coast", "buried_ruins", "locked_shrine"]

func _ok(c: bool, msg: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("  FAIL ", msg)

func _check_cloud_sheets() -> void:
	## Clouds v3: no square borders. Every cell of every cloud / wisp / shadow sheet is fully transparent in a band
	## at least 4 world px wide along all four edges (the cell's own border rows/cols are sampled texel by texel),
	## and transparent texels carry the cloud colour (no dark fringe under linear filtering).
	var specs := [["ambient/clouds.png", AmbientLayer.PUFF_SHAPES, 2], ["ambient/cloud-wisps.png", AmbientLayer.WISP_SHAPES, 2],
		["ambient/cloud-shadows.png", AmbientLayer.PUFF_SHAPES + AmbientLayer.WISP_SHAPES, 1]]
	for spec in specs:
		var img: Image = AssetStore.get_v2_tex(spec[0]).get_image()
		if img.is_compressed(): img.decompress()
		var h := img.get_height()
		var cw := h * 2
		var per_px: int = spec[2]                 # texels per world px
		var band := 4 * per_px
		_ok(img.get_width() == cw * int(spec[1]) and h >= 64 * per_px, "%s: %d cells of %dx%d" % [spec[0], spec[1], cw, h])
		var bad := 0
		var dark := 0
		var inside := 0
		var outside := 0
		for cell in int(spec[1]):
			var x0 := cell * cw
			var peak := 0.0
			for y in h:
				for x in cw:
					var px := img.get_pixel(x0 + x, y)
					var edge := mini(mini(x, cw - 1 - x), mini(y, h - 1 - y))
					if edge < band and px.a > 0.0: bad += 1
					var ins: Rect2 = AmbientLayer.BODY_INSET
					if spec[2] == 2 and px.a > 0.0 and not Rect2(ins.position * Vector2(cw, h), ins.size * Vector2(cw, h)).has_point(Vector2(x + 0.5, y + 0.5)): outside += 1
					if px.a == 0.0 and edge >= band and px.get_luminance() < 0.03 and spec[2] == 2: dark += 1
					peak = maxf(peak, px.a)
			if peak > 0.1: inside += 1
		_ok(bad == 0, "%s: every cell fades to alpha 0 with a %d px empty border (%d texels in the border band)" % [spec[0], 4, bad])
		_ok(inside == int(spec[1]), "%s: every cell holds a cloud (%d/%d)" % [spec[0], inside, spec[1]])
		if spec[2] == 2:
			_ok(outside == 0, "%s: the cloud art stays inside BODY_INSET, so clearing from the hero uses the real body (%d outside)" % [spec[0], outside])
			_ok(dark == 0, "%s: empty texels carry the cloud colour, no dark fringe when filtered (%d dark)" % [spec[0], dark])
	# linear filtering for the soft art only (pixel art stays nearest)
	var amb_probe := AmbientLayer.new()
	add_child(amb_probe)
	_ok(amb_probe._cloud_ground.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR and amb_probe._cloud_sky.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR \
		and amb_probe._weather_pass.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR, "clouds, shadows and fog draw with linear filtering")
	_ok(amb_probe.texture_filter != CanvasItem.TEXTURE_FILTER_LINEAR, "birds and glints keep crisp pixels")
	amb_probe.queue_free()
	for f in ["clouds", "cloud-wisps", "cloud-shadows"]:
		var ip := "res://assets/art_v2/ambient/%s.png.import" % f
		var imp := FileAccess.get_file_as_string(ip)
		if not imp.contains("[params]"):
			continue        # an exported pack keeps only a [remap] stub of each .import file, without its settings
		_ok(imp.contains("process/fix_alpha_border=true") and imp.contains("process/premult_alpha=false") and imp.contains("mipmaps/generate=false"),
			"%s import: alpha border fix on, straight alpha, no mipmaps" % f)


func _ready() -> void:
	print("=== TEST_AMBIENT ===")
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	SettingsManager.set_config_path("user://test_ambient_settings.cfg")
	SettingsManager.ambient_effects = true
	var wv: WorldView = main.world_view
	var amb: AmbientLayer = wv.ambient
	_ok(amb != null and amb.get_parent() == wv, "WorldView owns an AmbientLayer child")
	_ok(AssetStore.get_v2_tex("ambient/clouds.png") != null and AssetStore.get_v2_tex("ambient/cloud-shadows.png") != null and AssetStore.get_v2_tex("ambient/birds.png") != null, "ambient art loads")
	_ok(AssetStore.get_v2_tex("ambient/birds.png").get_size() == Vector2(64, 64), "bird sheet is 4x4 frames of 16x16")
	_check_cloud_sheets()

	# 1. config: every outdoor map is configured; every other map resolves to nothing
	var dir := DirAccess.open("res://data/maps")
	var all_maps: Array = []
	for f in dir.get_files():
		if f.ends_with(".json"): all_maps.append(f.get_basename())
	for id in all_maps:
		var data := DataStore.get_map(id)
		var c := AmbientLayer.config_for(id, data)
		if id in OUTDOOR:
			_ok(not c.is_empty(), id + " is outdoor and has ambient config")
		else:
			_ok(c.is_empty(), id + " (indoor/dungeon/Spire) has no ambient")
	_ok(AmbientLayer.config_for("town_a", {"indoor": true}).is_empty(), "an indoor flag always wins over the map list")
	_ok(AmbientLayer.config_for("forest_b", {"spire_floor": 3}).is_empty(), "a Spire floor never gets ambient")

	# 2. per-map spawns, real load path
	SettingsManager.art_style = "v2"
	for id in OUTDOOR:
		main.enter_world(id, Vector2(-1, -1))
		await get_tree().process_frame
		_check_facades(amb, id)
		var c: Dictionary = amb.cfg
		var n := amb.counts()
		_ok(amb.active and amb.visible, id + " ambient active")
		_ok(n.clouds == int(c.clouds), id + " clouds %d" % n.clouds)
		_ok(n.gulls == mini(int(c.gulls), AmbientLayer.MAX_GULLS), id + " gulls %d" % n.gulls)
		_ok(n.butterflies == mini(int(c.butterflies), AmbientLayer.MAX_BUTTERFLIES), id + " butterflies %d" % n.butterflies)
		var water_chars := str(c.get("water", ""))
		var expect_water := 0
		for r in wv.rows:
			for ch in str(r):
				if ch in water_chars and water_chars != "": expect_water += 1
		_ok(n.water == expect_water, id + " water cells %d" % n.water)
		if c.get("foam", false) and expect_water > 0 and expect_water < wv.map_w * wv.map_h:
			_ok(n.shore > 0, id + " has shoreline foam cells")
		print("  ", id, " ", n)
	for id in ["cave_d", "smithy", "tea_house", "pip_house", "kitchen", "spire_base", "spire_f12", "spire_f25", "portal_hub", "mine_e", "shrine_f", "snowstorm_tower", "warming_hut", "past_temple"]:
		main.enter_world(id, Vector2(-1, -1))
		await get_tree().process_frame
		_ok(not amb.active and not amb.visible and amb.clouds.is_empty(), id + " ambient off")

	# 3. clouds wrap, flocks pass and recycle (driven with a fixed camera and fixed seed)
	main.enter_world("ow_present", Vector2(-1, -1))
	await get_tree().process_frame
	amb.manual_camera = true
	amb.cam = Vector2(200, 160)
	amb.configure("ow_present", wv.map_data, wv.rows, 7)
	var screen := Rect2(Vector2.ZERO, AmbientLayer.VIEW)
	var max_birds := 0
	var empty_after_pass := false
	var most_on := 0
	var least_on := 999
	for i in 2400:            # 240 s at 10 steps/s, the camera wandering about like a walk on the world map
		amb.cam = Vector2(200, 160) + Vector2(sin(i * 0.004) * 160.0, cos(i * 0.003) * 90.0)
		amb.step(0.1)
		var on := amb.clouds_on_screen()
		most_on = maxi(most_on, on)
		if i > 100: least_on = mini(least_on, on)
		var b: int = amb.counts().flock_birds
		max_birds = maxi(max_birds, b)
		if amb.flocks_spawned >= 2 and b == 0: empty_after_pass = true
	_ok(amb.cloud_wraps >= amb.clouds.size(), "clouds keep coming back (%d re-entries)" % amb.cloud_wraps)
	var popped := 0
	for w in amb.wrap_log:
		if (w.old as Rect2).intersects(screen) or (w.new as Rect2).intersects(screen): popped += 1
	_ok(not amb.wrap_log.is_empty() and popped == 0, "no cloud or shadow is ever on screen in the frame it wraps (%d checked)" % amb.wrap_log.size())
	_ok(most_on >= 12, "a good dozen+ clouds on screen at times on the world map (max %d)" % most_on)
	_ok(least_on < most_on - 3, "gaps of clear sky (on screen %d..%d)" % [least_on, most_on])
	var kinds := {}
	for c in amb.clouds: kinds[c.layer] = true
	_ok(kinds.has("wisp") and kinds.has("puff"), "two layers: high wisps and low puffs")
	_ok(AmbientLayer.SHADOW_OFFSET.length() <= 14.0, "the shadow sits close under its cloud")
	_ok(amb.flocks_spawned >= 12, "flocks keep coming (%d in 240 s)" % amb.flocks_spawned)
	_ok(max_birds >= 2 and max_birds <= AmbientLayer.MAX_FLOCK_BIRDS, "flock birds pooled (max alive %d)" % max_birds)
	_ok(empty_after_pass, "birds are recycled after crossing the screen")
	_ok(amb.flock_birds.size() == AmbientLayer.MAX_FLOCK_BIRDS and amb.gulls.size() == AmbientLayer.MAX_GULLS, "pools never grow")
	# parallax: a camera move shifts body and shadow together (they never separate), a bit more than the ground
	var c0: Dictionary = amb.clouds.filter(func(c): return Rect2(c.s, amb.cloud_size(c)).intersects(screen))[0]
	var a1 := amb.cloud_screen_pos(c0)
	amb.cam += Vector2(10, 0)
	amb.step(0.0)
	var a2 := amb.cloud_screen_pos(c0)
	_ok(is_equal_approx(a1.x - a2.x, 10.0 * float(c0.parallax)) and float(c0.parallax) > 1.0, "clouds parallax faster than the ground, shadow attached")
	# re-entry gets a new look
	var looks := {}
	for w in 40:
		var cw: Dictionary = amb.clouds[1]
		amb._reenter(cw, Rect2(Vector2(500, 50), Vector2(10, 10)))
		looks["%d/%.2f" % [cw.shape, cw.scale]] = true
	_ok(looks.size() > 20, "re-entering clouds look different each time")
	# gulls circle and follow the view
	var g: Dictionary = amb.gulls[0]
	var gp := amb._gull_pos(g)
	amb.step(2.0)
	_ok(amb._gull_pos(g).distance_to(gp) > 4.0 and amb._gull_pos(g).distance_to(g.anchor) < 60.0, "gulls circle their anchor")
	amb.cam += Vector2(600, 0)
	amb.step(0.1)
	_ok(g.anchor.distance_to(amb.cam + AmbientLayer.VIEW * 0.5) < 330.0, "gulls come back near the view after a long walk")
	# polish: wispy, translucent bodies that thin out over the hero and the place labels
	var sheet: Image = AssetStore.get_v2_tex("ambient/clouds.png").get_image()
	var max_a := 0.0
	for y in sheet.get_height():
		for x in sheet.get_width():
			max_a = maxf(max_a, sheet.get_pixel(x, y).a)
	var core := max_a * amb.cloud_alpha({"fade": 1.0})
	_ok(max_a <= 0.75, "cloud sheet stays translucent (peak alpha %.2f)" % max_a)
	_ok(core >= 0.55 and core <= 0.75, "world-map cloud core alpha %.2f is within 0.55-0.75 (clouds v3: sunlit core)" % core)
	_ok(not amb.label_rects.is_empty(), "world-map labels collected (%d)" % amb.label_rects.size())
	var hero_hits := 0
	var label_hits := 0
	var worst := 0.0
	for i in 3000:                 # walk the camera around; nothing may stay strong over the hero or a label
		amb.cam = Vector2(200, 160) + Vector2(sin(i * 0.013) * 180.0, cos(i * 0.009) * 120.0)
		GameState.px = amb.cam.x + 184.0
		GameState.py = amb.cam.y + 110.0
		amb.step(1.0 / 30.0)
		for c in amb.clouds:
			amb._update_fade(c, 0.0)
			var r: Rect2 = amb.cloud_body_rect(c)      # the cell's empty margin may overlap; the cloud itself may not
			var over_hero := r.intersects(amb.hero_rect())
			var over_label := false
			for l in amb.label_rects:
				if r.intersects(l): over_label = true
			if over_hero: hero_hits += 1
			if over_label: label_hits += 1
			if over_hero or over_label:
				worst = maxf(worst, max_a * amb.cloud_alpha(c))
	_ok(hero_hits > 0 and label_hits > 0, "clouds crossed the hero (%d) and labels (%d) during the walk" % [hero_hits, label_hits])
	_ok(worst <= 0.15, "over the hero or a label a cloud is at most %.2f alpha" % worst)
	var faded: Dictionary = amb.clouds[0]
	faded["fade"] = AmbientLayer.CLEAR_FADE
	amb.cam = Vector2(200, 160)
	GameState.px = -999.0
	GameState.py = -999.0
	var tgt := amb.cloud_clear_target(faded)
	amb.step(1.0)
	_ok(tgt < 1.0 or amb.clouds[0]["fade"] > AmbientLayer.CLEAR_FADE, "a cloud fades back in once clear")
	amb.manual_camera = false

	# 4. never touches collision or input
	main.enter_world("coast_g", Vector2(-1, -1))
	await get_tree().process_frame
	var probes: Array = []
	for y in range(4, wv.map_h * 8, 13):
		for x in range(4, wv.map_w * 8, 11):
			probes.append(wv.can_stand(x, y))
	SettingsManager.ambient_effects = false
	SettingsManager.settings_changed.emit()
	var probes_off: Array = []
	for y in range(4, wv.map_h * 8, 13):
		for x in range(4, wv.map_w * 8, 11):
			probes_off.append(wv.can_stand(x, y))
	_ok(probes == probes_off, "collision identical with ambient on and off (%d probes)" % probes.size())
	_ok(amb.find_children("*", "Control", true, false).is_empty() and amb.find_children("*", "CollisionObject2D", true, false).is_empty(), "no Control or collision nodes")

	# 5. the setting
	_ok(not amb.active and not amb.visible, "Ambient effects OFF hides it immediately")
	main.enter_world("forest_b", Vector2(-1, -1))
	await get_tree().process_frame
	_ok(not amb.active, "stays off on the next outdoor map")
	SettingsManager.ambient_effects = true
	SettingsManager.settings_changed.emit()
	_ok(amb.active and amb.visible, "Ambient effects ON shows it again")
	var menu = main.settings_menu
	menu.open_settings()
	menu.select_row_by_key("ambient")
	_ok(menu._row_name("ambient") == "Ambient effects" and menu._row_value("ambient") == "< On >", "settings row reads Ambient effects < On >")
	menu.step_adjust(1)
	_ok(not SettingsManager.ambient_effects and not amb.active and menu._row_value("ambient") == "< Off >", "settings row turns it off")
	menu.step_adjust(1)
	_ok(SettingsManager.ambient_effects and amb.active, "and back on")
	var cfg := ConfigFile.new()
	_ok(cfg.load("user://test_ambient_settings.cfg") == OK and bool(cfg.get_value("graphics", "ambient_effects", false)), "setting is saved")
	menu.close_settings()
	SettingsManager.ambient_effects = false
	SettingsManager.save_settings()
	SettingsManager.load_settings()
	_ok(not SettingsManager.ambient_effects, "setting loads back")
	SettingsManager.reset_defaults()
	_ok(SettingsManager.ambient_effects, "on by default")

	# 6. cost: the busiest map, all effects running
	main.enter_world("ow_present", Vector2(-1, -1))
	await get_tree().process_frame
	amb.spawn_flock()
	var t0 := Time.get_ticks_usec()
	for i in 600:
		amb.step(1.0 / 60.0)
	var per := float(Time.get_ticks_usec() - t0) / 600.0
	_ok(per < 500.0, "update %.0f us per frame" % per)
	print("  update cost per frame us: %.0f" % per)
	print("  worst cloud alpha over hero/labels: %.3f (hero crossings %d, label crossings %d)" % [worst, hero_hits, label_hits])
	for i in 30:                # real frames: _process + _draw through the renderer, no errors
		await get_tree().process_frame
	_ok(amb.active and amb.t > 0.0, "runs on real frames")

	await _weather_and_time(main, wv, amb)

	if fails == 0:
		print("TEST_AMBIENT_OK checks=%d failures=0" % checks)
	else:
		print("TEST_AMBIENT checks=%d failures=%d" % [checks, fails])
	get_tree().quit(1 if fails else 0)


func _weather_and_time(main: Node, wv: WorldView, amb: AmbientLayer) -> void:
	var badge: ClockBadge = main.get_node("FieldLayer/ClockBadge")
	# 7. day/night clock: phases, speed, brightness floor, era flavour
	_ok(DayNight.phase(360) == "dawn" and DayNight.phase(720) == "day" and DayNight.phase(1110) == "dusk" and DayNight.phase(1380) == "night" and DayNight.phase(60) == "night", "clock phases")
	_ok(is_equal_approx(DayNight.advance(480.0, 60.0), 540.0) and is_equal_approx(DayNight.advance(1430.0, 20.0), 10.0), "one game hour per real minute, wraps at midnight")
	var t0 := 300.0
	var full := t0
	for i in 1440: full = DayNight.advance(full, 1.0)
	_ok(is_equal_approx(full, t0), "a full day takes 24 real minutes")
	var darkest := 1.0
	for era in ["", "past", "future"]:
		for m in range(0, 1440, 10):
			darkest = minf(darkest, DayNight.luminance(DayNight.tint(m, era)))
	_ok(darkest >= 0.6, "never too dark: tint luminance floor %.2f" % darkest)
	_ok(DayNight.tint(1110).r > DayNight.tint(1110).b + 0.3 and DayNight.tint(1300).b > DayNight.tint(1300).r + 0.3, "dusk is amber, night is blue")
	_ok(DayNight.tint(375).r > DayNight.tint(375).g, "dawn is pink/orange")
	_ok(DayNight.tint(1300, "past").r > DayNight.tint(1300).r and DayNight.tint(1300, "future").r > DayNight.tint(1300).r and DayNight.glow_color("future").b > 0.9, "Past warmer, Future neon night")
	# 8. the clock is saved and loaded, starts at 8:00, and runs while walking
	GameState.new_game(0, false)
	_ok(is_equal_approx(GameState.clock_min, DayNight.START_MINUTES), "new game starts at 8:00")
	GameState.clock_min = 1234.5
	var payload: Dictionary = GameState._save_payload()
	_ok(is_equal_approx(float(payload.get("clock_min", -1)), 1234.5), "clock is in the save payload")
	GameState.clock_min = 10.0
	GameState._apply_save_payload(JSON.parse_string(JSON.stringify(payload)))
	_ok(is_equal_approx(GameState.clock_min, 1234.5), "clock loads back")
	payload.erase("clock_min")
	GameState._apply_save_payload(payload)
	_ok(is_equal_approx(GameState.clock_min, DayNight.START_MINUTES), "older saves start at 8:00")
	main.enter_world("town_a", Vector2(-1, -1))
	GameState.clock_min = 600.0
	for i in 20: await get_tree().process_frame
	_ok(GameState.clock_min > 600.0 and GameState.clock_min < 610.0, "clock runs while walking (%.2f)" % GameState.clock_min)
	# 9. weather spells fade in and out over about a minute; biome rules
	var w := WeatherState.new(5)
	w.set_biome({"rain": 1}, 0.0)
	w.start("rain")
	for i in 300: w.step(0.1, 0.0, true, true, false)
	_ok(w.kind == "rain" and w.level > 0.45 and w.level < 0.55, "rain fades in over a minute (%.2f after 30 s)" % w.level)
	for i in 400: w.step(0.1, 0.0, true, true, false)
	_ok(is_equal_approx(w.level, 1.0), "rain at full strength")
	w.stop()
	for i in 300: w.step(0.1, 0.0, true, true, false)
	_ok(w.level > 0.4 and w.level < 0.6, "rain fades out slowly (%.2f after 30 s)" % w.level)
	var saw_rainbow := false
	for i in 600:
		w.step(0.1, 0.0, true, true, false)
		if w.rainbow > 0.5: saw_rainbow = true
	_ok(w.level == 0.0 and w.kind == "", "rain is over")
	w.start("snow", true)
	w.set_biome({"rain": 1}, 0.0)
	_ok(w.kind == "" and w.level == 0.0, "snow stops at once on a map that can't have it")
	var r := WeatherState.new(11)
	r.set_biome({"rain": 1, "fog": 1}, 0.0)
	var kinds := {}
	for i in 30000:
		r.step(0.1, 0.0, true, true, false)
		if r.kind != "": kinds[r.kind] = true
	_ok(kinds.has("rain") and kinds.has("fog"), "random spells come and go (%s)" % str(kinds.keys()))
	var rb := 0
	for seed_i in 6:
		var q := WeatherState.new(seed_i)
		q.set_biome({"rain": 1}, 0.0)
		q.start("rain", true)
		q.stop()
		for i in 1200:
			q.step(0.1, 0.0, true, true, false)
			if q.rainbow > 0.5: rb += 1; break
	_ok(saw_rainbow or rb > 0, "a rainbow after rain")
	# storms: soft, rare flashes (never a strobe), and the Lightning flashes option turns them off
	for allow in [true, false]:
		var st := WeatherState.new(3)
		st.set_biome({"storm": 1}, 0.0)
		st.start("storm", true)
		st.spell_left = 9999.0
		var flashes := 0
		var prev := 0.0
		for i in 3000:
			st.step(0.1, 0.0, true, allow, false)
			if st.flash > prev + 0.3: flashes += 1
			prev = st.flash
		if allow:
			_ok(flashes >= 4 and flashes <= 300 / 15 + 1, "storm flashes are rare (%d in 300 s)" % flashes)
		else:
			_ok(flashes == 0, "Lightning flashes OFF: no flashes")
	var sn := WeatherState.new(4)
	var shots := 0
	for i in 6000:
		sn.step(0.1, 1.0, false, true, true)
		if sn.shooting >= 0.0 and sn.shooting < 0.12: shots += 1
	_ok(shots >= 1, "shooting stars on clear nights")
	# 10. real maps: windows, sand, fog, rain particles, toggles
	main.enter_world("town_a", Vector2(-1, -1))
	await get_tree().process_frame
	_ok(amb.windows.size() >= 6, "Turtle Town lights windows at night (%d lights)" % amb.windows.size())
	amb.clock_override = 1300.0
	_ok(amb.night() == 1.0 and amb.daylight() < 0.3, "night dims the sun rays")
	amb.weather.start("rain", true)
	for i in 30: amb.step(1.0 / 30.0)
	_ok(amb.weather_counts().drops > 50, "rain falls (%d drops)" % amb.weather_counts().drops)
	# clouds v3 weather polish: drops at several depths (speed, length, alpha vary), splashes where they land (fixed
	# pool), soft round fog / lightning blob (alpha 0 at its rim, so no hard circle or square), the flash eases out
	var speeds := {}
	var alphas := {}
	for i in 120:
		var d: Dictionary = amb.drops[i]
		if d.v != Vector2.ZERO:
			speeds[int(d.v.length() / 20.0)] = true
			alphas[int(float(d.a) * 10.0)] = true
	_ok(speeds.size() >= 4 and alphas.size() >= 3, "rain drops vary in speed (%d bands) and alpha (%d bands)" % [speeds.size(), alphas.size()])
	for i in 60: amb.step(1.0 / 30.0)
	var live := amb.splashes.filter(func(sp): return sp.age < AmbientLayer.SPLASH_LIFE).size()
	_ok(live > 0 and amb.splashes.size() == AmbientLayer.MAX_SPLASHES, "rain splashes on the ground (%d live, pool %d)" % [live, amb.splashes.size()])
	var dot: Image = AmbientLayer.soft_dot().get_image()
	var rim := 0.0
	for k in dot.get_width():
		rim = maxf(rim, maxf(maxf(dot.get_pixel(k, 0).a, dot.get_pixel(k, dot.get_height() - 1).a), maxf(dot.get_pixel(0, k).a, dot.get_pixel(dot.get_width() - 1, k).a)))
	_ok(rim < 0.02 and dot.get_pixel(dot.get_width() / 2, dot.get_height() / 2).a > 0.9, "fog banks / lightning glow use a soft blob (rim alpha %.3f)" % rim)
	var fl := WeatherState.new(7)
	fl.set_biome({"storm": 1}, 0.0)
	fl.start("storm", true)
	fl.spell_left = 9999.0
	var xs := {}
	var tail := 0
	for i in 2000:
		var before_f := fl.flash
		fl.step(0.1, 0.0, true, true, false)
		if fl.flash > before_f + 0.3: xs[int(fl.flash_x * 5.0)] = true
		elif fl.flash > 0.01 and fl.flash < before_f: tail += 1
	_ok(xs.size() >= 2 and tail >= 20, "lightning glows at different spots along the sky and eases out (%d spots, %d fading steps)" % [xs.size(), tail])
	_ok(DayNight.luminance(amb.tint_color()) >= AmbientLayer.NIGHT_FLOOR - 0.001, "rain at night stays above the brightness floor")
	SettingsManager.weather_effects = false
	_ok(amb.tint_color().is_equal_approx(DayNight.tint(1300.0)) and amb.fog_amount() == 0.0, "Weather OFF: no rain darkening or fog")
	SettingsManager.weather_effects = true
	SettingsManager.day_night = false
	_ok(amb.night() == 0.0 and not badge.shows_time(), "Day/Night OFF: no night, no sun/moon badge")
	SettingsManager.day_night = true
	_ok(badge.shows_time(), "sun/moon badge shows outdoors")
	badge._process(0.2)
	_ok(badge.visible and badge.dial and badge.era == -1, "clock alone before Lens reward")
	SettingsManager.ambient_effects = false
	badge._process(0.2)
	_ok(not badge.visible, "Ambient OFF removes the clock and empty frame")
	SettingsManager.ambient_effects = true
	amb.weather.stop(true)
	amb.clock_override = -1.0
	main.enter_world("forest_b", Vector2(-1, -1))
	await get_tree().process_frame
	amb.clock_override = 375.0
	_ok(amb.fog_amount() > 0.5, "morning fog in Mossback Woods (%.2f)" % amb.fog_amount())
	amb.clock_override = 720.0
	_ok(amb.fog_amount() == 0.0, "no fog at noon without a fog spell")
	amb.weather.start("leaves", true)
	_ok(amb.weather_counts().flakes > 20, "autumn leaves fall in Mossback Woods")
	amb.weather.stop(true)
	main.enter_world("coast_g", Vector2(-1, -1))
	await get_tree().process_frame
	amb.clock_override = 780.0
	_ok(not amb.sand_runs.is_empty() and amb.shimmer_amount() > 0.9, "heat shimmer over the sand at noon")
	amb.weather.start("rain", true)
	_ok(amb.shimmer_amount() == 0.0, "no shimmer in the rain")
	amb.weather.stop(true)
	amb.clock_override = -1.0
	for id in ["smithy", "cave_d", "spire_f12"]:
		main.enter_world(id, Vector2(-1, -1))
		await get_tree().process_frame
		_ok(not amb.active and amb.daylight() == 1.0 and not badge.shows_time(), id + ": no time of day or weather indoors / underground")
	# settings rows and persistence
	var menu = main.settings_menu
	menu.open_settings()
	for key in ["weather", "day_night", "flashes"]:
		menu.select_row_by_key(key)
		_ok(menu._row_value(key) == "< On >", key + " row reads < On >")
		menu.step_adjust(1)
		_ok(menu._row_value(key) == "< Off >", key + " row turns off")
	_ok(not SettingsManager.weather_effects and not SettingsManager.day_night and not SettingsManager.lightning_flashes, "three toggles off")
	SettingsManager.load_settings()
	_ok(not SettingsManager.weather_effects and not SettingsManager.day_night and not SettingsManager.lightning_flashes, "toggles saved")
	menu.close_settings()
	SettingsManager.reset_defaults()
	_ok(SettingsManager.weather_effects and SettingsManager.day_night and SettingsManager.lightning_flashes, "all on by default")
	# cost with everything running
	main.enter_world("ow_present", Vector2(-1, -1))
	await get_tree().process_frame
	amb.weather.start("storm", true)
	amb.clock_override = 1300.0
	var c0 := Time.get_ticks_usec()
	for i in 600: amb.step(1.0 / 60.0)
	var per := float(Time.get_ticks_usec() - c0) / 600.0
	_ok(per < 600.0, "storm update %.0f us per frame" % per)
	for i in 20: await get_tree().process_frame
	amb.weather.stop(true)
	amb.clock_override = -1.0



# Independent points on the painted glass and doors, in 2x canvas pixels.
func _check_facades(amb: AmbientLayer, id: String) -> void:
	var glass := []
	var doors := []
	match id:
		"town_a":
			glass = [[52,86], [124,86], [316,89], [400,89], [130,330], [174,330]]
			doors = [[88,98], [360,98], [152,341]]
		"village_a":
			glass = [[76,54], [132,54], [220,54], [276,54], [380,56], [434,56],
				[76,326], [132,326], [380,328], [434,328]]
			doors = [[104,62], [248,62], [408,64], [104,334], [408,336]]
		"frozen_town":
			glass = [[76,61], [132,61], [220,61], [276,61], [380,61], [436,61],
				[76,317], [132,317], [380,317], [436,317]]
			doors = [[104,64], [248,64], [408,64], [104,320], [408,320]]
		_:
			_ok(amb.windows.is_empty() and amb.thresholds.is_empty(), id + " clears town lights")
			return
	_ok(amb.windows.size() == glass.size() and amb.thresholds.size() == doors.size(), id + " facade counts")
	for p in glass:
		_ok(amb.windows.any(func(r: Rect2): return r.has_point(Vector2(p[0], p[1])) and r.size.x <= 17 and r.size.y <= 18), id + " glass " + str(p))
	for p in doors:
		_ok(amb.thresholds.any(func(r: Rect2): return r.has_point(Vector2(p[0], p[1]))), id + " door " + str(p))
	SettingsManager.art_style = "classic"
	SettingsManager.settings_changed.emit()
	_ok(amb.windows.size() == (7 if id == "town_a" else 30) and amb.thresholds.size() == (2 if id == "town_a" else 5), id + " Classic tile lights")
	SettingsManager.art_style = "v2"
	SettingsManager.settings_changed.emit()
	_ok(amb.windows.size() == glass.size(), id + " restores sprite lights without reloading")
