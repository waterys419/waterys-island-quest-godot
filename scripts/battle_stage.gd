class_name BattleStage
extends Node2D
## Layered 1:1 art-v2 Mossback Woods Battle Stage (renders on layer 0 under HD2DLightingLayer & UILayer).
## Auto-uses Besty's battle/grove-bg.png when present; otherwise composes a crisp multi-depth
## Mossback Woods clearing using art-v2 grass variants, pebble path, layered trees, bushes,
## flowers, rocks, directional shadows, Hero (class sprite!), Coldmountain, and enemy.

const ALLY_FEET: Array[Vector2] = [Vector2(228.0, 212.0), Vector2(310.0, 222.0), Vector2(160.0, 222.0)]
const FOE_FEET: Array[Vector2] = [Vector2(496.0, 210.0), Vector2(586.0, 184.0), Vector2(648.0, 222.0)]
const TIDEBINDER_PAST_FOOT := BattleView.BossPose.PAST
const TIDEBINDER_FUTURE_FOOT := BattleView.BossPose.FUTURE

var battle_view: BattleView = null


static func foe_frame(key: String, hit: bool, era: int) -> Texture2D:
	if key == "tidebinder":
		key = "tidebinder_past" if era == 0 else "tidebinder_future"
	return AssetStore.get_v2_battle_foe_frame(key, hit)


func _ally_foot(slot: int) -> Vector2:
	if slot == 2 and battle_view.party_ids.size() > 2 and battle_view.party_ids[2] == GameState.WARLOCK_MEMBER:
		return ALLY_FEET[slot] - Vector2(32,0)
	return ALLY_FEET[slot]


func get_target_arrow_rect() -> Rect2:
	## On the back twin the arrow fits between the health frame and the crown.
	if battle_view == null:
		return Rect2()
	var info := battle_view.get_active_target_info()
	if not bool(info["active"]):
		return Rect2()
	var slot_idx := int(info["slot_index"])
	var anim_t := battle_view.anim_t
	var arrow_bob := roundf(sin(anim_t * 8.0) * 4.0)
	if str(info["mode"]) == "foe":
		if slot_idx < 0 or slot_idx >= FOE_FEET.size() or slot_idx >= battle_view.foes.size():
			return Rect2()
		var pose := battle_view.stage_body(slot_idx)
		if pose.size.y>0: return BattleView.BossPose.arrow(pose,arrow_bob)
		var foot := battle_view.foe_foot(slot_idx,false)
		var fkey := str(battle_view.foes[slot_idx].get("key","mossling"))
		var ftex := foe_frame(fkey, false, battle_view.tidebinder_era)
		var fh := float(ftex.get_height()) if ftex != null else 64.0
		var sprite_top := foot.y - (fh - 4.0)
		return Rect2(foot.x - 16.0, maxf(4.0, sprite_top - 36.0 + arrow_bob), 32.0, 32.0)
	if slot_idx < 0 or slot_idx >= ALLY_FEET.size():
		return Rect2()
	var afoot := _ally_foot(slot_idx)
	return Rect2(afoot.x - 16.0, maxf(4.0, afoot.y - 140.0 + arrow_bob), 32.0, 32.0)


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	if not visible or battle_view == null or not battle_view.active:
		return
	var high_fx := SettingsManager.high_quality()
	var shadow_tex := AssetStore.get_soft_shadow_texture()
	var anim_t := battle_view.anim_t

	# 1. Dedicated battle background if Besty delivered battle/grove-bg.png, else layered art-v2 grove!
	var ext_bg := AssetStore.get_v2_battle_bg_tex(GameState.map_id)
	var dungeon_family := AssetStore.get_battle_dungeon_family(GameState.map_id)
	if ext_bg != null:
		draw_texture_rect(ext_bg, Rect2(0, 0, 768, 432), false)
	else:
		# Deep lush Mossback Woods canopy backdrop at top (no hard flat edge!)
		draw_rect(Rect2(0, 0, 768, 96), Color("#0d2219"))
		var canopy_tex := AssetStore.get_v2_tex("forest/canopy-fill.png")
		if canopy_tex != null:
			for gy in range(0, 4):
				for gx in range(0, 24):
					draw_texture_rect(canopy_tex, Rect2(float(gx * 32), float(gy * 32), 32.0, 32.0), false, Color(0.58, 0.72, 0.64, 1.0))
		# 6-variant seamless 32x32 Mossback Woods floor filling the battle clearing
		for gy in range(3, 14):
			for gx in range(0, 24):
				var vidx := posmod(gx * 7 + gy * 13, 6)
				var gtex := AssetStore.get_v2_grove_floor_variant(vidx)
				if gtex != null:
					draw_texture_rect(gtex, Rect2(float(gx * 32), float(gy * 32), 32.0, 32.0), false)

		# Rounded pebble forest trail running horizontally across the battle arena (exact 1:1 32x32)
		var path_h := AssetStore.get_v2_grove_path_tile(10) # E+W straight horizontal pebble path
		if path_h != null:
			for gx in range(0, 24):
				draw_texture_rect(path_h, Rect2(float(gx * 32), 188.0, 32.0, 32.0), false)

		# Deep rear canopy treeline + foreground Mossback Woods treeline (exact 1:1 manifest sizes!)
		var t_oak := AssetStore.get_v2_tex("objects/tree-oak.png")
		var t_tall := AssetStore.get_v2_tex("objects/tree-tall.png")
		var t_gold := AssetStore.get_v2_tex("objects/tree-golden.png")
		if t_oak != null and t_tall != null:
			for bx in range(-20, 800, 62):
				var rt: Texture2D = t_tall if (posmod(bx, 124) == 0) else t_oak
				var rsz := Vector2(96, 128) if rt == t_tall else Vector2(96, 112)
				draw_texture_rect(rt, Rect2(float(bx), 98.0 - rsz.y, rsz.x, rsz.y), false, Color(0.68, 0.78, 0.74, 1.0))
		var back_trees := [
			{"x": 18, "y": 134, "tex": t_gold, "sz": Vector2(80, 96), "anc": Vector2(40, 92)},
			{"x": 92, "y": 140, "tex": t_oak,  "sz": Vector2(96, 112), "anc": Vector2(48, 108)},
			{"x": 176, "y": 128, "tex": t_tall, "sz": Vector2(96, 128), "anc": Vector2(48, 124)},
			{"x": 266, "y": 134, "tex": t_gold, "sz": Vector2(80, 96), "anc": Vector2(40, 92)},
			{"x": 356, "y": 124, "tex": t_oak,  "sz": Vector2(96, 112), "anc": Vector2(48, 108)},
			{"x": 450, "y": 132, "tex": t_tall, "sz": Vector2(96, 128), "anc": Vector2(48, 124)},
			{"x": 546, "y": 136, "tex": t_oak,  "sz": Vector2(96, 112), "anc": Vector2(48, 108)},
			{"x": 636, "y": 130, "tex": t_tall, "sz": Vector2(96, 128), "anc": Vector2(48, 124)},
			{"x": 726, "y": 138, "tex": t_oak,  "sz": Vector2(96, 112), "anc": Vector2(48, 108)},
			# Side framing trees
			{"x": 16, "y": 236, "tex": t_oak, "sz": Vector2(96, 112), "anc": Vector2(48, 108)},
			{"x": 752, "y": 234, "tex": t_oak, "sz": Vector2(96, 112), "anc": Vector2(48, 108)},
		]
		for bt in back_trees:
			var tt: Texture2D = bt["tex"]
			if tt != null:
				var foot := Vector2(float(bt["x"]), float(bt["y"]))
				if high_fx and shadow_tex != null:
					draw_texture_rect(shadow_tex, Rect2(foot.x - 16.0, foot.y - 10.0, bt["sz"].x * 0.85, 28.0), false)
				draw_texture_rect(tt, Rect2(foot - bt["anc"], bt["sz"]), false)

		# Mid-ground bushes, wildflowers & mossy rocks (exact 1:1 sizes)
		var b_fl := AssetStore.get_v2_tex("objects/bush-flowers.png")
		var b_br := AssetStore.get_v2_tex("objects/bush-berries.png")
		var fl_w := AssetStore.get_v2_tex("objects/flowers-white.png")
		var fl_o := AssetStore.get_v2_tex("objects/flowers-orange.png")
		var rock := AssetStore.get_v2_tex("objects/rocks.png")
		var tuft := AssetStore.get_v2_tex("objects/grass-tuft.png")
		for bp in [Vector2(142, 166), Vector2(616, 168)]:
			var bt: Texture2D = b_fl if bp.x < 400.0 else b_br
			if bt != null:
				if high_fx and shadow_tex != null:
					draw_texture_rect(shadow_tex, Rect2(bp.x - 14.0, bp.y - 7.0, 52.0, 18.0), false)
				draw_texture_rect(bt, Rect2(bp - Vector2(24, 36), Vector2(48, 40)), false)
		if rock != null:
			draw_texture_rect(rock, Rect2(Vector2(218, 152), Vector2(40, 32)), false)
			draw_texture_rect(rock, Rect2(Vector2(548, 226), Vector2(40, 32)), false)
		if fl_w != null:
			for fp in [Vector2(110, 224), Vector2(316, 156), Vector2(488, 158), Vector2(656, 228)]:
				draw_texture_rect(fl_w, Rect2(fp, Vector2(24, 28)), false)
		if fl_o != null:
			for fp in [Vector2(194, 232), Vector2(422, 234)]:
				draw_texture_rect(fl_o, Rect2(fp, Vector2(24, 28)), false)
		if tuft != null:
			for tp in [Vector2(272, 226), Vector2(376, 166), Vector2(582, 162)]:
				draw_texture_rect(tuft, Rect2(tp, Vector2(24, 24)), false)

	# 2. Snackwreck Beach & Shellstone Ruins placeholder arenas (until dedicated art-v2 battle backgrounds land)
	if GameState.map_id == "coast_g" and ext_bg == null:
		# Bright sunny coastal sky + animated sparkling turquoise sea + rippled golden sand beach!
		draw_rect(Rect2(0, 0, 768, 92), Color("#6ec8f5"))
		draw_rect(Rect2(0, 56, 768, 36), Color("#9be0ff"))
		var wtex := AssetStore.get_v2_coast_water_frame(int(anim_t * 3.5) % 4)
		for gy in range(2, 6):
			for gx in range(0, 24):
				if wtex != null:
					draw_texture_rect(wtex, Rect2(float(gx * 32), float(gy * 32) + 28.0, 32.0, 32.0), false)
				else:
					draw_rect(Rect2(float(gx * 32), float(gy * 32) + 28.0, 32.0, 32.0), Color("#1f8cc7"))
		# Sunlit white shoreline foam wave
		var wave_y := 184.0 + 2.0 * sin(anim_t * 2.8)
		draw_rect(Rect2(0, wave_y, 768, 8), Color(0.92, 0.98, 1.0, 0.78))
		# Golden beach sand foreground using Besty's 32x32 sand-variants.png
		for gy in range(6, 14):
			for gx in range(0, 24):
				var stex := AssetStore.get_v2_ruins_tile_variant("sand", posmod(gx * 5 + gy * 7, 3))
				if stex != null:
					draw_texture_rect(stex, Rect2(float(gx * 32), float(gy * 32), 32.0, 32.0), false)
				else:
					draw_rect(Rect2(float(gx * 32), float(gy * 32), 32.0, 32.0), Color("#e6c47a"))
		var ptex := AssetStore.get_v2_coast_picnic_tex()
		if ptex != null:
			draw_texture_rect(ptex, Rect2(22.0, 178.0, 64.0, 48.0), false)
	elif dungeon_family == "cave" and ext_bg == null:
		draw_rect(Rect2(0, 0, 768, 432), Color("#262230"))
		draw_rect(Rect2(0, 0, 768, 120), Color("#171421"))
		for gy in range(4, 14):
			for gx in range(0, 24):
				var ft := AssetStore.get_v2_ruins_tile_variant("floor", posmod(gx * 5 + gy * 7, 3))
				if ft != null:
					draw_texture_rect(ft, Rect2(float(gx * 32), float(gy * 32), 32.0, 32.0), false, Color(0.58, 0.56, 0.68, 1.0))
	elif dungeon_family == "mine" and ext_bg == null:
		draw_rect(Rect2(0, 0, 768, 432), Color("#1d2a3d"))
		draw_rect(Rect2(0, 0, 768, 120), Color("#111b29"))
		for gy in range(4, 14):
			for gx in range(0, 24):
				var ft := AssetStore.get_v2_ruins_tile_variant("floor", posmod(gx * 5 + gy * 7, 3))
				if ft != null:
					draw_texture_rect(ft, Rect2(float(gx * 32), float(gy * 32), 32.0, 32.0), false, Color(0.54, 0.68, 0.84, 1.0))
	elif dungeon_family == "shrine" and ext_bg == null:
		draw_rect(Rect2(0, 0, 768, 432), Color("#383440"))
		draw_rect(Rect2(0, 0, 768, 110), Color("#231f2e"))
		for gy in range(3, 14):
			for gx in range(0, 24):
				var ft := AssetStore.get_v2_ruins_tile_variant("floor", posmod(gx * 5 + gy * 7, 3))
				if ft != null:
					draw_texture_rect(ft, Rect2(float(gx * 32), float(gy * 32), 32.0, 32.0), false, Color(0.84, 0.80, 0.88, 1.0))
	elif GameState.map_id == "ruins_c" and ext_bg == null:
		draw_rect(Rect2(0, 0, 768, 432), Color("#d9bd84"))
		draw_rect(Rect2(0, 0, 768, 96), Color("#b98b52"))
		for dx in range(0, 768, 64):
			draw_rect(Rect2(float(dx), 340.0 + float((dx / 64) % 2) * 12.0, 54.0, 8.0), Color("#c7a66c"))
		for px in [Vector2(96, 174), Vector2(628, 172), Vector2(710, 250)]:
			draw_rect(Rect2(px.x, px.y, 18, 58), Color("#9b7648"))
			draw_rect(Rect2(px.x - 3, px.y, 24, 8), Color("#b98b52"))

	# 3. Party: every living member gets a clean formation slot above the 96px battle panel; Waterys uses her new art-v2 battle poses!
	var motion := battle_view.motion
	var origin := Vector2.ZERO
	var ends := PackedVector2Array()
	if motion != null and motion.phase > -1:
		for i in range(3):
			var foe_point := battle_view.foe_point(i,false,motion.from_foe)
			var ally_point := _ally_foot(i) * 0.5 - Vector2(0, 28)
			if motion.actor == i:
				origin = foe_point if motion.from_foe else ally_point
			ends.append(foe_point if motion.hostile != motion.from_foe else ally_point)
	for i in range(mini(battle_view.party_ids.size(), 3)):
		var mid := battle_view.party_ids[i]
		if not GameState.member_alive(mid):
			continue
		var role := GameState.member_role(mid)
		var foot := _ally_foot(i)
		var acting := not ends.is_empty() and not motion.from_foe and motion.actor == i
		var ally_hit := not ends.is_empty() and motion.from_foe and motion.hostile and not motion.dodged and motion.phase >= 0.0 and i in motion.targets
		if not ends.is_empty() and not motion.from_foe: foot += motion.party_offset(i) * 2
		if acting: foot += motion.offset(origin, ends[motion.targets[0]]) * 2
		if ally_hit: foot += motion.recoil(i) * 2
		var ally_col := Color.WHITE.lerp(motion.tint, 0.42 * (1.0 - motion.phase)) if ally_hit else Color.WHITE
		var posing := acting and motion.phase > -0.94 and motion.phase < 0.66
		var step_v2 := int(anim_t * 3.0) % 4
		var htex: Texture2D = null
		if role == "warlock":
			htex = AssetStore.warlock_battle_frame(motion.phase if acting else -1.0)
		elif role == "waterys":
			var is_cast := (battle_view.actor_mid == mid and battle_view.bstate == "target") or (int(anim_t * 2.0) % 4 == 3 and battle_view.bstate == "msg")
			htex = AssetStore.get_v2_waterys_battle_frame(posing if acting else is_cast)
		if htex == null:
			htex = AssetStore.get_v2_char_frame(role, 3, 0 if posing else step_v2, posing)
		var hsz := Vector2(96.0, 128.0)
		var hanc := Vector2(48.0, 120.0)
		if htex == null:
			htex = AssetStore.get_character_frame(role, 3, int(anim_t * 3.0) % 2)["tex"]
			hsz = Vector2(48.0, 96.0)
			hanc = Vector2(24.0, 90.0)
		if high_fx and shadow_tex != null:
			draw_texture_rect(shadow_tex, Rect2(foot.x - 18.0, foot.y - 8.0, 74.0, 22.0), false)
		draw_texture_rect(htex, Rect2(foot - hanc, hsz), false, ally_col)

	# Coldmountain companion slightly behind & left of the party (reflecting chosen coat color; clear of 3rd ally!)
	if GameState.dog_shown():
		var dog_foot := Vector2(92.0, 218.0) if battle_view.party_ids.size() >= 3 else Vector2(146.0, 218.0)
		var dtex := AssetStore.get_v2_dog_frame(3, int(anim_t * 4.0) % 4, false)
		var dsz := Vector2(96.0, 128.0) if dtex != null else Vector2(48.0, 48.0)
		var danc := Vector2(48.0, 120.0) if dtex != null else Vector2(24.0, 44.0)
		if dtex == null:
			dtex = AssetStore.get_prop_sprite("dog", int(anim_t * 4.0) % 2)
		if high_fx and shadow_tex != null:
			draw_texture_rect(shadow_tex, Rect2(dog_foot.x - 18.0, dog_foot.y - 8.0, 62.0, 18.0), false)
		draw_texture_rect(dtex, Rect2(dog_foot - danc, dsz), false)

	# 4. Foe groups (up to 3) cleanly staggered on the right above the battle UI panel.
	for i in range(mini(battle_view.foes.size(), 3)):
		var f: Dictionary = battle_view.foes[i]
		var affected := not ends.is_empty() and not motion.from_foe and motion.hostile and i in motion.targets
		var foe_acting := not ends.is_empty() and motion.from_foe and motion.actor == i
		var defeated := int(f.get("hp", 0)) <= 0
		if defeated and not affected: continue
		var is_hit := float(f.get("flash", 0.0)) > 0.0
		var shouting := affected and motion.spell_id == 6
		var show_foe := shouting or (not is_hit) or (int(anim_t * 24.0) % 2 == 0)
		if not show_foe and not affected: continue
		var body := battle_view.stage_body(i,is_hit)
		var foot := body.end if body.size.y>0 else battle_view.foe_foot(i,false)
		var bob := 2.0 if (int(anim_t * 3.5) % 2 == 1 and not is_hit) else 0.0
		var fkey := str(f.get("key", "mossling"))
		# The Placeholder copies an attack, never the previous enemy's body.
		if fkey == "tidebinder":
			# Tidebinder, the Twin Tide (F20): BOTH bodies always on screen, taking turns!
			# The acting/targetable twin is 100% opaque; the off-turn twin fades to ~35% ghostly.
			var facing_past: bool = (battle_view.tidebinder_era == 0)
			var ptex := foe_frame(fkey, is_hit and facing_past, 0)
			var ftex_fut := foe_frame(fkey, is_hit and not facing_past, 2)
			if ptex == null:
				ptex = AssetStore.get_prop_sprite("tidebinder_past", int(anim_t * 4.0) % 2)
			if ftex_fut == null:
				ftex_fut = AssetStore.get_prop_sprite("tidebinder_future", int(anim_t * 4.0) % 2)
			if defeated or not show_foe:
				continue
			var past_a: float = battle_view.get_tidebinder_twin_alpha("past")
			var fut_a: float = battle_view.get_tidebinder_twin_alpha("future")
			var p_bob: float = bob if facing_past else sin(anim_t * 2.2 + 1.5) * 2.0
			var f_bob: float = bob if not facing_past else sin(anim_t * 2.2) * 2.0
			var p_draw_foot := TIDEBINDER_PAST_FOOT
			var f_draw_foot := TIDEBINDER_FUTURE_FOOT
			if foe_acting:
				var act_off := motion.offset(origin, ends[motion.targets[0]]) * 2.0
				if facing_past:
					p_draw_foot += act_off
				else:
					f_draw_foot += act_off
			if affected and (is_hit or shouting):
				if facing_past:
					p_draw_foot += motion.recoil(i) * 2.0
				else:
					f_draw_foot += motion.recoil(i) * 2.0
			# 1. Back-right: Future Twin
			if high_fx and shadow_tex != null:
				draw_texture_rect(shadow_tex, Rect2(TIDEBINDER_FUTURE_FOOT.x - 24.0, TIDEBINDER_FUTURE_FOOT.y - 12.0, 66.0, 14.0), false, Color(1, 1, 1, fut_a))
			var f_col := Color.WHITE if not facing_past else Color(0.60, 0.88, 1.0, fut_a)
			if not facing_past and affected and is_hit:
				f_col = f_col.lerp(motion.tint, 0.4)
			elif not facing_past and foe_acting and motion.phase < 0.0:
				f_col = f_col.lerp(motion.tint, 0.25 * (1.0 + motion.phase))
			else:
				f_col.a = fut_a
			if ftex_fut != null:
				var pose := battle_view.boss_body(i,false,2)
				pose.position += f_draw_foot - TIDEBINDER_FUTURE_FOOT + Vector2(0,f_bob)
				draw_texture_rect(ftex_fut, BattleView.BossPose.frame_rect(ftex_fut,pose), false, f_col)
			if battle_view.tidebinder_frost_shield > 0 and not facing_past:
				draw_arc(f_draw_foot - Vector2(0.0, body.size.y * 0.5), 88.0, 0.0, TAU, 24, Color(0.55, 0.92, 1.0, 0.78), 2.5)
			draw_string(ThemeDB.fallback_font, TIDEBINDER_FUTURE_FOOT + Vector2(-34.0, 0.0), "FUTURE" + (" *" if not facing_past else ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("#7be4ff") if not facing_past else Color(0.55, 0.78, 0.92, 0.55))
			# 2. Front-left: Past Twin
			if high_fx and shadow_tex != null:
				draw_texture_rect(shadow_tex, Rect2(TIDEBINDER_PAST_FOOT.x - 24.0, TIDEBINDER_PAST_FOOT.y - 12.0, 66.0, 14.0), false, Color(1, 1, 1, past_a))
			var p_col := Color.WHITE if facing_past else Color(1.0, 0.80, 0.48, past_a)
			if facing_past and affected and is_hit:
				p_col = p_col.lerp(motion.tint, 0.4)
			elif facing_past and foe_acting and motion.phase < 0.0:
				p_col = p_col.lerp(motion.tint, 0.25 * (1.0 + motion.phase))
			else:
				p_col.a = past_a
			if ptex != null:
				var pose := battle_view.boss_body(i,false,0)
				pose.position += p_draw_foot - TIDEBINDER_PAST_FOOT + Vector2(0,p_bob)
				draw_texture_rect(ptex, BattleView.BossPose.frame_rect(ptex,pose), false, p_col)
			draw_string(ThemeDB.fallback_font, TIDEBINDER_PAST_FOOT + Vector2(-24.0, 0.0), "PAST" + (" *" if facing_past else ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("#f5c458") if facing_past else Color(0.90, 0.75, 0.48, 0.55))
			# 3. Twin Tide Meter HUD (showing active/visible twin + ghostly twin surge meter!)
			var pt: int = battle_view.tidebinder_past_tide
			var ft: int = battle_view.tidebinder_future_tide
			var unfaced_t: int = ft if facing_past else pt
			draw_rect(Rect2(14, 10, 368, 40), Color(0.05, 0.08, 0.14, 0.92))
			var alert := " · SHIFT NOW!" if unfaced_t >= 60 else (" · ICE SHIELD" if battle_view.tidebinder_frost_shield > 0 else "")
			var hdr := ("ACTIVE: PAST TWIN · FUTURE PHASED%s" % alert) if facing_past else ("ACTIVE: FUTURE TWIN · PAST PHASED%s" % alert)
			draw_string(ThemeDB.fallback_font, Vector2(22, 25), hdr, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#ff7878") if unfaced_t >= 60 else Color("#9cf2ff"))
			draw_string(ThemeDB.fallback_font, Vector2(22, 42), "PAST %d%%" % pt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#f5c458"))
			draw_rect(Rect2(88, 34, 84, 8), Color("#1e2533"))
			draw_rect(Rect2(88, 34, 84.0 * (float(pt) / 100.0), 8), Color("#f5c458"))
			draw_string(ThemeDB.fallback_font, Vector2(184, 42), "FUTURE %d%%" % ft, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#7be4ff"))
			draw_rect(Rect2(264, 34, 84, 8), Color("#1e2533"))
			draw_rect(Rect2(264, 34, 84.0 * (float(ft) / 100.0), 8), Color("#7be4ff"))
			continue
		var human := bool(f.get("vampire", false)) and not f.has("reveal")
		var ftex := BattleView.KingBat.frame(f, is_hit) if human else (BattleView.MOONPAW.battle_frame(battle_view.moonpaw_pose(f, is_hit)) if fkey == "moonpaw" else foe_frame(fkey, is_hit, battle_view.tidebinder_era))
		var fsz := Vector2(ftex.get_width(), ftex.get_height()) if ftex != null else Vector2(64.0, 64.0)
		# Keep the impact anchored even on blink frames and lethal hits.
		if affected and body.size.y==0: ends[i].y = (foot.y - fsz.y * 0.5 + 4) * 0.5
		if defeated or not show_foe: continue
		if ftex == null:
			ftex = AssetStore.get_prop_sprite(fkey, int(anim_t * 4.0) % 2)
			fsz = Vector2(64.0, 64.0)
		if high_fx and shadow_tex != null:
			var shadow := Rect2(foot.x - 20.0, foot.y - 8.0, 66.0, 20.0)
			if battle_view.moss_regular(i):
				shadow = Rect2(foot.x - 52, foot.y - 10, 104, 18)
			elif body.size.y>0: shadow = Rect2(foot.x - 72, foot.y - 12, 144, 14)
			draw_texture_rect(shadow_tex, shadow, false)
		# Overdue Librarian (F15): Noise Meter HUD bar!
		if fkey == "overdue_librarian":
			var n: int = battle_view.librarian_noise
			draw_rect(Rect2(16, 12, 276, 26), Color(0.05, 0.08, 0.14, 0.90))
			var n_col := Color("#78f09c") if n <= 1 else (Color("#ffd06b") if n <= 3 else Color("#ff6666"))
			var n_state := "QUIET" if n <= 1 else ("SHUSH! GUARD!" if n <= 3 else "OVERDUE RAGE!")
			draw_string(ThemeDB.fallback_font, Vector2(24, 29), "NOISE: %d/5 · %s" % [n, n_state], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, n_col)
		# Old Mossback (F5) heartbeat and calm countdown.
		if fkey == "old_mossback" and int(f.get("mp", 1)) >= 2:
			var g_txt := ""
			var g_col := Color("#ffb08a")
			if int(f.mp) == 2:
				g_txt = "HEARTBEAT %d/3 · BREAK THE COLD SPIKES" % int(f.get("meter", 0))
			else:
				var yawn := int(f.get("yawn", 3))
				g_txt = "CALM %d/3 · LAST YAWN IN %d" % [int(f.get("calm", 0)), yawn] if yawn > 1 else "CALM %d/3 · LAST YAWN NEXT: GUARD!" % int(f.get("calm", 0))
				g_col = Color("#a8f0a0") if yawn > 1 else Color("#ff8a6a")
			draw_rect(Rect2(16, 12, 300, 24), Color(0.10, 0.05, 0.03, 0.88))
			draw_string(ThemeDB.fallback_font, Vector2(24, 29), g_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, g_col)
		if fkey in ["quality_assurance", "the_patch_notes"]:
			var notice: String = battle_view.workshop.banner(battle_view.actor_mid)
			if fkey == "the_patch_notes":
				var frame := AssetStore.get_v2_tex("spire/patch-banner.png")
				draw_texture_rect(frame, Rect2(12, 2, 356, 56), false)
				draw_string(ThemeDB.fallback_font, Vector2(30, 40), notice, HORIZONTAL_ALIGNMENT_CENTER, 320, 13, Color("#281d2e"))
			else:
				draw_rect(Rect2(12, 10, 354, 28), Color("#efbd67"))
				draw_rect(Rect2(14, 12, 350, 24), Color("#232138"))
				draw_string(ThemeDB.fallback_font, Vector2(22, 29), notice, HORIZONTAL_ALIGNMENT_LEFT, 338, 13, Color("#fff0b9"))
		var color := Color.WHITE
		if foe_acting:
			foot += motion.offset(origin, ends[motion.targets[0]]) * 2.0
			if motion.phase < 0.0:
				color = color.lerp(motion.tint, 0.25 * (1.0 + motion.phase))
		if affected and (is_hit or shouting):
			foot += motion.recoil(i) * 2
			if not shouting: color = color.lerp(motion.tint, 0.4)
		var shift := foot-body.end+Vector2(0,bob)
		if human:
			var remaining := float(f.get("swirl", 0.0)) / BattleView.KingBat.DURATION
			# Gather inside the cape, then step forward as the swarm clears.
			shift.x += roundf(14 * sin(PI * remaining))
			if f.get("lunging", false) and not foe_acting: shift.x -= 16
		var dest := Rect2(foot-Vector2(fsz.x*0.5,fsz.y-4.0-bob),fsz)
		if body.size.y>0:
			shift.y=clampf(shift.y,BattleView.BossPose.HUD_BOTTOM-body.position.y,BattleView.BossPose.COMMAND_TOP-2-body.end.y)
			body.position+=shift
			dest=BattleView.BossPose.frame_rect(ftex,body)
		BattleView.Windup.draw_foe(self, f, ftex, dest, color, anim_t, 1.0)
		# Clockwork Concierge: draw orbiting spinning Gear-Pylons & Era banner!
		if fkey == "clockwork_concierge":
			var py_cnt: int = battle_view.concierge_pylons
			var in_past: bool = (battle_view.concierge_era == 0)
			var py_texs := [
				AssetStore.get_v2_tex("spire/gear-pylon.png"),
				AssetStore.get_v2_tex("spire/gear-pylon-2.png"),
				AssetStore.get_v2_tex("spire/gear-pylon-3.png"),
			]
			for p_idx in range(py_cnt):
				var ang := anim_t * (1.2 if in_past else 3.2) + float(p_idx) * (TAU / 3.0)
				var ppos := body.get_center() + Vector2(cos(ang)*110,sin(ang)*65)
				var ptex: Texture2D = py_texs[p_idx % 3] if py_texs[p_idx % 3] != null else py_texs[0]
				if ptex != null:
					draw_texture_rect(ptex, Rect2(ppos - Vector2(14, 14), Vector2(28, 28)), false, Color(0.65, 0.85, 1.0, 0.72) if in_past else Color.WHITE)
				else:
					draw_circle(ppos, 11.0, Color(0.55, 0.82, 1.0, 0.65) if in_past else Color("#e6b23c"))
					draw_circle(ppos, 5.0, Color("#243347") if in_past else Color("#5c3d14"))
			draw_rect(Rect2(16, 12, 290, 24), Color(0.05, 0.08, 0.14, 0.88))
			var b_lbl := ("ERA: PAST · PYLONS EXPOSED (%d/3)" % py_cnt) if in_past else (("ERA: PRESENT · IMMUNE (%d/3 PYLONS)" % py_cnt) if py_cnt > 0 else "ALL PYLONS SHATTERED · VULNERABLE!")
			draw_string(ThemeDB.fallback_font, Vector2(24, 29), b_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#8ce0ff") if in_past else (Color("#ffd06b") if py_cnt > 0 else Color("#78f09c")))
		if f.get("swirl", 0.0) > 0:
			BattleView.KingBat.draw_swarm(self, body.get_center(), body.size.y, f.swirl)
	if battle_view.spring_rain != null:
		var allies := PackedVector2Array()
		for i in ALLY_FEET.size():
			allies.append(_ally_foot(i) * 0.5 - Vector2(0, 28))
		battle_view.spring_rain.draw(self, Vector2.ZERO, allies, 2.0)
	if not ends.is_empty(): motion.draw(self, origin, ends, 2.0)

	# 5. Live animated target arrow directly above whichever foe, boss, or ally is currently targeted!
	var arrow_rect := get_target_arrow_rect()
	if arrow_rect.size.x > 0.0 and not battle_view.target_has_floating_arrow():
		var is_ally := (battle_view.target_mode == "ally")
		var atex := AssetStore.get_battle_target_arrow_tex(is_ally, int(anim_t * 6.0) % 2)
		if atex != null:
			draw_texture_rect(atex, arrow_rect, false)
