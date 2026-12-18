extends Node

var checks := 0
var failures := 0
var battle: BattleView
var endings := 0

func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(note)


func win(members: int, xp: int, gold: int, drop: bool) -> void:
	GameState.new_game(0,false)
	GameState.custom_hero_name = "Audrey"
	if members >= 2: GameState.join_waterys()
	if members >= 3: GameState.join_gamersnacks()
	battle.begin_battle("mossling",7)
	var foe: Dictionary = battle.foes[0]
	foe.hp = 0
	foe.xp = xp
	foe.gold = gold
	foe.drop_pct = 100 if drop else 0
	foe.drop_item = 1
	foe.drop_gear = -1
	battle._after_ally()


func tap(pad: bool) -> void:
	for binding in InputMap.action_get_events("confirm"):
		if (pad and binding is InputEventJoypadButton) or (not pad and binding is InputEventKey):
			for pressed in [true,false]:
				var event := binding.duplicate()
				event.pressed = pressed
				Input.parse_input_event(event)
				await get_tree().process_frame
				battle.handle_input()
				await get_tree().process_frame
			return
	check(false,"Missing confirm")


func _ready() -> void:
	AudioManager._headless = true
	GameState.save_path = "user://victory-pages.json"
	battle = BattleView.new()
	add_child(battle)
	battle.battle_ended.connect(func(_result,_slot): endings+=1)
	win(3,5,14,true)
	var card = battle._victory_card
	var paid := GameState._save_payload().duplicate(true)
	Input.action_press("cancel")
	battle.handle_input()
	Input.action_release("cancel")
	check(battle.active and card.page==0,"Cancel cannot skip rewards")
	await tap(false)
	check(battle.active and battle.bstate=="win" and endings==0,"First confirm must show loot before leaving battle")
	check(GameState._save_payload()==paid,"No second payout or early slot clear")
	await tap(true)
	check(not battle.active and endings==1 and GameState.foes_dead.has(7),"Controller closes the last page once")
	check_pages(card)
	print("VICTORY_PAGES checks=",checks," failures=",failures)
	get_tree().quit(int(failures>0))


func check_pages(card) -> void:
	check(card.pages.size()==2 and card.pages[0].rows.size()==3,"Three EXP rows")
	check(card.pages[1].rows.size()==2 and "Sea Brew" in card.pages[1].rows[0].text,"Drop precedes gold")
	win(1,5,0,false)
	check(card.page==0 and card.pages.size()==1 and card.pages[0].title=="Experience","EXP only, reset cursor")
	battle.step_confirm()
	win(2,0,7,false)
	check(card.pages.size()==1 and card.pages[0].title=="Gold" and card.pages[0].rows.size()==1,"Gold alone")
	battle.step_confirm()
	win(1,0,0,true)
	check(card.pages.size()==1 and card.pages[0].title=="Items","Item alone")
	battle.step_confirm()
	win(1,0,0,false)
	check(card.pages.size()==1,"No empty pages on a zero reward win")
	battle.step_confirm()
	win(2,36,8,false)
	check(card.pages[0].rows[0].level=="LEVEL UP  1 -> 3" and "HP +" in card.pages[0].rows[0].stats,"Multi-level totals")
	check(card.pages[0].rows[0].xp=="+36 EXP","EXP for survivors")
	check(card.pages.back().title=="Gold","No empty item heading")
	for i in card.pages.size(): battle.step_confirm()
	GameState.new_game(0,false)
	GameState.join_waterys()
	GameState.join_gamersnacks()
	GameState.recruit_warlock()
	# Combat fields three. Exercise the renderer with four real member records.
	var rewards := {}
	var expected := 0
	for mid in [0,1,2,3]:
		GameState.award_xp(mid,50000)
		rewards[mid] = GameState.last_level_rewards[mid]
		expected += rewards[mid].skills.size() + rewards[mid].milestones.size()
	card.configure(50000,120,rewards,[0,1,2,3],[0,1,2,3],["Found Sea Brew"])
	check(card.pages[0].rows.size()==4 and card.pages.back().title=="Items and gold","Four members and loot last")
	var seen := 0
	for i in card.pages.size():
		var current: Dictionary = card.pages[i]
		check(card.page==i and current.height<=card.MAX_BODY,"Visible page within bounds")
		for row in current.rows:
			if row.kind=="skill":
				seen+=1
				check(card._width(row.text)<=310,"Skill fits: "+row.text)
		check(card.advance()==(i+1<card.pages.size()),"One press per page")
	check(seen==expected,"Every skill and milestone appears exactly once")
	card.configure(5,0,{},[0,1],[0],[])
	check(card.pages[0].rows[1].xp=="Down - no EXP","Fallen member earns no EXP")
	check(card.pages[0].rows[0].xp=="Max level","Capped hero does not claim extra EXP")
