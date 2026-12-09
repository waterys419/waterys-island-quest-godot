class_name UiTheme
extends RefCounted
## Authentic SNES RPG visual styling:
## - Real crisp pixel bitmap FontFile built from res://assets/ui/font.png (128x96, 8x16 cells)
## - Classic vertical-gradient navy/cobalt SNES nine-slice panel matching waterys-quest-snes shots

const COL_BORDER := Color("#dce8ff")
const COL_GOLD := Color("#f5d451")
const COL_TEXT := Color("#f6f8ff")
const COL_MUTED := Color("#b7c7eb")
const COL_ACCENT := Color("#78e38a")
const COL_DANGER := Color("#ff8a8a")

static var _pixel_font: FontFile = null
static var _panel_tex: ImageTexture = null


static func wrap_display_lines(lines: Array, width: float) -> Array[String]:
	var font: Font = get_pixel_font()
	if font == null:
		font = ThemeDB.fallback_font
	var result: Array[String] = []
	for original in lines:
		for paragraph in str(original).split("\n"):
			var line := ""
			for word in paragraph.split(" ", false):
				var candidate := word if line.is_empty() else line + " " + word
				if not line.is_empty() and font.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x > width:
					result.append(line)
					line = word
				else:
					line = candidate
			result.append(line)
	return result


static func get_pixel_font() -> FontFile:
	if _pixel_font != null:
		return _pixel_font

	var img: Image = null
	var path := "res://assets/ui/font.png"
	if FileAccess.file_exists(path):
		img = Image.load_from_file(ProjectSettings.globalize_path(path))
	elif ResourceLoader.exists(path):
		var res := load(path)
		if res is Texture2D:
			img = (res as Texture2D).get_image()

	if img == null or img.is_empty():
		return null

	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)

	var f := FontFile.new()
	f.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	f.generate_mipmaps = false
	f.multichannel_signed_distance_field = false
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	f.fixed_size = 8
	f.fixed_size_scale_mode = TextServer.FIXED_SIZE_SCALE_INTEGER_ONLY
	f.set_cache_ascent(0, 8, 9.0)
	f.set_cache_descent(0, 8, 3.0)
	f.set_texture_image(0, Vector2i(8, 0), 0, img)

	for code in range(32, 128):
		var idx := code - 32
		var gx := (idx % 16) * 8
		var gy := (idx / 16) * 16
		var adv := 5
		var off_x := 0
		if code != 32:
			var min_x := 8
			var max_x := -1
			for ly in range(1, 13):
				for lx in range(8):
					if img.get_pixel(gx + lx, gy + ly).a > 0.1:
						if lx < min_x:
							min_x = lx
						if lx > max_x:
							max_x = lx
			if max_x >= min_x:
				off_x = -min_x
				adv = clampi(max_x - min_x + 2, 4, 8)
			else:
				adv = 5
		f.set_glyph_advance(0, 8, code, Vector2(float(adv), 0.0))
		f.set_glyph_offset(0, Vector2i(8, 0), code, Vector2(float(off_x), -9.0))
		f.set_glyph_size(0, Vector2i(8, 0), code, Vector2(8.0, 12.0))
		f.set_glyph_uv_rect(0, Vector2i(8, 0), code, Rect2(float(gx), float(gy + 1), 8.0, 12.0))
		f.set_glyph_texture_idx(0, Vector2i(8, 0), code, 0)

	_pixel_font = f
	return _pixel_font


static func _get_snes_panel_texture() -> ImageTexture:
	if _panel_tex != null:
		return _panel_tex

	# 32x32 classic SNES RPG nine-slice panel with beveled white/navy border + rich vertical gradient
	var w := 32
	var h := 32
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var c_out := Color("#0a1026")
	var c_rim_hi := Color("#f2f6ff")
	var c_rim_sh := Color("#9db8e8")
	var c_in_dk := Color("#102154")

	for y in range(h):
		for x in range(w):
			# Rounded 1px corners
			var corner := (x == 0 or x == w - 1) and (y == 0 or y == h - 1)
			if corner:
				continue
			# Outer 1px dark outline
			if x == 0 or x == w - 1 or y == 0 or y == h - 1:
				img.set_pixel(x, y, c_out)
			# Crisp white/silver bevel rim
			elif x == 1 or x == w - 2 or y == 1 or y == h - 2:
				var col := c_rim_hi if (y == 1 or x == 1) else c_rim_sh
				img.set_pixel(x, y, col)
			# Inner navy outline
			elif x == 2 or x == w - 3 or y == 2 or y == h - 3:
				img.set_pixel(x, y, c_in_dk)
			else:
				# Classic SNES vertical gradient: deep navy top -> vibrant royal blue band -> rich cobalt bottom
				var t := float(y - 3) / float(h - 7)
				var top_c := Color("#162c6e")
				var mid_c := Color("#2f5cb3")
				var bot_c := Color("#1b377a")
				var fill_c := top_c.lerp(mid_c, minf(1.0, t * 2.0)) if t < 0.5 else mid_c.lerp(bot_c, (t - 0.5) * 2.0)
				fill_c.a = 0.96
				img.set_pixel(x, y, fill_c)

	_panel_tex = ImageTexture.create_from_image(img)
	return _panel_tex


static func make_panel_style() -> StyleBox:
	var st := StyleBoxTexture.new()
	st.texture = _get_snes_panel_texture()
	st.texture_margin_left = 6
	st.texture_margin_right = 6
	st.texture_margin_top = 6
	st.texture_margin_bottom = 6
	st.content_margin_left = 8
	st.content_margin_right = 8
	st.content_margin_top = 5
	st.content_margin_bottom = 5
	return st


static func make_label(text: String, size: int = 8, color: Color = COL_TEXT) -> Label:
	var lbl := Label.new()
	lbl.text = text
	var pf := get_pixel_font()
	if pf != null:
		lbl.add_theme_font_override("font", pf)
		# Map logical sizes cleanly to integer bitmap sizes (8 or 16)
		lbl.add_theme_font_size_override("font_size", 16 if size >= 14 else 8)
		lbl.add_theme_constant_override("line_spacing", 2)
	else:
		lbl.add_theme_font_size_override("font_size", size)
		lbl.add_theme_color_override("font_shadow_color", Color(0.03, 0.05, 0.14, 0.95))
		lbl.add_theme_constant_override("shadow_offset_x", 1)
		lbl.add_theme_constant_override("shadow_offset_y", 1)
	lbl.add_theme_color_override("font_color", color)
	lbl.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return lbl


static func make_inventory_icon(parent: Node, pos: Vector2, size_px: int = 12) -> TextureRect:
	var icon := TextureRect.new()
	icon.position=pos
	icon.size=Vector2(size_px,size_px)
	icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
	icon.visible=false
	parent.add_child(icon)
	return icon
