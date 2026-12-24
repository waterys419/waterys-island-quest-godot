class_name AmbientLayer
extends Node2D
## Living outdoor maps: drifting clouds and their sliding ground shadows, passing bird flocks with tiny shadows,
## seagulls circling the coasts, butterflies in meadows, and glints/foam on water tiles.
## A child of WorldView, so it draws after (above) the ground and the party and below every CanvasLayer UI.
## It has no Control nodes and no collision, so it can never take input or block movement. Everything comes from
## small fixed pools that are reused, and only what is on screen is drawn.
## Per-map config: res://data/ambient.json. Toggle: SettingsManager.ambient_effects ("Ambient effects", on by default).
##
## Weather and time of day (visual only): WeatherState spells (rain, storms with soft distant flashes, snow, autumn
## leaves, petals, rolling fog, sea mist) fade in and out over about a minute; the game clock (GameState.clock_min,
## see DayNight) tints the outdoors through dawn / day / dusk / night, and at night lights windows and lamps, wakes
## fireflies, makes the tide glow and puts stars on the sea. Children draw on top of the layer in this order:
## Shimmer (heat haze over sand at noon, screen-texture shader) -> Tint (multiply) -> Glow (additive lights).
## Toggles: SettingsManager.weather_effects ("Weather"), .day_night ("Day/Night"), .lightning_flashes ("Lightning
## flashes"); all of it also follows the "Ambient effects" master switch.

const CONFIG_PATH := "res://data/ambient.json"
const VIEW := Vector2(384.0, 216.0)       # world px on screen (WorldView.VIEW_W/H); drawn at 2x
const CLOUD_CELL := Vector2(128.0, 64.0)    # world px a cloud cell covers at scale 1 (its texture cell is 2x that: 1 texel per screen px)
const BODY_INSET := Rect2(0.07, 0.12, 0.86, 0.8)   # share of a cell its cloud art can reach (tests check the art stays inside)
const PUFF_SHAPES := 6                    # cumulus cells in clouds.png
const WISP_SHAPES := 4                    # high streak cells in cloud-wisps.png (their shadows follow the puffs in cloud-shadows.png)
const CLOUD_PARALLAX := 1.18              # low puffy clouds slide a bit faster than the ground as the camera moves
const WISP_PARALLAX := 1.32               # high wisps a bit more
const SHADOW_OFFSET := Vector2(8.0, 10.0)  # sun from the upper left: the shadow sits just below-right of its cloud
const CLOUD_GAP := 170.0                  # up to this much clear sky before a cloud re-enters (so the sky breathes)
const WRAP_LOG_MAX := 64
const MAX_FLOCK_BIRDS := 10
const MAX_GULLS := 6
const MAX_BUTTERFLIES := 4
const BIRD_ROWS := {"songbird": 0, "gull": 1, "butterfly": 2, "finch": 3}
const EXCLUDE_KEYS := ["indoor", "spire_floor", "dungeon_family", "cave_floor", "mine_floor", "shrine_floor", "reliquary_floor"]

static var _config_cache: Dictionary = {}

var map_id := ""
var cfg: Dictionary = {}
var active := false
var t := 0.0
var rng := RandomNumberGenerator.new()
var cam := Vector2.ZERO           # world_view.cam_offset, sampled every frame
var manual_camera := false        # tests drive the camera directly

var clouds: Array = []            # {s: Vector2 body top-left on screen (world px), layer, shape, scale, speed, parallax, fade}
var wrap_log: Array = []          # recent re-entries: {"old": Rect2, "new": Rect2} body+shadow extents on screen (tests)
var cloud_wraps := 0
var _last_cam := Vector2.ZERO
var flock_birds: Array = []       # pool: {alive, kind, pos (world), vel, alt, phase, glide}
var gulls: Array = []             # pool: {alive, anchor, r, ang, w, alt, phase, flap_t}
var butterflies: Array = []       # pool: {alive, pos, vel, alt, phase, tint, turn_t}
var next_flock := 0.0
var flocks_spawned := 0
var water_rows: Dictionary = {}   # ty -> PackedInt32Array of water tx
var shore: Array = []             # [Vector2i cell, Vector2i dir toward land]
var water_count := 0
var bird_px := 2.0
var label_rects: Array = []       # world-map place labels in world px (clouds clear away from them)
const SHADOW_PASSES := 2
const CLEAR_FADE := 0.2           # a cloud over the hero or a label fades to this share of its alpha
const FADE_RATE := 1.6            # per second

const MAX_DROPS := 300
const MAX_FLAKES := 160
const MAX_RIPPLES := 24
const MAX_SPLASHES := 48
const SPLASH_LIFE := 0.28
const MAX_FIREFLIES := 14
const NIGHT_FLOOR := 0.6           # never darker than this luminance

var weather := WeatherState.new()
var era := ""
var drops: Array = []             # rain: {p (screen world px), v, len}
var flakes: Array = []            # snow / leaves / petals: {p, v, ph, kind, col}
var splashes: Array = []          # rain hitting the ground: {p (world), age, k}
var ripples: Array = []           # rain splashes on water: {p (world), age}
var fireflies: Array = []         # {p (world), v, ph}
var windows: Array[Rect2] = []    # glass bounds in 2x canvas pixels before camera offset
var thresholds: Array[Rect2] = []
var _light_rows: Array = []
var sand_runs: Array = []         # Rect2 world px rows of sand (heat shimmer)
var clock_override := -1.0        # capture scenes pin the time of day
static var _fog_tex: Texture2D
static var _soft_tex: Texture2D
var _shimmer: Node2D
var _tint: Node2D
var _glow: Node2D

var _tex_clouds: Texture2D
var _tex_wisps: Texture2D
var _cloud_ground: Node2D           # cloud shadows (drawn under the layer, soft art: linear filtering)
var _cloud_sky: Node2D              # cloud bodies (over the birds)
var _weather_pass: Node2D           # rain, snow, fog (over the clouds)
var _tex_shadows: Texture2D
var _tex_birds: Texture2D


static func load_config() -> Dictionary:
	if _config_cache.is_empty():
		var txt := FileAccess.get_file_as_string(CONFIG_PATH)
		var parsed = JSON.parse_string(txt) if not txt.is_empty() else null
		_config_cache = parsed if parsed is Dictionary else {"biomes": {}, "maps": {}}
	return _config_cache


static func config_for(id: String, data: Dictionary) -> Dictionary:
	## Resolved settings for a map, or {} when the map gets no ambient layer (not outdoor / not configured).
	for k in EXCLUDE_KEYS:
		if data.get(k, false):
			return {}
	var all := load_config()
	var entry: Dictionary = all.get("maps", {}).get(id, {})
	if entry.is_empty():
		return {}
	var out: Dictionary = all.get("biomes", {}).get(str(entry.get("biome", "")), {}).duplicate(true)
	for k in entry:
		out[k] = entry[k]
	out["biome"] = str(entry.get("biome", ""))
	return out


func _ready() -> void:
	name = "AmbientLayer"
	z_as_relative = true
	_tex_clouds = AssetStore.get_v2_tex("ambient/clouds.png")
	_tex_wisps = AssetStore.get_v2_tex("ambient/cloud-wisps.png")
	_tex_shadows = AssetStore.get_v2_tex("ambient/cloud-shadows.png")
	_tex_birds = AssetStore.get_v2_tex("ambient/birds.png")
	if has_node("/root/SettingsManager"):
		SettingsManager.settings_changed.connect(_refresh_enabled)
	for i in MAX_FLOCK_BIRDS: flock_birds.append({"alive": false})
	for i in MAX_GULLS: gulls.append({"alive": false})
	for i in MAX_BUTTERFLIES: butterflies.append({"alive": false})
	for i in MAX_DROPS: drops.append({"p": Vector2.ZERO, "v": Vector2.ZERO, "len": 6.0})
	for i in MAX_FLAKES: flakes.append({"p": Vector2.ZERO, "v": Vector2.ZERO, "ph": 0.0})
	for i in MAX_RIPPLES: ripples.append({"p": Vector2.ZERO, "age": 9.0})
	for i in MAX_SPLASHES: splashes.append({"p": Vector2.ZERO, "age": 9.0, "k": 0})
	for i in MAX_FIREFLIES: fireflies.append({"p": Vector2.ZERO, "v": Vector2.ZERO, "ph": 0.0})
	_reseed_particles()
	_shimmer = _Pass.new(_draw_shimmer)
	var sh := Shader.new()
	sh.code = SHIMMER_SHADER
	var sm := ShaderMaterial.new()
	sm.shader = sh
	_shimmer.material = sm
	_tint = _Pass.new(_draw_tint)
	var tsh := Shader.new()
	tsh.code = TINT_SHADER                # multiply done in the shader (blend-mode MUL isn't reliable on GL Compatibility)
	var tm := ShaderMaterial.new()
	tm.shader = tsh
	_tint.material = tm
	_glow = _Pass.new(_draw_glow)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow.material = add
	_glow.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR    # the soft lightning glow
	# The soft cloud and fog art is drawn with linear filtering (the rest of the game stays nearest). Shadows go under
	# the layer's own drawing (glints, bird shadows), bodies over the birds, weather over the clouds.
	_cloud_ground = _Pass.new(_draw_cloud_shadows)
	_cloud_ground.show_behind_parent = true
	_cloud_sky = _Pass.new(_draw_cloud_bodies)
	_weather_pass = _Pass.new(_draw_weather_pass)
	for n in [_cloud_ground, _cloud_sky, _weather_pass]:
		n.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	for n in [_cloud_ground, _cloud_sky, _weather_pass, _shimmer, _tint, _glow]:
		add_child(n)


func enabled_by_settings() -> bool:
	return not has_node("/root/SettingsManager") or bool(SettingsManager.get("ambient_effects"))


func _setting(key: String) -> bool:
	return not has_node("/root/SettingsManager") or bool(SettingsManager.get(key))


func weather_on() -> bool:
	return _setting("weather_effects")


func day_night_on() -> bool:
	return _setting("day_night")


func clock() -> float:
	return clock_override if clock_override >= 0.0 else float(GameState.clock_min)


func night() -> float:
	return DayNight.night_factor(clock()) if day_night_on() else 0.0


func daylight() -> float:
	## For the HD2D sun rays: full by day, mostly off at night (1 when the layer is off).
	if not active: return 1.0
	var sky := 1.0 - 0.85 * night()
	if weather_on():
		sky *= 1.0 - 0.85 * weather.wetness() - 0.5 * fog_amount()
	return clampf(sky, 0.0, 1.0)


func tint_color() -> Color:
	## Final multiply colour: time of day, darker skies in rain, never below NIGHT_FLOOR luminance.
	var c := DayNight.tint(clock(), era) if day_night_on() else Color.WHITE
	if weather_on():
		var wet := weather.wetness()
		var grey := Color(0.62, 0.65, 0.74) if weather.kind == "storm" else Color(0.74, 0.77, 0.85)
		c = c * Color.WHITE.lerp(grey, wet)
		c = c * Color.WHITE.lerp(Color(0.93, 0.94, 0.97), maxf(weather.amount("fog"), weather.amount("mist")) * 0.6)
	var lum := DayNight.luminance(c)
	if lum < NIGHT_FLOOR:
		c = c.lerp(Color.WHITE, (NIGHT_FLOOR - lum) / maxf(0.001, 1.0 - lum))
	return c


func fog_amount() -> float:
	## Rolling fog: forest fog / sea mist spells, plus morning fog where the biome has it.
	if not weather_on(): return 0.0
	var spell := maxf(weather.amount("fog"), weather.amount("mist"))
	var dawn := DayNight.dawn_factor(clock()) * float(cfg.get("dawn_fog", 0.0)) if day_night_on() else 0.0
	return clampf(maxf(spell, dawn), 0.0, 1.0)


func shimmer_amount() -> float:
	if not weather_on() or not cfg.get("shimmer", false) or sand_runs.is_empty(): return 0.0
	var noon := DayNight.noon_factor(clock()) if day_night_on() else 0.0
	return noon * (1.0 - weather.level if weather.kind != "" else 1.0)


func configure(id: String, data: Dictionary, rows: Array, seed_value: int = -1) -> void:
	map_id = id
	_light_rows = rows
	cfg = config_for(id, data)
	rng.seed = hash(id) if seed_value < 0 else seed_value
	t = 0.0
	clouds.clear()
	water_rows.clear()
	shore.clear()
	water_count = 0
	flocks_spawned = 0
	for b in flock_birds: b["alive"] = false
	for g in gulls: g["alive"] = false
	for b in butterflies: b["alive"] = false
	_sample_camera()
	if not cfg.is_empty():
		_build_water(rows, int(data.get("width", 32)), int(data.get("height", 28)))
		var n := int(cfg.get("clouds", 0))
		var wisps := int(round(n * float(cfg.get("wisp_share", 0.4))))
		wrap_log.clear()
		cloud_wraps = 0
		_last_cam = cam
		for i in n:
			var c := {"layer": "wisp" if i < wisps else "puff", "fade": 1.0}
			_restyle_cloud(c)
			# stratified spread over the screen and just around it, so some are in view from the start
			var cols := ceili(sqrt(float(n) * 1.8))
			var cell := Vector2((VIEW.x + 160.0) / cols, (VIEW.y + 60.0) / ceili(float(n) / cols))
			var k := Vector2(i % cols, i / cols)
			c["s"] = Vector2(-80.0, -40.0) + k * cell + Vector2(rng.randf_range(0.0, cell.x), rng.randf_range(0.0, cell.y)) - cloud_size(c) * 0.5
			clouds.append(c)
		for i in mini(int(cfg.get("gulls", 0)), MAX_GULLS):
			_spawn_gull(gulls[i])
		for i in mini(int(cfg.get("butterflies", 0)), MAX_BUTTERFLIES):
			_spawn_butterfly(butterflies[i])
		next_flock = rng.randf_range(2.0, 6.0)
		_collect_labels(data)
		era = str(data.get("era", ""))
		weather.set_biome(cfg.get("weather", {}), float(cfg.get("calm", 1.0)))
		_collect_sand(rows)
		_reseed_particles()
		for c in clouds:
			c["fade"] = cloud_clear_target(c)
	_refresh_enabled()
	queue_redraw()


func _refresh_enabled() -> void:
	_collect_windows()
	active = not cfg.is_empty() and enabled_by_settings()
	visible = active
	queue_redraw()
	for n in [_cloud_ground, _cloud_sky, _weather_pass, _shimmer, _tint, _glow]:
		if n != null: n.queue_redraw()


func _wind() -> Vector2:
	var w: Array = cfg.get("wind", [1.0, 0.0])
	var v := Vector2(float(w[0]), float(w[1]))
	return v.normalized() if v.length() > 0.001 else Vector2.RIGHT


func _sample_camera() -> void:
	if manual_camera:
		return
	var p := get_parent()
	if p != null and "cam_offset" in p:
		cam = p.cam_offset


func _process(delta: float) -> void:
	if not active or not is_visible_in_tree():
		return
	_sample_camera()
	step(delta)
	queue_redraw()
	for n in [_cloud_ground, _cloud_sky, _weather_pass, _shimmer, _tint, _glow]:
		n.queue_redraw()


func step(delta: float) -> void:
	## Advances every effect by delta seconds (tests call this directly).
	if not active:
		return
	t += delta
	var wind := _wind() * float(cfg.get("wind_speed", 6.0))
	_step_weather(delta)
	var dc := cam - _last_cam
	_last_cam = cam
	if dc.length() > 160.0:
		dc = Vector2.ZERO          # a jump (map load): clouds stay where they are on screen
	var screen := Rect2(Vector2.ZERO, VIEW)
	for c in clouds:
		var before := _rect_gap(cloud_extent(c), screen)
		var move: Vector2 = _wind() * float(c["speed"]) * delta - dc * float(c["parallax"])
		c["s"] += move
		var u := cloud_extent(c)
		if not u.intersects(screen):
			var after := _rect_gap(u, screen)
			# hysteresis: it must really be leaving (30 px past where it was parked), not just wobbling with the camera
			if (after > before + 0.0001 and after > float(c.get("parked", 0.0)) + 30.0) or after > CLOUD_GAP + 260.0:
				_reenter(c, u, move if move.length() > 0.0001 else _wind())
		_update_fade(c, delta)
	# bird flocks pass now and then
	if str(cfg.get("flock", "")) != "":
		next_flock -= delta
		if next_flock <= 0.0:
			spawn_flock()
	var view := Rect2(cam - Vector2(90, 90), VIEW + Vector2(180, 180))
	for b in flock_birds:
		if not b["alive"]: continue
		b["pos"] += b["vel"] * delta
		b["phase"] += delta
		if not view.has_point(b["pos"]) and b["phase"] > 1.0:
			b["alive"] = false
	for g in gulls:
		if not g["alive"]: continue
		g["ang"] += g["w"] * delta
		g["phase"] += delta
		if g["anchor"].distance_to(cam + VIEW * 0.5) > 330.0:
			_spawn_gull(g)       # the camera moved far away (overworld): bring the gull back near the view
	for f in butterflies:
		if not f["alive"]: continue
		f["phase"] += delta
		f["turn_t"] -= delta
		if f["turn_t"] <= 0.0:
			f["vel"] = Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(8.0, 16.0)
			f["turn_t"] = rng.randf_range(0.6, 1.6)
		f["pos"] += f["vel"] * delta + Vector2(0, sin(f["phase"] * 7.0) * 6.0 * delta)
		var r := Rect2(cam + Vector2(24, 24), VIEW - Vector2(48, 48))
		if not r.has_point(f["pos"]):
			f["vel"] = (r.get_center() - f["pos"]).normalized() * 12.0
			if not Rect2(cam - Vector2(64, 64), VIEW + Vector2(128, 128)).has_point(f["pos"]):
				_spawn_butterfly(f)


func spawn_flock() -> int:
	## A loose V of 2-5 birds that crosses the screen roughly along the wind (+-35 degrees), then is recycled.
	next_flock = rng.randf_range(float(cfg.flock_every[0]), float(cfg.flock_every[1]))
	var size_range: Array = cfg.get("flock_size", [2, 4])
	var n := rng.randi_range(int(size_range[0]), int(size_range[1]))
	var heading := _wind().angle() + rng.randf_range(-0.45, 0.45)   # mostly sideways: the sprites mirror, never rotate
	if rng.randf() < 0.35:
		heading += PI     # some flocks fly against the wind
	var dir := Vector2.from_angle(heading)
	var center := cam + VIEW * 0.5 + Vector2(rng.randf_range(-60, 60), rng.randf_range(-50, 50))
	var start := center - dir * 260.0
	var speed := rng.randf_range(52.0, 68.0)
	var spawned := 0
	for i in n:
		var b = _free(flock_birds)
		if b == null: break
		var row := (i + 1) / 2
		var side := -1.0 if i % 2 else 1.0
		var off := -dir * 9.0 * row + dir.orthogonal() * 10.0 * row * side
		b.merge({"alive": true, "kind": str(cfg.flock), "pos": start + off + Vector2(rng.randf_range(-2, 2), rng.randf_range(-2, 2)),
			"vel": dir * speed, "alt": rng.randf_range(20.0, 30.0), "phase": rng.randf_range(0.0, 1.0), "glide": rng.randf_range(2.0, 4.0)}, true)
		spawned += 1
	flocks_spawned += 1
	return spawned


func _collect_labels(data: Dictionary) -> void:
	label_rects.clear()
	var p := get_parent()
	if p == null or not p.has_method("overworld_label_rect"):
		return
	for pad in data.get("pads", []):
		if str(pad.get("label", "")) == "": continue
		var r: Rect2 = p.overworld_label_rect(pad)       # 2x screen px, before the camera offset
		label_rects.append(Rect2(r.position * 0.5, r.size * 0.5))


func hero_rect() -> Rect2:
	## The hero sprite's box in world px (feet at GameState.px/py), with a little margin.
	return Rect2(GameState.px - 14.0, GameState.py - 36.0, 44.0, 52.0)


func cloud_size(c: Dictionary) -> Vector2:
	return CLOUD_CELL * float(c["scale"])


func cloud_rect(c: Dictionary) -> Rect2:
	## Where the cloud body is drawn, in world px.
	return Rect2(cloud_screen_pos(c) + cam, cloud_size(c))


func cloud_body_rect(c: Dictionary) -> Rect2:
	## The part of the drawn cell the cloud itself can cover (the cell keeps an empty margin and the cumulus sits low
	## in it), in world px. Used for clearing away from the hero and labels.
	var r := cloud_rect(c)
	return Rect2(r.position + r.size * BODY_INSET.position, r.size * BODY_INSET.size)


func cloud_extent(c: Dictionary) -> Rect2:
	## Body and shadow together, in on-screen world px.
	return Rect2(c["s"], cloud_size(c) + SHADOW_OFFSET)


static func _rect_gap(r: Rect2, screen: Rect2) -> float:
	var dx := maxf(maxf(screen.position.x - r.end.x, r.position.x - screen.end.x), 0.0)
	var dy := maxf(maxf(screen.position.y - r.end.y, r.position.y - screen.end.y), 0.0)
	return Vector2(dx, dy).length()


func _restyle_cloud(c: Dictionary) -> void:
	## A fresh look each time a cloud re-enters: shape, size, speed (wisps are small, high and quick).
	var wisp: bool = c["layer"] == "wisp"
	c["shape"] = rng.randi_range(0, (WISP_SHAPES if wisp else PUFF_SHAPES) - 1)
	c["scale"] = rng.randf_range(0.6, 0.95) if wisp else rng.randf_range(0.85, 1.4)
	var ws := float(cfg.get("wind_speed", 6.0))
	c["speed"] = ws * (rng.randf_range(1.8, 2.6) if wisp else rng.randf_range(0.75, 1.2))
	c["parallax"] = WISP_PARALLAX if wisp else CLOUD_PARALLAX


func _reenter(c: Dictionary, old: Rect2, motion: Vector2 = Vector2.RIGHT) -> void:
	## Called only when body AND shadow are fully off screen and moving away: come back just outside the edge the sky
	## is moving in from (upwind, relative to the camera), on a new row, as a new-looking cloud, after a random
	## stretch of clear sky. It then drifts in naturally instead of popping.
	_restyle_cloud(c)
	var sz := cloud_size(c) + SHADOW_OFFSET
	var gap := rng.randf_range(2.0, CLOUD_GAP)
	var p := Vector2.ZERO
	if absf(motion.x) >= absf(motion.y) * 0.6:
		var y := rng.randf_range(-sz.y * 0.5, VIEW.y - sz.y * 0.5)
		p = Vector2(-sz.x - gap, y) if motion.x > 0.0 else Vector2(VIEW.x + gap, y)
	else:
		var x := rng.randf_range(-sz.x * 0.5, VIEW.x - sz.x * 0.5)
		p = Vector2(x, -sz.y - gap) if motion.y > 0.0 else Vector2(x, VIEW.y + gap)
	c["s"] = p
	c["parked"] = gap
	c["fade"] = 1.0
	cloud_wraps += 1
	wrap_log.append({"old": old, "new": cloud_extent(c), "motion": motion, "t": t})
	if wrap_log.size() > WRAP_LOG_MAX:
		wrap_log.pop_front()


func clouds_on_screen() -> int:
	var screen := Rect2(Vector2.ZERO, VIEW)
	return clouds.filter(func(c): return Rect2(c["s"], cloud_size(c)).intersects(screen)).size()


func cloud_clear_target(c: Dictionary) -> float:
	## Clouds never sit over the hero or a place label at full strength: they thin out there.
	var r := cloud_body_rect(c).grow(4.0)
	if r.intersects(hero_rect()):
		return CLEAR_FADE
	for l in label_rects:
		if r.intersects(l):
			return CLEAR_FADE
	return 1.0


func _update_fade(c: Dictionary, delta: float) -> void:
	## Thins out at once when it reaches the hero or a label (the camera can sweep clouds in fast), returns slowly.
	var target := cloud_clear_target(c)
	c["fade"] = target if target < float(c["fade"]) else move_toward(float(c["fade"]), target, FADE_RATE * delta)


func cloud_alpha(c: Dictionary) -> float:
	## Effective modulate alpha of a cloud body (the sheet itself peaks at 145/255).
	return float(cfg.get("cloud_alpha", 0.0)) * float(c.get("fade", 1.0)) if cfg.get("cloud_bodies", false) else 0.0


func _free(pool: Array):
	for b in pool:
		if not b["alive"]:
			return b
	return null


func _spawn_gull(g: Dictionary) -> void:
	var anchor := cam + Vector2(rng.randf_range(60, VIEW.x - 60), rng.randf_range(40, VIEW.y - 40))
	if not shore.is_empty() or water_count > 0:
		# prefer circling over the water near the view
		for tries in 12:
			var cell := _random_water_cell()
			var p := Vector2(cell) * 8.0 + Vector2(4, 4)
			if Rect2(cam - Vector2(40, 40), VIEW + Vector2(80, 80)).has_point(p):
				anchor = p
				break
	g.merge({"alive": true, "anchor": anchor, "r": rng.randf_range(26.0, 54.0), "ang": rng.randf() * TAU,
		"w": rng.randf_range(0.35, 0.6) * (-1.0 if rng.randf() < 0.5 else 1.0), "alt": rng.randf_range(30.0, 40.0),
		"phase": rng.randf_range(0.0, 6.0)}, true)


func _random_water_cell() -> Vector2i:
	if water_rows.is_empty():
		return Vector2i(-100, -100)
	var keys := water_rows.keys()
	var ty: int = keys[rng.randi_range(0, keys.size() - 1)]
	var xs: PackedInt32Array = water_rows[ty]
	return Vector2i(xs[rng.randi_range(0, xs.size() - 1)], ty)


func _spawn_butterfly(f: Dictionary) -> void:
	var tints := [Color(1, 1, 1), Color(0.62, 0.82, 1.0), Color(1.0, 0.66, 0.62)]
	f.merge({"alive": true, "pos": cam + Vector2(rng.randf_range(50, VIEW.x - 50), rng.randf_range(40, VIEW.y - 40)),
		"vel": Vector2.ZERO, "alt": rng.randf_range(5.0, 9.0), "phase": rng.randf() * 3.0, "tint": tints[rng.randi_range(0, 2)],
		"turn_t": 0.0}, true)


func _build_water(rows: Array, w: int, h: int) -> void:
	var chars := str(cfg.get("water", ""))
	if chars.is_empty():
		return
	var is_water := func(x: int, y: int) -> bool:
		if y < 0 or y >= rows.size() or x < 0 or x >= str(rows[y]).length():
			return true   # off-map counts as open sea: no foam along map edges
		return str(rows[y]).substr(x, 1) in chars
	for y in rows.size():
		var line := str(rows[y])
		var xs := PackedInt32Array()
		for x in line.length():
			if line.substr(x, 1) in chars:
				xs.append(x)
				water_count += 1
				if cfg.get("foam", false):
					for d in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
						if not is_water.call(x + d.x, y + d.y):
							shore.append([Vector2i(x, y), d])
		if not xs.is_empty():
			water_rows[y] = xs


static func _h(x: int, y: int, k: int) -> float:
	var n := (x * 374761393 + y * 668265263 + k * 2147483647) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float(n & 0xffff) / 65535.0


func counts() -> Dictionary:
	var alive := func(pool: Array) -> int: return pool.filter(func(e): return e["alive"]).size()
	return {"clouds": clouds.size(), "flock_birds": alive.call(flock_birds), "gulls": alive.call(gulls),
		"butterflies": alive.call(butterflies), "water": water_count, "shore": shore.size(), "flocks_spawned": flocks_spawned}


func cloud_screen_pos(c: Dictionary) -> Vector2:
	## Body top-left in on-screen world px (0..384 x 0..216 is visible).
	return c["s"]


func _draw() -> void:
	if not active:
		return
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(2.0, 2.0))
	_draw_water()
	bird_px = float(cfg.get("bird_px", 2))
	# ground layer (cloud shadows are drawn by _cloud_ground, under this): the little shadows of birds and butterflies
	for b in flock_birds:
		if b["alive"]: _draw_small_shadow(b["pos"] - cam, 3.0)
	for g in gulls:
		if g["alive"]: _draw_small_shadow(_gull_pos(g) - cam, 3.5)
	for f in butterflies:
		if f["alive"]: _draw_small_shadow(f["pos"] - cam, 1.5)
	# air layer
	for f in butterflies:
		if f["alive"]:
			var fr: int = [0, 3, 2, 3][int(f["phase"] * 12.0) % 4]
			_draw_bird_frame(2, fr, f["pos"] - cam - Vector2(0, f["alt"] + sin(f["phase"] * 3.0) * 2.0), 0.0, f["tint"], 1.0)
	for b in flock_birds:
		if not b["alive"]: continue
		var cyc: float = fmod(b["phase"], b["glide"] + 1.2)
		var fr: int = 3 if cyc > 1.2 and b["kind"] != "finch" else [0, 1, 2, 1][int(b["phase"] * 10.0) % 4]
		_draw_bird_frame(BIRD_ROWS.get(b["kind"], 0), fr, b["pos"] - cam - Vector2(0, b["alt"]), (b["vel"] as Vector2).angle(), Color.WHITE, bird_px)
	for g in gulls:
		if not g["alive"]: continue
		var tangent := Vector2.from_angle(g["ang"] + PI * 0.5 * signf(g["w"]))
		var flap: bool = fmod(g["phase"], 7.0) < 1.1
		var fr: int = [0, 1, 2, 1][int(g["phase"] * 9.0) % 4] if flap else 3
		_draw_bird_frame(1, fr, _gull_pos(g) - cam - Vector2(0, g["alt"]), tangent.angle(), Color.WHITE, bird_px)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _cloud_src(c: Dictionary, shadow: bool) -> Rect2:
	## The texture region of a cloud's cell. Cells are twice as wide as tall; the shadow sheet holds the puff shadows,
	## then the wisp shadows, at its own (lower) resolution.
	var tex: Texture2D = _tex_shadows if shadow else (_tex_wisps if c["layer"] == "wisp" else _tex_clouds)
	var h := float(tex.get_height())
	var idx := int(c["shape"]) + (PUFF_SHAPES if shadow and c["layer"] == "wisp" else 0)
	return Rect2(idx * h * 2.0, 0.0, h * 2.0, h)


func cloud_tint() -> Color:
	## Config tint, warmed at dawn and dusk (sunlit peach), cooled and dimmed at night. The time-of-day multiply
	## (Tint pass) still applies on top, like everything outdoors.
	var a: Array = cfg.get("cloud_tint", [1, 1, 1])
	var c := Color(float(a[0]), float(a[1]), float(a[2]))
	if day_night_on():
		var m := DayNight.wrap_min(clock())
		var warm := clampf(1.0 - absf(m - 1100.0) / 90.0, 0.0, 1.0) + 0.7 * clampf(1.0 - absf(m - 380.0) / 70.0, 0.0, 1.0)
		c = c * Color.WHITE.lerp(Color(1.0, 0.86, 0.76), clampf(warm, 0.0, 1.0))
		c = c * Color.WHITE.lerp(Color(0.72, 0.76, 0.86), night())
	if weather_on():
		c = c * Color.WHITE.lerp(Color(0.80, 0.82, 0.88), weather.wetness())     # rain clouds go grey
	return c


func _draw_cloud_shadows(n: Node2D) -> void:
	if not active or _tex_shadows == null: return
	n.draw_set_transform(Vector2.ZERO, 0.0, Vector2(2.0, 2.0))
	# softer shadows under a dim sky (night, rain), where there is little direct sun to cast them
	var sun := (1.0 - 0.75 * night()) * ((1.0 - 0.6 * weather.wetness()) if weather_on() else 1.0)
	for c in clouds:
		var s := cloud_screen_pos(c) + SHADOW_OFFSET
		if not Rect2(s, cloud_size(c)).intersects(Rect2(Vector2.ZERO, VIEW)): continue
		# the shadow thins out with its cloud (over the hero / a label) so the two always read as one
		var sh_a := (0.6 if c["layer"] == "wisp" else 1.0) * (0.35 + 0.65 * float(c.get("fade", 1.0))) * sun
		n.draw_texture_rect_region(_tex_shadows, Rect2(s, cloud_size(c)), _cloud_src(c, true), Color(1, 1, 1, sh_a))
	n.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_cloud_bodies(n: Node2D) -> void:
	if not active or not cfg.get("cloud_bodies", false) or _tex_clouds == null: return
	n.draw_set_transform(Vector2.ZERO, 0.0, Vector2(2.0, 2.0))
	var tint := cloud_tint()
	var dim := 1.0 - 0.4 * night()       # at night the clouds are a faint moonlit grey, not a bright blue glow
	# low puffs first, high wisps over them
	for layer in ["puff", "wisp"]:
		var tex: Texture2D = _tex_wisps if layer == "wisp" else _tex_clouds
		if tex == null: continue
		for c in clouds:
			if c["layer"] != layer: continue
			var s := cloud_screen_pos(c)
			if not Rect2(s, cloud_size(c)).intersects(Rect2(Vector2.ZERO, VIEW)): continue
			_update_fade(c, 0.0)
			n.draw_texture_rect_region(tex, Rect2(s, cloud_size(c)), _cloud_src(c, false), Color(tint.r, tint.g, tint.b, cloud_alpha(c) * dim))
	n.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_weather_pass(n: Node2D) -> void:
	if not active or not weather_on(): return
	n.draw_set_transform(Vector2.ZERO, 0.0, Vector2(2.0, 2.0))
	_draw_weather(n)
	n.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _gull_pos(g: Dictionary) -> Vector2:
	return g["anchor"] + Vector2.from_angle(g["ang"]) * Vector2(g["r"], g["r"] * 0.62)


func _draw_small_shadow(p: Vector2, r: float) -> void:
	draw_rect(Rect2(p + Vector2(-r, -0.5), Vector2(r * 2.0, 2.0)), Color(0.04, 0.09, 0.15, 0.22))
	draw_rect(Rect2(p + Vector2(-r + 1.0, -1.0), Vector2(r * 2.0 - 2.0, 3.0)), Color(0.04, 0.09, 0.15, 0.18))


func _draw_bird_frame(row: int, frame: int, screen: Vector2, heading: float, tint: Color, px: float) -> void:
	## px = screen pixels per art pixel: 1 on the world maps (distant, small), 2 on local maps.
	## Sprites face right and are mirrored for leftward flight; never rotated, so the pixels stay crisp.
	if _tex_birds == null:
		return
	var flip := -1.0 if cos(heading) < -0.05 else 1.0
	draw_set_transform((screen * 2.0).round(), 0.0, Vector2(px * flip, px))
	draw_texture_rect_region(_tex_birds, Rect2(-8, -8, 16, 16), Rect2(frame * 16, row * 16, 16, 16), tint)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(2.0, 2.0))


func _draw_water() -> void:
	if water_count == 0:
		return
	var x0 := int(floorf(cam.x / 8.0)) - 1
	var y0 := int(floorf(cam.y / 8.0)) - 1
	var x1 := x0 + int(VIEW.x / 8.0) + 2
	var y1 := y0 + int(VIEW.y / 8.0) + 2
	var rate := float(cfg.get("glint_rate", 0.05))
	var ice: bool = not cfg.get("foam", false)
	# glints: each water cell sparkles briefly now and then (a 4-point star that grows and fades)
	var tick := int(t * 2.0)
	var frac := fmod(t * 2.0, 1.0)
	for ty in range(maxi(y0, 0), y1):
		if not water_rows.has(ty): continue
		for tx in water_rows[ty]:
			if tx < x0 or tx > x1: continue
			var hv := _h(tx, ty, tick + (tx * 7 + ty * 3) % 5)
			if hv > rate: continue
			var p := Vector2(tx * 8, ty * 8) - cam + Vector2(1.0 + _h(tx, ty, 1) * 5.0, 1.0 + _h(tx, ty, 2) * 5.0)
			var life := sin(frac * PI)
			var col := Color(1.0, 1.0, 1.0, 0.85 * life) if not ice else Color(0.92, 0.97, 1.0, 0.9 * life)
			draw_rect(Rect2(p, Vector2(1, 1)), col)
			if life > 0.55:
				draw_rect(Rect2(p + Vector2(-1, 0), Vector2(3, 1)), Color(col.r, col.g, col.b, col.a * 0.6))
				draw_rect(Rect2(p + Vector2(0, -1), Vector2(1, 3)), Color(col.r, col.g, col.b, col.a * 0.6))
	# foam: broken white lines lapping in and out where water meets land
	for s in shore:
		var cell: Vector2i = s[0]
		if cell.x < x0 or cell.x > x1 or cell.y < y0 or cell.y > y1: continue
		var d: Vector2i = s[1]
		var lap := 0.5 + 0.5 * sin(t * 1.7 + cell.x * 0.9 + cell.y * 0.6)
		var base := Vector2(cell * 8) - cam
		var a := 0.25 + 0.35 * lap
		for seg in 4:
			if _h(cell.x * 4 + seg, cell.y, int(t * 0.8)) < 0.3: continue
			var along := float(seg) * 2.0
			var depth := 1.0 + lap * 1.5
			var r: Rect2
			match d:
				Vector2i.UP: r = Rect2(base + Vector2(along, depth - 1.0), Vector2(2, 1))
				Vector2i.DOWN: r = Rect2(base + Vector2(along, 8.0 - depth), Vector2(2, 1))
				Vector2i.LEFT: r = Rect2(base + Vector2(depth - 1.0, along), Vector2(1, 2))
				_: r = Rect2(base + Vector2(8.0 - depth, along), Vector2(1, 2))
			draw_rect(r, Color(0.95, 0.99, 1.0, a))


# ------------------------------------------------------------------ weather + day/night

const SHIMMER_SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float amount = 0.0;
void fragment() {
	float w = sin(SCREEN_UV.y * 260.0 + TIME * 5.0) * sin(SCREEN_UV.y * 47.0 - TIME * 2.3);
	COLOR = texture(screen_tex, SCREEN_UV + vec2(w * 0.0018 * amount, 0.0));
}
"""


const TINT_SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
void fragment() {
	// rgb = multiply tint (time of day, rain), a = moonlight amount (night): desaturate toward a cool blue
	vec3 src = texture(screen_tex, SCREEN_UV).rgb;
	vec3 col = src * COLOR.rgb;
	float lum = dot(src, vec3(0.299, 0.587, 0.114));
	vec3 moon = vec3(lum * 0.50, lum * 0.62, lum * 0.95) + vec3(0.01, 0.02, 0.05);   // ~62% of the source brightness
	COLOR = vec4(mix(col, moon, COLOR.a * 0.62), 1.0);
}
"""


class _Pass extends Node2D:
	## One extra draw pass on top of the layer (its material sets the blend mode).
	var fn: Callable
	func _init(f: Callable) -> void:
		fn = f
	func _draw() -> void:
		fn.call(self)


func _reseed_particles() -> void:
	for d in drops:
		d["p"] = Vector2(rng.randf_range(-40.0, VIEW.x + 40.0), rng.randf_range(-20.0, VIEW.y))
		d["len"] = rng.randf_range(7.0, 12.0)
		d["v"] = Vector2.ZERO
		d["land"] = VIEW.y + 10.0
		d["z"] = 0.5
		d["a"] = 0.4
	for f in flakes:
		f["p"] = Vector2(rng.randf_range(0.0, VIEW.x), rng.randf_range(0.0, VIEW.y))
		f["ph"] = rng.randf() * TAU
		f["v"] = Vector2(rng.randf_range(-6.0, 6.0), rng.randf_range(10.0, 22.0))
	for f in fireflies:
		f["p"] = cam + Vector2(rng.randf_range(20.0, VIEW.x - 20.0), rng.randf_range(20.0, VIEW.y - 20.0))
		f["v"] = Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(3.0, 7.0)
		f["ph"] = rng.randf() * 10.0


# Facade measurements use the same 2x canvas as the house sprites. Interaction
# tiles can sit halfway up a roof, and some buildings have no interaction at all.
func _collect_windows() -> void:
	windows.clear()
	thresholds.clear()
	if not cfg.get("night_windows", false):
		return
	if SettingsManager.art_style != "v2" or not AssetStore.has_art_v2:
		_classic_windows()
	elif map_id == "town_a":
		# WorldView._draw_town_a_v2: two full-sized cottages and Pip's Lookout.
		_house(Vector2(16, -8), Vector2.ONE, false, false)
		_house(Vector2(272, -8), Vector2.ONE, true, false)
		windows.append(Rect2(124, 323, 13, 14))
		windows.append(Rect2(168, 323, 13, 14))
		thresholds.append(Rect2(144, 326, 16, 30))
	else:
		# EraScenery draws one scaled sprite per seven-tile roof run.
		var snow := map_id == "frozen_town"
		var size := Vector2(112, 82 if snow else 100)
		for y in _light_rows.size():
			var row := str(_light_rows[y])
			for x in row.length():
				if row[x] != "R" or (x > 0 and row[x-1] == "R") or (y > 0 and _light_rows[y-1][x] == "R"):
					continue
				var origin := Vector2(x * 16, (y + 3) * 16 - size.y)
				_house(origin, size / Vector2(176 if x >= 15 else 144, 128), x >= 15, snow)


func _house(origin: Vector2, scale_px: Vector2, wide: bool, snow: bool) -> void:
	# Glass and recessed door in native sprite pixels. Scale each edge once
	# to keep even the smaller village windows aligned with their mullions.
	var glass := Rect2(36, 90, 17, 14) if wide else Rect2(28, 87, 17, 15)
	var door := Rect2(81, 94, 14, 27) if wide else Rect2(65, 90, 14, 31)
	var spacing := 84 if wide else 72
	if snow:
		glass = Rect2(36 if wide else 28, 89, 16, 18)
		spacing = 88 if wide else 72
		door = Rect2(78 if wide else 62, 88, 20, 30)
	for r: Rect2 in [glass, Rect2(glass.position + Vector2(spacing, 0), glass.size), door]:
		var start := (origin + r.position * scale_px).round()
		var end := (origin + r.end * scale_px).round()
		if r == door:
			thresholds.append(Rect2(start, end - start))
		else:
			windows.append(Rect2(start, end - start))


func _classic_windows() -> void:
	if map_id == "town_a":
		# The original town sheet has blank wall tiles and no southern cottage.
		for x in [3, 6, 8, 20, 21, 23, 24]:
			windows.append(Rect2(x * 16 + 4, 66, 8, 8))
		for x in [5, 22]:
			thresholds.append(Rect2(x * 16 + 3, 66, 10, 13))
		return
	for y in _light_rows.size():
		var row := str(_light_rows[y])
		for x in row.length():
			if row[x] == "H":
				windows.append(Rect2(x * 16 + 4, y * 16 + 4, 8, 6))
			elif row[x] == "D":
				thresholds.append(Rect2(x * 16 + 3, y * 16 + 2, 10, 13))


func _draw_house_lights(n: Node2D, strength: float) -> void:
	var offset := cam * 2.0
	var amber := Color(1.0, 0.58, 0.18)
	n.draw_set_transform(Vector2.ZERO)
	for glass: Rect2 in windows:
		var r := Rect2(glass.position - offset, glass.size)
		var light := strength * (0.96 + 0.04 * sin(t * 3.0 + glass.position.x))
		# Faint spill down the wall. Keep the crossbars between panes dark.
		for i in range(4, 0, -1):
			n.draw_rect(r.grow_individual(i, 0, i, 2*i), Color(amber, 0.024 * light))
		if r.size.x <= 8:
			n.draw_rect(r, Color(amber, 0.32 * light))
			continue
		var pane := (r.size * 0.5).floor() - Vector2.ONE
		for x in [r.position.x, r.end.x - pane.x]:
			for y in [r.position.y, r.end.y - pane.y]:
				n.draw_rect(Rect2(Vector2(x, y), pane), Color(amber, 0.43 * light))
	for door: Rect2 in thresholds:
		var r := Rect2(door.position - offset, door.size)
		# A little light between the planks and the sill, tapering onto the path.
		n.draw_rect(r, Color(amber, 0.075 * strength))
		n.draw_rect(Rect2(r.position.x, r.end.y - 1, r.size.x, 1), Color(amber, 0.42 * strength))
		for i in range(6, 0, -1):
			n.draw_rect(Rect2(r.position.x - i, r.end.y, r.size.x + i*2, i*2), Color(amber, 0.033 * strength))
	n.draw_set_transform(Vector2.ZERO, 0.0, Vector2(2, 2))


func _collect_sand(rows: Array) -> void:
	sand_runs.clear()
	if not cfg.get("shimmer", false):
		return
	for y in rows.size():
		var line := str(rows[y])
		var x := 0
		while x < line.length():
			if line[x] == "s":
				var x0 := x
				while x < line.length() and line[x] == "s": x += 1
				sand_runs.append(Rect2(x0 * 8.0, y * 8.0, (x - x0) * 8.0, 8.0))
			else:
				x += 1


func _step_weather(delta: float) -> void:
	var n := night()
	weather.step(delta, n, n < 0.3, _setting("lightning_flashes"), true)
	if not weather_on():
		return
	# rain
	var wet := weather.wetness()
	var storm := weather.kind == "storm"
	var nd := int(MAX_DROPS * wet * (1.0 if storm else 0.7))
	var slant := -1.0 if _wind().x < 0.0 else 1.0
	for i in nd:
		var d: Dictionary = drops[i]
		if d["v"] == Vector2.ZERO:
			_new_drop(d, slant, storm, false)
		d["p"] += d["v"] * delta
		if d["p"].y >= float(d["land"]):
			# lands: a near drop leaves a tiny splash where it hits (a ring on water is spawned below)
			if float(d["z"]) > 0.55:
				_splash(d["p"])
			_new_drop(d, slant, storm, true)
		elif d["p"].x < -50.0 or d["p"].x > VIEW.x + 50.0:
			_new_drop(d, slant, storm, true)
	for sp in splashes:
		sp["age"] += delta
	# splashes on water
	if wet > 0.1 and water_count > 0:
		var want := wet * (26.0 if storm else 14.0) * delta
		while want > 0.0:
			if rng.randf() < want:
				var r = _free_ripple()
				if r != null:
					var cell := _random_water_cell()
					var p := Vector2(cell) * 8.0 + Vector2(rng.randf_range(1.0, 7.0), rng.randf_range(1.0, 7.0))
					if Rect2(cam, VIEW).has_point(p):
						r["p"] = p
						r["age"] = 0.0
			want -= 1.0
	for r in ripples:
		r["age"] += delta
	# snow, leaves, petals
	var fk := weather.kind if weather.kind in ["snow", "leaves", "petals"] else ""
	var nf := int(MAX_FLAKES * weather.level * {"snow": 1.0, "leaves": 0.35, "petals": 0.35}.get(fk, 0.0))
	for i in nf:
		var f: Dictionary = flakes[i]
		f["ph"] += delta * (1.2 if fk == "snow" else 2.6)
		var sway := sin(f["ph"]) * (8.0 if fk == "snow" else 18.0)
		var drift := _wind().x * (6.0 if fk == "snow" else 14.0)
		f["p"] += (f["v"] + Vector2(sway + drift, 0.0)) * delta
		if f["p"].y > VIEW.y + 6.0 or f["p"].x < -20.0 or f["p"].x > VIEW.x + 20.0:
			f["p"] = Vector2(rng.randf_range(-10.0, VIEW.x + 10.0), rng.randf_range(-12.0, -2.0))
	# fireflies at night
	if int(cfg.get("fireflies", 0)) > 0 and n > 0.4:
		var view := Rect2(cam - Vector2(30, 30), VIEW + Vector2(60, 60))
		for f in fireflies:
			f["ph"] += delta
			if int(f["ph"] * 0.7) % 3 == 0:
				f["v"] = f["v"].rotated(rng.randf_range(-1.5, 1.5) * delta)
			f["p"] += f["v"] * delta
			if not view.has_point(f["p"]):
				f["p"] = cam + Vector2(rng.randf_range(20.0, VIEW.x - 20.0), rng.randf_range(20.0, VIEW.y - 20.0))


func _new_drop(d: Dictionary, slant: float, storm: bool, from_top: bool) -> void:
	## z: 0 far (slow, short, faint, thin) .. 1 near (fast, long, bright). Each drop falls to its own ground height.
	var z := rng.randf()
	var sp := lerpf(190.0, 320.0, z) * (1.2 if storm else 1.0)
	d["z"] = z
	d["v"] = Vector2(slant * sp * rng.randf_range(0.2, 0.28) * (1.35 if storm else 1.0), sp)
	d["len"] = lerpf(5.0, 13.0, z) * rng.randf_range(0.85, 1.15)
	d["a"] = lerpf(0.3, 0.8, z) * rng.randf_range(0.8, 1.0)
	d["land"] = rng.randf_range(VIEW.y * 0.15, VIEW.y + 8.0)
	if from_top:
		d["p"] = Vector2(rng.randf_range(-40.0, VIEW.x + 40.0), rng.randf_range(-24.0, -4.0))
	elif d["p"] == Vector2.ZERO:
		d["p"] = Vector2(rng.randf_range(-40.0, VIEW.x + 40.0), rng.randf_range(-20.0, VIEW.y))


func _splash(p: Vector2) -> void:
	## p: screen world px. Reuses the oldest finished splash (fixed pool).
	for sp in splashes:
		if sp["age"] >= SPLASH_LIFE:
			sp["p"] = p + cam
			sp["age"] = 0.0
			sp["k"] = rng.randi_range(0, 3)
			return


func _free_ripple():
	for r in ripples:
		if r["age"] >= 0.6:
			return r
	return null


func weather_counts() -> Dictionary:
	var wet := weather.wetness()
	var fk := weather.kind if weather.kind in ["snow", "leaves", "petals"] else ""
	return {"drops": int(MAX_DROPS * wet * (1.0 if weather.kind == "storm" else 0.7)),
		"flakes": int(MAX_FLAKES * weather.level * {"snow": 1.0, "leaves": 0.35, "petals": 0.35}.get(fk, 0.0)),
		"ripples": ripples.filter(func(r): return r["age"] < 0.6).size(), "windows": windows.size(), "sand": sand_runs.size()}


static func fog_texture() -> Texture2D:
	## A seamless soft noise bank (generated once, original): white with alpha from smooth noise.
	if _fog_tex == null:
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.seed = 4242
		noise.frequency = 0.011
		noise.fractal_octaves = 3
		var src: Image = noise.get_seamless_image(256, 256)
		var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
		for y in 256:
			for x in 256:
				var v := src.get_pixel(x, y).r
				var a := smoothstep(0.38, 0.78, v)
				img.set_pixel(x, y, Color(0.94, 0.95, 0.98, a * 0.9))
		_fog_tex = ImageTexture.create_from_image(img)
	return _fog_tex


static func soft_dot() -> Texture2D:
	## A round, fully soft blob (alpha 1 in the middle to exactly 0 at the rim): fog banks, lightning glow.
	if _soft_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.55))
		g.add_point(0.75, Color(1, 1, 1, 0.14))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.width = 64
		gt.height = 64
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(0.5, 0.0)
		_soft_tex = gt
	return _soft_tex


func _draw_weather(n: Node2D) -> void:
	## Drawn by the weather pass inside a 2x transform (world px on screen), linear filtering.
	var fog := fog_amount()
	if fog > 0.01:
		_draw_fog(n, fog)
	var wet := weather.wetness()
	if wet > 0.01:
		var nd := int(MAX_DROPS * wet * (1.0 if weather.kind == "storm" else 0.7))
		var fade_in := clampf(wet * 1.5, 0.0, 1.0)
		for i in nd:
			var d: Dictionary = drops[i]
			if d["v"] == Vector2.ZERO: continue
			# a motion-blurred streak: faint tail, brighter head; far drops are thinner and dimmer
			var dir := (d["v"] as Vector2).normalized()
			var head: Vector2 = d["p"]
			var ln := float(d["len"])
			var a := float(d["a"]) * fade_in
			var w := 0.5 if float(d["z"]) < 0.4 else 1.0
			var col := Color(0.84, 0.9, 1.0)
			n.draw_line(head - dir * ln, head - dir * ln * 0.45, Color(col.r, col.g, col.b, a * 0.3), w)
			n.draw_line(head - dir * ln * 0.45, head, Color(col.r, col.g, col.b, a), w)
		for sp in splashes:
			var age: float = sp["age"]
			if age >= SPLASH_LIFE: continue
			var k := age / SPLASH_LIFE
			var p: Vector2 = (sp["p"] as Vector2) - cam
			var al := 0.55 * (1.0 - k) * fade_in
			# two or three droplets thrown up and out, and a flat little crown
			for j in 3:
				var side := -1.0 if j == 0 else (1.0 if j == 1 else 0.3 * (float(sp["k"]) - 1.5))
				var dp := Vector2(side * (1.0 + 3.0 * k), -4.0 * k + 6.0 * k * k)
				n.draw_rect(Rect2(p + dp, Vector2(0.5, 0.5)), Color(0.88, 0.93, 1.0, al))
			n.draw_line(p + Vector2(-1.0 - 1.5 * k, 0.0), p + Vector2(1.0 + 1.5 * k, 0.0), Color(0.86, 0.92, 1.0, al * 0.7), 0.5)
		for r in ripples:
			var age: float = r["age"]
			if age >= 0.6: continue
			var rad := 1.0 + age * 7.0
			n.draw_arc(r["p"] - cam, rad, 0.0, TAU, 16, Color(0.85, 0.92, 1.0, 0.5 * (1.0 - age / 0.6)), 0.5)
	var fk := weather.kind if weather.kind in ["snow", "leaves", "petals"] else ""
	if fk != "" and weather.level > 0.01:
		var nf := int(MAX_FLAKES * weather.level * {"snow": 1.0, "leaves": 0.35, "petals": 0.35}[fk])
		for i in nf:
			var f: Dictionary = flakes[i]
			var p: Vector2 = f["p"]
			match fk:
				"snow":
					n.draw_rect(Rect2(p.round(), Vector2(1, 1) * (2.0 if i % 5 == 0 else 1.0)), Color(1, 1, 1, 0.85))
				"leaves":
					var cols := [Color(0.85, 0.42, 0.14), Color(0.72, 0.22, 0.12), Color(0.9, 0.66, 0.2)]
					var flip := sin(float(f["ph"]) * 2.0) > 0.0
					n.draw_rect(Rect2(p.round(), Vector2(3, 2) if flip else Vector2(2, 3)), cols[i % 3])
					n.draw_rect(Rect2(p.round() + Vector2(1, 1), Vector2(1, 1)), cols[(i + 1) % 3])
				"petals":
					n.draw_rect(Rect2(p.round(), Vector2(2, 2) if sin(float(f["ph"]) * 2.0) > 0.0 else Vector2(3, 1)), Color(1.0, 0.74, 0.84, 0.95) if i % 3 else Color(1, 0.96, 0.98, 0.95))


func _draw_fog(n: Node2D, fog: float) -> void:
	## Two drifting layers of a seamless noise texture (no tile edges: the texture wraps on itself), then soft banks
	## hugging the water in view (soft round blobs, no hard circles).
	var tex := fog_texture()
	var wind := _wind()
	var layers := [[1.0, 5.0, 0.55, Vector2.ZERO, 1.0], [1.08, 9.0, 0.38, Vector2(97, 41), 1.6]]
	for L in layers:
		var off: Vector2 = -cam * float(L[0]) + wind * t * float(L[1]) + (L[3] as Vector2)
		var size := 256.0 * float(L[4])
		var start := Vector2(fposmod(off.x, size) - size, fposmod(off.y, size) - size)
		var y := start.y
		while y < VIEW.y:
			var x := start.x
			while x < VIEW.x:
				n.draw_texture_rect(tex, Rect2(Vector2(x, y), Vector2(size, size)), false, Color(1, 1, 1, fog * float(L[2])))
				x += size
			y += size
	if water_count > 0:
		var dot := soft_dot()
		var x0 := int(floorf(cam.x / 8.0)); var y0 := int(floorf(cam.y / 8.0))
		for ty in range(maxi(y0, 0), y0 + int(VIEW.y / 8.0) + 2, 2):
			if not water_rows.has(ty): continue
			for tx in water_rows[ty]:
				if tx < x0 - 2 or tx > x0 + int(VIEW.x / 8.0) + 2 or tx % 2: continue
				var drift := sin(t * 0.3 + tx * 0.7 + ty * 0.4) * 3.0
				var c := Vector2(tx * 8 + 4 + drift, ty * 8 + 4) - cam
				n.draw_texture_rect(dot, Rect2(c - Vector2(16, 12), Vector2(32, 24)), false, Color(0.95, 0.96, 0.99, 0.10 * fog))


func _draw_shimmer(n: Node2D) -> void:
	var amt := shimmer_amount() if active else 0.0
	(n.material as ShaderMaterial).set_shader_parameter("amount", amt)
	if amt < 0.03: return
	var view := Rect2(cam, VIEW)
	for r in sand_runs:
		if r.intersects(view):
			n.draw_rect(Rect2((r.position - cam) * 2.0, r.size * 2.0), Color.WHITE)


func _draw_tint(n: Node2D) -> void:
	if not active: return
	var c := tint_color()
	var moon := night() * (0.8 if era == "future" else 1.0)
	if c.is_equal_approx(Color.WHITE) and moon < 0.01: return
	n.draw_rect(Rect2(-64, -64, VIEW.x * 2.0 + 128.0, VIEW.y * 2.0 + 128.0), Color(c.r, c.g, c.b, moon))


func _draw_glow(n: Node2D) -> void:
	if not active: return
	n.draw_set_transform(Vector2.ZERO, 0.0, Vector2(2.0, 2.0))
	var nt := night()
	var view := Rect2(cam - Vector2(20, 20), VIEW + Vector2(40, 40))
	if nt > 0.02:
		if not windows.is_empty():
			_draw_house_lights(n, nt)
		for lamp in cfg.get("lamps", []):
			var p := Vector2(lamp[0], lamp[1])
			if not view.has_point(p): continue
			var flick := 0.92 + 0.08 * sin(t * 7.0 + p.x * 0.3)
			for k in 3:
				n.draw_circle(p - cam, 9.0 * (1.0 - k * 0.3), Color(DayNight.glow_color(era), 0.13 * nt * flick))
		if int(cfg.get("fireflies", 0)) > 0 and nt > 0.4:
			var count := mini(int(cfg.fireflies), MAX_FIREFLIES)
			for i in count:
				var f: Dictionary = fireflies[i]
				var blink := clampf(sin(float(f["ph"]) * 2.3 + i) * 1.4, 0.0, 1.0) * (nt - 0.4) / 0.6
				if blink <= 0.02: continue
				var fp: Vector2 = f["p"] - cam
				n.draw_circle(fp, 4.0, Color(0.55, 0.85, 0.25, 0.10 * blink))
				n.draw_rect(Rect2(fp.round(), Vector2(1, 1)), Color(0.85, 1.0, 0.45, 0.9 * blink))
		if cfg.get("tide", false) and not shore.is_empty():
			for s in shore:
				var cell: Vector2i = s[0]
				var wp := Vector2(cell * 8) + Vector2(4, 4)
				if not view.has_point(wp): continue
				var tw := sin(t * 1.3 + cell.x * 1.7 + cell.y * 0.9)
				if tw < 0.55: continue
				n.draw_rect(Rect2((wp - cam + Vector2(_h(cell.x, cell.y, 3) * 4.0 - 2.0, 0)).round(), Vector2(1, 1)), Color(0.35, 0.95, 1.0, 0.8 * nt * (tw - 0.55) / 0.45))
		if cfg.get("stars", false) and water_count > 0:
			for i in 70:
				var sp := Vector2(_h(i, 1, 9) * VIEW.x, _h(i, 2, 9) * VIEW.y)
				var wc := Vector2i(int((sp.x + cam.x) / 8.0), int((sp.y + cam.y) / 8.0))
				if not water_rows.has(wc.y) or not (wc.x in water_rows[wc.y]): continue
				var tw := 0.5 + 0.5 * sin(t * (1.5 + _h(i, 3, 9) * 2.0) + i)
				n.draw_rect(Rect2(sp.round(), Vector2(1, 1)), Color(0.85, 0.9, 1.0, 0.75 * nt * tw))
	if weather.shooting >= 0.0:
		var k := weather.shooting
		var head := weather.shooting_from + weather.shooting_dir * 150.0 * k
		var fade := sin(k * PI)
		for i in 10:
			var p := head - weather.shooting_dir * float(i) * 2.2
			n.draw_rect(Rect2(p.round(), Vector2(1, 1)), Color(1, 1, 0.95, fade * (1.0 - i / 10.0)))
	if weather_on() and weather.rainbow > 0.01:
		var bands := [Color(0.9, 0.2, 0.2), Color(0.95, 0.55, 0.15), Color(0.95, 0.9, 0.25), Color(0.3, 0.85, 0.3), Color(0.25, 0.55, 0.95), Color(0.45, 0.3, 0.85)]
		for i in bands.size():
			var c: Color = bands[i]
			n.draw_arc(Vector2(VIEW.x * 0.62, VIEW.y * 1.25), 210.0 - i * 3.0, PI * 1.12, PI * 1.62, 48, Color(c.r, c.g, c.b, 0.16 * weather.rainbow), 3.0)
	if weather.flash > 0.01 and weather_on():
		# a soft sky brighten: a big glow somewhere along the top (behind the clouds) plus a faint even lift; it eases
		# out instead of switching off
		var f := weather.flash * weather.flash * (3.0 - 2.0 * weather.flash)
		var gx := VIEW.x * weather.flash_x
		n.draw_texture_rect(soft_dot(), Rect2(Vector2(gx - 260.0, -230.0), Vector2(520.0, 420.0)), false, Color(0.6, 0.65, 0.85, 0.42 * f))
		n.draw_rect(Rect2(Vector2.ZERO, VIEW), Color(0.5, 0.55, 0.7, 0.12 * f))
	n.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
