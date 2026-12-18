extends Node
var checks:=0
func check(ok:bool,message:String)->void:
	checks+=1
	if not ok:push_error(message);get_tree().quit(1)
func _ready()->void:call_deferred("run")
func run()->void:
	GameState.save_path="user://portrait-fixture.json"
	var b=load("res://scripts/battle_view.gd").new();add_child(b);b.set_process(false)
	for cls in DataStore.classes.size():
		for party_size in [1,2,3]:
			GameState.new_game(cls);GameState.lv=40;GameState.custom_hero_name="WWWWWWWWWWWW"
			if party_size>1:GameState.join_waterys()
			if party_size>2:GameState.join_gamersnacks()
			GameState.heal_all();b.begin_battle_group(["mossling"],7);b.step_confirm()
			for actor in b.party_ids:
				b.actor_mid=actor
				for state in [0,1,2]:
					for mid in b.party_ids:
						GameState.member_set_hp(mid,0 if state==0 else (1 if state==1 else GameState.member_max_hp(mid)))
						GameState.member_set_en(mid,0 if state==0 else GameState.member_max_en(mid))
						b.ultimate_ledger.bank[mid]=100 if state==2 else 62;b.ultimate_ledger.pending[mid]=18
					b._refresh_ui();await get_tree().process_frame
					check(b._panel.get_rect()==Rect2(10,114,364,98),"Actual panel footprint")
					for i in range(3):
						var row=b._ultimate_stats[i]
						check(row.visible==(i<party_size),"Unused rows hidden")
						if not row.visible:continue
						check(row.get_rect()==Rect2(6,3+13*i,258,12),"Actual row bounds stable")
						check(row.portrait.get_rect()==Rect2(0,0,12,12),"Fixed portrait slot")
						check(row.portrait_path == "res://assets/art_v2/portraits/"+GameState.member_role(b.party_ids[i])+".png" and row.portrait.texture.get_size()==Vector2(512,512),"Approved HD portrait loaded for the member")
						if i==2:check(row.shown_name=="Gamersnacks","Companion full name fits")
						for native in [true,false]:
							var rects:Array=row.text_bounds(native)
							for r in rects:
								check(Rect2(Vector2.ZERO,row.size).encloses(r),"Actual shaped text fits")
								check(not r.intersects(row.SLOT),"Portrait never covers text")
							check(not rects[0].intersects(rects[1]) and not rects[1].intersects(rects[2]),"Name/HP/EN never overlap")
						for n in [row,b._ultimate_meters[i],b._ultimate_labels[i]]:
							check(n.get_rect().end.y<=42,"Status never crosses command separator")
						check(not row.get_rect().intersects(b._ultimate_meters[i].get_rect()),"Sliver outside text row")
	b.free();print("PANEL_PORTRAITS_OK checks=%d"%checks);get_tree().quit()
