extends "res://scripts/ultimate_sliver_label.gd"
## Geometry and text runs are shared with the native-size layout fixture.
const SERIF = preload("res://assets/ui/type/DejaVuSerif-Bold.ttf")
const GOLD := Color("ffda85")
const IVORY := Color("fff3d8")
const MINT := Color("9de4d8")
var banner := false
var selected := false
var disabled := false
var section := ""
var title := ""
var meta := ""
var heading := false
var inventory := false

func set_entry(name_text: String, hint: String, active: bool, dim := false, header := false, category := "", item := false) -> void:
	title = name_text
	meta = hint
	selected = active
	disabled = dim
	heading = header
	inventory = item
	section = category
	text = title if meta.is_empty() else title + " " + meta
	queue_redraw()

func runs(native := get_window().size.x < 768 or get_window().size.y < 432) -> Array:
	# At one device pixel per logical pixel Godot undersamples vector fonts.
	var body: Font = UiTheme.get_pixel_font() if native else ThemeDB.fallback_font
	var display: Font = body if native else SERIF
	var body_size := 8 if native else 9
	var display_size := 8 if native else (9 if heading else 10)
	var ink := Color("9caeb9") if disabled else (GOLD if selected else IVORY)
	var parts := []
	if banner:
		var hint_width := display.get_string_size(meta,HORIZONTAL_ALIGNMENT_LEFT,-1,8).x
		var hint_x := size.x-minf(86,hint_width)-3
		return [[title,display,8,GOLD,3,hint_x-7],[meta,display,8,MINT,hint_x,size.x-hint_x-3]]
	var left := 5 if inventory else (13 if section.is_empty() else 58)
	if not section.is_empty():
		parts.append([section, display, display_size, GOLD, 5])
	ink = IVORY if not section.is_empty() else ink
	parts.append([title, display if heading else body, display_size if heading else body_size, ink, left])
	if not meta.is_empty():
		var width := body.get_string_size(meta, HORIZONTAL_ALIGNMENT_LEFT, -1, body_size).x
		parts.append([meta, body, body_size, Color("a7b6be") if disabled else MINT, size.x - width - 6])
	return parts

func run_rect(part: Array) -> Rect2:
	var extent: Vector2 = part[1].get_string_size(part[0], HORIZONTAL_ALIGNMENT_LEFT, -1, part[2])
	if banner: extent.x=minf(extent.x,part[5])
	elif heading: extent.x=minf(extent.x,size.x-part[4]-3)
	return Rect2(Vector2(part[4], floor((size.y - extent.y) / 2)), extent)

func _draw() -> void:
	if title.is_empty():
		var dy := 1 if text == "^" else -1
		draw_colored_polygon(PackedVector2Array([Vector2(1,6+dy*2),Vector2(5,6-dy*2),Vector2(9,6+dy*2)]), GOLD)
		return
	if not banner:
		_draw_background()
	for part in runs():
		var r := run_rect(part)
		var width:float=part[1].get_string_size(part[0],HORIZONTAL_ALIGNMENT_LEFT,-1,part[2]).x
		draw_set_transform(r.position,0,Vector2(r.size.x/maxf(1,width),1))
		draw_string(part[1],Vector2(0,part[1].get_ascent(part[2])),part[0],HORIZONTAL_ALIGNMENT_LEFT,-1,part[2],part[3])
		draw_set_transform(Vector2.ZERO)

func _draw_background() -> void:
	if not section.is_empty():
		draw_rect(Rect2(Vector2.ZERO,size),Color("102535"))
		draw_rect(Rect2(0,0,52,size.y),Color("244653"))
	elif selected:
		draw_rect(Rect2(Vector2.ZERO,size),Color("286063"))
		draw_rect(Rect2(Vector2.ZERO,size),GOLD,false,1)
		if not inventory: draw_colored_polygon(PackedVector2Array([Vector2(5,3),Vector2(10,6.5),Vector2(5,10)]),GOLD)
	else:
		draw_rect(Rect2(Vector2.ZERO,size),Color("163646") if heading else Color("102b3b"))
		draw_rect(Rect2(Vector2.ZERO,size),Color("305364"),false,1)
	if inventory:
		draw_rect(Rect2(size.x-18,1,17,size.y-2),Color("0b1d2c"))
