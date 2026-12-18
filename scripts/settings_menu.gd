class_name SettingsMenu
extends Control
## Full PC Settings screen accessible from both the Title Screen and Start Menu.
## - Left/Right on Window Mode & Window Size only stages the value (no popup while scrolling!).
## - Pressing Confirm on Window Mode / Window Size / "Apply Display" applies both in one step
##   and opens ONE Keep/Revert prompt with a 15-second auto-revert timer.
## - Art Style is explicitly guarded: Left/Right stages it, Confirm opens a confirmation prompt
##   so players can never accidentally switch to Classic.

signal god_mode_changed(enabled: bool)
signal closed
signal request_title
var debug_allowed := false

var active: bool = false
var _sel: int = 0
var _confirm_revert: bool = false
var _confirm_art: bool = false
var _revert_timer: float = 0.0

# Staged (pending) display & art style values — applied only on explicit Confirm/Apply
var _pend_window_mode: String = "windowed"
var _pend_res_idx: int = 1
var _pend_art_style: String = "v2"

var _panel: Panel
var _title_lbl: Label
var _row_labels: Array[Label] = []
var _val_labels: Array[Label] = []
var _footer_lbl: Label
var _confirm_panel: Panel
var _confirm_lbl: Label

const ROW_KEYS: Array[String] = [
	"window_mode",
	"resolution",
	"apply_display",
	"scaling",
	"filter",
	"vsync",
	"music_vol",
	"sfx_vol",
	"quality",
	"ambient",
	"weather",
	"day_night",
	"flashes",
	"art_style",
	"battle_animation",
	"attack_timing",
	"debug_options",
	"invincible",
	"damage",
	"infinite_en",
	"reset",
	"back",
]
var _row_keys: Array[String] = ROW_KEYS.duplicate()
const VISIBLE_ROWS := 9
const REVERT_SECONDS := 15.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.04, 0.12, 0.76)
	add_child(dim)

	_panel = Panel.new()
	_panel.position = Vector2(38, 12)
	_panel.size = Vector2(308, 192)
	_panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style())
	add_child(_panel)

	_title_lbl = UiTheme.make_label("SETTINGS", 8, UiTheme.COL_GOLD)
	_title_lbl.position = Vector2(12, 8)
	_title_lbl.size = Vector2(284, 14)
	_panel.add_child(_title_lbl)

	var sep := ColorRect.new()
	sep.position = Vector2(10, 23)
	sep.size = Vector2(288, 1)
	sep.color = Color("#8fb0f0", 0.55)
	_panel.add_child(sep)

	for i in range(VISIBLE_ROWS):
		var rl := UiTheme.make_label("", 8, UiTheme.COL_TEXT)
		rl.position = Vector2(12, 28 + i * 15)
		rl.size = Vector2(150, 14)
		_panel.add_child(rl)
		_row_labels.append(rl)

		var vl := UiTheme.make_label("", 8, UiTheme.COL_GOLD)
		vl.position = Vector2(162, 28 + i * 15)
		vl.size = Vector2(134, 14)
		vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_panel.add_child(vl)
		_val_labels.append(vl)

	_footer_lbl = UiTheme.make_label("Left/Right: pick  Z: apply  X/Esc: back", 8, UiTheme.COL_MUTED)
	_footer_lbl.position = Vector2(12, 171)
	_footer_lbl.size = Vector2(284, 14)
	_panel.add_child(_footer_lbl)

	# Safe display-change Keep / Revert & Art Style confirmation modal
	_confirm_panel = Panel.new()
	_confirm_panel.position = Vector2(64, 72)
	_confirm_panel.size = Vector2(256, 70)
	_confirm_panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style())
	_confirm_panel.visible = false
	add_child(_confirm_panel)

	_confirm_lbl = UiTheme.make_label("", 8, UiTheme.COL_GOLD)
	_confirm_lbl.position = Vector2(10, 10)
	_confirm_lbl.size = Vector2(236, 50)
	_confirm_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_panel.add_child(_confirm_lbl)


func _sync_pending_from_manager() -> void:
	_pend_window_mode = SettingsManager.window_mode
	_pend_res_idx = SettingsManager.resolution_index
	_pend_art_style = SettingsManager.art_style


func open_settings(in_game := false) -> void:
	_row_keys = ROW_KEYS.duplicate()
	if in_game:
		_row_keys.insert(_row_keys.find("back"), "return_title")
	active = true
	visible = true
	_sel = 0
	_confirm_revert = false
	_confirm_art = false
	_confirm_panel.visible = false
	_sync_pending_from_manager()
	AudioManager.play_sfx("confirm")
	_refresh()


func close_settings() -> void:
	if _confirm_revert:
		_do_revert()
	_confirm_art = false
	_sync_pending_from_manager() # discard unapplied staged display/art changes
	SettingsManager.save_settings()
	active = false
	visible = false
	closed.emit()


func has_pending_display() -> bool:
	return _pend_window_mode != SettingsManager.window_mode or _pend_res_idx != SettingsManager.resolution_index


func has_pending_art() -> bool:
	return _pend_art_style != SettingsManager.art_style


func is_confirm_revert_open() -> bool:
	return _confirm_revert


func is_art_confirm_open() -> bool:
	return _confirm_art


func get_revert_timer() -> float:
	return _revert_timer


func _row_name(key: String) -> String:
	match key:
		"window_mode": return "Window Mode"
		"resolution": return "Window Size"
		"apply_display": return "Apply Display"
		"scaling": return "Scaling"
		"filter": return "Pixel Filter"
		"vsync": return "VSync"
		"music_vol": return "Music Volume"
		"sfx_vol": return "Sound Volume"
		"quality": return "Graphics FX"
		"ambient": return "Ambient effects"
		"weather": return "Weather"
		"day_night": return "Day/Night"
		"flashes": return "Lightning flashes"
		"art_style": return "Art Style"
		"battle_animation": return "Battle Animations"
		"attack_timing": return "Attack timing"
		"debug_options": return "Debug options"
		"invincible": return "Invincible"
		"damage": return "Damage multiplier"
		"infinite_en": return "Infinite MP / EN"
		"reset": return "Reset Defaults"
		"return_title": return "Return to Main Menu"
		"back": return "Back"
	return key


func _mode_label(wm: String) -> String:
	match wm:
		"borderless": return "Borderless"
		"fullscreen": return "Fullscreen"
		_: return "Windowed"


func _res_label(idx: int) -> String:
	var r := SettingsManager.RESOLUTIONS[clampi(idx, 0, SettingsManager.RESOLUTIONS.size() - 1)]
	return "%dx%d" % [r.x, r.y]


func _row_value(key: String) -> String:
	match key:
		"window_mode":
			var star := "*" if _pend_window_mode != SettingsManager.window_mode else ""
			return "< %s >%s" % [_mode_label(_pend_window_mode), star]
		"resolution":
			if _pend_window_mode != "windowed":
				return "(Auto)"
			var star := "*" if _pend_res_idx != SettingsManager.resolution_index else ""
			return "< %s >%s" % [_res_label(_pend_res_idx), star]
		"apply_display":
			return "[Apply*]" if has_pending_display() else "[Applied]"
		"scaling":
			return "< Integer >" if SettingsManager.scaling_mode == "integer" else "< Fit >"
		"filter":
			return "< Sharp >" if SettingsManager.pixel_filter == "sharp" else "< Smooth >"
		"vsync":
			return "< On >" if SettingsManager.vsync else "< Off >"
		"music_vol":
			return "< %d%% >" % SettingsManager.music_volume
		"sfx_vol":
			return "< %d%% >" % SettingsManager.sfx_volume
		"quality":
			return "< High >" if SettingsManager.graphics_quality == "high" else "< Low >"
		"ambient":
			return "< On >" if SettingsManager.ambient_effects else "< Off >"
		"weather":
			return "< On >" if SettingsManager.weather_effects else "< Off >"
		"day_night":
			return "< On >" if SettingsManager.day_night else "< Off >"
		"flashes":
			return "< On >" if SettingsManager.lightning_flashes else "< Off >"
		"art_style":
			var lbl := "Modern Pixel" if _pend_art_style == "v2" else "Classic"
			return "< %s >*" % lbl if has_pending_art() else "< %s >" % lbl
		"battle_animation": return "< %s >" % SettingsManager.battle_animation.capitalize()
		"attack_timing": return {"normal": "< Normal >", "wide": "< Wider window >", "auto": "< Automatic Good >"}.get(SettingsManager.attack_timing, "< Normal >")
		"debug_options": return ""
		"invincible": return ("ON" if GameState.debug_invincible else "OFF") if debug_allowed else "Load a game first"
		"damage": return ("< %dx >" % GameState.debug_damage) if debug_allowed else "Load a game first"
		"infinite_en": return ("ON" if GameState.debug_infinite_en else "OFF") if debug_allowed else "Load a game first"
		"reset", "return_title":
			return "[Confirm]"
		"back":
			return "[Return]"
	return ""


func _refresh() -> void:
	_footer_lbl.text = "All OFF / 1x restores pre-test progress." if _row_keys[_sel] in ["invincible","damage","infinite_en"] else "Left/Right: pick  Z: apply  X/Esc: back"
	if _row_keys[_sel] == "battle_animation":
		_footer_lbl.text = "Left/Right: change and save  X/Esc: back"
	var top := maxi(0, _sel - (VISIBLE_ROWS - 1))
	for i in range(VISIBLE_ROWS):
		var idx := top + i
		if idx >= _row_keys.size():
			_row_labels[i].visible = false
			_val_labels[i].visible = false
			continue
		var key := _row_keys[idx]
		var is_sel := (idx == _sel)
		_row_labels[i].visible = true
		_val_labels[i].visible = true
		_row_labels[i].text = ("> " if is_sel else "  ") + _row_name(key)
		_val_labels[i].text = _row_value(key)
		var rcol := UiTheme.COL_GOLD if is_sel else UiTheme.COL_TEXT
		var vcol := UiTheme.COL_GOLD if is_sel else UiTheme.COL_MUTED
		if key == "resolution" and _pend_window_mode != "windowed":
			vcol = Color("#6f7ea3")
		elif key == "apply_display" and has_pending_display():
			vcol = UiTheme.COL_ACCENT if not is_sel else UiTheme.COL_GOLD
		elif key == "art_style" and has_pending_art():
			vcol = UiTheme.COL_ACCENT if not is_sel else UiTheme.COL_GOLD
		_row_labels[i].add_theme_color_override("font_color", rcol)
		_val_labels[i].add_theme_color_override("font_color", vcol)

	_title_lbl.text = "SETTINGS   [%d/%d]" % [_sel + 1, _row_keys.size()]
	if _confirm_revert:
		_confirm_panel.visible = true
		_confirm_lbl.text = "Keep display settings?\nZ/Enter: Keep   X/Esc: Revert\nAuto-revert in %ds" % maxi(1, int(ceilf(_revert_timer)))
	elif _confirm_art:
		_confirm_panel.visible = true
		var target_lbl := "Modern Pixel" if _pend_art_style == "v2" else "Classic"
		_confirm_lbl.text = "Switch Art Style to\n%s?\nZ/Enter: Confirm  X/Esc: Cancel" % target_lbl
	else:
		_confirm_panel.visible = false


func _apply_pending_display() -> void:
	if not has_pending_display():
		AudioManager.play_sfx("move")
		_refresh()
		return
	SettingsManager.begin_display_confirm_snapshot()
	SettingsManager.window_mode = _pend_window_mode
	SettingsManager.resolution_index = _pend_res_idx
	SettingsManager.apply_all()
	_confirm_revert = true
	_revert_timer = REVERT_SECONDS
	AudioManager.play_sfx("confirm")
	_refresh()


func _adjust_debug(key: String, dir: int) -> void:
	if not debug_allowed: return
	match key:
		"invincible": GameState.set_debug_option(key, not GameState.debug_invincible)
		"infinite_en": GameState.set_debug_option(key, not GameState.debug_infinite_en)
		"damage":
			var values := [1,2,5,10]
			GameState.set_debug_option(key, values[posmod(values.find(GameState.debug_damage)+dir,4)])
	god_mode_changed.emit(GameState.god_mode)
	_refresh()

func _adjust_selected(dir: int) -> void:
	if _row_keys[_sel] in ["invincible","damage","infinite_en"]:
		_adjust_debug(_row_keys[_sel],dir)
		return
	var key := _row_keys[_sel]
	match key:
		"battle_animation":
			var styles := SettingsManager.BATTLE_ANIMATIONS
			SettingsManager.battle_animation = styles[posmod(styles.find(SettingsManager.battle_animation) + dir, styles.size())]
			SettingsManager.save_settings()
		"attack_timing":
			var modes := SettingsManager.ATTACK_TIMING_MODES
			SettingsManager.attack_timing = modes[posmod(modes.find(SettingsManager.attack_timing) + dir, modes.size())]
			SettingsManager.save_settings()
		"window_mode":
			# Stage only — never apply or prompt while scrolling!
			var idx := SettingsManager.WINDOW_MODES.find(_pend_window_mode)
			idx = posmod(idx + dir, SettingsManager.WINDOW_MODES.size())
			_pend_window_mode = SettingsManager.WINDOW_MODES[idx]
		"resolution":
			if _pend_window_mode != "windowed":
				AudioManager.play_sfx("cancel")
				return
			# Stage only — never apply or prompt while scrolling!
			_pend_res_idx = posmod(_pend_res_idx + dir, SettingsManager.RESOLUTIONS.size())
		"scaling":
			SettingsManager.scaling_mode = "fit" if SettingsManager.scaling_mode == "integer" else "integer"
			SettingsManager.apply_all()
			SettingsManager.save_settings()
		"filter":
			SettingsManager.pixel_filter = "smooth" if SettingsManager.pixel_filter == "sharp" else "sharp"
			SettingsManager.apply_all()
			SettingsManager.save_settings()
		"vsync":
			SettingsManager.vsync = not SettingsManager.vsync
			SettingsManager.apply_all()
			SettingsManager.save_settings()
		"music_vol":
			SettingsManager.music_volume = clampi(SettingsManager.music_volume + dir * 10, 0, 100)
			SettingsManager.apply_audio()
			SettingsManager.save_settings()
		"sfx_vol":
			SettingsManager.sfx_volume = clampi(SettingsManager.sfx_volume + dir * 10, 0, 100)
			SettingsManager.apply_audio()
			SettingsManager.save_settings()
		"quality":
			SettingsManager.graphics_quality = "low" if SettingsManager.graphics_quality == "high" else "high"
			SettingsManager.apply_all()
			SettingsManager.save_settings()
		"ambient":
			SettingsManager.ambient_effects = not SettingsManager.ambient_effects
			SettingsManager.save_settings()
			SettingsManager.settings_changed.emit()
		"weather", "day_night", "flashes":
			var prop: String = {"weather": "weather_effects", "day_night": "day_night", "flashes": "lightning_flashes"}[key]
			SettingsManager.set(prop, not bool(SettingsManager.get(prop)))
			SettingsManager.save_settings()
			SettingsManager.settings_changed.emit()
		"art_style":
			# Stage only — requires explicit Confirm modal so Classic cannot be hit by accident!
			_pend_art_style = "classic" if _pend_art_style == "v2" else "v2"
		_:
			return
	AudioManager.play_sfx("move")
	_refresh()


func _do_revert() -> void:
	_confirm_revert = false
	_revert_timer = 0.0
	SettingsManager.revert_display_snapshot()
	_sync_pending_from_manager()
	AudioManager.play_sfx("cancel")
	_refresh()


func _do_keep() -> void:
	_confirm_revert = false
	_revert_timer = 0.0
	SettingsManager.confirm_display_snapshot()
	_sync_pending_from_manager()
	AudioManager.play_sfx("confirm")
	_refresh()


func _do_confirm_art() -> void:
	_confirm_art = false
	SettingsManager.art_style = _pend_art_style
	SettingsManager.apply_all()
	SettingsManager.save_settings()
	AudioManager.play_sfx("confirm")
	_refresh()


func _do_cancel_art() -> void:
	_confirm_art = false
	_pend_art_style = SettingsManager.art_style
	AudioManager.play_sfx("cancel")
	_refresh()


func _process(delta: float) -> void:
	if not active or not _confirm_revert:
		return
	_revert_timer -= delta
	if _revert_timer <= 0.0:
		_do_revert()
	else:
		_refresh()


func select_row_by_key(key: String) -> void:
	var idx := _row_keys.find(key)
	if idx >= 0:
		_sel = idx
		_refresh()


func step_adjust(dir: int) -> void:
	if active and not _confirm_revert and not _confirm_art:
		_adjust_selected(dir)


func step_confirm() -> void:
	if not active:
		return
	if _confirm_revert:
		_do_keep()
		return
	if _confirm_art:
		_do_confirm_art()
		return
	var key := _row_keys[_sel]
	match key:
		"window_mode", "resolution", "apply_display":
			_apply_pending_display()
		"art_style":
			if has_pending_art():
				_confirm_art = true
				AudioManager.play_sfx("confirm")
				_refresh()
		"invincible", "damage", "infinite_en":
			_adjust_debug(_row_keys[_sel],1)
		"reset":
			SettingsManager.reset_defaults()
			_sync_pending_from_manager()
			AudioManager.play_sfx("confirm")
			_refresh()
		"return_title":
			AudioManager.play_sfx("confirm")
			request_title.emit()
		"back":
			AudioManager.play_sfx("confirm")
			close_settings()


func step_cancel() -> void:
	if not active:
		return
	if _confirm_revert:
		_do_revert()
	elif _confirm_art:
		_do_cancel_art()
	else:
		AudioManager.play_sfx("cancel")
		close_settings()


func handle_input() -> bool:
	if not active:
		return false
	if _confirm_revert:
		if Input.is_action_just_pressed("confirm"):
			_do_keep()
		elif Input.is_action_just_pressed("cancel") or Input.is_action_just_pressed("menu"):
			_do_revert()
		return true
	if _confirm_art:
		if Input.is_action_just_pressed("confirm"):
			_do_confirm_art()
		elif Input.is_action_just_pressed("cancel") or Input.is_action_just_pressed("menu"):
			_do_cancel_art()
		return true

	if Input.is_action_just_pressed("move_up") and _sel > 0:
		_sel -= 1; AudioManager.play_sfx("move"); _refresh()
	elif Input.is_action_just_pressed("move_down") and _sel + 1 < _row_keys.size():
		_sel += 1; AudioManager.play_sfx("move"); _refresh()
	elif Input.is_action_just_pressed("move_left"):
		_adjust_selected(-1)
	elif Input.is_action_just_pressed("move_right"):
		_adjust_selected(1)
	elif Input.is_action_just_pressed("cancel") or Input.is_action_just_pressed("menu"):
		step_cancel()
	elif Input.is_action_just_pressed("confirm"):
		step_confirm()
	return true
