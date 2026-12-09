class_name DialogueBox
extends Control
## Classic SNES dialogue box with gold speaker tag, typewriter reveal, and scene chaining.

signal finished(action_tag: String)

var _panel: Panel
var _speaker_lbl: Label
var _body_lbl: Label
var _next_lbl: Label

var _boxes: Array = []
var _box_idx: int = 0
var _full_text: String = ""
var _shown_chars: float = 0.0
var _action_tag: String = ""
var _blink_t: float = 0.0
var active: bool = false

const CHARS_PER_SEC := 72.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

	_panel = Panel.new()
	_panel.position = Vector2(28, 144)
	_panel.size = Vector2(328, 64)
	_panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style())
	add_child(_panel)

	_speaker_lbl = UiTheme.make_label("", 8, UiTheme.COL_GOLD)
	_speaker_lbl.position = Vector2(10, 6)
	_speaker_lbl.size = Vector2(290, 13)
	_panel.add_child(_speaker_lbl)

	_body_lbl = UiTheme.make_label("", 8, UiTheme.COL_TEXT)
	_body_lbl.position = Vector2(12, 20)
	_body_lbl.size = Vector2(300, 38)
	_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_panel.add_child(_body_lbl)

	_next_lbl = UiTheme.make_label("v", 8, UiTheme.COL_GOLD)
	_next_lbl.position = Vector2(312, 48)
	_panel.add_child(_next_lbl)


func start_scenes(scene_ids: Array, action_tag: String = "") -> void:
	_boxes.clear()
	for sid in scene_ids:
		for box in DataStore.get_scene(str(sid)):
			_boxes.append(box)
	if _boxes.is_empty():
		finished.emit(action_tag)
		return
	_begin(action_tag)


func start_dynamic(speaker: String, lines: Array, action_tag: String = "") -> void:
	_boxes = [{"speaker": speaker, "lines": lines}]
	_begin(action_tag)


func _begin(action_tag: String) -> void:
	var fitted: Array = []
	for box in _boxes:
		var lines := UiTheme.wrap_display_lines(box.get("lines", []), 300.0)
		for start in range(0, maxi(1, lines.size()), 3):
			var page: Dictionary = box.duplicate()
			page["lines"] = lines.slice(start, start + 3)
			fitted.append(page)
	_boxes = fitted
	_action_tag = action_tag
	_box_idx = 0
	active = true
	visible = true
	_load_current_box()


func _load_current_box() -> void:
	var box: Dictionary = _boxes[_box_idx]
	var speaker := str(box.get("speaker", ""))
	if not GameState.custom_hero_name.is_empty() and speaker in ["You", "MAGE", "WARRIOR", "ROGUE", "PRIEST"]:
		speaker = GameState.hero_name()
	var spk := speaker.to_upper()
	_speaker_lbl.text = spk
	var lines: Array = box.get("lines", [])
	var joined := ""
	for i in range(lines.size()):
		if i > 0:
			joined += "\n"
		joined += str(lines[i])
	_full_text = joined
	_shown_chars = 0.0
	_body_lbl.text = ""
	_next_lbl.visible = false


func _process(delta: float) -> void:
	if not active:
		return
	_blink_t += delta
	if _shown_chars < float(_full_text.length()):
		_shown_chars = minf(float(_full_text.length()), _shown_chars + CHARS_PER_SEC * delta)
		_body_lbl.text = _full_text.substr(0, int(_shown_chars))
		_next_lbl.visible = false
	else:
		_body_lbl.text = _full_text
		_next_lbl.visible = fmod(_blink_t, 0.7) < 0.45


func advance() -> void:
	if not active:
		return
	if _shown_chars < float(_full_text.length()):
		_shown_chars = float(_full_text.length())
		_body_lbl.text = _full_text
		return
	AudioManager.play_sfx("confirm")
	_box_idx += 1
	if _box_idx >= _boxes.size():
		active = false
		visible = false
		var tag := _action_tag
		_action_tag = ""
		finished.emit(tag)
	else:
		_load_current_box()


func handle_input() -> bool:
	if not active:
		return false
	if Input.is_action_just_pressed("confirm") or Input.is_action_just_pressed("cancel"):
		advance()
	return true
