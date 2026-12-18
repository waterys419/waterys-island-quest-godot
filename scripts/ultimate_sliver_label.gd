extends Control
## Small fixed-height caption; avoids the theme's 23px Label minimum.
var text := "":
	set(next):
		text=next
		queue_redraw()
func _ready() -> void:
	get_viewport().size_changed.connect(queue_redraw)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	clip_contents=true
func _draw() -> void:
	if text.is_empty(): return
	var native := get_window().size.x < 768 or get_window().size.y < 432
	var font := UiTheme.get_pixel_font() if native else preload("res://assets/ui/type/DejaVuSerif-Bold.ttf")
	var points := 8 if native else 9
	draw_string(font,Vector2(0,font.get_ascent(points)),text,HORIZONTAL_ALIGNMENT_LEFT,-1,points,Color("a2cfff") if text.begins_with("+") else Color("ffda85"))
