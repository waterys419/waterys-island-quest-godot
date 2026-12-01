class_name TitleScreen
extends Control
## Authentic SNES-inspired 16:9 Title screen:
## - Sunset-gold pixel-art "WATERYS ISLAND / QUEST" logo over a starry twilight sky
## - Clean menu options: NEW GAME, CONTINUE (when save exists), SETTINGS
## - No engine/slice/port subtitles anywhere
## - Scenic wildflower meadow with animated Coldmountain dog

signal new_game_requested
signal continue_requested
signal settings_requested

var _sel: int = 0
var _opts: Array[String] = []
var _menu_box: Panel
var _opt_labels: Array[Label] = []
var _dog_x: float = 96.0
var _anim_t: float = 0.0
var _logo_top_tex: ImageTexture = null
var _logo_bot_tex: ImageTexture = null


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	_logo_top_tex = _render_gradient_pixel_word("WATERYS ISLAND", 2, Color("#fff2a6"), Color("#f09c38"), Color("#c45b1e"))
	_logo_bot_tex = _render_gradient_pixel_word("QUEST", 3, Color("#fff7bd"), Color("#f5a638"), Color("#c7541c"))

	_menu_box = Panel.new()
	_menu_box.position = Vector2(132, 92)
	_menu_box.size = Vector2(120, 44)
	_menu_box.add_theme_stylebox_override("panel", UiTheme.make_panel_style())
	add_child(_menu_box)

	for i in range(3):
		var lbl := UiTheme.make_label("", 8, UiTheme.COL_TEXT)
		lbl.position = Vector2(14, 9 + i * 15)
		lbl.size = Vector2(96, 14)
		_menu_box.add_child(lbl)
		_opt_labels.append(lbl)

	var foot1 := UiTheme.make_label("Original art and music.", 8, UiTheme.COL_TEXT)
	foot1.position = Vector2(0, 185)
	foot1.size = Vector2(384, 13)
	foot1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(foot1)

	var foot2 := UiTheme.make_label("Z/Enter: Confirm  Esc: Menu  F11: Fullscreen", 8, UiTheme.COL_GOLD)
	foot2.position = Vector2(0, 198)
	foot2.size = Vector2(384, 13)
	foot2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(foot2)

	refresh()


func _render_gradient_pixel_word(word: String, scale: int, c_top: Color, c_mid: Color, c_bot: Color) -> ImageTexture:
	var path := "res://assets/ui/font.png"
	var src: Image = null
	if FileAccess.file_exists(path):
		src = Image.load_from_file(ProjectSettings.globalize_path(path))
	if src == null or src.is_empty():
		return null
	if src.get_format() != Image.FORMAT_RGBA8:
		src.convert(Image.FORMAT_RGBA8)

	var char_w := 8
	var char_h := 11
	var w := word.length() * char_w * scale + 4
	var h := char_h * scale + 4
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))

	for ci in range(word.length()):
		var code := word.unicode_at(ci)
		if code < 32 or code >= 128:
			continue
		var idx := code - 32
		var gx := (idx % 16) * 8
		var gy := (idx / 16) * 16 + 1
		for ly in range(char_h):
			var t := float(ly) / float(maxi(1, char_h - 1))
			var grad := c_top.lerp(c_mid, minf(1.0, t * 2.0)) if t < 0.5 else c_mid.lerp(c_bot, (t - 0.5) * 2.0)
			for lx in range(char_w):
				var px := src.get_pixel(gx + lx, gy + ly)
				if px.a < 0.2:
					continue
				# White interior pixels get the sunset-gold gradient; dark outline pixels become deep brown-black
				var lum := px.r * 0.3 + px.g * 0.59 + px.b * 0.11
				var dst_col := grad if lum > 0.45 else Color("#180d24")
				var bx := ci * char_w * scale + lx * scale
				var by := ly * scale
				for sy in range(scale):
					for sx in range(scale):
						# Drop shadow offset (+2, +2)
						var shx := bx + sx + 2
						var shy := by + sy + 2
						if shx < w and shy < h and out.get_pixel(shx, shy).a < 0.1:
							out.set_pixel(shx, shy, Color(0.03, 0.04, 0.12, 0.85))
						out.set_pixel(bx + sx, by + sy, dst_col)

	return ImageTexture.create_from_image(out)


func refresh() -> void:
	_opts.clear()
	_opts.append("NEW GAME")
	if GameState.has_save():
		_opts.append("CONTINUE")
	_opts.append("SETTINGS")
	_sel = clampi(_sel, 0, _opts.size() - 1)
	_update_labels()
	queue_redraw()


func _update_labels() -> void:
	# Compact snug panel sized cleanly to 2 or 3 options
	var h := 14 + _opts.size() * 15
	_menu_box.position = Vector2(136, 94 if _opts.size() == 2 else 88)
	_menu_box.size = Vector2(112, h)

	for i in range(_opt_labels.size()):
		if i < _opts.size():
			_opt_labels[i].visible = true
			_opt_labels[i].text = ("> " if i == _sel else "  ") + _opts[i]
			_opt_labels[i].add_theme_color_override("font_color", UiTheme.COL_GOLD if i == _sel else UiTheme.COL_TEXT)
		else:
			_opt_labels[i].visible = false


func _process(delta: float) -> void:
	if not visible:
		return
	_anim_t += delta
	_dog_x = 76.0 + fmod(_anim_t * 28.0, 224.0)
	queue_redraw()


func _draw() -> void:
	# Deep twilight sky gradient matching SNES title atmosphere
	draw_rect(Rect2(0, 0, 384, 152), Color("#0b122b"))
	draw_rect(Rect2(0, 86, 384, 66), Color("#152452"))
	draw_rect(Rect2(0, 126, 384, 26), Color("#233c78"))
	draw_rect(Rect2(0, 144, 384, 8), Color("#34589c"))

	# Subtle twinkling stars in upper twilight sky
	for si in range(26):
		var sx := posmod(si * 71 + 19, 368) + 8
		var sy := posmod(si * 37 + 11, 88) + 6
		var tw := 0.45 + 0.55 * absf(sin(_anim_t * 1.8 + float(si)))
		var scol := Color(0.95, 0.96, 1.0, tw * 0.75) if (si % 3 != 0) else Color(1.0, 0.9, 0.55, tw * 0.85)
		draw_rect(Rect2(sx, sy, 1, 1), scol)

	# Sunset-gold pixel-art "WATERYS ISLAND / QUEST" logo floating cleanly (no box!)
	if _logo_top_tex != null:
		var tw := float(_logo_top_tex.get_width())
		draw_texture(_logo_top_tex, Vector2(floorf((384.0 - tw) * 0.5), 14.0))
	if _logo_bot_tex != null:
		var bw := float(_logo_bot_tex.get_width())
		draw_texture(_logo_bot_tex, Vector2(floorf((384.0 - bw) * 0.5), 42.0))

	# Real SNES town_a scenic 2x2 bush horizon + pure wildflower meadow at bottom
	var am := DataStore.get_asset_map("town_a")
	var sheet := str(am.get("sheet", ""))
	var cols := int(am.get("sheet_columns", 16))
	var use_real := not sheet.is_empty()
	var grass_ids: Array[int] = [48, 49, 52, 90]
	var flower_ids: Array[int] = [89, 103, 104, 105, 106, 109]

	for tx in range(48):
		var bx := tx / 2
		var tall_tree := posmod(bx * 7 + 3, 11) < 7
		if tall_tree:
			var ttop: Texture2D = AssetStore.get_map_sheet_tile("town_a", 122 if (tx % 2 == 0) else 123, sheet, cols) if use_real else AssetStore.get_tile("T", 0)
			var tbot: Texture2D = AssetStore.get_map_sheet_tile("town_a", 131 if (tx % 2 == 0) else 132, sheet, cols) if use_real else AssetStore.get_tile("T", 0)
			if ttop != null:
				draw_texture_rect(ttop, Rect2(tx * 8, 144, 8, 8), false)
			if tbot != null:
				draw_texture_rect(tbot, Rect2(tx * 8, 152, 8, 8), false)
		else:
			var gtop: Texture2D = AssetStore.get_map_sheet_tile("town_a", grass_ids[tx % grass_ids.size()], sheet, cols) if use_real else AssetStore.get_tile(".", 0)
			if gtop != null:
				draw_texture_rect(gtop, Rect2(tx * 8, 152, 8, 8), false)

		for ty in range(20, 27):
			var gtex: Texture2D = null
			var h := posmod(tx * 31 + ty * 17, 19)
			if use_real:
				var gid := flower_ids[h % flower_ids.size()] if h < 3 else grass_ids[posmod(tx * 3 + ty * 5, grass_ids.size())]
				gtex = AssetStore.get_map_sheet_tile("town_a", gid, sheet, cols)
			if gtex == null:
				gtex = AssetStore.get_tile("," if h < 3 else ".", 0)
			draw_texture_rect(gtex, Rect2(tx * 8, ty * 8, 8, 8), false)

	# Clean translucent dark bar behind bottom credits/controls line
	draw_rect(Rect2(16, 182, 352, 30), Color(0.04, 0.07, 0.16, 0.72))

	# Coldmountain (dog_0/dog_1 already face RIGHT) trotting cleanly across the meadow
	var dog_frame := int(_anim_t * 6.0) % 2
	var dog_tex := AssetStore.get_prop_sprite("dog", dog_frame)
	draw_texture_rect(dog_tex, Rect2(floorf(_dog_x), 163, 16, 16), false)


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
		_:
			new_game_requested.emit()


func handle_input() -> void:
	if not visible:
		return
	if Input.is_action_just_pressed("move_up") and _sel > 0:
		_sel -= 1
		AudioManager.play_sfx("move")
		_update_labels()
	elif Input.is_action_just_pressed("move_down") and _sel + 1 < _opts.size():
		_sel += 1
		AudioManager.play_sfx("move")
		_update_labels()
	elif Input.is_action_just_pressed("confirm") or Input.is_action_just_pressed("menu"):
		_activate()
