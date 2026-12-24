extends RefCounted
## The three local rooms have no overworld index or outbound travel pad.
const SHORE := "secret_island"
const HOME := "secret_home"
const LOFT := "secret_loft"
const SPAWN := Vector2(224,396)
const VIEW := Vector2(768,432)
const DOCK_END := Vector2(1252,462) # pilings and end beam over the last planks (island px)
const STROKE_FPS := 6.4 # 8 frames: one stroke in 1.25 s
const TEX := "res://assets/art_v2/secret/"
const CROSSING := 9.5
const IMPACT := 2.5 # Seconds after the coast loads under the sea mist.
const ASHORE := 6.4
const WRECK := Vector2(316,254) # Coast art pixels, just across the water collision edge.
const REEF := preload("res://assets/art_v2/objects/rocks.png")
const LANDING := Vector2(43,95)
const MIST := Color(0.88,0.96,0.96)
const SPOTS := {
	SHORE: { "planks": Vector2i(10,24), "raft": Vector2i(12,25), "robot":Vector2i(6,14),
		"bin":Vector2i(17,6), "home":Vector2i(21,10), "boat":Vector2i(40,15),
		"tide":Vector2i(10,20), "beacon":Vector2i(31,18), "plant":Vector2i(23,10), "flowers":Vector2i(18,10), "shell":Vector2i(13,20) },
	HOME: { "bed":Vector2i(5,6), "tea":Vector2i(11,7), "door":Vector2i(4,10),
		"crate":Vector2i(17,10), "stairs":Vector2i(18,4), "books":Vector2i(8,3),
		"books2":Vector2i(15,3), "exit":Vector2i(12,12), "rug":Vector2i(11,9) },
	LOFT: { "scope":Vector2i(12,4), "oars":Vector2i(5,7), "down":Vector2i(18,4),
		"knot":Vector2i(5,10), "sill":Vector2i(5,3), "books":Vector2i(8,3), "books2":Vector2i(15,3) }
}
var phase := ""
var clock := 0.0
var lens := false
var lens_start := 0.0
var location_time := 0.0
var surf: AudioStreamPlayer
var follower := Vector2.ZERO
var trail: Array[Vector2] = []
var art: Dictionary = {}

func here() -> bool:
	return GameState.map_id in SPOTS

var cat_time := 0.0

# Along the clear strip east of the teapot, away from the exit and crate.
func cat_position() -> Vector2:
	var t := fmod(cat_time,16.0)
	var x := 244.0
	if t>=3 and t<5: x-=14*(t-3)
	elif t>=5 and t<13: x=216
	elif t>=13: x=216+28*minf(1,(t-13)/2)
	return Vector2(x,135)

func cat_frame() -> int:
	var t := fmod(cat_time,16.0)
	if (t>=3 and t<5) or (t>=13 and t<15): return 2+int(t*8)%4
	if t>=6 and t<12: return 6+int(t*1.4)%2
	return 1 if fmod(t,2.3)<0.14 else 0

func draw_cat(w,offset:Vector2) -> void:
	if GameState.flags.has("SPIRE_TROPHY_CATBED"):
		var bed_at := (Vector2(216.0, 135.0) * 2.0).round() + offset
		var btex := AssetStore.get_v2_tex("spire/trophy-cat-bed.png")
		if btex != null:
			w.draw_texture_rect(btex, Rect2(bed_at - Vector2(24, 38), Vector2(48, 40)), false)
		else:
			w.draw_rect(Rect2(bed_at - Vector2(18, 10), Vector2(36, 16)), Color("#4d2e6b"))
			w.draw_rect(Rect2(bed_at - Vector2(14, 7), Vector2(28, 10)), Color("#c48cf0"))
			w.draw_rect(Rect2(bed_at - Vector2(18, 10), Vector2(36, 16)), Color("#f0c869"), false, 2.0)
	var at := (cat_position()*2).round()+offset
	var side := 1 if fmod(cat_time,16.0)>=12 else 0
	var sheet := AssetStore.get_v2_tex("secret/franklin.png")
	if sheet:
		w.draw_texture_rect_region(sheet, Rect2(at-Vector2(24,38),Vector2(48,40)), Rect2(48*cat_frame(),40*side,48,40))

func setup(w) -> void:
	cat_time=0.6
	phase = ""
	lens = false
	location_time = 0.0
	if is_instance_valid(surf): surf.stop()
	if not here(): return
	if GameState.map_id == LOFT and not art.has("glints"):
		art.glints = load(TEX + "glints.png")
	if not art.has("island"):
		for k in ["island","home","loft","boat","broken","view","sea","keepsakes","sea-edge","oars","dock-end"]:
			art[k] = load(TEX + k + ".png")
		surf = AudioStreamPlayer.new()
		w.add_child(surf)
		surf.stream = load("res://assets/audio/secret_surf.wav")
		surf.finished.connect(surf.play)
	trail.clear()
	follower = Vector2(GameState.px,GameState.py)
	for shift in [Vector2(-20,0),Vector2(20,0),Vector2(0,20),Vector2(0,-20)]:
		if w.can_stand(follower.x+shift.x, follower.y+shift.y):
			follower += shift
			break
	if GameState.map_id == SHORE:
		surf.volume_db = linear_to_db(SettingsManager.sfx_volume / 100.0)
		if not AudioManager._headless: surf.play()

func begin(main) -> void:
	main.enter_world(SHORE, SPAWN)
	main.world_view.paused = true
	phase = "wake"
	clock = 0.0

func tick(w,dt:float) -> void:
	if here() and surf.playing:
		surf.volume_db = linear_to_db(SettingsManager.sfx_volume / 100.0) - (14 if w.in_battle else 0)
	if phase in ["row","land"]:
		# Ignore the press that accepted the boat prompt.
		var skip := (phase=="land" or clock > 0.3) and Input.is_action_just_pressed("confirm")
		var previous := clock
		clock += dt
		if phase == "row" and (skip or clock >= CROSSING):
			var elapsed := maxf(0.0,clock - CROSSING)
			w.load_map("coast_g", LANDING)
			# Map setup clears any old cinematic.
			phase = "land"
			clock = elapsed
			previous = 0.0
		if phase == "land":
			if skip or clock >= ASHORE:
				finish_landing(w)
			elif previous < IMPACT and clock >= IMPACT:
				AudioManager.play_sfx("hit")
		return
	if not here(): return
	if GameState.map_id==HOME and not w.paused: cat_time+=dt
	if not w.paused: location_time=maxf(0,location_time-dt)
	if phase.is_empty(): return
	clock += dt
	if phase == "wake" and clock >= 4.6:
		phase = "ask"
		say(w,"wake","name")

func finish_landing(w) -> void:
	phase = ""
	GameState.flags["ISLE_LANDED"] = true
	GameState.flags["BOAT_WRECKED"] = true
	GameState.face = 3
	for i in GameState.trail.size():
		GameState.trail[i] = LANDING - Vector2(mini(21,i*4),0)
	GameState.save_game()
	say(w,"land")

func wreck_visible() -> bool:
	return GameState.map_id=="coast_g" and GameState.flags.has("BOAT_WRECKED") and phase!="land"

func near_wreck() -> bool:
	var feet := Vector2(GameState.px+8, GameState.py+13)
	return wreck_visible() and feet.distance_to(WRECK/2) <= 30

func follow() -> void:
	var pos := Vector2(GameState.px, GameState.py)
	if trail.is_empty() or pos.distance_to(trail.back()) >= 2:
		trail.append(pos)
	while trail.size()>1 and pos.distance_to(trail[1]) >= 20:
		trail.pop_front()
	if trail.size()>20: trail.pop_front()
	if pos.distance_to(trail.front()) >= 18: follower = trail.front()

func events(w) -> void:
	follow()
	if GameState.map_id == SHORE and not GameState.flags.has("ISLE_CRABS") and GameState.py < 353:
		w.start_battle.emit("crab", 253, Vector2(224,332), ["crab","crab"])

func say(w,key:String,after:String="") -> void:
	w.trigger_scenes.emit(["isle_"+key], "isle_"+after if after!="" else "")

func spot() -> String:
	var feet := Vector2(GameState.px+8,GameState.py+13)
	var best := ""
	var score := 35.0
	var face:Vector2 = [Vector2.DOWN,Vector2.UP,Vector2.LEFT,Vector2.RIGHT][GameState.face]
	for key in SPOTS[GameState.map_id]:
		if key=="oars" and GameState.flags.has("ISLE_OARS"): continue
		var d := Vector2(SPOTS[GameState.map_id][key])*16+Vector2(8,8)-feet
		if d.length()>36: continue
		var rank := d.length()-face.dot(d.normalized())*11
		if rank<score:
			score = rank
			best = key
	# A story hotspot always wins, even while Franklin crosses the rug.
	if GameState.map_id==HOME and best.is_empty() and feet.distance_to(cat_position())<=22:
		return "franklin"
	return best

func move_room(w,id:String,at:Vector2) -> void:
	AudioManager.play_sfx("door")
	w.load_map(id,at)
	GameState.save_game()

func interact(w) -> bool:
	var key := spot()
	match key:
		"": return false
		"home":
			move_room(w,HOME,Vector2(192,172))
			if not GameState.flags.has("ISLE_HOME"):
				GameState.flags["ISLE_HOME"]=true
				GameState.save_game()
				say(w,"home")
		"exit": move_room(w,SHORE,Vector2(336,172))
		"stairs": move_room(w,LOFT,Vector2(288,76))
		"down": move_room(w,HOME,Vector2(288,76))
		"knot": say(w,"wax" if GameState.flags.has("ISLE_ROPE") else "knot")
		"books2": say(w,"chart")
		"tea","bed":
			if GameState.flags.has("ISLE_REST_"+key):
				say(w,"warm" if key=="tea" else "wake_bed")
			else: say(w,key,"rest_"+key)
		"raft":
			say(w,"sail" if GameState.flags.has("ISLE_RAFT") else "raft")
			GameState.flags["ISLE_RAFT"]=true
		"robot":
			if GameState.flags.has("ISLE_COG"): say(w,"quiet")
			else: say(w,"robot","cog")
		"scope":
			lens_start = w.anim_t
			lens = true
			GameState.flags["ISLE_VIEW"]=true
			GameState.save_game()
			say(w,"scope","close")
		"crate":
			say(w,"crate","rope" if not GameState.flags.has("ISLE_ROPE") else "")
		"oars": take(w,key)
		"planks":
			if GameState.flags.has("ISLE_PLANKS"): say(w,"drift")
			else: take(w,key)
		"boat":
			if GameState.flags.has("ISLE_BOAT"):
				ask(w.get_parent())
			elif not GameState.flags.has("ISLE_DOCK"):
				GameState.flags["ISLE_DOCK"]=true
				GameState.save_game()
				say(w,"boat","repair")
			else: repair(w)
		_: say(w,key)
	return true

func take(w,key:String) -> void:
	GameState.flags["ISLE_"+key.to_upper()]=true
	AudioManager.play_sfx("chest")
	GameState.save_game()
	say(w,key)

func repair(w) -> void:
	if GameState.island_missing()!="":
		say(w,"missing")
	elif not GameState.flags.has("ISLE_VIEW"):
		say(w,"look")
	elif int(GameState.flags.get("ISLE_PATCH",0))<DataStore.island.repairs.size():
		var job:Dictionary = DataStore.island.repairs[int(GameState.flags.get("ISLE_PATCH",0))]
		w.paused = true
		w.get_parent().choice_menu.open_choice(job.prompt,job.options,"isle_mend")
	else:
		GameState.flags["ISLE_BOAT"]=true
		GameState.save_game()
		AudioManager.play_sfx("door")
		say(w,"fixed","board")

func choose(main,tag:String,index:int) -> void:
	var w=main.world_view
	if tag=="isle_mend":
		var step:=int(GameState.flags.get("ISLE_PATCH",0))
		var job:Dictionary=DataStore.island.repairs[step]
		if index<0 or index==job.options.size()-1:
			w.paused=false
			return
		if index==int(job.correct):
			GameState.flags["ISLE_PATCH"]=step+1
			AudioManager.play_sfx("door")
			GameState.save_game()
			say(w,job.scene,"repair")
		else: say(w,"try_"+job.scene,"repair")
	elif tag=="isle_row":
		if index==0: row()
		else: w.paused=false
	elif index==0:
		var key:=tag.trim_prefix("isle_rest_")
		GameState.flags["ISLE_REST_"+key]=true
		GameState.heal_all()
		GameState.save_game()
		say(w,"brunch" if key=="tea" else "sleep")
	else: w.paused=false

func ask(main) -> void:
	main.world_view.paused=true
	main.choice_menu.open_choice(DataStore.island.prompt,DataStore.island.options,"isle_row")

func finish(main,tag:String) -> void:
	var w = main.world_view
	match tag:
		"isle_name":
			main.mode = main.Mode.NAME_ENTRY
			main.hero_name_entry.open_name("",str(DataStore.get_class_data(GameState.hero_class).name))
			main.hero_name_entry.title.text=DataStore.island.name_prompt
		"isle_cog":
			if not GameState.flags.has("ISLE_COG"):
				GameState.give_gear(108)
				GameState.flags["ISLE_COG"]=true
				GameState.save_game()
			say(w,"cog")
		"isle_rest_tea","isle_rest_bed":
			var prompt:Array=DataStore.island.rests[tag.trim_prefix("isle_rest_")]
			main.choice_menu.open_choice(prompt[0],prompt.slice(1),tag)
		"isle_rope": take(w,"rope")
		"isle_repair": repair(w)
		"isle_board": ask(main)
		"isle_close":
			lens=false
			w.paused=false

func row() -> void:
	clock=0
	# Keep the island theme until load_map starts the coast crossfade.
	phase="row"

func actor(w,role:String,p:Vector2,face:int,walk:bool,lying:=false) -> void:
	var tex:=AssetStore.get_v2_char_frame(role,face,int(w.anim_t*7)%4,walk)
	if not tex: return
	w.draw_set_transform(p.round(), -PI/2 if lying else 0.0)
	w.draw_texture(tex,Vector2(-24,-32 if lying else -60))
	w.draw_set_transform(Vector2.ZERO)

# Atlas regions and positions use the island’s native 32 pixels per tile.
func detail(w, offset:Vector2, source:Rect2, at:Vector2) -> void:
	w.draw_texture_rect_region(art.keepsakes, Rect2(offset+at,source.size), source)

func draw_details(w, offset:Vector2) -> void:
	if GameState.map_id == SHORE:
		detail(w,offset,Rect2(0,0,92,54),Vector2(278,620)) # tide pool
		detail(w,offset,Rect2(96,0,42,30),Vector2(992,562)) # high-water ribbon
		detail(w,offset,Rect2(140,0,30,26),Vector2(416,640)) # shell
		detail(w,offset,Rect2(172,0,38,38),Vector2(724,292)) # mint
		detail(w,offset,Rect2(212,0,36,26),Vector2(538,168)) # gears
		detail(w,offset,Rect2(60,84,54,34),Vector2(386,770)) # sail
		if GameState.flags.has("ISLE_PLANKS"):
			detail(w,offset,Rect2(118,84,34,22),Vector2(322,776))
		return
	detail(w,offset,Rect2(96,40,46,40),Vector2(468,72)) # coast chart
	if GameState.map_id == HOME:
		detail(w,offset,Rect2(0,56,18,22),Vector2(326,188)) # tea tin
		var warm := GameState.flags.has("ISLE_REST_tea")
		detail(w,offset,Rect2(54 if warm else 20,56,34,22),Vector2(384,196))
		for x in [256,494]:
			detail(w,offset,Rect2(156,84,20,10),Vector2(x,312))
	else:
		detail(w,offset,Rect2(146,40,58,24),Vector2(130,50)) # gulls
		if GameState.flags.has("ISLE_OARS"):
			# The oars are baked into the room. Copy bare boards from across the rug.
			w.draw_texture_rect_region(art.loft,Rect2(offset+Vector2(148,180),Vector2(56,72)),Rect2(564,180,56,72))

## Open sea past the island picture's edge, on the picture's own 32 px grid and drawn from its own deep-sea
## tiles (sea-edge.png, cut from island.png by tools/boat_scene_art.py), so leaving the dock shows no rectangle.
func draw_open_sea(w, offset:Vector2) -> void:
	var size:Vector2=art.island.get_size()
	var cols:=int(size.x)/32
	var rows:=int(size.y)/32
	var kinds:=int(art["sea-edge"].get_width())/32
	for ty in range(floori(-offset.y/32.0),ceili((VIEW.y-offset.y)/32.0)):
		for tx in range(floori(-offset.x/32.0),ceili((VIEW.x-offset.x)/32.0)):
			if tx>=0 and tx<cols and ty>=0 and ty<rows: continue
			w.draw_texture_rect_region(art["sea-edge"],Rect2(offset+Vector2(tx,ty)*32,Vector2(32,32)),Rect2(32*sea_kind(tx,ty,kinds),0,32,32))

static func sea_kind(tx:int,ty:int,kinds:int) -> int:
	var h:=(tx*73856093)^(ty*19349663)
	return posmod(h^(h>>7),kinds)

## Rowing: one oar each side, pivoting on the gunwale beside the rower. oars.png has 8 stroke frames:
## 0-4 drive (blade in the water from the bow back to the stern, catch splash, release swirl), 5-7 recovery
## (blade lifted and feathered, dripping). Row 0 is the near oar (over the hull side, drawn after the boat),
## row 1 the far oar (behind the rowers, drawn before them).
func stroke_frame() -> int:
	return int(clock*STROKE_FPS)%8

func draw_oar(w, seat:Vector2, far:int) -> void:
	var lock:=seat+Vector2(19,-18 if far else 10)
	var at:=lock-Vector2(48,104 if far else 6)
	w.draw_texture_rect_region(art.oars,Rect2(at,Vector2(96,112)),Rect2(96*stroke_frame(),112*far,96,112))

func draw(w) -> void:
	var offset:Vector2 = -w.cam_offset*2
	var t:float=w.anim_t
	var rowing:=phase=="row"
	var progress:=smoothstep(0.0,6.0,clock) if rowing else 0.0
	var drift:=roundf(62*clock) if rowing else 0.0
	offset.x-=round(progress*460) + drift
	if GameState.map_id==SHORE:
		draw_open_sea(w,offset)
	w.draw_texture(art[GameState.map_id.trim_prefix("secret_")],offset)
	if GameState.map_id==SHORE:
		w.draw_texture(art["dock-end"],offset+DOCK_END)
	draw_details(w,offset)
	var role:=str(DataStore.get_class_data(GameState.hero_class).key)
	var hero:=Vector2(GameState.px,GameState.py)*2+Vector2(16,30)+offset
	if GameState.map_id==SHORE:
		for i in 42:
			var x:=posmod(i*131+int(t*11),768)
			var y:=posmod(i*71,430)
			var tile:=Vector2i((Vector2(x,y)-offset)/32.0)
			if (tile.x>=36 or tile.y>=29 or tile.x<3) and (tile.y!=15 or tile.x>40):
				w.draw_line(Vector2(x,y),Vector2(x+8,y),Color(0.85,1,1,0.22+0.2*sin(t*2+i)),2)
		if not GameState.flags.has("ISLE_CRABS"):
			var crab:=AssetStore.get_v2_battle_foe_frame("crab",false)
			if crab:
				for i in 2: w.draw_texture_rect(crab,Rect2(Vector2(424+38*i,677+sin(t*4+i)*3)+offset,Vector2(40,40)),false)
		var seat:=Vector2(1325+round(progress*300)+drift,492+round(sin(t*2)*2))+offset
		if rowing:
			draw_oar(w,seat,1)
			actor(w,"waterys",seat+Vector2(-20,1),3,false)
			actor(w,role,seat+Vector2(19,1),2,false)
		w.draw_texture(art["boat" if GameState.flags.has("ISLE_BOAT") else "broken"],seat-Vector2(49,24))
		if not GameState.flags.has("ISLE_BOAT"):
			detail(w,seat,Rect2(180,84,22,18),Vector2(-15,-14))
		if rowing:
			draw_oar(w,seat,0)
			w.draw_rect(Rect2(Vector2.ZERO,VIEW), Color(MIST,smoothstep(CROSSING-1.6,CROSSING,clock)))
			return
	if w.in_battle: return
	if phase in ["wake","ask"]:
		var approach:=smoothstep(1.8,4.5,clock)
		actor(w,"waterys",hero+Vector2(0,-124+approach*82),0,approach>0 and approach<1)
		actor(w,role,hero,0,false,true)
		w.draw_rect(Rect2(0,0,768,432),Color(0,0,0,1-smoothstep(0.6,2.6,clock)))
		return
	var companion:=follower*2+Vector2(16,30)+offset
	var cat_front := GameState.map_id==HOME and cat_position().y*2+offset.y>hero.y
	if GameState.map_id==HOME and not cat_front: draw_cat(w,offset)
	if companion.y<=hero.y: actor(w,"waterys",companion,GameState.face,w.moving)
	actor(w,role,hero,GameState.face,w.moving)
	if companion.y>hero.y: actor(w,"waterys",companion,GameState.face,w.moving)
	if cat_front: draw_cat(w,offset)
	if location_time>0.0 and not w.paused:
		var alpha:=minf(1.0,location_time*2.0)
		w.draw_rect(Rect2(190,12,388,38),Color(0.04,0.09,0.17,0.78*alpha))
		w.draw_set_transform(Vector2(0,14),0,Vector2(2,2))
		w.draw_string(UiTheme.get_pixel_font(),Vector2(95,12),DataStore.island.place,HORIZONTAL_ALIGNMENT_CENTER,194,8,Color(1,0.88,0.59,alpha))
		w.draw_set_transform(Vector2.ZERO)
	if lens:
		w.draw_texture(art.view, Vector2.ZERO)
		# Eight seconds at 16 fps. Pack only the four moving regions per cell.
		var frame := floori((t - lens_start) * 16.0) % 128
		var cell := Vector2((frame % 8) * 416, (frame >> 3) * 140)
		w.draw_texture_rect_region(art.glints, Rect2(176,216,416,74), Rect2(cell, Vector2(416,74)))
		w.draw_texture_rect_region(art.glints, Rect2(278,31,180,66), Rect2(cell + Vector2(0,74), Vector2(180,66)))
		w.draw_texture_rect_region(art.glints, Rect2(228,151,26,58), Rect2(cell + Vector2(180,74), Vector2(26,58)))
		w.draw_texture_rect_region(art.glints, Rect2(395,128,85,58), Rect2(cell + Vector2(206,74), Vector2(85,58)))
	elif not w.paused and spot()!="":
		var p:=hero-Vector2(0,68+round(2*sin(t*4)))
		w.draw_circle(p,7,Color("#251935"))
		w.draw_colored_polygon(PackedVector2Array([p+Vector2(-4,-2),p+Vector2(4,-2),p+Vector2(0,4)]),Color("#ffe592"))

# The moving hull and the permanent beach object share the same anchor.
func draw_landing(w) -> void:
	var offset:Vector2 = -w.cam_offset*2
	var role:=str(DataStore.get_class_data(GameState.hero_class).key)
	var seat:=WRECK+offset
	if clock < IMPACT:
		w.draw_texture(REEF,seat+Vector2(-37,-3))
		seat.x += round(260.0*(1.0-clock/IMPACT))
		seat.y += round(3*sin(clock*5))
		draw_oar(w,seat,1)
		actor(w,"waterys",seat+Vector2(-20,1),3,false)
		actor(w,role,seat+Vector2(19,1),2,false)
		w.draw_texture(art.boat,seat-Vector2(49,24))
		draw_oar(w,seat,0)
		w.draw_rect(Rect2(Vector2.ZERO,VIEW),Color(MIST,1.0-smoothstep(0.0,1.45,clock)))
		return
	var age := clock-IMPACT
	var lift := sin(PI*clampf(age/0.5,0,1))
	var hull := seat-Vector2(0,round(9*lift))
	# Hop over the near gunwale, then walk through the shallows in front of the boat.
	var hop := smoothstep(0.44,1.0,age)
	var step := smoothstep(1.0,ASHORE-IMPACT,age)
	var jump_y := 36*hop-24*sin(PI*hop)
	if hop < 0.5:
		actor(w,"waterys",hull+Vector2(-20,jump_y-18*lift),2,false)
		actor(w,role,hull+Vector2(19,jump_y-18*lift),2,false)
	w.draw_texture(art.broken,hull-Vector2(49,24))
	w.draw_texture(REEF,seat+Vector2(-37,-3))
	if hop >= 0.5:
		for i in 2:
			var start := seat+Vector2(-20 if i==0 else 19,jump_y)
			var end := offset+LANDING*2+Vector2(-26 if i==0 else 16,30)
			var feet := start.lerp(end,step)
			feet.y += 18*sin(PI*step)
			actor(w,"waterys" if i==0 else role,feet,2 if step<0.99 else 3,step>0 and step<0.99)
			if step>0 and feet.x>seat.x-32:
				var width:=roundf(14+4*sin(age*16+i))
				w.draw_rect(Rect2(feet-Vector2(width,4),Vector2(2*width,5)),Color(0.85,1,1,0.8))
	if age < 0.8:
		for i in 18:
			var t:=age/0.8
			var drop:=seat+Vector2((i-8.5)*(4+6*t),10-4*t*(1-t)*(32+i%5*13))
			w.draw_circle(drop.round(),(1-t)*5,Color.WHITE if i%2 else Color("#87e4ee"))
