class_name WeatherState
extends RefCounted
## Random weather spells per biome, with slow fades (about a minute in and out). Lives on the AmbientLayer and keeps
## going across map changes; a spell the new biome can't have (snow in town) stops at once. Visual only.
##
## Biome config (data/ambient.json): "weather": {"rain": 3, "storm": 1, "fog": 2, ...} weights, "calm": weight of
## a clear spell. Kinds: rain, storm (heavier rain + soft distant flashes), snow, leaves, petals, fog, mist.

const FADE_PER_SEC := 1.0 / 60.0       # 0 -> full in a minute
const SPELL_SECONDS := Vector2(150.0, 330.0)
const GAP_SECONDS := Vector2(120.0, 360.0)
const WET := ["rain", "storm"]

var rng := RandomNumberGenerator.new()
var kind := ""            # current spell ("" = clear)
var level := 0.0          # 0..1 shown strength
var target := 0.0
var spell_left := 0.0
var gap_left := 60.0
var options: Dictionary = {}
var calm := 1.0
# treats and flashes
var rainbow := 0.0        # 0..1, fades in after rain in daytime
var rainbow_left := 0.0
var flash := 0.0          # lightning light, 0..1, soft decay
var flash_x := 0.5        # where along the sky (0..1 of the view width) the glow sits
var next_flash := 20.0
var shooting := -1.0      # progress of a shooting star (-1 none)
var shooting_from := Vector2.ZERO
var shooting_dir := Vector2.ZERO
var next_shooting := 30.0
var _was_wet := false


func _init(seed_value: int = -1) -> void:
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	gap_left = rng.randf_range(40.0, 120.0)


func set_biome(weather: Dictionary, calm_weight: float) -> void:
	options = weather.duplicate()
	calm = calm_weight
	if kind != "" and not options.has(kind):
		# e.g. leaving the snowy north: that spell doesn't follow you
		kind = ""
		level = 0.0
		target = 0.0
		gap_left = rng.randf_range(GAP_SECONDS.x, GAP_SECONDS.y) * 0.5


func start(new_kind: String, instant := false) -> void:
	## Begin a spell (tests and the capture scenes call this directly).
	if new_kind != kind:
		level = 0.0
	kind = new_kind
	target = 1.0 if kind != "" else 0.0
	spell_left = rng.randf_range(SPELL_SECONDS.x, SPELL_SECONDS.y)
	if instant:
		level = target


func stop(instant := false) -> void:
	target = 0.0
	spell_left = 0.0
	gap_left = rng.randf_range(GAP_SECONDS.x, GAP_SECONDS.y)
	if instant:
		level = 0.0
		kind = ""


func pick() -> String:
	var total := calm
	for k in options: total += float(options[k])
	var r := rng.randf() * total
	for k in options:
		r -= float(options[k])
		if r < 0.0: return str(k)
	return ""


func step(delta: float, night: float, daytime: bool, allow_flashes: bool, starry: bool) -> void:
	if target > 0.0:
		spell_left -= delta
		if spell_left <= 0.0:
			stop()
	elif level <= 0.0:
		if kind != "":
			kind = ""
		gap_left -= delta
		if gap_left <= 0.0 and not options.is_empty():
			var k := pick()
			if k == "":
				gap_left = rng.randf_range(GAP_SECONDS.x, GAP_SECONDS.y)
			else:
				start(k)
	level = move_toward(level, target, FADE_PER_SEC * delta)
	# a rainbow after rain (daytime only)
	var wet := kind in WET and level > 0.3
	if _was_wet and not wet and target == 0.0 and daytime and rng.randf() < 0.7:
		rainbow_left = 50.0
	_was_wet = wet
	if rainbow_left > 0.0:
		rainbow_left -= delta
		rainbow = move_toward(rainbow, 1.0 if rainbow_left > 8.0 and daytime else 0.0, delta / 8.0)
	else:
		rainbow = move_toward(rainbow, 0.0, delta / 8.0)
	# soft, rare, distant lightning in storms (never a strobe: one slow pulse, 15-40 s apart)
	flash = maxf(0.0, flash - delta * 1.1)
	if kind == "storm" and level > 0.5 and allow_flashes:
		next_flash -= delta
		if next_flash <= 0.0:
			flash = 0.55 + 0.25 * rng.randf()
			flash_x = rng.randf_range(0.15, 0.85)
			next_flash = rng.randf_range(15.0, 40.0)
	# shooting stars on clear nights
	if shooting >= 0.0:
		shooting += delta / 0.9
		if shooting > 1.0: shooting = -1.0
	elif starry and night > 0.8 and level < 0.3:
		next_shooting -= delta
		if next_shooting <= 0.0:
			next_shooting = rng.randf_range(25.0, 70.0)
			shooting = 0.0
			shooting_from = Vector2(rng.randf_range(60.0, 330.0), rng.randf_range(10.0, 70.0))
			shooting_dir = Vector2.from_angle(rng.randf_range(0.35, 0.75) * (1.0 if rng.randf() < 0.5 else -1.0) + (0.0 if rng.randf() < 0.5 else PI))
			shooting_dir.y = absf(shooting_dir.y)


func amount(k: String) -> float:
	return level if kind == k else 0.0


func wetness() -> float:
	return level if kind in WET else 0.0
