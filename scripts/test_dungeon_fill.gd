extends Node
# Minimum field encounters and total chests, excluding bosses from the counts.
const TARGETS := {
	"ruins_c":[6,5],
	"mine_e":[15,7], "mine_b2":[6,5], "mine_b3":[6,5], "mine_depths":[6,5],
	"shrine_f":[11,5], "shrine_f_b2":[11,5], "shrine_f_b3":[11,5], "shrine_f_b4":[9,5],
	"cave_d":[11,5], "cave_d_b2":[11,5], "cave_d_b3":[11,5], "cave_d_b4":[11,5],
}
var failures := 0
var chest_ids := {}
var mimics := 0
var secrets := 0

func check(ok: bool, message: String) -> void:
	if ok: return
	failures += 1
	push_error(message)

func _ready() -> void:
	call_deferred("run")

func run() -> void:
	AudioManager._headless = true
	GameState.save_path = "user://test_dungeon_fill.json"
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	GameState.new_game(0, false)
	GameState.flags["MELTED"] = true
	GameState.flags["LANTERN"] = true
	var w: WorldView = main.world_view
	for hit in [false,true]:
		var art := AssetStore.get_v2_battle_foe_frame("mimic", hit)
		check(art is AtlasTexture and art.get_size() == Vector2(64,64), "mimic battle sheet")
		check(AssetStore.get_prop_sprite("mimic", int(hit)) == art, "classic mimic lookup")
	for id in TARGETS:
		var m := DataStore.get_map(id)
		main.enter_world(id, Vector2(m.spawn_px[0], m.spawn_px[1]))
		var slots := {}
		check(m.foes.size() >= TARGETS[id][0], id + " encounters")
		check(m.chests.size() >= TARGETS[id][1], id + " treasure")
		for foe in m.foes:
			var slot := int(foe.slot)
			check(slot not in [254,255] and not slots.has(slot), id + " duplicate or reserved slot")
			slots[slot] = true
			for key in foe.get("group", [foe.enemy]):
				check(not DataStore.get_enemy(key).is_empty(), id + " unknown enemy " + key)
			var p := w._entity_px(foe)
			check(w.can_stand(p.x,p.y), id + " blocked foe " + str(foe.tile))
			if not foe.get("stationary",false):
				for dx in [-8,8]:
					check(w.can_stand(p.x+dx,p.y), id + " blocked patrol " + str(foe.tile))
		for sign_post in m.get("signs", []):
			check(not DataStore.get_scene(sign_post.scene).is_empty(), id + " missing sign")
		if m.has("passage"):
			secrets += 1
			var r: Array = m.passage
			for y in range(r[1],r[1]+r[3]):
				for x in range(r[0],r[0]+r[2]):
					check(w._raw_tile_char(x,y) == "O" and w._solid_tile(x,y) and w.can_stand(x*8-4,y*8-9), id + " false wall")
		for chest in m.chests:
			var cid := int(chest.id)
			check(not slots.has(cid) and not chest_ids.has(cid), id + " chest ID conflict")
			chest_ids[cid] = true
			if chest.kind == "joke":
				var gold := GameState.gold
				var pos := w._entity_px(chest)
				GameState.px = pos.x
				GameState.py = pos.y + 8
				check(w.try_interact() and main.dialogue_box.active and "sandwich" in main.dialogue_box._full_text, "sandwich IOU")
				check(GameState.gold == gold and GameState.chests_open.has(cid), "joke chest consumed without gold")
				for step in 8:
					if not main.dialogue_box.active: break
					main.dialogue_box.advance()
			if chest.kind == "mimic":
				mimics += 1
				test_mimic(main, chest)
		print(id, " encounters=", slots.size(), " chests=", m.chests.size())
	check(mimics == 4 and secrets == 4, "Missing mimics or hidden stashes")
	print("DUNGEON_FILL mimics=", mimics, " secrets=", secrets, " failures=", failures)
	get_tree().quit(int(failures > 0))

func test_mimic(main, chest: Dictionary) -> void:
	var w: WorldView = main.world_view
	var b: BattleView = main.battle_view
	var cid := int(chest.id)
	var x := int(chest.tile[0])
	var y := int(chest.tile[1])
	for side in [-2,2]:
		check(w._raw_tile_char(x+side,y+1) == "O", "stone fang tell")
	GameState.heal_all()
	GameState.px = x*8-4
	GameState.py = y*8-1
	GameState.face = 1
	check(w.try_interact() and b.active and b.enemy_key == "mimic", "opening starts mimic")
	if not b.active: return
	check(not b.no_run and b.foes[0].hp == EnemyHealth.starting_hp(DataStore.get_enemy("mimic")), "ordinary scaled encounter")
	b.step_confirm()
	var hp := GameState.hp
	b._start_enemy_phase()
	check(GameState.hp < hp, "mimic can attack")
	b.bstate = "run"
	b.step_confirm()
	check(not GameState.chests_open.has(cid), "flee leaves mimic closed")
	check(w.try_interact() and b.active, "can retry")
	b.step_confirm()
	var gold := GameState.gold
	b._damage_foe(0,999,false)
	b._after_ally()
	for page in range(12):
		if not b.active: break
		b.step_confirm()
	check(not b.active and GameState.chests_open.has(cid) and GameState.gold > gold, "victory settles treasure")
	var paid := GameState.gold
	check(GameState.load_game() and GameState.chests_open.has(cid), "mimic victory persisted")
	check(w.try_interact() and not b.active and GameState.gold == paid, "no second payout")
	for step in 8:
		if not main.dialogue_box.active: break
		main.dialogue_box.advance()
