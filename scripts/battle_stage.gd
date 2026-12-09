class_name BattleStage
extends Node2D
## Layered 1:1 art-v2 Mossback Woods Battle Stage (renders on layer 0 under HD2DLightingLayer & UILayer).
## Auto-uses Besty's battle/grove-bg.png when present; otherwise composes a crisp multi-depth
## Mossback Woods clearing using art-v2 grass variants, pebble path, layered trees, bushes,
## flowers, rocks, directional shadows, Hero (class sprite!), Coldmountain, and enemy.

const ALLY_FEET: Array[Vector2] = [Vector2(228.0, 212.0), Vector2(310.0, 222.0), Vector2(160.0, 222.0)]
const FOE_FEET: Array[Vector2] = [Vector2(496.0, 210.0), Vector2(586.0, 184.0), Vector2(648.0, 222.0)]

var battle_view: BattleView = null


func get_target_arrow_rect() -> Rect2:
	## Computes the exact 2x-integer (32x32) target arrow rect directly above the active target on the Modern v2 stage.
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
		var f: Dictionary = battle_view.foes[slot_idx]
		var foot: Vector2 = FOE_FEET[slot_idx]
		var fkey := str(f.get("key", "mossling"))
		var ftex := AssetStore.get_v2_battle_foe_frame(fkey, false)
		var fh := float(ftex.get_height()) if ftex != null else 64.0
		var sprite_top := foot.y - (fh - 4.0)
		return Rect2(foot.x - 16.0, maxf(4.0, sprite_top - 36.0 + arrow_bob), 32.0, 32.0)
	if slot_idx < 0 or slot_idx >= ALLY_FEET.size():
		return Rect2()
	var afoot: Vector2 = ALLY_FEET[slot_idx]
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
	for i in range(mini(battle_view.party_ids.size(), 3)):
		var mid := battle_view.party_ids[i]
		if not GameState.member_alive(mid):
			continue
		var role := GameState.member_role(mid)
		var foot: Vector2 = ALLY_FEET[i]
		var step_v2 := int(anim_t * 3.0) % 4
		var htex: Texture2D = null
		if role == "waterys":
			var is_cast := (battle_view.actor_mid == mid and battle_view.bstate == "target") or (int(anim_t * 2.0) % 4 == 3 and battle_view.bstate == "msg")
			htex = AssetStore.get_v2_waterys_battle_frame(is_cast)
		if htex == null:
			htex = AssetStore.get_v2_char_frame(role, 3, step_v2, false)
		var hsz := Vector2(96.0, 128.0)
		var hanc := Vector2(48.0, 120.0)
		if htex == null:
			htex = AssetStore.get_character_frame(role, 3, int(anim_t * 3.0) % 2)["tex"]
			hsz = Vector2(48.0, 96.0)
			hanc = Vector2(24.0, 90.0)
		if high_fx and shadow_tex != null:
			draw_texture_rect(shadow_tex, Rect2(foot.x - 18.0, foot.y - 8.0, 74.0, 22.0), false)
		draw_texture_rect(htex, Rect2(foot - hanc, hsz), false)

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
		if int(f.get("hp", 0)) <= 0:
			continue
		var is_hit := float(f.get("flash", 0.0)) > 0.0
		var show_foe := (not is_hit) or (int(anim_t * 24.0) % 2 == 0)
		if not show_foe:
			continue
		var foot: Vector2 = FOE_FEET[i]
		var bob := 2.0 if (int(anim_t * 3.5) % 2 == 1 and not is_hit) else 0.0
		var fkey := str(f.get("key", "mossling"))
		var ftex := AssetStore.get_v2_battle_foe_frame(fkey, is_hit)
		var fsz := Vector2(ftex.get_width(), ftex.get_height()) if ftex != null else Vector2(64.0, 64.0)
		if ftex == null:
			ftex = AssetStore.get_prop_sprite(fkey, int(anim_t * 4.0) % 2)
			fsz = Vector2(64.0, 64.0)
		if high_fx and shadow_tex != null:
			draw_texture_rect(shadow_tex, Rect2(foot.x - 20.0, foot.y - 8.0, 66.0, 20.0), false)
		draw_texture_rect(ftex, Rect2(foot - Vector2(fsz.x * 0.5, fsz.y - 4.0 - bob), fsz), false)

	# 5. Live animated target arrow directly above whichever foe, boss, or ally is currently targeted!
	var arrow_rect := get_target_arrow_rect()
	if arrow_rect.size.x > 0.0:
		var is_ally := (battle_view.target_mode == "ally")
		var atex := AssetStore.get_battle_target_arrow_tex(is_ally, int(anim_t * 6.0) % 2)
		if atex != null:
			draw_texture_rect(atex, arrow_rect, false)
