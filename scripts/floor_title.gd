extends RefCounted
## One visit to a map. The entry banner and the minimap share its subtitle.
const HOLD := 10.0
const FADE := 0.75
const STRIP_HEIGHT := 36
const PANEL_COLOR := Color(0.04, 0.06, 0.10, 0.92)
const LABEL_WIDTH := 142
const FONT_SIZE := 12

var elapsed := 0.0
var subtitle := ""
var heading := ""
var label := ""
var label_size := FONT_SIZE

func bind(data: Dictionary) -> void:
	subtitle = str(data.get("subtitle", data.name))
	var parts := subtitle.split(" · ", true, 1)
	if data.has("mine_floor"):
		parts = subtitle.split(" - ", true, 1)
		heading = parts[0].replace(" / ", "  F")
	elif data.has("spire_floor"):
		heading = parts[0]
		if heading == "Gearworks":
			heading += "  F%d" % data.spire_floor
	else:
		# The Grotto, both temples and Mossback put the place name first.
		parts.reverse()
		heading = parts[0]
	label = parts[1] if parts.size() > 1 else subtitle
	if width(label) > LABEL_WIDTH:
		label = label.trim_prefix("The ").replace("Rest Sanctuary & ", "Rest · ").replace("Three Gears", "3 Gears")
	label_size = FONT_SIZE if width(label) <= LABEL_WIDTH else 11
	if width(label, label_size) > LABEL_WIDTH:
		label += "…"
		while width(label, label_size) > LABEL_WIDTH:
			label = label.left(-2).strip_edges() + "…"

func width(text: String, size := FONT_SIZE) -> float:
	return ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x

func alpha() -> float:
	return 1.0 - smoothstep(HOLD, HOLD + FADE, elapsed)

func draw_banner(canvas, spire: bool, testing := false) -> void:
	var opacity := alpha()
	if opacity <= 0.0: return
	var rect := Rect2(10,8,412,26) if spire else Rect2(12,40,410,27)
	var bg := Color(0.05,0.07,0.12,0.90) if spire else Color(0.04,0.06,0.10,0.88)
	var ink := Color("#f5e6c4") if spire else Color("#ead9ba")
	var pos := Vector2(18,25) if spire else Vector2(22,59)
	canvas.draw_rect(rect, Color(bg, bg.a * opacity))
	canvas.draw_string(ThemeDB.fallback_font, pos, subtitle, HORIZONTAL_ALIGNMENT_LEFT, 306 if testing else -1, 13 if spire else 16, Color(ink, opacity))

func strip_rect(panel: Rect2) -> Rect2:
	# Raised Spire maps need the space above for era, key and water status.
	var y := panel.end.y if panel.position.y < 100 else panel.position.y - STRIP_HEIGHT
	return Rect2(panel.position.x, y, panel.size.x, STRIP_HEIGHT)

func draw_label(canvas, panel: Rect2) -> void:
	var strip := strip_rect(panel)
	canvas.draw_rect(strip, PANEL_COLOR)
	var seam := strip.position.y if strip.position.y == panel.end.y else strip.end.y - 1
	canvas.draw_rect(Rect2(strip.position.x + 6, seam, LABEL_WIDTH, 1), Color("#655a46"))
	canvas.draw_string(ThemeDB.fallback_font, strip.position + Vector2(6,14), heading, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color("#f2ca79"))
	canvas.draw_string(ThemeDB.fallback_font, strip.position + Vector2(6,30), label, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size, Color("#fff7df"))
