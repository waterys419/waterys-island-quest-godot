extends RefCounted
## Hand-detailed art_v2 renderer for The Frozen Reliquary (locked_shrine_b1..b4).
## Mirrors Present Tortuga Temple's 4-floor architecture in frozen ancient Future stonework,
## with frosted Tortuga pillars, icy cloister water, guarded ladders, and the Ash Sanctum brazier.

static func draw_world(w) -> void:
	var floor_id: int = int(w.map_data.reliquary_floor)
	var ox: float = -w.cam_offset.x * 2.0
	var oy: float = -w.cam_offset.y * 2.0
	# Per-floor color progression:
	# 0 Frosted Garden of Stone (crisp glacial blue-silver)
	# 1 Ice-Bound Cloister (deep arctic teal)
	# 2 Silent Reliquary (twilight slate-lavender frost)
	# 3 Ash Sanctum (charcoal ash stone, warming slightly when Cinderkeeper is beaten)
	var warm_sanctum := (floor_id == 3 and GameState.flags.has("CINDERKEEPER"))
	var palettes := [
		[Color("#c8dcef"), Color("#566f87"), Color("#b8e6ff")],
		[Color("#b4d4dc"), Color("#4b6973"), Color("#94e0eb")],
		[Color("#beb6d4"), Color("#544e69"), Color("#c4b2eb")],
		[Color("#d9c2a8") if warm_sanctum else Color("#a8a6b4"), Color("#6b5952") if warm_sanctum else Color("#4a4a58"), Color("#ffd088") if warm_sanctum else Color("#a6c8e0")],
	]
	var colors: Array = palettes[clampi(floor_id, 0, palettes.size() - 1)]

	if is_instance_valid(w.cave_water):
		w.cave_water.visible = true
		w.cave_water.position = Vector2(ox, oy)
		w.cave_water.material.set_shader_parameter("water_time", w.anim_t)

	var objects: Array = []
	var shadow_tex = AssetStore.get_soft_shadow_texture()
	var floor_tex = AssetStore.get_v2_tex("future/reliquary/floor-variants.png")
	var wall_tex = AssetStore.get_v2_tex("future/reliquary/wall-variants.png")
	var pillar_tex = AssetStore.get_v2_tex("future/reliquary/pillar.png")
	var brazier_sheet = AssetStore.get_v2_tex("future/reliquary/brazier.png")

	var min_x: int = maxi(0, int(w.cam_offset.x / 8) - 2)
	var max_x: int = mini(w.map_w, int((w.cam_offset.x + 384) / 8) + 2)
	var min_y: int = maxi(0, int(w.cam_offset.y / 8) - 6)
	var max_y: int = mini(w.map_h, int((w.cam_offset.y + 216) / 8) + 6)

	for y in range(min_y, max_y):
		for x in range(min_x, max_x):
			var ch: String = w._tile_char(x, y)
			var pos := Vector2(x * 16 + ox, y * 16 + oy)
			var rect := Rect2(pos, Vector2(16, 16))
			var variant: int = posmod(x / 2 * 5 + y / 2 * 7, 3)
			var src := Rect2(variant * 32 + posmod(x, 2) * 16, posmod(y, 2) * 16, 16, 16)
			if ch == "~":
				continue
			if ch == "O":
				w.draw_rect(rect, Color("#121720") if floor_id < 3 else Color("#18161a"))
				if wall_tex != null:
					w.draw_texture_rect_region(wall_tex, rect, src, colors[0].darkened(0.28))
				# Beveled frost-stone cliff edge facing walkable floor
				if w._tile_char(x, y + 1) not in ["O", "~"]:
					w.draw_rect(Rect2(pos + Vector2(0, 10), Vector2(16, 6)), colors[1])
					w.draw_line(pos + Vector2(0, 10), pos + Vector2(16, 10), colors[2], 2)
					w.draw_rect(Rect2(pos + Vector2(0, 16), Vector2(16, 5)), Color(0, 0, 0, 0.30))
				if w._tile_char(x + 1, y) not in ["O", "~"]:
					w.draw_line(pos + Vector2(15, 0), pos + Vector2(15, 16), colors[1], 2)
				if w._tile_char(x - 1, y) not in ["O", "~"]:
					w.draw_line(pos, pos + Vector2(0, 16), colors[1], 2)
				continue

			if floor_tex != null:
				w.draw_texture_rect_region(floor_tex, rect, src, colors[0])
			else:
				w.draw_rect(rect, colors[0])

			# Frosted curb trim along glacial reflection pools
			for side in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if w._tile_char(x + side.x, y + side.y) == "~":
					var start := pos + Vector2(16 if side.x > 0 else 0, 16 if side.y > 0 else 0)
					w.draw_line(start, start + Vector2(0, 16) if side.x != 0 else start + Vector2(16, 0), colors[2], 3)

			if ch == "P" and pillar_tex != null:
				var foot := pos + Vector2(8, 14)
				objects.append({
					"y": foot.y,
					"pos": foot - Vector2(24, 76),
					"size": Vector2(48, 80),
					"tex": pillar_tex,
					"shadow": Rect2(foot + Vector2(-12, -5), Vector2(40, 16)),
				})

	# Stairs / ladders with clear guarded labels
	for pad in w.map_data.pads:
		var box: Rect2 = w._pad_rect_px(pad)
		var center: Vector2 = box.get_center() * 2 + Vector2(ox, oy)
		var tex = AssetStore.get_v2_ladder_tex() if pad.kind == "ladder" else AssetStore.get_v2_stone_x_pad_tex()
		if tex != null:
			w.draw_texture_rect(tex, Rect2(center - Vector2(18, 18), Vector2(36, 36)), false)
		if center.x < -20 or center.x > 788 or center.y < -40 or center.y > 460:
			continue
		center.x = clampf(center.x, 62, 706)
		var label: String = str(pad.get("label", ""))
		if pad.has("guard_slot"):
			for foe in w.map_data.foes:
				if int(foe.slot) == int(pad.guard_slot) and not w._cave_foe_cleared(foe):
					label = "GUARDED · DOWN"
		w.draw_rect(Rect2(center + Vector2(-60, 20), Vector2(120, 18)), Color("#141a24"))
		w.draw_string(ThemeDB.fallback_font, center + Vector2(-55, 33), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#dff0ff"))

	# Ash Sanctum Sanctuary Brazier (cold ash before Cinderkeeper, blazing warm golden hearth after!)
	w.last_portal_screen_pos = Vector2.ZERO
	if w.map_data.has("brazier_tile"):
		var b: Array = w.map_data.brazier_tile
		var foot := Vector2((float(b[0]) + 1.0) * 16.0 + ox, (float(b[1]) + 1.8) * 16.0 + oy)
		var lit := GameState.flags.has("CINDERKEEPER")
		if lit:
			var glow = AssetStore.get_radial_glow_texture(Color(1.0, 0.64, 0.22, 0.58), "reliquary_brazier_warm")
			w.draw_texture_rect(glow, Rect2(foot - Vector2(78, 102), Vector2(156, 156)), false)
		else:
			var cglow = AssetStore.get_radial_glow_texture(Color(0.55, 0.80, 1.0, 0.28), "reliquary_brazier_cold")
			w.draw_texture_rect(cglow, Rect2(foot - Vector2(56, 80), Vector2(112, 112)), false)
		if brazier_sheet != null:
			var at := AtlasTexture.new()
			at.atlas = brazier_sheet
			at.region = Rect2(64 if lit else 0, 0, 64, 64)
			objects.append({
				"y": foot.y,
				"pos": foot - Vector2(32, 60),
				"size": Vector2(64, 64),
				"tex": at,
				"shadow": Rect2(foot + Vector2(-20, -6), Vector2(40, 14)),
			})
		w.last_portal_screen_pos = foot - Vector2(0, 32)

	w._append_common_dungeon_entities_v2(objects, ox, oy, SettingsManager.high_quality())
	w._append_party_v2(objects, ox, oy, false)
	objects.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.y) < float(b.y))
	for d in objects:
		if d.has("shadow") and shadow_tex != null:
			w.draw_texture_rect(shadow_tex, d.shadow, false)
		if d.tex != null:
			w.draw_texture_rect(d.tex, Rect2(d.pos, d.size), false)
	w._draw_cave_map_panel()
