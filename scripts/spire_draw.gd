extends RefCounted
## Art-v2 renderer for The Endless Spire (Base Lobby + Wings I–III, Floors 1–30).
## Renders FORMAT v1 & v2 puzzle rooms (32x32px per puzzle cell at cell_scale=2) and
## Sanctuary/Lobby maps (16x16px per tile at cell_scale=1), seamlessly using Picky's &
## Worker 3's art_v2/spire/* assets when present with crisp Wing-themed fallbacks.

const WATER := preload("res://scripts/water_tiles.gd")
static func _spire_tex(rel: String) -> Texture2D:
	return AssetStore.get_v2_tex("spire/" + rel)


static func _wing_tex(wing: int, name_base: String) -> Texture2D:
	if wing >= 2:
		var wt := _spire_tex("wing%d/%s" % [wing, name_base])
		if wt != null:
			return wt
		var wt2 := _spire_tex("wing%d-%s" % [wing, name_base])
		if wt2 != null:
			return wt2
	return _spire_tex("wing1-" + name_base) if name_base.begins_with("floor-") or name_base.begins_with("wall-") or name_base.begins_with("pillar-") else _spire_tex(name_base)


const VINE := Color("#53f5bd")
const BARK := Color("#102633")
const BUD := Color("#e8fff0")


# Only a two-part seed + switch lock gets two lamps. Bridge seeds and
# unrelated plate doors can share a room without implying a connection.
static func seed_lock(sr: SpireRoom, era: int) -> Dictionary:
	if sr.seeds.is_empty(): return {}
	for door in sr.doors:
		if era not in door.eras or not door.open_when is Dictionary: continue
		var parts: Array = door.open_when.get("all", [])
		if parts.size() != 2: continue
		var pair := {}
		for part in parts:
			if part is Dictionary: pair.merge(part)
		if not pair.has("seed") or not pair.has("switch"): continue
		var seed_data: Dictionary = sr.seeds[sr.id_map[pair.seed].idx]
		var lever: Dictionary = sr.switches[sr.id_map[pair.switch].idx]
		return {"door":door, "plant":seed_data, "lever":lever,
			"grown":seed_data.planted, "on":lever.timeline[era]}
	return {}


static func seed_prompt(sr: SpireRoom, hero: Vector2i, era: int, lock: Dictionary) -> String:
	var hint := ""
	for plant in sr.seeds:
		if not plant.planted and sr._is_adjacent(hero, plant.at):
			hint = "[%s] Plant" % InputPrompts.confirm_glyph() if era == SpireRoom.ERA_PAST else "Plant in the Past"
			break
	if lock.is_empty(): return hint
	var at_gate := sr._is_adjacent(hero, lock.door.at)
	var at_tree := sr._is_adjacent(hero, lock.plant.at)
	if not at_gate and not at_tree: return hint
	if lock.grown and lock.on: return ""
	var needed := PackedStringArray()
	if not lock.grown: needed.append("the " + str(lock.plant.id))
	if not lock.on: needed.append("the %s switch" % GameState.spire.era_name(lock.lever.eras[0]))
	var status := "Sealed: needs " + " and ".join(needed)
	if hint.is_empty(): return status
	return hint + "  |  " + status if at_gate else hint


static func _draw_seed_lock(w, lock: Dictionary, origin: Vector2, cs: float, era: int) -> void:
	var tree := origin + Vector2(lock.plant.at) * cs + Vector2(16,31)
	var gate := origin + Vector2(lock.door.at) * cs
	var lever := origin + Vector2(lock.lever.at) * cs + Vector2(16,16)
	# A leaf trail runs along the roots, below the walking lane.
	var end := gate + Vector2(4,26)
	w.draw_arc(tree-Vector2(0,7),11,0,PI,16,BARK,6)
	w.draw_arc(tree-Vector2(0,7),11,0,PI,16,VINE,2)
	w.draw_line(tree, end, BARK, 6)
	w.draw_line(tree, end, VINE, 2)
	for t in [0.55,0.9]:
		var stem := tree.lerp(end,t)
		var leaf := stem + Vector2(-4,-5)
		w.draw_line(stem,leaf,BARK,7)
		w.draw_line(stem,leaf,VINE,4)
	var opened: bool = lock.grown and lock.on
	if not opened:
		w.draw_rect(Rect2(gate+Vector2.ONE,Vector2(30,30)),BARK)
	# Leaf and tilted handle mirror the two objects. Lit halves split into
	# narrow posts when both conditions hold, leaving the opening clear.
	for i in 2:
		var lit: bool = lock.grown if i == 0 else lock.on
		var lamp := Rect2(gate + Vector2(2+i*15,3),Vector2(13,26))
		if opened: lamp = Rect2(gate+Vector2(i*27,0),Vector2(5,32))
		w.draw_rect(lamp, VINE if lit else Color("#234453"))
		w.draw_rect(lamp, BUD if lit else VINE, false, 1)
		if opened: continue
		var ink := BARK if lit else VINE
		var c := lamp.get_center()
		if i == 0:
			w.draw_line(c+Vector2(-3,5),c+Vector2(3,-5),ink,2)
			w.draw_circle(c+Vector2(1,-2),3,ink)
			w.draw_circle(c+Vector2(-2,1),2,ink)
		else:
			w.draw_line(c+Vector2(-2,5),c+Vector2(2,-4),ink,2)
			w.draw_circle(c+Vector2(2,-4),2.5,ink)
			w.draw_rect(Rect2(c+Vector2(-4,4),Vector2(8,2)),ink)
	if era in lock.lever.eras:
		_draw_lever(w,lever,lock.on,BUD if lock.on else VINE,BARK)
		if lock.on: w.draw_arc(lever,11,0,TAU,32,VINE,2,true)
	else:
		w.draw_arc(lever,9,0,TAU,24,VINE.darkened(0.3),2,true)


static func era_label(sr: SpireRoom) -> String:
	if not sr.shift_available(): return ""
	return "ERA: " + GameState.spire.era_name(sr.current_era()).to_upper() + " [" + InputPrompts.era_pair() + "]"


static func draw_world(w) -> void:
	var sr: SpireRoom = w.spire_room
	var era: int = sr.current_era()
	var wing: int = 1 if sr.floor_num <= 10 else (2 if sr.floor_num <= 20 else 3)
	var ox: float = -w.cam_offset.x * 2.0
	var oy: float = -w.cam_offset.y * 2.0
	var shadow_tex = AssetStore.get_soft_shadow_texture()

	# Wing-themed era palettes:
	# Wing I (Foyer): sandstone / grey checker / frosted blueprint
	# Wing II (Drowned Archive): warm library oak / green reading-room carpet + walnut shelves / frozen crystal stacks
	# Wing III (Gearworks): brass blueprints / oiled steel / frosted powered metal
	var floor_cols: Array
	var floor_alt: Array
	var wall_cols: Array
	var wall_top: Array
	var era_accent: Array
	if wing == 2:
		floor_cols = [Color("#ccb27e"), Color("#365c44"), Color("#89c0de")]
		floor_alt  = [Color("#bba06c"), Color("#2b4a37"), Color("#76acc9")]
		wall_cols  = [Color("#543d27"), Color("#2a1c15"), Color("#213a52")]
		wall_top   = [Color("#85633f"), Color("#6f4f35"), Color("#4b7ba1")]
		era_accent = [Color("#f7cb5e"), Color("#7de0d4"), Color("#9bf0ff")]
	elif wing == 3:
		floor_cols = [Color("#c2a878"), Color("#8e8c84"), Color("#84a8c4")]
		floor_alt  = [Color("#b09668"), Color("#7d7b73"), Color("#7296b2")]
		wall_cols  = [Color("#4a3b2c"), Color("#38383d"), Color("#223447")]
		wall_top   = [Color("#82684c"), Color("#63626b"), Color("#4a7299")]
		era_accent = [Color("#f2be54"), Color("#e89a48"), Color("#6be8ff")]
	else:
		floor_cols = [Color("#cbb88e"), Color("#9da3b0"), Color("#8cb4cf")]
		floor_alt  = [Color("#baa67c"), Color("#8a909e"), Color("#7aa2bd")]
		wall_cols  = [Color("#4e4234"), Color("#393c47"), Color("#283b50")]
		wall_top   = [Color("#7c6853"), Color("#5f6576"), Color("#55799c")]
		era_accent = [Color("#f5c458"), Color("#d2d9e6"), Color("#7be4ff")]
	var era_tag: String = ["past", "present", "future"][era]

	var floor_tex := _spire_tex("wing%d-floor-%s.png" % [wing, era_tag])
	var wall_tex := _spire_tex("wing%d-wall-%s.png" % [wing, era_tag])
	var bridge_tex := _spire_tex("bridge-%s.png" % era_tag)
	var gap_tex := _spire_tex("gap-%s.png" % era_tag)
	var block_tex := _spire_tex("block.png")
	var plate_tex := _spire_tex("plate.png")
	var key_tex := _spire_tex("spire-key.png")
	var lens_tex := _spire_tex("era-lens.png")
	var stairs_tex := _spire_tex("stairs.png")
	var pillar_tex := _spire_tex("wing%d-pillar-%s.png" % [wing, era_tag])
	if pillar_tex == null:
		pillar_tex = _spire_tex("wing1-pillar-%s.png" % era_tag)
	if pillar_tex == null:
		pillar_tex = AssetStore.get_v2_tex("future/reliquary/pillar.png" if era == 2 else "shrine/pillar.png")

	w.draw_rect(Rect2(0, 0, 768, 432), Color("#0f141c") if wing == 2 else Color("#11131a"))
	var objects: Array = []
	var lock := seed_lock(sr,era)

	if sr.has_puzzle:
		_draw_puzzle_room(w, sr, wing, era, ox, oy, floor_cols, floor_alt, wall_cols, wall_top, era_accent, floor_tex, wall_tex, bridge_tex, gap_tex, block_tex, plate_tex, key_tex, lens_tex, objects, lock)
	else:
		_draw_free_room(w, sr, era, ox, oy, floor_cols, floor_alt, wall_cols, wall_top, era_accent, floor_tex, wall_tex, pillar_tex, objects)

	# Rest Brazier (F5/F10/F15/F20/F25/F30 Sanctuaries ONLY)
	if sr.brazier_tile != Vector2i(-1, -1):
		var bp := Vector2((float(sr.brazier_tile.x) + 0.5) * 16.0 + ox, (float(sr.brazier_tile.y) + 1.0) * 16.0 + oy)
		var glow = AssetStore.get_radial_glow_texture(Color(1.0, 0.65, 0.24, 0.55), "spire_brazier_glow")
		w.draw_texture_rect(glow, Rect2(bp - Vector2(64, 84), Vector2(128, 128)), false)
		var bsheet := AssetStore.get_v2_tex("future/reliquary/brazier.png")
		if bsheet != null:
			var at := AtlasTexture.new()
			at.atlas = bsheet
			at.region = Rect2(64, 0, 64, 64)
			objects.append({"y": bp.y, "pos": bp - Vector2(32, 58), "size": Vector2(64, 64), "tex": at})

	# Stairs & transition pads
	var captions: Array[Dictionary] = []
	var lad_tex := stairs_tex if stairs_tex != null else AssetStore.get_v2_ladder_tex()
	var x_tex := AssetStore.get_v2_stone_x_pad_tex()
	for pad in w.map_data.get("pads", []):
		var box: Rect2 = w._pad_rect_px(pad)
		var center: Vector2 = box.get_center() * 2.0 + Vector2(ox, oy)
		var tex: Texture2D = lad_tex if str(pad.get("kind", "")) == "ladder" else x_tex
		var is_spire_stairs := bool(pad.get("is_spire_stairs", false))
		var locked_lbl := ""
		if is_spire_stairs and sr.has_puzzle and sr.has_stairs_obj:
			if not sr.room_key_taken:
				locked_lbl = "KEY NEEDED · "
			elif era not in sr.stairs_eras:
				locked_lbl = "WRONG ERA · "
			elif not sr.eval_cond(sr.stairs_open_when, sr.hero_cell(w), era, sr.compute_light(era, sr.hero_cell(w))):
				locked_lbl = "SEALED · "
		elif pad.has("requires_flag") and not GameState.flags.has(str(pad["requires_flag"])):
			locked_lbl = "BOSS LOCK · "
		elif bool(pad.get("requires_spire_key", false)) and not GameState.spire.has_key(str(pad.get("floor_key_id", sr.map_id))):
			locked_lbl = "LOCKED · "

		if tex != null:
			var tint := Color(0.55, 0.55, 0.65, 0.85) if not locked_lbl.is_empty() else Color.WHITE
			w.draw_texture_rect(tex, Rect2(center - Vector2(18, 18), Vector2(36, 36)), false, tint)
		var lbl := locked_lbl + str(pad.get("label", ""))
		if not lbl.is_empty() and center.x >= -20 and center.x <= 788 and center.y >= -40 and center.y <= 460:
			if sr.map_id == "spire_f20" and sr.water_level != 1:
				lbl += " · MID"
			captions.append({"at":center, "text":lbl, "locked":not locked_lbl.is_empty()})

	# Common entities (NPCs, signs, bosses, foes) + Party
	w._append_common_dungeon_entities_v2(objects, ox, oy, SettingsManager.high_quality())
	w._append_party_v2(objects, ox, oy, false)
	objects.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.y) < float(b.y))
	for d in objects:
		if d.has("shadow") and shadow_tex != null:
			w.draw_texture_rect(shadow_tex, d.shadow, false)
		if d.tex != null:
			w.draw_texture_rect(d.tex, Rect2(d.pos, d.size), false)

	w._draw_spire_minimap_panel()
	for caption in captions:
		_draw_caption(w, caption, objects)
	if sr.map_id == "spire_f15" and era == SpireRoom.ERA_FUTURE:
		var mirror := Vector2(sr.mirrors[0].at)*32 + Vector2(ox+16,oy-39)
		mirror.x = minf(mirror.x+23,704)
		_tag(w, mirror, "Aligned" if sr.compute_light().has(0) else "Turn · Confirm", Color("#ffdf86"))
	if w.map_data.has("spire_switch_hint"):
		_draw_lever_hint(w, sr, era, Vector2(ox, oy))

	# 0.7s Water Rise/Fall wave shimmer across the room when a Wing II valve is turned!
	if sr.water_anim_t > 0.0:
		var wa := (sr.water_anim_t / SpireRoom.WATER_ANIM_DURATION) * 0.18
		var wcol := Color(0.24, 0.76, 0.96, wa) if sr.water_anim_dir > 0 else Color(0.74, 0.88, 0.62, wa)
		w.draw_rect(Rect2(0, 0, 768, 432), wcol)
		var prog := 1.0 - (sr.water_anim_t / SpireRoom.WATER_ANIM_DURATION)
		var sweep_y := (432.0 * (1.0 - prog)) if sr.water_anim_dir > 0 else (432.0 * prog)
		w.draw_line(Vector2(0, sweep_y), Vector2(768, sweep_y), Color(0.70, 0.94, 1.0, wa * 2.2), 2.5)

	draw_shimmer(w, sr.shimmer_t, era_accent[era])

	# Spire HUD bar
	var testing := GameState.in_spire_test()
	w.floor_title.draw_banner(w, true, testing)
	if testing:
		_tag(w, Vector2(373, 21), "SPIRE TEST", Color("#ffdf86"))

	var era_badge := era_label(sr)
	var hud_x := 580.0 if era_badge.is_empty() else 430.0
	w.draw_rect(Rect2(hud_x, 8, 758-hud_x, 26), Color(0.05, 0.07, 0.12, 0.90))
	if not era_badge.is_empty():
		w.draw_string(ThemeDB.fallback_font, Vector2(hud_x + 8, 25), era_badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, era_accent[era])
	var extra_badge := ""
	if sr.has_water_mechanics():
		extra_badge = "POOL " if sr.valves.is_empty() else "H2O:%s " % SpireRoom.water_level_name(sr.water_level)
	var key_str := ("KEY:OK " if sr.room_key_taken else "KEY:-- ") if (sr.has_puzzle and sr.has_key_obj) else ""
	var shard_str := "SH:%d" % GameState.spire.shards
	w.draw_string(ThemeDB.fallback_font, Vector2(588, 25), extra_badge + key_str + shard_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#ffd978"))

	if not sr.seeds.is_empty():
		var prompt := seed_prompt(sr, sr.hero_cell(w), era, lock)
		if not prompt.is_empty():
			var width := ceilf(ThemeDB.fallback_font.get_string_size(prompt,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x) + 40
			# Leave a gap before the minimap at x=605, even with both hints.
			var box := Rect2(minf(floorf(384-width/2),595-width),385,width,30)
			w.draw_rect(box,BARK)
			w.draw_rect(box,VINE,false,1)
			w.draw_string(ThemeDB.fallback_font,box.position+Vector2(20,20),prompt,HORIZONTAL_ALIGNMENT_LEFT,-1,14,BUD)

	# Always-visible WATER LEVEL HUD gauge on all Archive floors (Wing II) — bottom-left, zero overlap!
	if sr.has_water_mechanics():
		_draw_water_level_hud(w, sr)

	if sr.toast_t > 0.0 and not sr.toast_text.is_empty():
		var t_w := clampf(ThemeDB.fallback_font.get_string_size(sr.toast_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 28.0, 220.0, 720.0)
		var t_x := (768.0 - t_w) * 0.5
		w.draw_rect(Rect2(t_x, 40, t_w, 26), Color(0.06, 0.08, 0.14, 0.94))
		w.draw_rect(Rect2(t_x, 40, t_w, 2), era_accent[era])
		w.draw_string(ThemeDB.fallback_font, Vector2(t_x + 12, 57), sr.toast_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#fff2b8"))


static func _gauge_rect(w) -> Rect2:
	var feet := (Vector2(GameState.px, GameState.py) + Vector2(8,13) - Vector2(w.cam_offset)) * 2
	return Rect2(10.0, 82.0 if feet.x < 244 and feet.y > 340 else 360.0, 212.0, 62.0)


static func _draw_water_level_hud(w, sr: SpireRoom) -> void:
	var box := _gauge_rect(w)
	if sr.valves.is_empty():
		_tag(w, box.position + Vector2(68,40), "FIXED POOL", Color("#90ddff"))
		return
	var lv := clampi(sr.water_level, 0, 2)
	var vlv := clampf(sr.visual_water_level, 0.0, 2.0)
	var lv_name := SpireRoom.water_level_name(lv)
	var lv_cols := [Color("#f5d588"), Color("#6ce0f5"), Color("#4ea8ff")]
	var accent: Color = lv_cols[lv]
	w.draw_rect(box, Color(0.04, 0.07, 0.13, 0.93))
	w.draw_rect(box, accent.darkened(0.25), false, 1.5)

	# Tiny droplet / gauge icon on left
	var gauge_tex := _spire_tex("wing2-gauge.png")
	if gauge_tex != null and gauge_tex.get_width() >= 72:
		w.draw_texture_rect_region(gauge_tex, Rect2(box.position + Vector2(8.0, 7.0), Vector2(24.0, 48.0)), Rect2(24.0 * float(roundi(vlv)), 0.0, 24.0, 48.0))
	else:
		# Crisp procedural water droplet icon
		var dc := box.position + Vector2(20.0, 35.0)
		w.draw_circle(dc, 8.0, accent)
		w.draw_polygon(PackedVector2Array([dc + Vector2(0, -14), dc + Vector2(-7, -2), dc + Vector2(7, -2)]), PackedColorArray([accent, accent, accent]))
		w.draw_circle(dc + Vector2(-2.5, 1.5), 2.2, Color(1.0, 1.0, 1.0, 0.65))

	# Header & animated rise/fall arrow
	var arrow := ""
	if sr.water_anim_t > 0.0:
		arrow = " ▲" if sr.water_anim_dir > 0 else (" ▼" if sr.water_anim_dir < 0 else "")
	w.draw_string(ThemeDB.fallback_font, box.position + Vector2(40.0, 20.0), "WATER LEVEL", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#9ec8de"))
	w.draw_string(ThemeDB.fallback_font, box.position + Vector2(126.0, 20.0), lv_name + arrow, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, accent)

	# 3-tier bar (LOW / MID / HIGH) with smooth animated fill
	var bar_x := box.position.x + 40.0
	var bar_y := box.position.y + 28.0
	var bar_w := 160.0
	var bar_h := 11.0
	w.draw_rect(Rect2(bar_x, bar_y, bar_w, bar_h), Color("#152030"))
	var fill_frac := clampf((vlv + 0.35) / 2.35, 0.14, 1.0)
	var fill_col := Color("#54a8c4").lerp(Color("#1f78d8"), vlv * 0.5)
	w.draw_rect(Rect2(bar_x + 1.0, bar_y + 1.0, (bar_w - 2.0) * fill_frac, bar_h - 2.0), fill_col)
	# Tier dividers
	w.draw_line(Vector2(bar_x + bar_w * 0.33, bar_y), Vector2(bar_x + bar_w * 0.33, bar_y + bar_h), Color(0.04, 0.07, 0.13, 0.9), 1.5)
	w.draw_line(Vector2(bar_x + bar_w * 0.66, bar_y), Vector2(bar_x + bar_w * 0.66, bar_y + bar_h), Color(0.04, 0.07, 0.13, 0.9), 1.5)

	# LOW / MID / HIGH tick labels
	var ticks := ["LOW", "MID", "HIGH"]
	for ti in range(3):
		var tx := bar_x + float(ti) * 56.0 + 4.0
		var tcol: Color = lv_cols[ti] if ti == lv else Color("#c2d1e3")
		w.draw_string(ThemeDB.fallback_font, Vector2(tx, box.position.y + 53.0), ticks[ti], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, tcol)


# Keep the approval label clear of the hero on the return trip.
static func _draw_lever_hint(w, sr: SpireRoom, era: int, origin: Vector2) -> void:
	var hint: Dictionary = w.map_data.spire_switch_hint
	for lever in sr.switches:
		if lever.id != hint.id: continue
		var on := bool(lever.timeline[era])
		var active: bool = era in lever.eras
		var accent := Color("#79ffb4") if on else Color("#ffd269")
		var ink := Color("#141323")
		var at := origin + Vector2(lever.at) * 32 + Vector2(16, 16)
		var panel := Rect2(10, 86 if sr.hero_cell(w).y >= 10 else 344, 156, 74)
		w.draw_rect(panel, ink)
		w.draw_rect(panel, accent, false, 2)
		var status := str(hint.label) + ("  ON" if on else "  OFF")
		var cue := "Shift to Past" if not on else "Approval carried"
		if active:
			cue = "Confirm to flip" if sr._is_adjacent(sr.hero_cell(w), lever.at) else "Stand beside it"
		w.draw_string(ThemeDB.fallback_font, panel.position + Vector2(8, 22), status, HORIZONTAL_ALIGNMENT_CENTER, 140, 14, accent)
		w.draw_string(ThemeDB.fallback_font, panel.position + Vector2(8, 43), cue, HORIZONTAL_ALIGNMENT_CENTER, 140, 12, Color.WHITE)
		var held := sr.block_at_cell(sr.plates[0].at, SpireRoom.ERA_FUTURE) >= 0
		w.draw_string(ThemeDB.fallback_font, panel.position + Vector2(8,63), "Weight set" if held else "Weight needed", HORIZONTAL_ALIGNMENT_CENTER, 140, 12, Color("#79ffb4") if held else Color("#ffd269"))
		# The map lever can be under a party sprite. Repeat its pose above the label.
		_draw_lever(w, panel.position + Vector2(78, -16), on, accent, ink)
		_draw_lever(w, at, on, accent, ink)
		w.draw_colored_polygon(PackedVector2Array([at+Vector2(-24,-6), at+Vector2(-16,0), at+Vector2(-24,6)]), accent)


static func _draw_lever(w, at: Vector2, on: bool, accent: Color, ink: Color) -> void:
	# A tilted handle and explicit ON/OFF keep the state readable without hue.
	w.draw_circle(at, 15, ink)
	w.draw_arc(at, 14, 0, TAU, 32, accent, 2, true)
	var tip := at + Vector2(6 if on else -6, -6)
	w.draw_line(at + Vector2(0, 7), tip, Color.WHITE, 4, true)
	w.draw_circle(tip, 5, accent)
	w.draw_rect(Rect2(at + Vector2(-8, 6), Vector2(16, 4)), accent)



# The two tutorial offices share a brass-trimmed aisle. Desk banks use the
# solid wall runs in the proof grids, so decoration never changes collision.
static func _foyer_office(w, sr: SpireRoom, origin: Vector2, objects: Array) -> void:
	var bridge := sr.floor_num == 2
	var desk := AssetStore.get_v2_tex("future/desk.png")
	var terminal := _spire_tex("terminal.png")
	var pillar := _spire_tex("wing1-pillar-present.png")
	var carpet := AssetStore.get_v2_tex("future/tower/carpet-variants.png")
	var banks := [Vector3i(5,3,4), Vector3i(19,3,4), Vector3i(4,6,3), Vector3i(21,6,3),
			Vector3i(4,10,3), Vector3i(21,10,3), Vector3i(5,13,4), Vector3i(19,13,4)]
	if bridge:
		banks = [Vector3i(3,4,3), Vector3i(8,4,3), Vector3i(17,4,3), Vector3i(22,4,3),
				Vector3i(5,13,3), Vector3i(19,13,3), Vector3i(24,13,3), Vector3i(21,10,3)]
	# Blueprint paper and brass rails line the edges of the unfinished span.
	if bridge:
		for y in range(1, sr.h - 1):
			if y == 8: continue
			var lip := origin + Vector2(13 * 32, y * 32)
			w.draw_rect(Rect2(lip, Vector2(64,32)), Color("#17356888"))
			for edge in [0, 60]:
				w.draw_rect(Rect2(lip + Vector2(edge,0), Vector2(4,32)), Color("#563d39"))
				w.draw_rect(Rect2(lip + Vector2(edge+1,0), Vector2(2,32)), Color("#bb8444"))
				w.draw_rect(Rect2(lip + Vector2(edge-1,12), Vector2(6,7)), Color("#f3d58b"))
			for x in [8, 24, 40, 56]:
				w.draw_rect(Rect2(lip + Vector2(x,15), Vector2(1,1)), Color("#7398be"))
	var aisles := [Vector2i(3,14), Vector2i(15,24)] if not bridge else [Vector2i(5,13), Vector2i(15,20)]
	for aisle in aisles:
		var start := origin + Vector2(aisle.x * 32, 256)
		var length: int = (aisle.y - aisle.x) * 32
		for i in range(aisle.x, aisle.y):
			var pos := origin + Vector2(i * 32, 256)
			w.draw_texture_rect_region(carpet, Rect2(pos, Vector2(32,32)), Rect2((i % 3)*32,0,32,32))
			if bridge:
				w.draw_rect(Rect2(pos, Vector2(32,32)), Color("#174767c9"))
			if i % 2 == 0:
				for j in [-2,-1,0,1,2]:
					var dx := 6 - 3 * absi(j)
					for side in [-1,1]:
						w.draw_rect(Rect2(pos + Vector2(15 + side*dx,15 + 3*j),Vector2(3,3)), Color("#659bab") if bridge else Color("#ac6e51"))
		for row in [1, 28]:
			w.draw_rect(Rect2(start + Vector2(0,row), Vector2(length,3)), Color("#452334"))
			w.draw_rect(Rect2(start + Vector2(1,row+1), Vector2(length-2,1)), Color("#efc375"))
	for bank in banks:
		var at := origin + Vector2(bank.x,bank.y)*32
		var span: int = bank.z * 32
		w.draw_rect(Rect2(at + Vector2(1,27), Vector2(span,10)), Color(0,0,0,0.32))
		for i in bank.z:
			w.draw_texture(desk, at + Vector2(i*32,0))
		var left: bool = bank.x < 14
		var screen := at + Vector2(16 if left else span-16, 16)
		objects.append({"tex":terminal,"pos":screen-Vector2(20,47),"size":Vector2(40,52),"y":screen.y})
		# Stacks of unsigned forms and a red approval stamp.
		var paper := at + Vector2(span-28 if left else 9, 4)
		w.draw_rect(Rect2(paper + Vector2(3,2), Vector2(16,16)), Color("#9b6339"))
		w.draw_rect(Rect2(paper, Vector2(16,15)), Color("#f3deb1"))
		for row in [2,5,8]:
			w.draw_rect(Rect2(paper + Vector2(2,row), Vector2(10,1)), Color("#8b725e"))
		w.draw_rect(Rect2(paper + Vector2(10,10), Vector2(4,3)), Color("#b34037"))
	var columns := [Vector2i(12,3),Vector2i(16,3),Vector2i(12,13),Vector2i(16,13)]
	if bridge:
		columns = [Vector2i(4,8),Vector2i(23,8),Vector2i(8,11),Vector2i(20,10)]
	for cell in columns:
		var foot := origin + Vector2(cell)*32 + Vector2(16,32)
		objects.append({"tex":pillar,"pos":foot-Vector2(24,80),"size":Vector2(48,80),"y":foot.y})


# Keep the raised face inside the blocked cell. Only exposed sides get an
# outline, so adjacent wall cells read as a continuous barrier.
static func _future_wall_edges(w, rect: Rect2, north: bool, east: bool, south: bool, west: bool) -> void:
	var ink := Color("#0a1124")
	var x := rect.position.x
	var y := rect.position.y
	var size := rect.size.x
	var depth := 9.0 if size == 32 else 5.0
	if south:
		var lip := rect.end.y - depth
		w.draw_rect(Rect2(x, lip, size, depth), ink)
		w.draw_rect(Rect2(x + 1, lip + 2, size - 2, depth - 3), Color("#182644"))
		w.draw_rect(Rect2(x, lip, size, 1), Color("#82b8d6"))
		w.draw_rect(Rect2(x + 2, lip + 2, 2, depth - 3), Color("#354b6a"))
	if north:
		w.draw_rect(Rect2(x, y, size, 2), ink)
		w.draw_rect(Rect2(x, y + 2, size, 1), Color("#92cbe2"))
	if west:
		w.draw_rect(Rect2(x, y, 2, size), ink)
	if east:
		w.draw_rect(Rect2(rect.end.x - 2, y, 2, size), ink)


# Paint on the receiving row, after its floor texture, before puzzle objects.
static func _future_wall_shadow(w, rect: Rect2) -> void:
	var size := rect.size.x
	w.draw_rect(Rect2(rect.position, Vector2(size, size / 8)), Color("#0a11244d"))
	w.draw_rect(Rect2(rect.position, Vector2(size, size / 16)), Color("#0a11245c"))


static func _draw_puzzle_room(w, sr: SpireRoom, wing: int, era: int, ox: float, oy: float,
		floor_cols: Array, floor_alt: Array, wall_cols: Array, wall_top: Array, era_accent: Array,
		floor_tex: Texture2D, wall_tex: Texture2D, bridge_tex: Texture2D, gap_tex: Texture2D,
		block_tex: Texture2D, plate_tex: Texture2D,
		key_tex: Texture2D, lens_tex: Texture2D, objects: Array, lock: Dictionary) -> void:
	var cs := float(sr.cell_scale) * 16.0  # 32.0 px per puzzle cell!
	var hc := sr.hero_cell(w)
	var lit := sr.compute_light(era, hc)
	var era_tag: String = ["past", "present", "future"][era]
	var valve_tex := _spire_tex("wing2-valve-%s.png" % era_tag)
	var plat_tex := _spire_tex("wing2-raft-%s.png" % era_tag)
	var water_tex := _spire_tex("wing2-water-%s.png" % era_tag)
	var basin_tex := _spire_tex("wing2-basin-%s.png" % era_tag)
	var ice_tex := _spire_tex("wing2-ice.png")
	var mark1_tex := _spire_tex("wing2-mark-1.png")
	var mark2_tex := _spire_tex("wing2-mark-2.png")
	var book_tex := _spire_tex("wing2-float-book.png")
	var crate_tex := _spire_tex("wing2-float-crate.png")

	# 1. Base per-era terrain grid (# . = o ~ I) + v2 water level / platforms / floats
	for cy in range(sr.h):
		for cx in range(sr.w):
			var cell := Vector2i(cx, cy)
			var raw_t := sr.raw_grid_char(cell, era)
			var pos := Vector2(float(cx) * cs + ox, float(cy) * cs + oy)
			var rect := Rect2(pos, Vector2(cs, cs))
			var checker := ((cx + cy) & 1) == 0

			if raw_t == "#":
				if wall_tex != null:
					w.draw_texture_rect(wall_tex, rect, false)
				else:
					w.draw_rect(rect, wall_cols[era] if checker else wall_cols[era].darkened(0.12))
					w.draw_rect(Rect2(pos + Vector2(2, 2), Vector2(cs - 4, cs - 4)), wall_cols[era].lightened(0.06), false, 1.0)
					if sr.raw_grid_char(Vector2i(cx, cy + 1), era) != "#":
						w.draw_rect(Rect2(pos + Vector2(0, cs - 10), Vector2(cs, 10)), wall_top[era])
						w.draw_line(pos + Vector2(0, cs - 10), pos + Vector2(cs, cs - 10), era_accent[era], 2.0)
						w.draw_rect(Rect2(pos + Vector2(0, cs), Vector2(cs, 5)), Color(0, 0, 0, 0.30))
				if era == SpireRoom.ERA_FUTURE:
					_future_wall_edges(w, rect, sr.raw_grid_char(cell + Vector2i.UP, era) != "#",
						sr.raw_grid_char(cell + Vector2i.RIGHT, era) != "#",
						sr.raw_grid_char(cell + Vector2i.DOWN, era) != "#",
						sr.raw_grid_char(cell + Vector2i.LEFT, era) != "#")
				continue

			if raw_t == "o":
				if gap_tex != null:
					w.draw_texture_rect(gap_tex, rect, false)
				else:
					w.draw_rect(rect, Color("#0d0f18"))
					w.draw_rect(Rect2(pos + Vector2(2, 2), Vector2(cs - 4, cs - 4)), Color("#07080e"))
					w.draw_rect(Rect2(pos, Vector2(cs, 3)), Color("#252938"))
			elif raw_t == "~":
				var th := int(sr.water_thresholds.get(cell, 0))
				var vlv := clampf(sr.visual_water_level, 0.0, 2.0)
				if sr.is_v2 and sr.is_water_dry(cell):
					if basin_tex != null:
						w.draw_texture_rect(basin_tex, rect, false)
					else:
						var dcol: Color = floor_cols[era].darkened(0.14) if checker else floor_alt[era].darkened(0.14)
						w.draw_rect(rect, dcol)
						w.draw_rect(Rect2(pos + Vector2(2, 2), Vector2(cs - 4, cs - 4)), Color(0.32, 0.62, 0.72, 0.42), false, 1.5)
					# Smooth draining water veil while water lowers off this shelf!
					if sr.water_anim_t > 0.0 and vlv > float(th) - 1.0:
						var drain_a := clampf(vlv - float(th - 1), 0.0, 1.0) * 0.62
						w.draw_rect(rect, Color(0.16, 0.56, 0.80, drain_a))
						var foam_y := pos.y + cs * clampf(1.0 - drain_a, 0.15, 0.88)
						w.draw_line(Vector2(pos.x + 2, foam_y), Vector2(pos.x + cs - 2, foam_y), Color(0.84, 0.97, 1.0, drain_a), 2.0)
					var mtex: Texture2D = mark1_tex if th == 1 else (mark2_tex if th == 2 else null)
					if mtex != null:
						w.draw_texture_rect(mtex, rect, false)
					elif th > 0:
						w.draw_string(ThemeDB.fallback_font, pos + Vector2(3, 11), SpireRoom.water_level_name(th), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.75, 0.90, 0.98, 0.70))
				else:
					var world := Vector2(cx, cy) * cs
					WATER.draw(w, "library-" + era_tag, rect, world, w.anim_t)
					# A lost page (Past) or a lump of ice (Future) drifts here and there.
					var hsh := posmod(cx * 73 + cy * 151 + cx * cy * 7, 23)
					if hsh < 3 and water_tex != null and era != SpireRoom.ERA_PRESENT:
						var bit := Rect2(17, 18, 11, 6) if era == SpireRoom.ERA_FUTURE else Rect2(18, 22, 8, 6)
						w.draw_texture_rect_region(water_tex, Rect2(pos + Vector2(3 + hsh * 8, 6 + (cx * 5 + cy * 3) % 18 + roundf(sin(w.anim_t * 1.7 + float(hsh + cx)))), bit.size), bit)
					# On-map depth tinting (shallow turquoise at LOW -> rich teal at MID -> deep abyssal blue at HIGH)
					var depth := clampf(vlv - float(th) + 1.0, 0.0, 3.0)
					var tint_col: Color
					if depth < 1.35:
						tint_col = Color(0.32, 0.82, 0.92, 0.22)
					elif depth < 2.35:
						tint_col = Color(0.08, 0.42, 0.68, 0.36)
					else:
						tint_col = Color(0.03, 0.14, 0.40, 0.52)
					w.draw_rect(rect, tint_col)
					if sr.water_anim_t > 0.0:
						var flow_a := (sr.water_anim_t / SpireRoom.WATER_ANIM_DURATION) * 0.48
						var fy := pos.y + fposmod(w.anim_t * (32.0 if sr.water_anim_dir < 0 else -32.0) + float(cx * 7), cs)
						w.draw_line(Vector2(pos.x + 2, fy), Vector2(pos.x + cs - 2, fy), Color(0.86, 0.98, 1.0, flow_a), 2.0)
					if sr.is_v2 and sr.water_thresholds.has(cell):
						var mtex2: Texture2D = mark1_tex if th == 1 else (mark2_tex if th == 2 else null)
						if mtex2 != null:
							# The depth gauge stands along the banks, on every other cell: no grid of signs on open water.
							var bank := false
							for d: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
								if sr.raw_grid_char(cell + d, era) != "~" or int(sr.water_thresholds.get(cell + d, 0)) != th: bank = true
							if bank and (cx + cy) % 2 == 0:
								w.draw_texture_rect(mtex2, rect, false)
						elif th > 0:
							w.draw_string(ThemeDB.fallback_font, pos + Vector2(3, 11), SpireRoom.water_level_name(th), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.85, 0.96, 1.0, 0.60))
				# Past floating books / crates — visibly rise & bob on water, sink onto dry shelves!
				if sr.is_v2 and sr.has_float_at(cell, era):
					var fl_kind := "book"
					for fl in sr.floats:
						if fl["at"] == cell:
							fl_kind = str(fl.get("kind", "book"))
					var is_floating := not sr.is_water_dry(cell)
					var float_lift := (-2.5 * vlv + sin(w.anim_t * 3.8 + float(cx + cy)) * 2.2) if is_floating else 2.5
					var fpos := pos + Vector2(0.0, float_lift)
					if is_floating:
						# Animated water ripple ring beneath floating book/crate
						var rad := 10.5 + sin(w.anim_t * 3.8 + float(cx)) * 1.8
						w.draw_arc(pos + Vector2(cs * 0.5, cs * 0.62), rad, 0.0, TAU, 16, Color(0.75, 0.96, 1.0, 0.55), 1.5)
					else:
						# Resting ground shadow on dry shelf
						w.draw_rect(Rect2(pos + Vector2(5, cs - 6), Vector2(cs - 10, 4)), Color(0.0, 0.0, 0.0, 0.30))
					var ftex: Texture2D = crate_tex if (fl_kind == "crate" and crate_tex != null) else book_tex
					if ftex != null:
						w.draw_texture_rect(ftex, Rect2(fpos, Vector2(cs, cs)), false)
					else:
						w.draw_rect(Rect2(fpos + Vector2(3, 5), Vector2(cs - 6, cs - 10)), Color("#7a2d3a"))
						w.draw_rect(Rect2(fpos + Vector2(6, 7), Vector2(cs - 12, cs - 14)), Color("#f2e3bc"))
						w.draw_line(fpos + Vector2(16, 7), fpos + Vector2(16, 25), Color("#9c8359"), 2.0)
			elif raw_t == "I":
				if ice_tex != null:
					w.draw_texture_rect(ice_tex, rect, false)
				else:
					w.draw_rect(rect, Color("#9fe0fa"))
					w.draw_rect(Rect2(pos + Vector2(1, 1), Vector2(cs - 2, cs - 2)), Color("#c8f2ff"), false, 1.5)
					w.draw_line(pos + Vector2(5, 7), pos + Vector2(19, 7), Color("#ffffff"), 2.0)
					w.draw_line(pos + Vector2(11, 22), pos + Vector2(27, 22), Color("#dff9ff"), 1.5)
			elif raw_t == "=":
				if bridge_tex != null:
					w.draw_texture_rect(bridge_tex, rect, false)
				else:
					var plank_col := Color("#9f6f3c") if era == SpireRoom.ERA_PAST else (Color("#7e7468") if era == SpireRoom.ERA_PRESENT else Color("#6a8ba3"))
					var seam_col := plank_col.darkened(0.35)
					w.draw_rect(rect, Color("#11131d"))
					w.draw_rect(Rect2(pos + Vector2(0, 2), Vector2(cs, cs - 4)), plank_col)
					for py_off in [8.0, 16.0, 24.0]:
						w.draw_line(pos + Vector2(0, py_off), pos + Vector2(cs, py_off), seam_col, 2.0)
					w.draw_rect(Rect2(pos + Vector2(0, 2), Vector2(cs, 3)), plank_col.lightened(0.25))
			else:
				if floor_tex != null:
					w.draw_texture_rect(floor_tex, rect, false)
				else:
					w.draw_rect(rect, floor_cols[era] if checker else floor_alt[era])
					w.draw_rect(Rect2(pos, Vector2(cs, cs)), Color(0, 0, 0, 0.06), false, 1.0)

			if sr.is_seed_bridge_active(cell, era):
				w.draw_rect(Rect2(pos + Vector2(0, 3), Vector2(cs, cs - 6)), Color("#5c4429"))
				w.draw_rect(Rect2(pos + Vector2(2, 6), Vector2(cs - 4, cs - 12)), Color("#458a3c"))
				w.draw_line(pos + Vector2(2, 12), pos + Vector2(cs - 2, 12), Color("#73bd59"), 2.0)
				w.draw_line(pos + Vector2(4, 20), pos + Vector2(cs - 4, 20), Color("#37692e"), 2.0)
			if era == SpireRoom.ERA_FUTURE and cy > 0 and sr.raw_grid_char(cell + Vector2i.UP, era) == "#":
				_future_wall_shadow(w, rect)

	if w.map_data.has("spire_foyer_offset"):
		_foyer_office(w, sr, Vector2(ox,oy), objects)
	else:
		# Terminals, card catalogues and machinery mark the ends of wall bays.
		var fixture := _spire_tex("terminal.png" if wing == 1 else "wing%d-pillar-%s.png" % [wing, era_tag])
		if fixture != null:
			for y in range(2, sr.h - 1):
				for x in range(1, sr.w - 1):
					if (x + y + sr.floor_num) % 3 != 0: continue
					if sr.grids[era][y][x] != "#" or sr.grids[era][y+1][x] != ".": continue
					var at := Vector2(ox,oy) + Vector2(x,y)*32
					w.draw_texture_rect(fixture, Rect2(at, Vector2(32,32)), false)
	if wing == 3 or not sr.emitters.is_empty():
		w.gear_floor.machines(w, sr, era_tag, Vector2(ox,oy))

	# 1b. Wing II Floating Platforms / Reading Rafts (smoothly slide & bob as water rises/falls!)
	if sr.is_v2 and not sr.platforms.is_empty():
		var vlv_p := clampf(sr.visual_water_level, 0.0, 2.0)
		var anim_t_norm := 1.0 - clampf(sr.water_anim_t / SpireRoom.WATER_ANIM_DURATION, 0.0, 1.0)
		var smooth_t := anim_t_norm * anim_t_norm * (3.0 - 2.0 * anim_t_norm)
		for pl in sr.platforms:
			if era not in pl["eras"]:
				continue
			var cur_c: Vector2i = pl["positions"][clampi(sr.water_level, 0, 2)]
			if cur_c == Vector2i(-1, -1):
				continue
			var prev_c: Vector2i = pl["positions"][clampi(sr.water_prev_level, 0, 2)]
			var draw_cell := Vector2(cur_c)
			if sr.water_anim_t > 0.0 and prev_c != Vector2i(-1, -1):
				draw_cell = Vector2(prev_c).lerp(Vector2(cur_c), smooth_t)
			var r_lift := -2.0 * vlv_p + sin(w.anim_t * 3.2 + draw_cell.x) * 1.8
			var rpos := Vector2(draw_cell.x * cs + ox, draw_cell.y * cs + oy + r_lift)
			# Wake ripple beneath raft
			w.draw_rect(Rect2(rpos + Vector2(1, cs - 4 - r_lift * 0.4), Vector2(cs - 2, 4)), Color(0.70, 0.95, 1.0, 0.42))
			if plat_tex != null:
				w.draw_texture_rect(plat_tex, Rect2(rpos, Vector2(cs, cs)), false)
			else:
				w.draw_rect(Rect2(rpos + Vector2(2, 3), Vector2(cs - 4, cs - 6)), Color("#96683a"))
				w.draw_rect(Rect2(rpos + Vector2(4, 5), Vector2(cs - 8, cs - 10)), Color("#bf8b52"))
				w.draw_line(rpos + Vector2(4, 12), rpos + Vector2(cs - 4, 12), Color("#6e4822"), 2.0)
				w.draw_line(rpos + Vector2(4, 20), rpos + Vector2(cs - 4, 20), Color("#6e4822"), 2.0)

	if wing == 2:
		_archive_routes(w, sr, era, Vector2(ox,oy), lit)
	# 2. Doors
	for d in sr.doors:
		if not lock.is_empty() and d.id == lock.door.id: continue
		var dt: Vector2i = d["at"]
		var pos := Vector2(float(dt.x) * cs + ox, float(dt.y) * cs + oy)
		var in_era: bool = era in d["eras"]
		if d.open_when is Dictionary and d.open_when.has("key") and not sr.room_key_taken:
			_tag(w, pos + Vector2(16,-11), "PASS", Color("#ffdf86"))
		if wing == 3 and in_era:
			var gate := _spire_tex("wing3-door-%s.png" % era_tag)
			var frame := int(sr.eval_cond(d.open_when,hc,era,lit))
			w.draw_texture_rect_region(gate, Rect2(pos,Vector2(32,32)), Rect2(frame*32,0,32,32))
			continue
		if not in_era:
			w.draw_rect(Rect2(pos + Vector2(0, 0), Vector2(5, cs)), era_accent[era].darkened(0.2))
			w.draw_rect(Rect2(pos + Vector2(cs - 5, 0), Vector2(5, cs)), era_accent[era].darkened(0.2))
		else:
			var is_open := sr.eval_cond(d["open_when"], hc, era, lit)
			if is_open:
				w.draw_rect(Rect2(pos + Vector2(0, 0), Vector2(5, cs)), Color("#54e386"))
				w.draw_rect(Rect2(pos + Vector2(cs - 5, 0), Vector2(5, cs)), Color("#54e386"))
			else:
				w.draw_rect(Rect2(pos + Vector2(1, 1), Vector2(cs - 2, cs - 2)), Color("#434d63"))
				w.draw_rect(Rect2(pos + Vector2(4, 4), Vector2(cs - 8, cs - 8)), Color("#262c3b"))
				w.draw_line(pos + Vector2(4, 10), pos + Vector2(cs - 4, 10), Color("#5c6882"), 2.0)
				w.draw_line(pos + Vector2(4, 22), pos + Vector2(cs - 4, 22), Color("#5c6882"), 2.0)
				w.draw_circle(pos + Vector2(cs * 0.5, cs * 0.5), 4.0, Color("#ff5959"))

	# 3. Pressure plates
	for p in sr.plates:
		if era not in p["eras"]:
			# A dashed target previews the future destination without signalling weight.
			var target := Vector2(p.at) * cs + Vector2(ox+16,oy+16)
			for corner in [Vector2(-1,-1), Vector2(1,-1), Vector2(1,1), Vector2(-1,1)]:
				var end: Vector2 = target + corner * 11
				w.draw_line(end, end - Vector2(corner.x*7,0), Color("#ffce60"), 2)
				w.draw_line(end, end - Vector2(0,corner.y*7), Color("#ffce60"), 2)
			continue
		var pt: Vector2i = p["at"]
		var pos := Vector2(float(pt.x) * cs + ox, float(pt.y) * cs + oy)
		var down := sr.is_plate_pressed(p, hc, era)
		if plate_tex != null and plate_tex.get_width() >= 32:
			w.draw_texture_rect_region(plate_tex, Rect2(pos + Vector2(4, 4), Vector2(cs - 8, cs - 8)), Rect2(16 if down else 0, 0, 16, 16))
		else:
			w.draw_rect(Rect2(pos + Vector2(4, 4), Vector2(cs - 8, cs - 8)), Color("#34c96d") if down else Color("#cf8e30"))
			w.draw_rect(Rect2(pos + Vector2(8, 8), Vector2(cs - 16, cs - 16)), Color("#9cf7bc") if down else Color("#fae084"))

	# 3b. Wing II Valves (3-frame 96x40 sheet, 32x40 per frame = level 0/1/2, anchor (16, 37))
	for vl in sr.valves:
		var vt: Vector2i = vl["at"]
		var pos := Vector2(float(vt.x) * cs + ox, float(vt.y) * cs + oy)
		var active: bool = era in vl["eras"]
		var lv_idx := clampi(int(vl["level"]), 0, 2)
		var is_cur: bool = (sr.water_level == lv_idx)
		if valve_tex != null and valve_tex.get_width() >= 96:
			var vfoot := pos + Vector2(cs * 0.5, cs - 2.0)
			w.draw_texture_rect_region(valve_tex, Rect2(vfoot - Vector2(16.0, 37.0), Vector2(32.0, 40.0)), Rect2(32.0 * float(lv_idx), 0.0, 32.0, 40.0), Color.WHITE if active else Color(0.55, 0.60, 0.70, 0.65))
		elif valve_tex != null:
			var vfoot2 := pos + Vector2(cs * 0.5, cs - 2.0)
			w.draw_texture_rect(valve_tex, Rect2(vfoot2 - Vector2(16.0, 37.0), Vector2(32.0, 40.0)), false, Color.WHITE if active else Color(0.55, 0.60, 0.70, 0.65))
		else:
			w.draw_circle(pos + Vector2(16, 16), 11.0, Color("#243340"))
			w.draw_circle(pos + Vector2(16, 16), 8.0, Color("#5ce0b8") if is_cur else (Color("#e09c3e") if active else Color("#5b626e")))
			w.draw_circle(pos + Vector2(16, 16), 3.0, Color("#18222c"))
		if is_cur and active:
			w.draw_arc(pos + Vector2(16, 16), 13.0, 0.0, TAU, 16, Color("#78f5c4"), 1.5)
		if sr.floor_num == 14:
			var action := "RAISE" if lv_idx == 1 else "LOWER"
			_tag(w, pos + Vector2(16, -16), action, Color("#ffdf86") if active else Color("#9aa3b2"))
			continue
		var lv_tag := SpireRoom.water_level_name(lv_idx)
		w.draw_rect(Rect2(pos + Vector2(3, 1), Vector2(26, 11)), Color(0.05, 0.08, 0.14, 0.84))
		w.draw_string(ThemeDB.fallback_font, pos + Vector2(5, 10), lv_tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("#78f5c4") if (is_cur and active) else (Color("#fff5c0") if active else Color("#9aa3b2")))

	# 4. Switches
	for s in sr.switches:
		if not lock.is_empty() and s.id == lock.lever.id and era in s.eras: continue
		if s.id == w.map_data.get("spire_switch_hint", {}).get("id", ""): continue
		var st: Vector2i = s["at"]
		var pos := Vector2(float(st.x) * cs + ox, float(st.y) * cs + oy)
		var on := bool(s["timeline"][era])
		var active: bool = era in s["eras"]
		if active:
			w.draw_rect(Rect2(pos + Vector2(6, 8), Vector2(cs - 12, cs - 12)), Color("#2b2622"))
			w.draw_rect(Rect2(pos + Vector2(11, 5), Vector2(10, 18)), Color("#5be888") if on else Color("#e8a445"))
			w.draw_circle(pos + Vector2(16, 9 if on else 19), 4.0, Color("#d4ffe0") if on else Color("#ffe1a6"))
		else:
			w.draw_rect(Rect2(pos + Vector2(9, 11), Vector2(14, 10)), Color(0.20, 0.22, 0.28, 0.7))
			w.draw_circle(pos + Vector2(16, 16), 3.0, Color("#5be888") if on else Color("#666a78"))

	if not lock.is_empty():
		_draw_seed_lock(w,lock,Vector2(ox,oy),cs,era)

	# 5. Reset lever
	if sr.has_reset_obj and (era in sr.reset_eras):
		var rp := Vector2(float(sr.reset_at.x) * cs + ox, float(sr.reset_at.y) * cs + oy)
		w.draw_rect(Rect2(rp + Vector2(3, 18), Vector2(14, 11)), Color("#302c3d"))
		w.draw_rect(Rect2(rp + Vector2(8, 12), Vector2(4, 10)), Color("#f26d5b"))
		# A return arrow on a dark round cap stays visible on ice and stone.
		var cap := rp + Vector2(10, 9)
		w.draw_circle(cap, 9, Color("#241d31"))
		var gold := Color("#ffe09e")
		w.draw_arc(cap, 5, -PI / 2, PI, 20, gold, 2, true)
		w.draw_colored_polygon(PackedVector2Array([cap + Vector2(-4,-5),
			cap + Vector2(1,-9), cap + Vector2(1,-1)]), gold)

	# 6. Seeds / Saplings / Trees / Stumps
	var seed_tex := _spire_tex("seed.png")
	var sapling_tex := _spire_tex("sapling.png")
	var tree_tex := _spire_tex("tree.png")
	var stump_tex := _spire_tex("stump.png")
	for sd in sr.seeds:
		var st: Vector2i = sd["at"]
		var pos := Vector2(float(st.x) * cs + ox, float(st.y) * cs + oy)
		var planted := bool(sd["planted"])
		var ptex: Texture2D = null
		if not planted:
			ptex = seed_tex
		elif era == SpireRoom.ERA_PAST:
			ptex = sapling_tex
		elif era == SpireRoom.ERA_PRESENT:
			ptex = tree_tex
		else:
			ptex = stump_tex
		if ptex != null:
			var bcenter := pos + Vector2(cs * 0.5, cs)
			objects.append({"y": bcenter.y - 2.0, "pos": bcenter - Vector2(16.0, 61.0), "size": Vector2(32.0, 64.0), "tex": ptex})

	# 7. Optional FORMAT v1/v2 chests
	for c in sr.chests:
		if era not in c["eras"]:
			continue
		var ct: Vector2i = c["at"]
		var pos := Vector2(float(ct.x) * cs + ox, float(ct.y) * cs + oy)
		var claimed := GameState.flags.has("SPIRE_CHEST_" + str(c["id"]))
		var unlocked := sr.eval_cond(c["open_when"], hc, era, lit)
		var body_col := Color("#5e5a55") if claimed else (Color("#d9992b") if unlocked else Color("#6e4c36"))
		w.draw_rect(Rect2(pos + Vector2(5, 8), Vector2(22, 18)), Color("#1a1410"))
		w.draw_rect(Rect2(pos + Vector2(7, 10), Vector2(18, 14)), body_col)
		w.draw_rect(Rect2(pos + Vector2(14, 14), Vector2(4, 6)), Color("#8cf5ae") if unlocked and not claimed else Color("#e6d8a8"))

	# 8. Pushable blocks
	for b in sr.blocks:
		var bt: Vector2i = b["pos"][era]
		if bt == Vector2i(-1, -1):
			continue
		var pos := Vector2(float(bt.x) * cs + ox, float(bt.y) * cs + oy)
		if block_tex != null:
			objects.append({"y": pos.y + cs - 2, "pos": pos + Vector2(0, -6), "size": Vector2(cs, cs + 6), "tex": block_tex})
		else:
			var bcol := Color("#c99949") if era == 0 else (Color("#928d85") if era == 1 else Color("#71a9cf"))
			w.draw_rect(Rect2(pos + Vector2(3, 4), Vector2(cs - 6, cs - 6)), Color("#141118"))
			w.draw_rect(Rect2(pos + Vector2(5, 6), Vector2(cs - 10, cs - 10)), bcol)

	# 9. Key & Era Lens pickups
	var bob := roundf(sin(w.anim_t * 4.5) * 3.0)
	if sr.has_key_obj and not sr.room_key_taken and (era in sr.key_eras):
		var kp := Vector2(float(sr.key_at.x) * cs + ox, float(sr.key_at.y) * cs + oy + bob)
		if key_tex != null:
			w.draw_texture_rect(key_tex, Rect2(kp + Vector2(2, 2), Vector2(28, 28)), false)
		else:
			w.draw_circle(kp + Vector2(16, 16), 10.0, Color(1.0, 0.86, 0.28, 0.40))
			w.draw_circle(kp + Vector2(16, 12), 5.0, Color("#ffd84d"))
	if sr.has_lens_obj and not sr.room_lens and (era in sr.lens_eras):
		var ep := Vector2(float(sr.lens_at.x) * cs + ox, float(sr.lens_at.y) * cs + oy + bob)
		if lens_tex != null:
			w.draw_texture_rect(lens_tex, Rect2(ep + Vector2(2, 2), Vector2(28, 28)), false)
		else:
			w.draw_circle(ep + Vector2(16, 16), 11.0, Color(0.50, 0.88, 1.0, 0.45))


static func _draw_free_room(w, sr: SpireRoom, era: int, ox: float, oy: float,
		floor_cols: Array, floor_alt: Array, wall_cols: Array, wall_top: Array, era_accent: Array,
		floor_tex: Texture2D, wall_tex: Texture2D, pillar_tex: Texture2D, objects: Array) -> void:
	var min_x: int = maxi(0, int(w.cam_offset.x / 8) - 2)
	var max_x: int = mini(w.map_w, int((w.cam_offset.x + 384) / 8) + 2)
	var min_y: int = maxi(0, int(w.cam_offset.y / 8) - 6)
	var max_y: int = mini(w.map_h, int((w.cam_offset.y + 216) / 8) + 6)
	for y in range(min_y, max_y):
		for x in range(min_x, max_x):
			var raw_ch: String = w._raw_tile_char(x, y)
			var pos := Vector2(x * 16 + ox, y * 16 + oy)
			var rect := Rect2(pos, Vector2(16, 16))
			var checker := ((x + y) & 1) == 0
			if raw_ch in ["O", "#"]:
				if wall_tex != null:
					var src := Rect2(posmod(x, 2) * 16, posmod(y, 2) * 16, 16, 16)
					w.draw_texture_rect_region(wall_tex, rect, src)
				else:
					w.draw_rect(rect, wall_cols[era] if checker else wall_cols[era].darkened(0.14))
					if w._raw_tile_char(x, y + 1) not in ["O", "#"]:
						w.draw_rect(Rect2(pos + Vector2(0, 10), Vector2(16, 6)), wall_top[era])
						w.draw_line(pos + Vector2(0, 10), pos + Vector2(16, 10), era_accent[era], 2)
						w.draw_rect(Rect2(pos + Vector2(0, 16), Vector2(16, 4)), Color(0, 0, 0, 0.28))
				if era == SpireRoom.ERA_FUTURE:
					_future_wall_edges(w, rect, w._raw_tile_char(x, y - 1) not in ["O", "#"],
						w._raw_tile_char(x + 1, y) not in ["O", "#"],
						w._raw_tile_char(x, y + 1) not in ["O", "#"],
						w._raw_tile_char(x - 1, y) not in ["O", "#"])
				continue
			if floor_tex != null:
				var src := Rect2(posmod(x, 2) * 16, posmod(y, 2) * 16, 16, 16)
				w.draw_texture_rect_region(floor_tex, rect, src)
			else:
				w.draw_rect(rect, floor_cols[era] if checker else floor_alt[era])
			if era == SpireRoom.ERA_FUTURE and y > 0 and w._raw_tile_char(x, y - 1) in ["O", "#"]:
				_future_wall_shadow(w, rect)
			if raw_ch == "P" and pillar_tex != null:
				var foot := pos + Vector2(8, 14)
				objects.append({"y": foot.y, "pos": foot - Vector2(24, 76), "size": Vector2(48, 80), "tex": pillar_tex, "shadow": Rect2(foot + Vector2(-12, -5), Vector2(40, 16))})


static func draw_shimmer(w, remaining: float, accent: Color) -> void:
	# 0.4s Prismatic Era Lens Shimmer Overlay + 8-frame 64x64 ring centered on hero (20 fps)
	if remaining > 0.0:
		var shimmer_tex := _spire_tex("shift-shimmer.png")
		var ox: float = -w.cam_offset.x * 2.0
		var oy: float = -w.cam_offset.y * 2.0
		var a := (remaining / 0.40) * 0.36
		w.draw_rect(Rect2(0, 0, 768, 432), Color(accent.r, accent.g, accent.b, a))
		if shimmer_tex != null and shimmer_tex.get_width() >= 512:
			var f_idx := clampi(int((0.40 - remaining) * 20.0), 0, 7)
			var hcenter := Vector2((GameState.px + 8.0) * 2.0 + ox, (GameState.py + 8.0) * 2.0 + oy)
			w.draw_texture_rect_region(shimmer_tex, Rect2(hcenter - Vector2(32, 32), Vector2(64, 64)), Rect2(f_idx * 64, 0, 64, 64))

# Try below, above, then to either side. Keep the caption inside the viewport
# and clear of the minimap and moving party, even as the camera scrolls.
static func _draw_caption(w, caption: Dictionary, objects: Array) -> void:
	var center: Vector2 = caption.at
	var width := ceilf(ThemeDB.fallback_font.get_string_size(caption.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x) + 16
	var x := clampf(center.x - width/2, 24, 736-width)
	var best := Rect2()
	var cost := INF
	var panel: Rect2 = w.minimap_panel()
	panel = panel.merge(w.floor_title.strip_rect(panel))
	var left_gap := 42 if w.spire_room.map_id == "spire_f15" else 20
	for at in [Vector2(x,center.y+19), Vector2(x,center.y-37), center+Vector2(-width-left_gap,-8), center+Vector2(20,-8)]:
		var box := Rect2(at, Vector2(width,17))
		if not Rect2(4,35,760,392).encloses(box): continue
		var score := 100000.0 if box.intersects(panel) else 0.0
		if w.spire_room.toast_t > 0 and box.position.y < 66:
			score += 10000
		if w.spire_room.has_water_mechanics() and box.intersects(_gauge_rect(w)):
			score += 100000
		if w.map_data.has("spire_switch_hint"):
			var lever := Vector2(w.spire_room.switches[0].at)*32 - Vector2(w.cam_offset)*2
			if box.intersects(Rect2(lever-Vector2(10,4),Vector2(44,40))): score += 50000
		if w.spire_room.map_id == "spire_f15" and w.spire_room.current_era() == SpireRoom.ERA_FUTURE:
			var beam_x: float = w.spire_room.mirrors[0].at.x * 32.0 + 16.0 - w.cam_offset.x*2.0
			if box.position.x <= beam_x and box.end.x >= beam_x: score += 20000
		for sprite in objects:
			score += box.intersection(Rect2(sprite.pos,sprite.size)).get_area()
		if score < cost:
			cost = score
			best = box
		if cost == 0: break
	if best.has_area():
		w.draw_rect(best, Color("#101321f5"))
		w.draw_string(ThemeDB.fallback_font, best.position+Vector2(8,12), caption.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#ffc483") if caption.locked else Color("#fff2c8"))


static func _tag(w, center: Vector2, text: String, ink: Color) -> void:
	var width := ceilf(ThemeDB.fallback_font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,11).x)+14
	var box := Rect2((center - Vector2(width/2,9)).round(),Vector2(width,18))
	w.draw_rect(box, Color("#0a1725f5"))
	w.draw_rect(box, ink.darkened(0.32), false)
	w.draw_string(ThemeDB.fallback_font,box.position+Vector2(7,13),text,HORIZONTAL_ALIGNMENT_LEFT,-1,11,ink)


static func _archive_routes(w, sr: SpireRoom, era: int, origin: Vector2, lit: Dictionary) -> void:
	var mint := Color("#92ffca")
	var blue := Color("#afeaff")
	var gold := Color("#ffdf86")
	# Outline each contiguous walkable shelf. Its boundaries come from the same
	# depth thresholds used by collision, including both basins on F16.
	for cell in sr.water_thresholds:
		if not sr.is_water_dry(cell): continue
		var pos: Vector2 = origin + Vector2(cell)*32
		w.draw_rect(Rect2(pos,Vector2(32,32)),Color(0.17,0.95,0.60,0.14+sr.water_anim_t*0.38))
		for dir in [Vector2i.LEFT,Vector2i.RIGHT]:
			if sr.is_water_dry(cell+dir): continue
			var edge := pos + Vector2(1 if dir.x < 0 else 29,0)
			w.draw_rect(Rect2(edge,Vector2(2,32)),mint)
		if cell.y == 5 and not sr.is_water_dry(cell+Vector2i.LEFT):
			var span := 1
			while sr.is_water_dry(cell+Vector2i(span,0)): span += 1
			_tag(w, pos+Vector2(span*16,16), "DRY", mint)
	if sr.floor_num == 11 and sr.water_level == 1:
		_tag(w, origin+Vector2(sr.valves[0].at)*32+Vector2(16,-18), "LOW · Confirm", gold)
	if sr.floor_num == 15 and era == SpireRoom.ERA_FUTURE:
		if lit.has(0):
			w.draw_rect(Rect2(origin+Vector2(sr.key_at)*32-Vector2(3,3),Vector2(38,38)),mint,false,3)
	if sr.floor_num == 16 and not sr.room_key_taken:
		_tag(w,origin+Vector2(sr.key_at)*32+Vector2(16,-15),"LOW + weight",gold)
	if sr.platforms.is_empty(): return
	var ghost: bool = era not in sr.platforms[0].eras
	var first: Vector2i = sr.platforms[0].positions[sr.water_level]
	var last: Vector2i = sr.platforms[-1].positions[sr.water_level]
	if first.y != last.y: return
	for pl in sr.platforms:
		var pos := origin+Vector2(pl.positions[sr.water_level])*32
		var rect := Rect2(pos+Vector2(1,1),Vector2(30,30))
		if ghost:
			w.draw_rect(rect,Color("#6fd9ff44"))
			var corners := [rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)]
			for i in range(4):
				w.draw_dashed_line(corners[i],corners[(i+1)%4],blue,2,5)
		elif sr.water_anim_t <= 0:
			w.draw_rect(rect,mint,false,2)
	if sr.floor_num == 14: return
	var label := "LOW · LEFT" if sr.water_level == 0 else "MID"
	if ghost: label = "Shift to Past" if sr.floor_num == 17 else "Shift to Present"
	_tag(w, origin+Vector2(first+last)*16+Vector2(16,-15), label, blue if ghost else mint)
