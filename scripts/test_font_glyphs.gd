extends Node
## Every character the pixel-font UI can show must exist in that font (Waterys, Dec 17). A missing glyph (the
## long dash in battle hints, the Travel title and the victory card) falls back to an OS font and looks out of
## place. Static: every string literal in these UI scripts. Live: the real Travel title and victory card lines.

const SCRIPTS := ["res://scripts/battle_view.gd", "res://scripts/travel_menu.gd", "res://scripts/level_victory_card.gd",
	"res://scripts/start_menu.gd", "res://scripts/party_status.gd", "res://scripts/class_select.gd"]
var count := 0
var fails := 0
var font: Font

func check(ok: bool, label: String) -> void:
	count += 1
	if not ok:
		fails += 1
		push_error("GLYPH_FAIL " + label)

func missing(text: String) -> String:
	var out := ""
	for i in text.length():
		var c := text.unicode_at(i)
		if c >= 32 and not font.has_char(c) and not out.contains(text[i]): out += text[i]
	return out

## String literals outside comments, escapes resolved enough for glyph checks.
func literals(source: String) -> Array:
	var found: Array = []
	for line in source.split("\n"):
		var quote := ""
		var cur := ""
		var i := 0
		while i < line.length():
			var ch := line[i]
			if quote.is_empty():
				if ch == "#": break
				if ch == "\"" or ch == "'":
					quote = ch
					cur = ""
			elif ch == "\\":
				i += 1
			elif ch == quote:
				found.append(cur)
				quote = ""
			else:
				cur += ch
			i += 1
	return found

func _ready() -> void:
	call_deferred("run")

func run() -> void:
	AudioManager._headless = true
	font = UiTheme.get_pixel_font()
	check(font != null and font.has_char(0x2d) and font.has_char(0x41), "pixel font loads")
	for path in SCRIPTS:
		var bad: Array = []
		for s in literals(FileAccess.get_file_as_string(path)):
			if not missing(s).is_empty(): bad.append(s)
		check(bad.is_empty(), "%s literals all in the pixel font %s" % [path.get_file(), str(bad)])

	var travel := TravelMenu.new()
	add_child(travel)
	await get_tree().process_frame
	var labels := travel.find_children("*", "Label", true, false)
	check(not labels.is_empty(), "travel menu built")
	for l in labels:
		check(missing(l.text).is_empty(), "travel label '%s' in the pixel font" % l.text)
	travel.queue_free()

	GameState.new_game(0, false)
	GameState.join_waterys()
	var card = preload("res://scripts/level_victory_card.gd").new()
	add_child(card)
	var party: Array = GameState.active_party_ids()
	card.configure(10, 5, {}, party, [party[0]], [])
	var down := false
	for page in card.pages:
		check(missing(page.title).is_empty(), "victory page title in the pixel font")
		for row in page.rows:
			for field in ["name", "xp", "level", "stats", "text"]:
				if not row.has(field): continue
				var value := str(row[field])
				check(missing(value).is_empty(), "victory field '%s' in the pixel font" % value)
			if row.get("xp", "") == "Down - no EXP": down = true
	check(down and party.size() >= 2, "a fallen member shows on the victory card")
	print("FONT_GLYPHS checks=", count, " failures=", fails)
	get_tree().quit(int(fails > 0))
