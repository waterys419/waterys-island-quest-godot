extends RefCounted
## Draws the in-game Debug Room (data/maps/debug_room.json): stone floor and walls, flickering wall torches, the key sign,
## the glowing exit portal and the practice dummy, with the party y-sorted among them. Art: assets/art_v2/debug_room/.

const TORCH_TILES := [14, 18, 22]


static func draw_world(w) -> void:
	var offset: Vector2 = -w.cam_offset * 2.0
	w.draw_rect(Rect2(0, 0, 768, 432), Color("#14121c"))
	var stone: Texture2D = AssetStore.get_v2_tex("debug_room/stone.png")
	for ty in range(w.map_h):
		for tx in range(w.map_w):
			var ch: String = w._tile_char(tx, ty)
			if ch == "O":
				continue
			var pos := Vector2(tx * 16, ty * 16) + offset
			var wall := ch == "H"
			var variant := 3 if wall else posmod((tx / 2) * 5 + (ty / 2) * 7, 3)
			if stone != null:
				w.draw_texture_rect_region(stone, Rect2(pos, Vector2(16, 16)), Rect2(variant * 32 + posmod(tx, 2) * 16, posmod(ty, 2) * 16, 16, 16))
			else:
				w.draw_rect(Rect2(pos, Vector2(16, 16)), Color("#3a3848") if wall else Color("#5c5866"))
			if wall and ty >= 1 and w._tile_char(tx, ty + 1) != "H" and w._tile_char(tx, ty + 1) != "O":
				w.draw_rect(Rect2(pos + Vector2(0, 13), Vector2(16, 3)), Color(0, 0, 0, 0.35))   # wall foot shadow
	var t: float = w.anim_t
	# torches on the back wall, each with a warm pool of light on the wall
	var torch: Texture2D = AssetStore.get_v2_tex("debug_room/torch.png")
	for i in TORCH_TILES.size():
		var tx: int = TORCH_TILES[i]
		var base := Vector2(tx * 16, 5 * 16 - 4) + offset
		var flick := 0.16 + 0.05 * sin(t * 9.0 + i * 1.7)
		w.draw_circle(base + Vector2(8, 10), 18.0, Color(1.0, 0.62, 0.25, flick * 0.5))
		w.draw_circle(base + Vector2(8, 10), 10.0, Color(1.0, 0.75, 0.35, flick))
		if torch != null:
			w.draw_texture_rect_region(torch, Rect2(base, Vector2(16, 32)), Rect2((int(t * 8.0 + i) % 4) * 16, 0, 16, 32))
	# exit portal under the actors
	var portal: Texture2D = AssetStore.get_v2_tex("debug_room/portal.png")
	for pad in w.map_data.get("pads", []):
		if str(pad.get("id", "")) != "debug_exit":
			continue
		var c: Vector2 = w._pad_rect_px(pad).get_center() * 2.0 + offset
		var pulse := 0.22 + 0.08 * sin(t * 3.0)
		w.draw_circle(c, 40.0, Color(0.6, 0.35, 1.0, pulse * 0.45))
		if portal != null:
			w.draw_texture_rect_region(portal, Rect2(c - Vector2(32, 26), Vector2(64, 48)), Rect2((int(t * 6.0) % 4) * 64, 0, 64, 48))
		w.draw_string(UiTheme.get_pixel_font(), c + Vector2(-40, 30), "EXIT", HORIZONTAL_ALIGNMENT_CENTER, 80, 8, Color("#d8c8ff"))
	var drawables: Array = []
	# the key sign
	var sign: Texture2D = AssetStore.get_v2_tex("debug_room/sign.png")
	for s in w.map_data.get("signs", []):
		var sp := Vector2(float(s["px"][0]), float(s["px"][1])) * 2.0 + offset
		drawables.append({"y": sp.y + 20.0, "pos": sp + Vector2(-20, -24), "size": Vector2(56, 44), "tex": sign, "label": "DEBUG\nROOM"})
	# the practice dummy (idle sway)
	var dummy: Texture2D = AssetStore.get_v2_tex("debug_room/dummy.png")
	for npc in w.map_data.get("npcs", []):
		if npc.get("sprite") == "warlock" and not GameState.warlock_joined():
			var pos: Vector2 = w._entity_px(npc) * 2.0 + offset
			drawables.append({"y": pos.y + 30, "pos": pos - Vector2(8,30), "size": Vector2(48,64),
				"tex": AssetStore.get_v2_char_frame("warlock", 0, 0, false)})
			w.draw_string(UiTheme.get_pixel_font(),pos - Vector2(26,36),"MORROW",HORIZONTAL_ALIGNMENT_CENTER,84,8,Color("ffe591"))
		if str(npc.get("sprite", "")) != "practice_dummy" or dummy == null:
			continue
		var foot: Vector2 = w._entity_px(npc) * 2.0 + offset + Vector2(16.0, 30.0)
		var frame := int(t * 4.0) % 4
		w.draw_rect(Rect2(foot + Vector2(-14, -4), Vector2(28, 6)), Color(0, 0, 0, 0.28))
		var atlas := AtlasTexture.new()
		atlas.atlas = dummy
		atlas.region = Rect2(frame * 40, 0, 40, 64)
		# Respawn pop after a fight: the dummy springs up from its base.
		var dr = w.get_parent().get_node_or_null("DebugRoom") if w.get_parent() else null
		var pop: float = clampf(float(dr.dummy_pop) / 0.6, 0.0, 1.0) if dr != null else 0.0
		var sz := Vector2(40.0 * (1.0 + 0.15 * pop), 64.0 * (1.0 - 0.6 * pop * pop))
		drawables.append({"y": foot.y, "pos": foot - Vector2(sz.x * 0.5, sz.y - 2.0), "size": sz, "tex": atlas})
	w._append_party_v2(drawables, offset.x, offset.y, false)
	drawables.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["y"]) < float(b["y"]))
	for entry in drawables:
		if entry.get("tex") != null:
			w.draw_texture_rect(entry["tex"], Rect2(entry["pos"], entry["size"]), false)
		if entry.has("label"):
			var lines: PackedStringArray = str(entry["label"]).split("\n")
			for i in lines.size():
				w.draw_string(UiTheme.get_pixel_font(), entry["pos"] + Vector2(4, 14 + i * 10), lines[i], HORIZONTAL_ALIGNMENT_CENTER, 48, 8, Color("#2a1a10"))

	# Keep the test shortcut discoverable from either Debug Room entrance.
	w.draw_rect(Rect2(272, 394, 224, 26), Color("#101321ee"))
	w.draw_string(ThemeDB.fallback_font, Vector2(272, 412), "Pause for Spire Test", HORIZONTAL_ALIGNMENT_CENTER, 224, 14, Color("#ffdf86"))
