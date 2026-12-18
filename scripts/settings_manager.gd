extends Node
## SettingsManager: manages video, audio, and graphics preferences with live application,
## persistence to user://settings.cfg, safe defaults, and automatic display-mode revert support.

signal settings_changed

const CFG_PATH := "user://settings.cfg"

const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(768, 432),
	Vector2i(1152, 648),
	Vector2i(1280, 720),
	Vector2i(1536, 864),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
]
const WINDOW_MODES: Array[String] = ["windowed", "borderless", "fullscreen"]
const SCALING_MODES: Array[String] = ["integer", "fit"]
const FILTER_MODES: Array[String] = ["sharp", "smooth"]
const QUALITY_MODES: Array[String] = ["high", "low"]
const ATTACK_TIMING_MODES: Array[String] = ["normal", "wide", "auto"]
const BATTLE_ANIMATIONS: Array[String] = ["off", "quick", "heavy"]
const ART_STYLES: Array[String] = ["v2", "classic"]

var resolution_index: int = 1 # 1152x648 safe default
var window_mode: String = "windowed"
var scaling_mode: String = "integer"
var pixel_filter: String = "sharp"
var vsync: bool = true
var music_volume: int = 80 # 0..100
var sfx_volume: int = 80   # 0..100
var graphics_quality: String = "high" # "high" (lighting/shadows/particles/glow) or "low"
var art_style: String = "v2"          # "v2" (art-v2 when present) or "classic" (SNES)
var ambient_effects: bool = true      # clouds, birds and water life on outdoor maps (master switch for the three below)
var weather_effects: bool = true      # rain, storms, snow, leaves, fog, mist, heat shimmer
var day_night: bool = true            # visual day/night cycle outdoors
var lightning_flashes: bool = true    # soft distant flashes in storms

# A launch preview only applies until the player chooses a style, including Off.
# Keep it out of the config when unrelated settings are saved.
var _battle_animation_choice := ""
var battle_animation: String:
	get:
		if _battle_animation_choice != "":
			return _battle_animation_choice
		var preview := OS.get_environment("WQ_BATTLE_MOTION")
		return preview if preview in BATTLE_ANIMATIONS else "off"
	set(value):
		_battle_animation_choice = value if value in BATTLE_ANIMATIONS else "off"

var attack_timing := "normal"

var _cfg_path: String = CFG_PATH
var _revert_snapshot: Dictionary = {}


func _ready() -> void:
	load_settings()
	call_deferred("apply_all")


func set_config_path(path: String) -> void:
	_cfg_path = path


func reset_defaults() -> void:
	resolution_index = 1
	window_mode = "windowed"
	scaling_mode = "integer"
	pixel_filter = "sharp"
	vsync = true
	music_volume = 80
	sfx_volume = 80
	graphics_quality = "high"
	art_style = "v2"
	ambient_effects = true
	weather_effects = true
	day_night = true
	lightning_flashes = true
	battle_animation = "off"
	attack_timing = "normal"
	apply_all()
	save_settings()


func snapshot_display() -> Dictionary:
	return {
		"resolution_index": resolution_index,
		"window_mode": window_mode,
		"scaling_mode": scaling_mode,
	}


func begin_display_confirm_snapshot() -> void:
	_revert_snapshot = snapshot_display()


func revert_display_snapshot() -> void:
	if _revert_snapshot.is_empty():
		return
	resolution_index = clampi(int(_revert_snapshot.get("resolution_index", 1)), 0, RESOLUTIONS.size() - 1)
	window_mode = str(_revert_snapshot.get("window_mode", "windowed"))
	scaling_mode = str(_revert_snapshot.get("scaling_mode", "integer"))
	_revert_snapshot.clear()
	apply_all()
	save_settings()


func confirm_display_snapshot() -> void:
	_revert_snapshot.clear()
	save_settings()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	_battle_animation_choice = ""
	if cfg.load(_cfg_path) != OK:
		return
	resolution_index = clampi(int(cfg.get_value("video", "resolution_index", 1)), 0, RESOLUTIONS.size() - 1)
	var wm := str(cfg.get_value("video", "window_mode", "windowed"))
	window_mode = wm if WINDOW_MODES.has(wm) else "windowed"
	var sc := str(cfg.get_value("video", "scaling_mode", "integer"))
	scaling_mode = sc if SCALING_MODES.has(sc) else "integer"
	var pf := str(cfg.get_value("video", "pixel_filter", "sharp"))
	pixel_filter = pf if FILTER_MODES.has(pf) else "sharp"
	vsync = bool(cfg.get_value("video", "vsync", true))
	var gq := str(cfg.get_value("graphics", "quality", "high"))
	graphics_quality = gq if QUALITY_MODES.has(gq) else "high"
	ambient_effects = bool(cfg.get_value("graphics", "ambient_effects", true))
	weather_effects = bool(cfg.get_value("graphics", "weather_effects", true))
	day_night = bool(cfg.get_value("graphics", "day_night", true))
	lightning_flashes = bool(cfg.get_value("graphics", "lightning_flashes", true))
	var timing := str(cfg.get_value("combat", "attack_timing", "normal"))
	attack_timing = timing if timing in ATTACK_TIMING_MODES else "normal"
	if cfg.has_section_key("graphics", "battle_animation"):
		battle_animation = str(cfg.get_value("graphics", "battle_animation"))
	var ast := str(cfg.get_value("graphics", "art_style", "v2"))
	art_style = ast if ART_STYLES.has(ast) else "v2"
	music_volume = clampi(int(cfg.get_value("audio", "music_volume", 80)), 0, 100)
	sfx_volume = clampi(int(cfg.get_value("audio", "sfx_volume", 80)), 0, 100)


func save_settings() -> bool:
	var cfg := ConfigFile.new()
	cfg.set_value("video", "resolution_index", resolution_index)
	cfg.set_value("video", "window_mode", window_mode)
	cfg.set_value("video", "scaling_mode", scaling_mode)
	cfg.set_value("video", "pixel_filter", pixel_filter)
	cfg.set_value("video", "vsync", vsync)
	cfg.set_value("graphics", "quality", graphics_quality)
	cfg.set_value("graphics", "ambient_effects", ambient_effects)
	cfg.set_value("graphics", "weather_effects", weather_effects)
	cfg.set_value("graphics", "day_night", day_night)
	cfg.set_value("graphics", "lightning_flashes", lightning_flashes)
	cfg.set_value("graphics", "art_style", art_style)
	if _battle_animation_choice != "":
		cfg.set_value("graphics", "battle_animation", _battle_animation_choice)
	cfg.set_value("combat", "attack_timing", attack_timing)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	return cfg.save(_cfg_path) == OK


func apply_all() -> void:
	apply_audio()
	apply_video()
	settings_changed.emit()


func apply_audio() -> void:
	if has_node("/root/AudioManager"):
		AudioManager.set_music_volume(music_volume)
		AudioManager.set_sfx_volume(sfx_volume)


func apply_video() -> void:
	var root := get_tree().root if get_tree() != null else null
	if root != null:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		root.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_INTEGER if scaling_mode == "integer" else Window.CONTENT_SCALE_STRETCH_FRACTIONAL
		root.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST if pixel_filter == "sharp" else Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR

	if DisplayServer.get_name() == "headless":
		return

	# VSync
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED
	)

	# Window mode & resolution (guarded against invalid screen sizes)
	var screen := DisplayServer.window_get_current_screen()
	var usable := DisplayServer.screen_get_usable_rect(screen)
	match window_mode:
		"fullscreen":
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		"borderless":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
			var screen_sz := DisplayServer.screen_get_size(screen)
			var screen_pos := DisplayServer.screen_get_position(screen)
			if screen_sz.x > 0 and screen_sz.y > 0:
				DisplayServer.window_set_size(screen_sz)
				DisplayServer.window_set_position(screen_pos)
		_:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			var target := RESOLUTIONS[clampi(resolution_index, 0, RESOLUTIONS.size() - 1)]
			if usable.size.x > 0 and usable.size.y > 0:
				target.x = mini(target.x, usable.size.x)
				target.y = mini(target.y, usable.size.y)
			DisplayServer.window_set_size(target)
			if usable.size.x >= target.x and usable.size.y >= target.y:
				var cx := usable.position.x + (usable.size.x - target.x) / 2
				var cy := usable.position.y + (usable.size.y - target.y) / 2
				DisplayServer.window_set_position(Vector2i(cx, cy))


func toggle_fullscreen_hotkey() -> void:
	if window_mode == "fullscreen":
		window_mode = "windowed"
	else:
		window_mode = "fullscreen"
	apply_video()
	save_settings()
	settings_changed.emit()


func resolution_label() -> String:
	var r := RESOLUTIONS[clampi(resolution_index, 0, RESOLUTIONS.size() - 1)]
	return "%dx%d" % [r.x, r.y]


func high_quality() -> bool:
	return graphics_quality == "high"
