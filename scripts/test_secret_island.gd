extends Node

var main
var w
var b
var count:=0
var fails:=0
var steps:=0
var capture:=false

func check(ok:bool,label:String) -> void:
	count+=1
	if not ok:
		fails+=1
		push_error("ISLAND_FAIL "+label)

func _ready() -> void:
	call_deferred("run")

func shot(id:String) -> void:
	if not capture:return
	w.queue_redraw()
	main.battle_stage.visible=b.active
	main.battle_stage.queue_redraw()
	if main.dialogue_box.active and main.dialogue_box._shown_chars<main.dialogue_box._full_text.length():
		main.dialogue_box.advance()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img:=get_viewport().get_texture().get_image()
	check(img.save_png(OS.get_environment("ISLAND_SHOTS")+"/"+id+".png")==OK,id)

func drain() -> void:
	for i in 140:
		if not main.dialogue_box.active:return
		main.dialogue_box.advance()
	check(false,"dialogue did not close")

func walk(x:int,y:int) -> void:
	var start:=Vector2i(roundi(GameState.px/16),roundi((GameState.py+4)/16))
	var end:=Vector2i(x,y)
	var prev:={start:start}
	var queue:=[start]
	while not queue.is_empty() and not prev.has(end):
		var p:Vector2i=queue.pop_front()
		for dir in [Vector2i.UP,Vector2i.RIGHT,Vector2i.LEFT,Vector2i.DOWN]:
			var n:Vector2i=p+dir
			if not prev.has(n) and w.can_stand(n.x*16,n.y*16-4):
				prev[n]=p
				queue.append(n)
	check(prev.has(end),"no route to "+str(end))
	if not prev.has(end):return
	var path:=[]
	while end!=start:
		path.push_front(end-prev[end])
		end=prev[end]
	for d in path:
		for i in 8:
			if w.paused or b.active:
				check(false,"unexpected stop "+str(d))
				return
			if d.x!=0:w._step_x(d.x*2.0,false)
			else:w._step_y(d.y*2.0,false)
			GameState.face=3 if d.x>0 else (2 if d.x<0 else (0 if d.y>0 else 1))
			w._update_camera()
			w.check_world_events()
			steps+=1
			if b.active:return
			if GameState.map_id=="secret_island" and GameState.px<520 and x==39:
				check(w.secret.follower.x<520,"Waterys led onto pier")
	check(Vector2(GameState.px,GameState.py)==Vector2(x*16,y*16-4),"collision along route "+str([x,y]))

func use_at(x:int,y:int,face:int,key:String) -> void:
	walk(x,y)
	GameState.face=face
	check(w.secret.spot()==key,"wanted "+key+" got "+w.secret.spot())
	check(w.try_interact(),key)

func examine(x:int,y:int,face:int,key:String,words:String) -> void:
	use_at(x,y,face,key)
	check(main.dialogue_box.active and words in main.dialogue_box._full_text.replace("\n"," "),"examine "+key+" for "+words)
	drain()

# Capture the actual overlay drawn on the baked-in loft oars.
class LoftDetails:
	var floor_texture: Texture2D
	var source: Rect2
	func draw_texture_rect_region(texture: Texture2D, dest: Rect2, region: Rect2) -> void:
		if dest.has_point(Vector2(176,216)):
			floor_texture = texture
			source = region

func check_collected_oars() -> void:
	var details := LoftDetails.new()
	w.secret.draw_details(details,Vector2.ZERO)
	check(details.floor_texture == w.secret.art.loft and details.source.position.x > 530, "plain boards cover collected oars")
	check(w.can_stand(80,92) and w.can_stand(80,108),"both oar tiles cleared")
	check(w.secret.spot() == "" and not w.try_interact(),"no examine on empty floor")
	drain()

func run() -> void:
	capture=OS.get_environment("ISLAND_SHOTS")!=""
	GameState.save_path="user://island_test.json"
	AudioManager._headless=true
	SettingsManager.reset_defaults()
	main=load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.process_mode=Node.PROCESS_MODE_DISABLED
	w=main.world_view
	b=main.battle_view
	main._on_new_game_requested(2)
	main.class_select._sel=1
	main.class_select.refresh()
	await shot("01-class")
	main._on_class_chosen(1)
	check(not GameState.waterys_joined and w.paused,"wash up alone")
	await shot("01b-surf")
	w.secret.tick(w,2.65)
	await shot("02-wake")
	w.secret.tick(w,2.1)
	await shot("03-found")
	while main.dialogue_box._box_idx+1 < main.dialogue_box._boxes.size():main.dialogue_box.advance()
	await shot("04-question")
	drain()
	check(main.hero_name_entry.visible,"name after question")
	main.hero_name_entry.entry.text="Robin"
	await shot("05-name")
	main.hero_name_entry.submit()
	await shot("06-join")
	drain()
	check(GameState.active_slot==2 and GameState.hero_name()=="Robin" and GameState.waterys_joined,"named save")
	check(GameState.map_id=="secret_island" and GameState.active_party_ids()==[0,1],"healer")
	await shot("06b-island")
	w.secret.tick(w,5.0)
	walk(14,23)
	await shot("07-path")
	walk(14,22)
	check(b.active and b.foes.size()==2 and b.no_run,"crab pair")
	await shot("08-fight")
	var rings:=0
	for i in 120:
		if not b.active:break
		match b.bstate:
			"timing":
				check(b.attack_timing.count==1,"single ring")
				rings+=1
				if rings==1:
					b.advance_attack_timing(0.25)
					await shot("09-ring")
				b.advance_attack_timing(1.4)
			"menu":b.choose_menu_index(0)
			_:b.step_confirm()
	check(rings>0 and not b.active and GameState.flags.has("ISLE_CRABS"),"win without timing bonus")
	drain()
	if fails>0:
		get_tree().quit(1)
		return
	# The encounter can start between cells. Finish that same northward step.
	for i in 6:
		if GameState.py>348:w._step_y(-1,false)
	check(not w.can_stand(10*16,20*16-4),"tide pool stays solid")
	examine(14,20,2,"shell","shell")
	examine(11,19,2,"tide","shrimp")
	walk(9,13)
	GameState.face=2
	check(w.secret.spot()!="tide","no pool on the old grass")
	examine(30,18,3,"beacon","red ribbon")
	examine(23,11,1,"plant","mint")
	examine(18,11,1,"flowers","flowers")
	# Reach the dock first. A broken boat must not allow early departure.
	use_at(39,15,3,"boat")
	await shot("09b-broken")
	while main.dialogue_box._action_tag=="isle_repair":main.dialogue_box.advance()
	await shot("09c-needed")
	check("planks" in main.dialogue_box._full_text and "rope" in main.dialogue_box._full_text and "oars" in main.dialogue_box._full_text,"lists all missing parts")
	drain()
	check(not GameState.flags.has("ISLE_BOAT") and not main.choice_menu.active,"cannot leave without parts")
	use_at(11,24,2,"planks")
	await shot("10-planks")
	drain()
	examine(11,24,2,"planks","crab")
	examine(12,24,0,"raft","sail")
	examine(12,24,0,"raft","stitched")
	use_at(7,14,2,"robot")
	await shot("11-robot")
	var before:=GameState.member_def(0)
	while main.dialogue_box._action_tag=="isle_cog":main.dialogue_box.advance()
	main.dialogue_box.advance()
	main.dialogue_box.advance()
	await shot("12-cog")
	drain()
	check(GameState.get_equipped(0,"trinket_1")==108 and GameState.member_def(0)==before+2,"real trinket")
	check(AssetStore.get_inventory_icon(108,true)!=null,"icon")
	main._on_open_start_menu()
	main.start_menu.select_main_by_name("Equip")
	main.start_menu.step_confirm()
	main.start_menu.select_equip_slot_by_key("trinket_1")
	await shot("13-equipped")
	main.start_menu.close_menu()
	w.try_interact()
	check(main.dialogue_box._action_tag=="","no repeat gift")
	drain()
	use_at(17,7,1,"bin")
	await shot("14-bin")
	drain()
	walk(21,11)
	await shot("15-house")
	GameState.face=1
	w.try_interact()
	check(GameState.map_id=="secret_home","main floor")
	await shot("16-home")
	for i in 6:main.dialogue_box.advance()
	await shot("16b-sleep")
	drain()
	use_at(11,8,1,"tea")
	await shot("17-tea")
	drain()
	check(main.choice_menu.active, "kettle invitation")
	main.choice_menu.choose(0)
	await shot("17b-share")
	drain()
	examine(11,8,1,"tea","warm cups")
	examine(11,9,0,"rug","rug")
	examine(8,4,1,"books","Tide tables")
	examine(15,4,1,"books2","chart")
	use_at(6,7,1,"bed")
	await shot("17c-bed")
	drain()
	main.choice_menu.choose(1)
	use_at(6,10,2,"door")
	main.dialogue_box.advance()
	main.dialogue_box.advance()
	await shot("18-locked")
	drain()
	check(GameState.map_id=="secret_home","locked")
	# Check both loft crates before finding the actual rope downstairs.
	use_at(18,5,1,"stairs")
	for x in [4,6]:
		examine(x,9,0,"knot","crate downstairs")
	check(not GameState.flags.has("ISLE_ROPE"),"loft hint does not give rope")
	use_at(18,5,1,"down")
	use_at(16,10,3,"crate")
	await shot("19-logo")
	while main.dialogue_box._action_tag=="isle_rope":main.dialogue_box.advance()
	await shot("19b-rope")
	drain()
	check(GameState.flags.has("ISLE_ROPE"),"rope")
	use_at(18,5,1,"stairs")
	check(GameState.map_id=="secret_loft","upper floor")
	await shot("20-loft")
	examine(6,9,0,"knot","Just old oar wax.")
	examine(8,4,1,"books","Tide tables")
	examine(15,4,1,"books2","chart")
	use_at(5,4,1,"sill")
	check("gulls" in main.dialogue_box._full_text,"gulls on loft sill")
	var heard_surf := false
	for i in 20:
		if not main.dialogue_box.active: break
		if "hear the surf" in main.dialogue_box._full_text.replace("\n"," "): heard_surf = true
		main.dialogue_box.advance()
	check(heard_surf,"surf at the wall window")
	check(not w.can_stand(80,108),"oars block movement before pickup")
	use_at(6,7,2,"oars")
	await shot("21-oars")
	drain()
	check_collected_oars()
	use_at(12,5,1,"scope")
	await shot("22-view")
	while main.dialogue_box._box_idx+1<main.dialogue_box._boxes.size() and not "friends" in main.dialogue_box._full_text:main.dialogue_box.advance()
	await shot("22b-friends")
	drain()
	check(GameState.load_slot(2) and GameState.map_id=="secret_loft" and GameState.island_missing()=="","save and reload parts")
	main.enter_world(GameState.map_id,Vector2(GameState.px,GameState.py))
	walk(6,7)
	GameState.face=2
	check_collected_oars()
	use_at(18,5,1,"down")
	use_at(12,11,0,"exit")
	check(GameState.map_id=="secret_island","back outside")
	walk(32,15)
	await shot("23-edge")
	walk(39,15)
	check(w.secret.follower.x>520 and w.secret.follower.x<GameState.px,"follow onto dock")
	await shot("24-dock")
	GameState.face=3
	w.try_interact()
	drain()
	check(main.choice_menu.active and main.choice_menu.tag=="isle_mend","repair choice")
	await shot("25b-mend")
	main.choice_menu.choose(0)
	drain()
	check(not GameState.flags.has("ISLE_PATCH"),"wrong part costs nothing")
	main.choice_menu.choose(1)
	await shot("25c-patch")
	drain()
	main.choice_menu.choose(-1)
	check(not w.paused and GameState.load_slot(2) and GameState.flags.ISLE_PATCH==1,"resume halfway")
	main.enter_world(GameState.map_id,Vector2(GameState.px,GameState.py))
	w.try_interact()
	main.choice_menu.choose(0)
	await shot("25d-lash")
	drain()
	main.choice_menu.choose(0)
	await shot("25e-fit")
	while main.dialogue_box._action_tag=="isle_repair":main.dialogue_box.advance()
	await shot("26-fixed")
	while main.dialogue_box._box_idx+1<main.dialogue_box._boxes.size():main.dialogue_box.advance()
	await shot("26b-thanks")
	drain()
	check(main.choice_menu.active and GameState.flags.has("ISLE_BOAT"),"boat ready")
	await shot("26c-leave")
	main.choice_menu.choose(1)
	check(not w.paused,"stay")
	w.try_interact()
	main.choice_menu.choose(0)
	w.secret.tick(w,2.6)
	await shot("27-row")
	w.secret.tick(w,1.9)
	await shot("28-sea")
	w.secret.tick(w,2)
	check(GameState.map_id=="secret_island" and w.paused,"still at sea after six seconds")
	w.secret.tick(w,3.1)
	check(GameState.map_id=="coast_g" and w.paused and not main.dialogue_box.active,"coast comes into view before impact")
	await shot("28b-approach")
	w.secret.tick(w,2.5)
	await shot("28c-splash")
	w.secret.tick(w,1.0)
	await shot("28d-wade")
	w.secret.tick(w,3.5)
	check(GameState.flags.has("BOAT_WRECKED") and main.dialogue_box.active,"wreck before landing dialogue")
	await shot("29-coast")
	main.dialogue_box.advance()
	main.dialogue_box.advance()
	await shot("29b-stranded")
	var landing: Array = main.dialogue_box._boxes
	check(landing.size()==3 and "stranded" in str(landing[1].lines) and "Gamersnacks" in str(landing[2].lines),"stranded beat leads straight to picnic")
	check("portal" not in str(DataStore.island.scenes).to_lower(),"no early portal reveal")
	drain()
	check(GameState.map_id=="coast_g" and w.can_stand(GameState.px,GameState.py),"safe landing")
	check(GameState.active_party_ids()==[0,1] and not GameState.flags.has("PORTAL"),"coast party and portals")
	check(GameState.load_slot(2) and GameState.map_id=="coast_g" and GameState.get_equipped(0,"trinket_1")==108,"coast save")
	# A save from before the wreck flag existed should restore the prop without the cutscene.
	GameState.flags.erase("BOAT_WRECKED")
	GameState.save_game()
	check(GameState.load_slot(2) and GameState.flags.has("BOAT_WRECKED"),"migrate a previous beach save")
	main.enter_world(GameState.map_id,Vector2(128,128))
	check(w.can_stand(128,128) and w.secret.phase=="" and not w.paused,"walk to wreck without replay")
	check(w.try_interact() and "fix this" in main.dialogue_box._full_text,"examine stranded hull")
	drain()
	check(GameState.load_slot(2),"restore original landing")
	# Follow the ordinary route from the landing to the picnic without warps.
	main.enter_world(GameState.map_id,Vector2(GameState.px,GameState.py))
	for i in 17:
		w._step_x(2.0,false)
		w.check_world_events()
	GameState.face=3
	check(w.try_interact() and main.dialogue_box._action_tag=="start_boss:gulls","Gamer available at picnic")
	await shot("30-picnic")
	drain()
	check(b.active and b.foes.size()==3,"ordinary Coast G encounter")
	# The rest of the campaign is covered by smoke. Restore the landing before the town fixtures.
	b.active=false
	check(GameState.load_slot(2),"restore arrival")
	main.enter_world("town_a",Vector2(28,191))
	GameState.flags.erase("BOAT_WRECKED")
	check(GameState.save_game() and GameState.load_slot(2) and GameState.flags.has("BOAT_WRECKED"),"restore wreck from a later town save")
	main.enter_world(GameState.map_id,Vector2(GameState.px,GameState.py))
	var prior: Dictionary=GameState.member_state[1].duplicate()
	for i in 3: w.check_world_events()
	check(not main.dialogue_box.active and not w.paused,"island arrival skips Coldmountain")
	drain()
	check(GameState.qstate==0 and not GameState.dog_shown() and GameState.member_state[1]==prior,"no quest or second join")
	check("Snackwreck Beach" in main.start_menu.get_next_goal_text(),"picnic still available")
	GameState.join_gamersnacks()
	check("Tuck" in main.start_menu.get_next_goal_text(),"next campaign goal after the picnic")
	GameState.px=216
	GameState.py=154
	w.check_world_events()
	drain()
	check(GameState.map_id=="town_a" and not GameState.flags.has("PORTAL"),"portal stays closed")
	GameState.px=150
	w.check_world_events()
	GameState.flags["FOREMAN"]=true
	GameState.px=216
	w.check_world_events()
	drain()
	check(GameState.map_id=="portal_hub" and GameState.flags.has("PORTAL") and GameState.waterys_joined,"first hub works")
	print("SECRET_ISLAND_", "OK" if fails==0 else "FAIL", " checks=",count," movement steps=",steps," rings=",rings)
	get_tree().quit(int(fails>0))
