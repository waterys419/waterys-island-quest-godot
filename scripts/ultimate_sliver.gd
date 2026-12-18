extends Control
## Fixed geometry: no ProgressBar theme/font minimum can enlarge this accent.
var value: float = 0.0:
	set(next):
		value=next
		queue_redraw()
var max_value: float = 100.0:
	set(next):
		max_value=maxf(1.0,next)
		queue_redraw()
var fill_color := Color("#f5d451")
var background_color := Color.TRANSPARENT

func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	clip_contents=true

func fill_rect() -> Rect2:
	return Rect2(Vector2.ZERO,Vector2(size.x*clampf(value/max_value,0.0,1.0),size.y))

func _draw() -> void:
	if background_color.a>0.0:draw_rect(Rect2(Vector2.ZERO,size),background_color)
	draw_rect(fill_rect(),fill_color)
