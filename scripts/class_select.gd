class_name ClassSelect
extends Control
## SNES-faithful 4-class hero picker (MAGE, WARRIOR, ROGUE, PRIEST) with live sprite preview.

signal class_chosen(cls_id: int)
signal cancelled

var _sel: int = 0
var _anim_t: float = 0.0
var _name_labels: Array[Label] = []
var _desc_lbl: Label
var _stats_lbl: Label
var _skills_lbl: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false

	var hdr := Panel.new()
	hdr.position = Vector2(92, 10)
	hdr.size = Vector2(200, 28)
	hdr.add_theme_stylebox_override("panel", UiTheme.make_panel_style())
	add_child(hdr)

	var hdr_lbl := UiTheme.make_label("Choose your hero!", 11, UiTheme.COL_GOLD)
	hdr_lbl.position = Vector2(0, 4)
	hdr_lbl.size = Vector2(200, 20)
	hdr_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_child(hdr_lbl)

	for i in range(4):
		var lbl := UiTheme.make_label("", 9, UiTheme.COL_TEXT)
		lbl.position = Vector2(24 + i * 88, 106)
		lbl.size = Vector2(80, 16)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add_child(lbl)
		_name_labels.append(lbl)

	var info := Panel.new()
	info.position = Vector2(24, 128)
	info.size = Vector2(336, 78)
	info.add_theme_stylebox_override("panel", UiTheme.make_panel_style())
	add_child(info)

	_desc_lbl = UiTheme.make_label("", 10, UiTheme.COL_TEXT)
	_desc_lbl.position = Vector2(12, 8)
	info.add_child(_desc_lbl)

	_stats_lbl = UiTheme.make_label("", 9, UiTheme.COL_GOLD)
	_stats_lbl.position = Vector2(12, 26)
	info.add_child(_stats_lbl)

	_skills_lbl = UiTheme.make_label("", 8, UiTheme.COL_MUTED)
	_skills_lbl.position = Vector2(12, 42)
	info.add_child(_skills_lbl)

	var prompt := UiTheme.make_label("Left/Right: choose   Confirm: pick   Cancel: title", 8, UiTheme.COL_MUTED)
	prompt.position = Vector2(12, 58)
	info.add_child(prompt)

	refresh()


func refresh() -> void:
	for i in range(4):
		var c := DataStore.get_class_data(i)
		var nm := str(c.get("name", ""))
		_name_labels[i].text = ("> " + nm) if i == _sel else nm
		_name_labels[i].add_theme_color_override("font_color", UiTheme.COL_GOLD if i == _sel else UiTheme.COL_TEXT)

	var cur := DataStore.get_class_data(_sel)
	_desc_lbl.text = str(cur.get("desc", ""))
	_stats_lbl.text = "HP %d   EN %d   ATK %d   DEF %d" % [
		int(cur.get("base_hp", 25)), int(cur.get("base_en", 10)),
		int(cur.get("base_atk", 4)), int(cur.get("base_def", 1))
	]
	var sk_names: Array[String] = []
	for sid in cur.get("skills", []):
		sk_names.append(str(DataStore.get_skill(int(sid)).get("name", "")))
	_skills_lbl.text = "Skills: " + ", ".join(sk_names)
	queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	_anim_t += delta
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(0, 0, 384, 216), Color("#111b3b"))
	for i in range(4):
		var cx := 56 + i * 88
		var cy := 62
		if i == _sel:
			draw_rect(Rect2(cx - 12, cy - 4, 40, 44), Color("#2649a6", 0.7))
			draw_rect(Rect2(cx - 12, cy - 4, 40, 44), UiTheme.COL_GOLD, false, 1.5)
		var c := DataStore.get_class_data(i)
		var role := str(c.get("key", "mage"))
		var dir := 0
		var step := 0
		if i == _sel:
			var cycle := int(_anim_t * 1.2) % 4
			dir = [0, 2, 0, 3][cycle]
			step = int(_anim_t * 6.0) % 2
		var frame_info := AssetStore.get_character_frame(role, dir, step)
		var tex: Texture2D = frame_info["tex"]
		draw_texture_rect(tex, Rect2(cx, cy, 16, 32), false)


func handle_input() -> void:
	if not visible:
		return
	if Input.is_action_just_pressed("move_left") and _sel > 0:
		_sel -= 1
		AudioManager.play_sfx("move")
		refresh()
	elif Input.is_action_just_pressed("move_right") and _sel < 3:
		_sel += 1
		AudioManager.play_sfx("move")
		refresh()
	elif Input.is_action_just_pressed("cancel"):
		AudioManager.play_sfx("cancel")
		cancelled.emit()
	elif Input.is_action_just_pressed("confirm"):
		AudioManager.play_sfx("confirm")
		class_chosen.emit(_sel)
