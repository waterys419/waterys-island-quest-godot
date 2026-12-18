class_name PortalFx
extends Control
## Short warp effect for the Debug Room: a violet swirl opens over the screen, fades to the portal colour, the warp
## happens at the midpoint (signal `midpoint`), then the swirl closes (`finished`). Draws on the 2x UI layer, ignores input.

signal midpoint
signal finished

const DURATION := 0.9
var t := -1.0
var _mid_sent := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func play() -> void:
	t = 0.0
	_mid_sent = false
	visible = true
	AudioManager.play_sfx("door")
	queue_redraw()


func playing() -> bool:
	return t >= 0.0


func _process(delta: float) -> void:
	if t < 0.0:
		return
	t += delta
	if not _mid_sent and t >= DURATION * 0.5:
		_mid_sent = true
		midpoint.emit()
	if t >= DURATION:
		t = -1.0
		visible = false
		finished.emit()
	queue_redraw()


func _draw() -> void:
	if t < 0.0:
		return
	var k := clampf(t / DURATION, 0.0, 1.0)
	var open := sin(k * PI)                     # 0 -> 1 -> 0
	var c := Vector2(192, 108)
	draw_rect(Rect2(0, 0, 384, 216), Color(0.08, 0.03, 0.16, 0.9 * open))
	var reach := 20.0 + 250.0 * open
	for arm in 4:
		var base := t * 6.5 + arm * TAU / 4.0
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		for i in 48:
			var s := float(i) / 47.0
			var a := base + s * 4.8
			pts.append(c + Vector2(cos(a), sin(a) * 0.62) * reach * (1.0 - s))
			var col := Color(0.72, 0.47, 1.0).lerp(Color(0.42, 0.88, 0.97), s)
			col.a = open * (0.25 + 0.75 * s)
			cols.append(col)
		draw_polyline_colors(pts, cols, 7.0 if open > 0.5 else 3.0)
	for r in [26.0, 18.0, 11.0, 6.0]:
		draw_circle(c, r * (0.4 + 0.6 * open), Color(0.85, 0.8, 1.0, 0.16 * open))
	draw_circle(c, 3.0 + 3.0 * open, Color(1, 1, 1, 0.8 * open))
