extends Node
var checks := 0
var failures: Array[String] = []
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label);push_error(label)
func _ready() -> void: call_deferred("run")
func run() -> void:
	GameState.save_path="user://era-chests-test.json"
	GameState.new_game(0)
	var world=load("res://scripts/world_view.gd").new()
	add_child(world);world.set_process(false);world.hide()
	var totals := {"past":0,"future":0}
	var maps := {"past":0,"future":0}
	var closed := AssetStore.get_v2_tex("objects/chest-closed.png")
	var opened := AssetStore.get_v2_tex("objects/chest-open.png")
	check(closed != null and opened != null,"Both shipped v2 textures load")
	check(closed.get_size()==Vector2(40,48) and opened.get_size()==Vector2(40,48),"Native art dimensions")
	for file in DirAccess.get_files_at("res://data/maps"):
		if not file.ends_with(".json"): continue
		var data: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/"+file))
		var era: String=data.get("era","")
		if era not in ["past","future"] or data.get("chests",[]).is_empty(): continue
		world.map_data=data
		maps[era]+=1;totals[era]+=data.chests.size()
		for is_open in [false,true]:
			GameState.chests_open.clear()
			if is_open:
				for chest in data.chests: GameState.chests_open[int(chest.id)]=true
			var before:=GameState.chests_open.duplicate(true)
			var entries: Array=[]
			var offset:=Vector2(-48,-22)
			world._append_era_chests_v2(entries,offset)
			check(entries.size()==data.chests.size(),"Every chest drawn once "+file)
			for i in range(entries.size()):
				var entry: Dictionary=entries[i]
				var chest: Dictionary=data.chests[i]
				var foot: Vector2=world._entity_px(chest)*2+offset+Vector2(16,28)
				check(entry.tex==(opened if is_open else closed),"V2 open/closed texture "+file+str(chest.id))
				check(entry.size==Vector2(40,48) and entry.pos==foot-Vector2(20,44),"Size/anchor "+file+str(chest.id))
				check(entry.y==foot.y and entry.era_chest and entry.shadow==Rect2(foot.x-8,foot.y-5,38,15),"Y-sort foot and shadow "+file+str(chest.id))
			check(GameState.chests_open==before,"Drawing does not change saved open state "+file)
	check(totals=={"past":13,"future":22} and maps=={"past":7,"future":13},"Exact authorized 35 chests across 20 maps")
	# Simulate unavailable PNGs using the loader cache, never moving/deleting assets.
	for is_open in [false,true]:
		var path: String="res://assets/art_v2/objects/chest-"+("open" if is_open else "closed")+".png"
		var saved: Texture2D=AssetStore._sheets[path]
		AssetStore._sheets[path]=null
		GameState.chests_open.clear()
		world.map_data={"chests":[{"id":9999,"px":[40,50]}]}
		if is_open: GameState.chests_open[9999]=true
		var entries: Array=[];world._append_era_chests_v2(entries,Vector2.ZERO)
		check(entries[0].tex==AssetStore.get_prop_sprite("chest_open" if is_open else "chest_closed",0),"Missing v2 uses correct null fallback")
		AssetStore._sheets[path]=saved
	world.free()
	print("ERA_CHESTS_OK checks=%d"%checks if failures.is_empty() else "ERA_CHESTS_FAILED "+str(failures))
	get_tree().quit(0 if failures.is_empty() else 1)
