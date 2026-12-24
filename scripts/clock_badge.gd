class_name ClockBadge
extends Control
## One native-resolution field panel. The Spire owns its entire HUD.

const MARGIN := 6
const HEIGHT := 23
const DIAL_WIDTH := 30
const TRACK := Color("#607eab")
# Hourglass, sprout, faceted crystal. Rows run from top to bottom.
const GLYPHS := [
	["#######", ".#####.", "..###..", "...#...", "..#.#..", ".#...#.", "#######"],
	[".....##", "....###", "##.###.", "###.#..", ".###...", "...#...", "...#..."],
	["...#...", "..###..", ".##..#.", "##...##", ".#..##.", "..###..", "...#..."],
]

var main: MainController
var era := -1
var dial := false
var _label_map := ""
var _labels: Array[Rect2] = []
var panel := UiTheme.make_panel_style()
var font := UiTheme.get_pixel_font()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	modulate.a = 0
	hide()


func shows_time() -> bool:
	var amb := main.world_view.ambient
	return is_instance_valid(amb) and amb.active and amb.enabled_by_settings() and amb.day_night_on()


func _process(delta: float) -> void:
	var w := main.world_view
	if not w.visible or w.map_data.has("spire_floor") or GameState.map_id == "spire_base":
		modulate.a = 0
		hide()
		return
	era = w.lens.place(GameState.map_id).find(GameState.map_id) if w.lens.available() else -1
	dial = shows_time()
	var walking := main.mode == main.Mode.WORLD and not w.paused and not w.in_battle \
			and not main.dialogue_box.visible and not main.finale_card.visible
	modulate.a = move_toward(modulate.a, 1.0 if walking else 0.0, delta * 10)
	visible = modulate.a > 0 and (era >= 0 or dial)
	if not visible:
		return
	var width := 8
	if era >= 0:
		width += 19 + ceili(font.get_string_size(SpireState.ERA_NAMES[era], HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x)
	if dial:
		width += DIAL_WIDTH
	size = Vector2(width, HEIGHT)
	var view := get_viewport_rect().size
	var window := get_window().size if DisplayServer.get_name() != "headless" else Vector2i(view)
	position = corner(view, window)
	if position.x < MARGIN:
		hide()
		return
	if GameState.map_id in ["ow_present", "ow_past", "ow_future"] and w._use_v2_world():
		_avoid_labels(w)
	# The cave subtitle ends at x=422 and the map label moves with the minimap.
	var cave_blocked := w.map_data.has("cave_floor") and (position.x <= 422 or get_rect().end.y >= w.floor_title.strip_rect(w.minimap_panel()).position.y)
	if cave_blocked or get_rect().end.y > view.y - MARGIN:
		hide()
		return
	queue_redraw()


func corner(view: Vector2, window: Vector2i) -> Vector2:
	# Below native size, integer stretch clips the top and right of the framebuffer.
	return Vector2(minf(view.x, window.x) - MARGIN - size.x, maxf(0, view.y - window.y) + MARGIN)


func _avoid_labels(w: WorldView) -> void:
	# Stay on the right edge. Skip any scrolling landmark captions, in any pad order.
	if _label_map != GameState.map_id:
		_label_map = GameState.map_id
		_labels.clear()
		for pad in w.map_data.get("pads", []):
			_labels.append(w.overworld_label_rect(pad))
		_labels.sort_custom(func(a, b): return a.position.y < b.position.y)
	for label in _labels:
		var rect := label
		rect.position -= w.cam_offset * 2
		if get_rect().grow(3).intersects(rect):
			position.y = ceilf(rect.end.y) + 3


func lens_charge() -> float:
	var lens := main.world_view.lens
	return 1.0 - lens.cooldown / lens.RECHARGE


func _draw() -> void:
	draw_style_box(panel, Rect2(Vector2.ZERO, size))
	if era >= 0:
		var color: Color = main.world_view.lens.COLORS[era]
		var center := Vector2(12, 11)
		var charge := lens_charge()
		for i in 48:
			var point := center + (Vector2.from_angle(TAU * i / 48 - PI / 2) * 7).round()
			draw_rect(Rect2(point, Vector2.ONE), color if i < charge * 48 else TRACK)
		_glyph(center, GLYPHS[era], color)
		draw_string(font, Vector2(23, 15), SpireState.ERA_NAMES[era], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, color)
	if dial:
		if era >= 0:
			draw_rect(Rect2(size.x - DIAL_WIDTH - 3, 6, 1, 11), TRACK)
		_draw_dial(Vector2(size.x - 18, 15), main.world_view.ambient.clock())


func _glyph(center: Vector2, rows: Array, color: Color) -> void:
	for y in rows.size():
		for x in rows[y].length():
			if rows[y][x] == "#":
				draw_rect(Rect2(center + Vector2(x - 3, y - 3), Vector2.ONE), color)


func _draw_dial(origin: Vector2, minutes: float) -> void:
	# Sunrise to sunset, then sunset to sunrise. The lit trail marks elapsed time.
	var moon := minutes >= 1080 or minutes < 360
	var progress := fposmod((minutes - 360) / 720, 1.0)
	var color := Color("#d5edff") if moon else Color("#ffda63")
	var body := origin
	for i in 33:
		var point := origin + (Vector2.from_angle(PI + PI * i / 32) * 8).round()
		if i <= roundi(progress * 32):
			body = point
		draw_rect(Rect2(point, Vector2.ONE), color if i <= progress * 32 else TRACK)
	draw_rect(Rect2(body - Vector2(3, 3), Vector2(7, 7)), Color("#142e5e"))
	if moon:
		_glyph(body, ["..###..", ".##....", "###....", "###....", "####..#", ".#####.", "..###.."], color)
	else:
		_glyph(body, ["...#...", ".#...#.", "..###..", "#.###.#", "..###..", ".#...#.", "...#..."], color)
