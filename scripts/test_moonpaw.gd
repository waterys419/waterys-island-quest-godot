extends Node

const Mere = preload("res://scripts/moonpaw.gd")
var main: MainController
var w: WorldView
var b: BattleView
var fails := 0
var checks := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		push_error("MOONPAW " + label)

func _ready() -> void:
	call_deferred("run")

func walk(goal: Vector2i, bank := 0) -> void:
	var start := Vector2i(GameState.px, GameState.py)
	var route := {start:start}
	var todo := [start]
	while not todo.is_empty() and not route.has(goal):
		var p: Vector2i = todo.pop_front()
		for d in [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]:
			var q: Vector2i = p+d*4
			if bank*(q.x-184)<0 or route.has(q) or not w.can_stand(q.x,q.y): continue
			route[q] = p
			todo.append(q)
	check(route.has(goal), "Reachable %s from %s" % [goal,start])
	if not route.has(goal): return
	var steps := []
	while goal != start:
		steps.push_front(goal-route[goal])
		goal = route[goal]
	for d in steps:
		if d.x: w._step_x(d.x,false)
		else: w._step_y(d.y,false)
		w.check_world_events()
		if w.paused: break
	check(not w.paused and not b.active,"No forced battle or dialogue")

func stamp(img: Image, tex: Texture2D, box: Rect2) -> void:
	var src := tex.get_image()
	src.convert(Image.FORMAT_RGBA8)
	src.resize(roundi(box.size.x),roundi(box.size.y),Image.INTERPOLATE_NEAREST)
	img.blend_rect(src,Rect2i(Vector2i.ZERO,src.get_size()),Vector2i(box.position))

func proof_trail(dir: String) -> void:
	var img := Image.create(768, 432, false, Image.FORMAT_RGBA8)
	var ox := -w.cam_offset.x * 2.0
	var oy := -w.cam_offset.y * 2.0
	for gy in range(-1, 15):
		for gx in range(0, 24):
			var gtex := AssetStore.get_v2_grove_floor_variant(posmod(gx * 5 + gy * 11 + (gx ^ gy), 6))
			if gtex != null:
				stamp(img, gtex, Rect2(float(gx * 32), float(gy * 32) + oy, 32.0, 32.0))
	var fl_w := AssetStore.get_v2_tex("objects/flowers-white.png")
	var fl_ws := AssetStore.get_v2_tex("objects/flowers-white-small.png")
	var fl_r := AssetStore.get_v2_tex("objects/flowers-red-small.png")
	var fl_o := AssetStore.get_v2_tex("objects/flowers-orange-small.png")
	var tuft_s := AssetStore.get_v2_tex("objects/grass-tuft-small.png")
	var rock_tex := AssetStore.get_v2_tex("objects/rocks.png")
	for ty in range(2, w.map_h - 3):
		for tx in range(2, w.map_w - 2):
			var ch := str(w.rows[ty]).substr(tx, 1)
			if ch == ",":
				var ftex: Texture2D = fl_w if ((tx + ty) % 3 == 0) else (fl_o if ((tx + ty) % 3 == 1) else fl_r)
				if ftex != null:
					stamp(img, ftex, Rect2(float(tx) * 16.0 + ox, float(ty) * 16.0 + oy - 4.0, float(ftex.get_width()), float(ftex.get_height())))
			elif ch == ".":
				var h := posmod(tx * 43 + ty * 79, 29)
				if h == 0 and tuft_s != null:
					stamp(img, tuft_s, Rect2(float(tx) * 16.0 + ox + 2.0, float(ty) * 16.0 + oy, 12.0, 12.0))
				elif h == 1 and fl_ws != null:
					stamp(img, fl_ws, Rect2(float(tx) * 16.0 + ox + 2.0, float(ty) * 16.0 + oy, 12.0, 14.0))
	if rock_tex != null:
		for rpos in [Vector2(7.0, 13.5), Vector2(19.5, 6.2), Vector2(26.5, 13.8)]:
			stamp(img, rock_tex, Rect2(rpos.x * 16.0 + ox, rpos.y * 16.0 + oy, 40.0, 32.0))
	var tracks := AssetStore.get_v2_tex("moonpaw/tracks.png")
	var at: Vector2 = (Mere.ROOT - w.cam_offset) * 2 + Vector2(-10, -2)
	stamp(img, tracks, Rect2(at, tracks.get_size()))
	var drawables: Array = []
	var t_oak := AssetStore.get_v2_tex("objects/tree-oak.png")
	var t_tall := AssetStore.get_v2_tex("objects/tree-tall.png")
	var grove_trees := [
		{"tex": t_oak, "sz": Vector2(96.0, 112.0), "anc": Vector2(48.0, 108.0)},
		{"tex": t_tall, "sz": Vector2(96.0, 128.0), "anc": Vector2(48.0, 124.0)},
	]
	for tx in range(-7, w.map_w + 9, 4):
		var t_bot: Dictionary = grove_trees[posmod(tx * 7 + 2, 2)]
		if tx != 13 and t_bot["tex"] != null:
			var by_tile := 26.8 if (tx >= 8 and tx <= 22) else 25.0
			var fp := Vector2(float(tx) * 16.0 + ox + float(posmod(tx * 11, 9) - 4), by_tile * 16.0 + oy + float(posmod(tx * 5, 7) - 3))
			drawables.append({"y": fp.y, "pos": fp - t_bot["anc"], "size": t_bot["sz"], "tex": t_bot["tex"]})
	var b_fl := AssetStore.get_v2_tex("objects/bush-flowers.png")
	var b_br := AssetStore.get_v2_tex("objects/bush-berries.png")
	for gb in [{"t": Vector2(4.0, 15.6), "b": b_br}, {"t": Vector2(20.0, 15.6), "b": b_fl}, {"t": Vector2(7.0, 19.6), "b": b_fl}, {"t": Vector2(21.0, 21.6), "b": b_fl}]:
		var bp := Vector2(gb["t"].x * 16.0 + ox, gb["t"].y * 16.0 + oy)
		drawables.append({"y": bp.y, "pos": bp - Vector2(24.0, 36.0), "size": Vector2(48.0, 40.0), "tex": gb["b"]})
	var hedge_wall_tex := AssetStore.get_v2_hedge_wall_tex()
	var hedge_gate_tex := AssetStore.get_v2_hedge_gate_frame(GameState.gate_open)
	var wall_x := 16.0 * 16.0 + ox - 32.0
	if hedge_gate_tex != null:
		drawables.append({"y": 200.0 + oy, "pos": Vector2(wall_x, 80.0 + oy), "size": Vector2(64.0, 192.0), "tex": hedge_gate_tex})
	for wy in [260.0, 344.0]:
		drawables.append({"y": wy + 86.0 + oy, "pos": Vector2(wall_x, wy + oy), "size": Vector2(64.0, 96.0), "tex": hedge_wall_tex})
	var ch_closed := AssetStore.get_v2_tex("objects/chest-closed.png")
	for chest in w.map_data.get("chests", []):
		var foot: Vector2 = w._entity_px(chest) * 2.0 + Vector2(ox, oy) + Vector2(16.0, 28.0)
		drawables.append({"y": foot.y, "pos": foot - Vector2(20.0, 44.0), "size": Vector2(40.0, 48.0), "tex": ch_closed})
	for foe in w.map_data.get("foes", []):
		var fp: Vector2 = w._foe_patrol_pos(foe) * 2.0 + Vector2(ox, oy) + Vector2(16.0, 28.0)
		var fdraw: Dictionary = w._field_foe_drawable(str(foe.get("enemy", "mossling")), fp, int(foe.get("slot", 0)), w._foe_faces_right(foe))
		if not fdraw.is_empty():
			drawables.append(fdraw)
	w._append_party_v2(drawables, ox, oy, false)
	drawables.sort_custom(func(a, b2): return float(a["y"]) < float(b2["y"]))
	for d in drawables:
		stamp(img, d["tex"], Rect2(d["pos"], d["size"]))
	var crop := img.get_region(Rect2i(168, 154, 310, 266))
	check(crop.save_png(dir + "/00-trail.png") == OK, "proof 00-trail")

func proof(id: String) -> void:
	var dir := OS.get_environment("MOONPAW_PROOFS")
	if dir.is_empty(): return
	if id == "00-trail":
		proof_trail(dir)
		return
	var img := Image.create(768,432,false,Image.FORMAT_RGBA8)
	if b.active:
		stamp(img,AssetStore.get_v2_battle_bg_tex(Mere.ID),Rect2(0,0,768,432))
		var tex := Mere.battle_frame(b.moonpaw_pose(b.foes[0], false))
		stamp(img,tex,b.BossPose.frame_rect(tex,b.boss_body(0,false)))
		var role := str(DataStore.get_class_data(GameState.hero_class).key)
		stamp(img,AssetStore.get_v2_char_frame(role,3,0,false),Rect2(180,92,96,128))
	else:
		for part in Mere.layers(w):
			stamp(img,part.tex,Rect2(part.pos,part.size))
	check(img.save_png(dir+"/"+id+".png")==OK,"proof "+id)

func run() -> void:
	AudioManager._headless = true
	GameState.save_path = "user://moonpaw.json"
	main = preload("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.process_mode = Node.PROCESS_MODE_DISABLED
	GameState.new_game(0,false)
	main.enter_world("forest_b", Vector2(100,75))
	w = main.world_view
	b = main.battle_view
	w.anim_t = 1.0

	# Frame lookup hooks resolve dedicated approved art at exact sizes and distinct poses.
	var field_texs := {}
	for state in ["sleep", "stir", "awake", "pup"]:
		var ftex := Mere.field_frame(state)
		check(ftex != null, "Field frame resolves for " + state)
		if ftex != null:
			var want := Vector2(40, 36) if state == "pup" else Vector2(80, 72)
			check(ftex.get_size() == want, "Field frame size for %s == %s" % [state, str(want)])
			field_texs[ftex] = true
	check(field_texs.size() == 4, "All 4 field poses load distinct art")
	var battle_texs := {}
	for pose_name in ["idle", "attack", "inhale", "howl", "hit"]:
		var btex := Mere.battle_frame(pose_name)
		check(btex != null, "Battle frame resolves for " + pose_name)
		if btex != null:
			check(btex.get_size() == Vector2(416, 368), "Battle frame size for %s == 416x368" % pose_name)
			battle_texs[btex] = true
	check(battle_texs.size() == 5, "All 5 battle poses load distinct art")

	# 1. Entrance from forest_b into Moonpaw Mere
	walk(Vector2i(100,175))
	check(not w.try_interact() and GameState.map_id=="forest_b","Return spot does not re-enter")
	walk(Vector2i(100,183))
	GameState.face = 0
	proof("00-trail")
	check(w.try_interact() and GameState.map_id==Mere.ID,"Found paw trail while visible above prints")
	check(w.can_stand(GameState.px,GameState.py) and not w.can_stand(184,91),"Dry entry and solid pond")
	var unlit_stands := Mere.layers(w).filter(func(p): return p.size == Vector2(32,32)).size()
	check(unlit_stands == 2,"Both unlit chime stands visible on dais")
	check(Mere.pose() == "sleep" and Mere.bells_rung() == 0, "Moonpaw starts asleep")
	proof("01-mere")
	check(not w.can_stand(184,32) and not w.can_stand(48,97),"Shrine bodies block movement")

	# 2. Confirming while asleep: snore reaction only, no fight, no dialogue/hint text
	walk(Vector2i(184,47),-1)
	check(w.try_interact() and not b.active and not main.dialogue_box.active,"Asleep confirm triggers no fight and no dialogue")
	check(w.moonpaw_snore_t > 0.0 and w.moonpaw_wake_t < 0.0,"Asleep confirm plays snore reaction")
	check(not Mere.tick(w, 0.5) and w.moonpaw_snore_t > 0.0, "Snore ticks without locking movement")

	# 3. First bell (West): Moonpaw stirs, chime lights, persists, cannot be unrung, still no fight
	walk(Vector2i(48,107),-1)
	check(w.try_interact() and GameState.flags.has(Mere.NOTES[0]) and not GameState.flags.has(Mere.NOTES[1]),"First bell (west) rings")
	check(Mere.pose() == "stir" and w.moonpaw_stir_t > 0.0 and w.moonpaw_wake_t < 0.0 and not b.active,"First bell stirs dog without starting fight")
	check(GameState.load_game() and GameState.flags.has(Mere.NOTES[0]) and not GameState.flags.has(Mere.NOTES[1]),"First bell persists across reload")
	check(w.try_interact() and GameState.flags.has(Mere.NOTES[0]),"Rung west bell cannot be unrung")
	check(GameState.load_game() and GameState.flags.has(Mere.NOTES[0]),"West bell stays rung across reload")
	walk(Vector2i(184,47),-1)
	check(w.try_interact() and not b.active and not main.dialogue_box.active and w.moonpaw_snore_t > 0.0,"Confirm while stirring still only snores, no fight")

	# 4. Leave mid-state (1 bell) and return
	walk(Vector2i(184,195),-1)
	check(GameState.map_id=="forest_b" and w.can_stand(GameState.px,GameState.py),"Leave mid-state to woods")
	walk(Vector2i(100,191))
	check(w.try_interact() and GameState.map_id==Mere.ID and GameState.flags.has(Mere.NOTES[0]) and Mere.pose() == "stir","Re-enter preserves 1-bell stir state")

	# 5. Opposite order check: East bell first -> stir, cannot be unrung
	GameState.flags.erase(Mere.NOTES[0])
	GameState.save_game()
	check(Mere.pose() == "sleep","Reset to sleep for east-first check")
	walk(Vector2i(184,115))
	walk(Vector2i(320,107),1)
	check(w.try_interact() and GameState.flags.has(Mere.NOTES[1]) and not GameState.flags.has(Mere.NOTES[0]),"East bell first rings")
	check(Mere.pose() == "stir" and w.moonpaw_stir_t > 0.0 and w.moonpaw_wake_t < 0.0 and not b.active,"East bell first stirs without starting fight")
	check(w.try_interact() and GameState.flags.has(Mere.NOTES[1]),"Rung east bell cannot be unrung")

	# 6. Second bell (West after East): wakes, stands, short beat -> auto-starts fight
	walk(Vector2i(184,115))
	walk(Vector2i(48,107),-1)
	check(w.try_interact() and GameState.flags.has(Mere.NOTES[0]) and GameState.flags.has(Mere.NOTES[1]),"Second bell lights both bells")
	check(Mere.pose() == "awake" and w.moonpaw_wake_t > 0.0 and not b.active,"Second bell begins wake beat before fight")
	check(w.try_interact() and not b.active,"Extra confirms ignored during wake beat")
	check(Mere.tick(w, 0.3) and w.moonpaw_wake_t > 0.0 and not b.active,"Wake beat holds input mid-beat")
	check(Mere.tick(w, 0.7) and w.moonpaw_wake_t < 0.0 and b.active and b.no_run and b.active_boss_id == Mere.ID,"Wake beat starts Moonpaw battle")
	proof("02-challenge")

	# 7. Single fight (no soft_paws / soft_howl), readable attacks, battle poses & Guard
	b.step_confirm()
	b.enemy_turn_pos = 0
	b.b_turn = 0
	b._enemy_act()
	check("Pounce" in b.msg1 and not ("Play Bow" in b.msg1),"Turn 0 Pounce (no soft_paws)")
	check(b.moonpaw_pose(b.foes[0], false) == "attack" and b.moonpaw_pose(b.foes[0], true) == "hit","Pounce and hit poses")
	b.step_confirm()
	b.enemy_turn_pos = 0
	b.b_turn = 1
	b._enemy_act()
	check("Moonrise" in b.msg1 and "goes quiet" in b.msg2,"Turn 1 Moonrise warns before the howl")
	check(b.moonpaw_pose(b.foes[0], false) == "inhale","Moonrise uses inhale pose")
	b.step_confirm()
	b.b_turn = 2
	check(b.moonpaw_pose(b.foes[0], false) == "inhale","Holds inhale pose while party prepares for Howl")
	# Verify Guard meaningfully reduces High Tide Howl
	GameState.lv = 4
	GameState.hp = GameState.max_hp()
	GameState.join_waterys(4)
	GameState.heal_all()
	b.party_ids = GameState.party_ids.duplicate()
	b.guard_by = {0: 1, 1: 0}
	b.enemy_turn_pos = 0
	b._enemy_act()
	check("High Tide Howl" in b.msg1 and not ("Little Yip" in b.msg1),"Turn 2 High Tide Howl (no soft_howl)")
	check(b.moonpaw_pose(b.foes[0], false) == "howl","High Tide Howl uses howl pose")
	var guarded_loss := GameState.member_max_hp(0) - GameState.member_hp(0)
	var unguarded_loss := GameState.member_max_hp(1) - GameState.member_hp(1)
	check(guarded_loss > 0 and unguarded_loss > guarded_loss and GameState.member_alive(0),"Guard saves hero from High Tide Howl")
	b.step_confirm()
	GameState.heal_all()
	b.enemy_turn_pos = 0
	b.b_turn = 3
	b._enemy_act()
	check("Pounce" in b.msg1,"Turn 3 Pounce follow-up")

	# 8. Loss: both bells stay rung, Moonpaw stays awake, no instant battle on reload, confirm retries
	b._lose_battle()
	b.step_confirm()
	check(GameState.map_id==Mere.ID and not b.active and not GameState.flags.has(Mere.WON),"Lost fight returns to grove")
	check(GameState.flags.has(Mere.NOTES[0]) and GameState.flags.has(Mere.NOTES[1]) and Mere.pose() == "awake","After loss both bells stay rung and Moonpaw stays awake")
	check(w.moonpaw_wake_t < 0.0,"No automatic wake fight on reload after loss")
	walk(Vector2i(184,19),-1)
	var layers := Mere.layers(w)
	var hero_idx := -1
	var mini_idx := -1
	for i in layers.size():
		if layers[i].size == Vector2(48,64): hero_idx = i
		elif layers[i].size == Vector2(32,32): mini_idx = i
	check(hero_idx >= 0 and mini_idx > hero_idx,"Mini bells depth-sort in front of hero behind dais")
	walk(Vector2i(184,171),-1)
	GameState.reset_trail()
	proof("03-bells")
	walk(Vector2i(184,47),1)
	check(w.try_interact() and b.active and b.active_boss_id == Mere.ID,"Confirm on awake Moonpaw retries fight")

	# 9. Win: small happy pup, persistent victory, friendly on confirm
	GameState.heal_all()
	var gold := GameState.gold
	b._damage_foe(0,9999,true,"frost")
	for i in 12:
		if not b.active: break
		b._advance_win()
	check(GameState.flags.has(Mere.WON) and GameState.gold==gold+77 and Mere.pose() == "pup","Boss victory, gold, and pup state")
	var pup_layers := Mere.layers(w).filter(func(p): return p.size == Vector2(40,36))
	check(pup_layers.size() == 1,"Small happy pup drawn after win")
	check(GameState.load_game() and GameState.flags.has(Mere.WON),"Persistent victory")
	check(w.try_interact() and not b.active and GameState.gold==gold+77,"Friendly after victory")

	# 10. Old save compatibility: 1 bell, 2 bells, and WON without bells
	GameState.flags.clear()
	GameState.flags[Mere.NOTES[0]] = true
	GameState.save_game()
	check(GameState.load_game() and Mere.pose() == "stir","Old save with west bell loads as stir")
	GameState.flags.clear()
	GameState.flags[Mere.NOTES[1]] = true
	GameState.save_game()
	check(GameState.load_game() and Mere.pose() == "stir","Old save with east bell loads as stir")
	GameState.flags.clear()
	GameState.flags[Mere.NOTES[0]] = true
	GameState.flags[Mere.NOTES[1]] = true
	GameState.save_game()
	main.enter_world(Mere.ID, Vector2(184, 47))
	check(Mere.pose() == "awake" and w.moonpaw_wake_t < 0.0 and not b.active,"Old save with two bells loads awake without instant fight")
	check(w.try_interact() and b.active,"Old 2-bell save fights on confirm")
	b._lose_battle()
	b.step_confirm()
	GameState.flags.clear()
	GameState.flags[Mere.WON] = true
	GameState.save_game()
	main.enter_world(Mere.ID, Vector2(48, 107))
	check(Mere.pose() == "pup" and w.try_interact() and w.moonpaw_wake_t < 0.0 and not b.active,"Old WON save stays pup even if bell is rung")

	walk(Vector2i(184,195),-1)
	check(GameState.map_id=="forest_b" and w.can_stand(GameState.px,GameState.py),"Return to woods")
	print("MOONPAW checks=",checks," failures=",fails)
	get_tree().quit(int(fails>0))
