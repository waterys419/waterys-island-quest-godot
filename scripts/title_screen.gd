class_name TitleScreen
extends Control
## Approved title-only crops. Time choice is session-local and never enters saves.
signal new_game_requested
signal continue_requested
signal settings_requested
signal debug_room_requested
const VISIBLE_ROWS := 3 # the painted menu holds three rows; a fourth option scrolls
const CONFIG=preload("res://scripts/title_time.gd")
var _sel:=0
var _top:=0
var _opts:Array[String]=[]
var _menu_box:Panel
var _opt_labels:Array[Label]=[]
var _preview_button:Button
var _preview_focus:=false
var variant:="day"
var background:Texture2D
var background_rect := Rect2()
var _title_scaling := false
var _previous_aspect: Window.ContentScaleAspect
var _previous_stretch: Window.ContentScaleStretch
const CANVAS := Vector2(384,216)
var _ambient := preload("res://scripts/title_ambient.gd").new()
func _ready()->void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(_ambient)
	_menu_box=Panel.new();add_child(_menu_box)
	var style:=StyleBoxFlat.new();style.bg_color=Color("102c34");style.border_color=Color("bfa772");style.set_border_width_all(1);style.set_corner_radius_all(4)
	_menu_box.add_theme_stylebox_override("panel",style)
	_menu_box.draw.connect(_draw_scroll_marks)
	for i in range(VISIBLE_ROWS):
		var lbl:=UiTheme.make_label("",8,UiTheme.COL_TEXT);lbl.position=Vector2(8,6+i*17);lbl.size=Vector2(87,14);lbl.mouse_filter=Control.MOUSE_FILTER_IGNORE
		_menu_box.add_child(lbl);_opt_labels.append(lbl)
	_preview_button=Button.new();_preview_button.position=Vector2(332,4);_preview_button.size=Vector2(48,14);_preview_button.focus_mode=Control.FOCUS_NONE
	_preview_button.add_theme_font_override("font",UiTheme.get_pixel_font());_preview_button.add_theme_font_size_override("font_size",8)
	var button_style:=style.duplicate();button_style.content_margin_top=1;button_style.content_margin_bottom=1;button_style.content_margin_left=2;button_style.content_margin_right=2
	for state in ["normal","hover","pressed"]:_preview_button.add_theme_stylebox_override(state,button_style)
	_preview_button.pressed.connect(toggle_preview);add_child(_preview_button)
	visibility_changed.connect(_on_visibility_changed)
	get_viewport().size_changed.connect(_layout_title)
	SettingsManager.settings_changed.connect(_on_display_settings)
	_set_title_scaling(is_visible_in_tree())
	choose_clock();refresh()
func _on_visibility_changed()->void:
	_set_title_scaling(is_visible_in_tree())
	if is_visible_in_tree() and is_instance_valid(_preview_button):choose_clock()

func _exit_tree() -> void:
	_set_title_scaling(false)

func _set_title_scaling(enabled: bool) -> void:
	if enabled == _title_scaling: return
	var window := get_window()
	_title_scaling = enabled
	if enabled:
		_previous_aspect = window.content_scale_aspect
		_previous_stretch = window.content_scale_stretch
		window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
		window.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_FRACTIONAL
	else:
		window.content_scale_aspect = _previous_aspect
		window.content_scale_stretch = _previous_stretch

func _on_display_settings() -> void:
	if not _title_scaling: return
	# Settings can change the saved gameplay mode while the title is showing.
	_previous_stretch = Window.CONTENT_SCALE_STRETCH_INTEGER if SettingsManager.scaling_mode == "integer" else Window.CONTENT_SCALE_STRETCH_FRACTIONAL
	get_window().content_scale_stretch = Window.CONTENT_SCALE_STRETCH_FRACTIONAL
	_layout_title()

func choose_clock(hour:int=-1)->void:
	_preview_focus=false
	set_variant(CONFIG.variant_for_hour(int(Time.get_datetime_dict_from_system().hour) if hour<0 else hour))
func set_variant(value:String)->void:
	variant=value
	_ambient.use_day(variant == "day")
	background=load(CONFIG.data[variant].texture)
	_layout_title()
	_preview_button.text="Dark" if variant=="day" else "Light"
	_preview_button.tooltip_text="Preview "+("night" if variant=="day" else "day")+" title. Automatic on next title entry."
	queue_redraw()
func _layout_title() -> void:
	if not _title_scaling or background == null: return
	var frame := get_viewport().get_visible_rect().size / 2.0
	var source := background.get_size()
	# Frame the day logo above the dog's paws. The narrower night painting
	# needs side bleed to retain both the lettering and the sleeping dog's face.
	var night := variant == "night"
	var bleed := 112.0 if night else 0.0
	var area := Vector2(source.x + bleed, source.y)
	var cover := maxf(frame.x / area.x, frame.y / area.y)
	var scaled := source * cover
	var left := clampf((frame.x-scaled.x)*0.5, -cover*8, cover*40 if night else 0.0)
	var top := maxf((frame.y-scaled.y)*(0.88 if night else 0.52), -cover*(75 if night else 44))
	var origin := Vector2(left,top)
	background_rect = Rect2(origin,scaled)
	# Round-three effects are authored against the original contained artwork.
	var reference := (source * minf(CANVAS.x/source.x,CANVAS.y/source.y)).floor()
	var ratio := scaled.y/reference.y
	_ambient.scale = Vector2.ONE*ratio
	_ambient.position = origin - (CANVAS-reference)*0.5*ratio
	# Keep the painted mock menu covered by the actual three live commands.
	var r: Array = CONFIG.data[variant].menu_rect
	var ink := Rect2(56,306,181,136) if night else Rect2(22,440,263,206)
	var painted := Rect2(origin+ink.position*cover,ink.size*cover).intersection(Rect2(Vector2.ZERO,frame))
	var box_size := Vector2(r[2],r[3]).max(painted.size.ceil()+Vector2(2,2))
	_menu_box.size = box_size
	_menu_box.position = (painted.get_center()-box_size/2).round().clamp(Vector2.ZERO,frame-box_size)
	for i in range(_opt_labels.size()):
		_opt_labels[i].position = Vector2(8,6+17*i)+((box_size-Vector2(r[2],r[3]))/2).floor()
	_preview_button.position = Vector2(frame.x-52,4)
	queue_redraw()

func toggle_preview()->void:
	set_variant("night" if variant=="day" else "day")
func refresh()->void:
	_opts=["NEW GAME"]
	if GameState.has_any_save():_opts.append("CONTINUE")
	_opts.append("SETTINGS");_opts.append("DEBUG ROOM");_sel=clampi(_sel,0,_opts.size()-1);_update_labels()
func _update_labels()->void:
	_top=clampi(_top,maxi(0,_sel-VISIBLE_ROWS+1),mini(_sel,maxi(0,_opts.size()-VISIBLE_ROWS)))
	for row in range(_opt_labels.size()):
		var i:=_top+row
		_opt_labels[row].visible=i<_opts.size()
		if i<_opts.size():
			_opt_labels[row].text=(">" if i==_sel and not _preview_focus else " ")+_opts[i]
			_opt_labels[row].add_theme_color_override("font_color",UiTheme.COL_GOLD if i==_sel and not _preview_focus else UiTheme.COL_TEXT)
	if is_instance_valid(_menu_box):_menu_box.queue_redraw()
	_preview_button.add_theme_color_override("font_color",UiTheme.COL_GOLD if _preview_focus else UiTheme.COL_TEXT)
func visible_options()->Array[String]:
	return _opts.slice(_top,_top+VISIBLE_ROWS)
func _draw_scroll_marks()->void:
	# Small gold arrows on the right edge when rows are hidden above/below (like the other scrolling lists).
	var x:=_menu_box.size.x-8.0
	var col:=UiTheme.COL_GOLD
	if _top>0:
		var y:=_opt_labels[0].position.y+3.0
		_menu_box.draw_colored_polygon(PackedVector2Array([Vector2(x,y+3),Vector2(x+4,y+3),Vector2(x+2,y)]),col)
	if _top+VISIBLE_ROWS<_opts.size():
		var y:=_opt_labels[VISIBLE_ROWS-1].position.y+9.0
		_menu_box.draw_colored_polygon(PackedVector2Array([Vector2(x,y),Vector2(x+4,y),Vector2(x+2,y+3)]),col)
func _draw()->void:
	if background == null: return
	draw_texture_rect(background,background_rect,false)
	# Only the unlettered foliage and outer window trim extend past the crop.
	# Reuse those edges at the exact same scale as the rest of the painting.
	var frame := get_viewport().get_visible_rect().size / 2.0
	for edge in [background_rect.position.x,background_rect.end.x]:
		if edge > 0 and edge < frame.x:
			draw_set_transform(Vector2(2*edge,0),0,Vector2(-1,1))
			draw_texture_rect(background,background_rect,false)
	draw_set_transform(Vector2.ZERO)
func select_option_by_name(opt_name: String) -> void:
	var idx := _opts.find(opt_name)
	if idx >= 0:
		_sel = idx
		_update_labels()
		_activate()


func _activate() -> void:
	AudioManager.play_sfx("confirm")
	var chosen := _opts[_sel]
	match chosen:
		"CONTINUE":
			continue_requested.emit()
		"SETTINGS":
			settings_requested.emit()
		"DEBUG ROOM":
			debug_room_requested.emit()
		_:
			new_game_requested.emit()


func handle_input()->void:
	if not visible:return
	if Input.is_action_just_pressed("move_right"):
		_preview_focus=true;_update_labels()
	elif Input.is_action_just_pressed("move_left") or (_preview_focus and Input.is_action_just_pressed("cancel")):
		_preview_focus=false;_update_labels()
	elif Input.is_action_just_pressed("move_up") and _sel>0:
		_preview_focus=false;_sel-=1;AudioManager.play_sfx("move");_update_labels()
	elif Input.is_action_just_pressed("move_down") and _sel+1<_opts.size():
		_preview_focus=false;_sel+=1;AudioManager.play_sfx("move");_update_labels()
	elif Input.is_action_just_pressed("confirm") or Input.is_action_just_pressed("menu"):
		if _preview_focus:toggle_preview()
		else:_activate()
