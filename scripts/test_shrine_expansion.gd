extends Node
var failures: Array[String] = []
var lengths: Dictionary = {}
func check(ok: bool, note: String) -> void:
	if not ok:
		failures.append(note)
		push_error(note)
func _ready() -> void:
	call_deferred("run")
func flood(w, start: Vector2) -> Dictionary:
	var seen: Dictionary = {start: start}
	var queue: Array[Vector2] = [start]
	var head := 0
	while head < queue.size():
		var here := queue[head]
		head += 1
		for dir in [Vector2(4,0),Vector2(-4,0),Vector2(0,4),Vector2(0,-4)]:
			var to: Vector2 = here + dir
			if not seen.has(to) and w.can_stand(to.x,to.y):
				seen[to] = here
				queue.append(to)
	return seen
func near(seen: Dictionary, target: Vector2) -> Vector2:
	var best := Vector2(-10000,-10000)
	for v in seen:
		if v.distance_to(target) < best.distance_to(target):best=v
	return best
func route(seen: Dictionary, end: Vector2) -> Array[Vector2]:
	var result: Array[Vector2] = [end]
	var now := end
	while seen[now] != now:
		now = seen[now]
		result.push_front(now)
	return result
func run() -> void:
	GameState.save_path="user://shrine_expansion_test.json"
	SettingsManager.set_config_path("user://shrine_expansion_test.cfg")
	var main=load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	GameState.new_game(0)
	GameState.qstate=4
	GameState.flags["TUCK"]=true
	for i in range(3): GameState.flags["SHRINE_GUARD_"+str(i)]=true
	GameState.join_waterys()
	main.enter_world("shrine_f",Vector2(28,95))
	var w=main.world_view
	w.paused=true
	var ids=["shrine_f","shrine_f_b2","shrine_f_b3","shrine_f_b4"]
	for id in ids:
		var m: Dictionary=DataStore.get_map(id)
		check(not m.is_empty(),"registered "+id)
		var spawn=Vector2(m.spawn_px[0],m.spawn_px[1])
		w.load_map(id,spawn)
		w.run_cool=999
		check(w.can_stand(GameState.px,GameState.py),"safe spawn "+id)
		var seen=flood(w,spawn)
		for chest in m.chests:
			var cp: Vector2=w._entity_px(chest)
			check(near(seen,cp).distance_to(cp)<20,"reachable chest %s/%s"%[id,chest.id])
		if id == "shrine_f_b4":
			var chest_end=near(seen,w._entity_px(m.bosses[0]))
			lengths[id]=(route(seen,chest_end).size()-1)*4
			check(lengths[id]>500,"long final floor route")
		for pad in m.pads:
			var pr: Rect2=w._pad_rect_px(pad)
			var target=near(seen,pr.get_center()-Vector2(8,13))
			check(Rect2(target+Vector2(4,10),Vector2(8,6)).intersects(pr),"reachable stair "+pad.id)
			var points=route(seen,target)
			if pad.get("label","")=="DOWN":
				lengths[id]=(points.size()-1)*4
				check(lengths[id]>500,"meaningfully longer floor "+id)
			# Walk every edge through real collision/movement, then trigger the pad.
			w.load_map(id,spawn)
			w.run_cool=999
			for pos in points:
				w._step_x(pos.x-GameState.px,false)
				w._step_y(pos.y-GameState.py,false)
				check(Vector2(GameState.px,GameState.py).distance_to(pos)<0.1,"walk edge "+id)
			w.check_world_events()
			check(GameState.map_id==pad.target,"pad reaches "+pad.target)
			w.run_cool=999
			check(w.can_stand(GameState.px,GameState.py),"safe destination "+pad.id)
			w.check_world_events()
			check(GameState.map_id==pad.target,"no arrival bounce "+pad.id)
		w.load_map(id,spawn)
		GameState.save_game()
		GameState.map_id="town_a"
		check(GameState.load_game(),"floor save load "+id)
		check(GameState.map_id==id and GameState.flags.has("TUCK"),"floor and quest persist "+id)
		w.load_map(id,Vector2(GameState.px,GameState.py))
		check(w.can_stand(GameState.px,GameState.py),"loaded floor is safe "+id)
	# Old Tortuga Temple positions: walls are relocated safely; existing state survives.
	GameState.flags["LANTERN"]=true
	GameState.flags["WARDEN"]=true
	GameState.chests_open[8]=true
	for old_pos in [Vector2(124,32),Vector2(124,76),Vector2(104,175),Vector2(208,103),Vector2(28,95)]:
		w.load_map("shrine_f",old_pos)
		check(w.can_stand(GameState.px,GameState.py),"old save safe "+str(old_pos))
		check(GameState.flags.has("LANTERN") and GameState.flags.has("WARDEN") and GameState.chests_open.has(8),"old progression retained")
	# King Bat victory must not bypass Shrine guards; Warden victory may.
	GameState.flags.erase("WARDEN")
	GameState.flags["KINGBAT"] = true
	GameState.flags.erase("SHRINE_GUARD_0")
	w.load_map("shrine_f",Vector2(28,95))
	var guard: Dictionary=w.map_data.foes[-1]
	check(not w._cave_foe_cleared(guard),"King Bat does not clear Shrine guards")
	GameState.flags["SHRINE_GUARD_0"]=true
	check(w._cave_foe_cleared(guard),"guard victory persists independently")
	print("SHRINE_ROUTE_LENGTHS ",JSON.stringify(lengths))
	print("SHRINE_EXPANSION_OK" if failures.is_empty() else "SHRINE_EXPANSION_FAILED "+str(failures.size()))
	get_tree().quit(0 if failures.is_empty() else 1)
