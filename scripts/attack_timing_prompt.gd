extends Control
## Presentation only: never samples RNG or resolves combat.
const Art = preload("res://scripts/qte_art.gd")
var timing: RefCounted
var flash_grade := ""
var flash_left := 0.0
var critical_left := 0.0

func _ready() -> void:
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2(145, 4)
	size = Vector2(94, 106)
	InputPrompts.changed.connect(queue_redraw)

func button_glyph() -> String:
	return InputPrompts.qte_glyph(timing.button if timing != null else 0)

func result_word() -> String:
	return timing.result if timing != null and (timing.used or timing.gap_left > 0 or timing.finished) else ""

func show_grade(grade: String) -> void:
	flash_grade=grade;flash_left=0.30;queue_redraw()

func show_critical() -> void:
	critical_left=0.38;show();queue_redraw()

func _process(delta: float) -> void:
	flash_left=maxf(0.0,flash_left-delta)
	if critical_left>0.0:
		critical_left=maxf(0.0,critical_left-delta)
		if critical_left==0.0 and (timing==null or timing.finished): hide()
	if visible: queue_redraw()

func art_layers() -> Array[Dictionary]:
	var layers: Array[Dictionary]=[]
	var center:=Vector2(47,43)
	if critical_left>0.0:
		layers.append({"key":"flash_crit","tex":Art.texture("flash_crit",256),"rect":Rect2(center-Vector2(45,45),Vector2(90,90)),"alpha":minf(1.0,critical_left/0.18)})
		return layers
	if timing==null: return layers
	var glyph:=button_glyph()
	var width:=8.0 if glyph in ["Square","Triangle"] else UiTheme.get_pixel_font().get_string_size(glyph,HORIZONTAL_ALIGNMENT_LEFT,-1,8).x
	var inner:=maxf(14.0,width*0.5+4.0)
	var radius:=lerpf(inner+20.0,inner,clampf(timing.elapsed/timing.IMPACT,0.0,1.0))
	if timing.gap_left<=0:
		for key in ["ring_target","ring_outer"]:
			layers.append({"key":key,"tex":Art.texture(key),"rect":Art.ring_rect(key,center,inner if key=="ring_target" else radius),"alpha":1.0})
	if flash_left>0.0:
		var key: String="flash_"+flash_grade.to_lower()
		layers.append({"key":key,"tex":Art.texture(key),"rect":Rect2(center-Vector2(34,34),Vector2(68,68)),"alpha":minf(1.0,flash_left/0.15)})
	var key:=Art.glyph_key(timing.button,InputPrompts.last_pad,InputPrompts.pad_name,InputPrompts.pad_guid,glyph)
	layers.append({"key":key,"tex":Art.texture(key),"rect":Rect2(center-Vector2(16,16),Vector2(32,32)),"alpha":1.0})
	return layers

func _draw() -> void:
	if timing != null and timing.paused and not timing.finished:
		var panel := Rect2(-position + Vector2(54, 79), Vector2(276, 58))
		draw_rect(Rect2(-position, Vector2(384, 216)), Color(0, 0, 0, 0.56))
		draw_rect(panel, Color("#101c2b"))
		draw_rect(panel, UiTheme.COL_GOLD, false, 1)
		var face := UiTheme.get_pixel_font()
		draw_string(face, panel.position + Vector2(0, 23), "Paused", HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 14, UiTheme.COL_GOLD)
		draw_string(face, panel.position + Vector2(0, 43), "Focus the window to continue", HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 10, UiTheme.COL_TEXT)
		return
	if timing==null and critical_left<=0.0: return
	var layers:=art_layers()
	for layer in layers:
		if layer.tex!=null: draw_texture_rect(layer.tex,layer.rect,false,Color(1,1,1,layer.alpha))
	if critical_left>0.0:
		if Art.texture("flash_crit",256)==null: draw_arc(Vector2(47,43),30,0,TAU,48,UiTheme.COL_GOLD,3,true)
		return
	var font:=UiTheme.get_pixel_font()
	var glyph:=button_glyph()
	var width:=8.0 if glyph in ["Square","Triangle"] else font.get_string_size(glyph,HORIZONTAL_ALIGNMENT_LEFT,-1,8).x
	var center:=Vector2(47,43)
	var inner:=maxf(14.0,width*0.5+4.0)
	var radius:=lerpf(inner+20.0,inner,clampf(timing.elapsed/timing.IMPACT,0.0,1.0))
	if timing.gap_left<=0:
		if Art.texture("ring_target")==null: draw_arc(center,inner,0,TAU,64,UiTheme.COL_TEXT,2,true)
		if Art.texture("ring_outer")==null: draw_arc(center,radius,0,TAU,96,UiTheme.COL_GOLD,2,true)
	if timing.ultimate:
		draw_arc(center,inner+3,0,TAU,64,UiTheme.COL_GOLD,1,true)
		for i in range(timing.count):
			draw_circle(Vector2(47+(i-(timing.count-1)/2.0)*11,82),3,UiTheme.COL_GOLD if i<timing.results.size() else Color("#66758c"))
	var key:=Art.glyph_key(timing.button,InputPrompts.last_pad,InputPrompts.pad_name,InputPrompts.pad_guid,glyph)
	if Art.texture(key)==null:
		if glyph=="Square": draw_rect(Rect2(center-Vector2(4,4),Vector2(8,8)),UiTheme.COL_TEXT,false,1)
		elif glyph=="Triangle": draw_polyline(PackedVector2Array([center+Vector2(0,-5),center+Vector2(5,4),center+Vector2(-5,4),center+Vector2(0,-5)]),UiTheme.COL_TEXT,1)
		else: draw_string(font,Vector2(center.x-width*0.5,center.y+4),glyph,HORIZONTAL_ALIGNMENT_LEFT,-1,8,UiTheme.COL_TEXT)
	if flash_left>0.0 and Art.texture("flash_"+flash_grade.to_lower())==null:
		draw_arc(center,inner+6,0,TAU,48,Color("#a5adc0") if flash_grade=="Miss" else UiTheme.COL_GOLD,2,true)
	var result:=result_word()
	if not result.is_empty():
		var result_width:=font.get_string_size(result,HORIZONTAL_ALIGNMENT_LEFT,-1,8).x
		draw_string(font,Vector2(center.x-result_width*0.5,99),result,HORIZONTAL_ALIGNMENT_LEFT,-1,8,UiTheme.COL_GOLD)
