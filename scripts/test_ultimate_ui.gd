extends Node
const Timing=preload("res://scripts/attack_timing.gd")
var checks:=0
var failures:Array[String]=[]
func check(ok:bool,note:String)->void:
	checks+=1
	if not ok:failures.append(note);push_error(note)
func _ready()->void:call_deferred("run")
func run()->void:
	GameState.save_path="user://ultimate-ui.json"
	var rng:=RandomNumberGenerator.new()
	for seed_value in range(32):
		rng.seed=seed_value
		for mode in ["normal","wide","auto"]:
			var t:=Timing.new();t.configure(4,seed_value%4,rng);t.mode=mode
			check(t.button!=seed_value%4,"First ultimate button avoids last command")
			for i in range(4):
				t.release();t.advance(0.8)
				if mode!="auto":t.press_button(t.button)
				t.advance(0.3)
				if i<3:t.advance(0.13)
			check(t.finished and t.results.size()==4 and t.button_history.size()==4,"All four rings resolve")
			var unique:Dictionary={}
			for button in t.button_history:unique[button]=true
			check(unique.size()==4,"Four unique face buttons")
			check(t.multiplier()==(1.25 if mode=="auto" else 1.6),"Ultimate scoring/accessibility")
	var b=load("res://scripts/battle_view.gd").new();add_child(b);b.set_process(false)
	for mode in ["normal","wide","auto","miss"]:
		GameState.new_game(0);GameState.ultimate_charge[0]=100
		SettingsManager.attack_timing="normal" if mode=="miss" else mode
		b.begin_battle_group(["mossling"],2);b.step_confirm();b.foes[0].hp=500;b.foes[0].max_hp=500
		b.choose_menu_index(2);b.choose_menu_index(b.menu_list.find(b.ULTIMATE_CODE))
		check(b.bstate=="timing" and b.attack_timing.count==4 and b.attack_timing.ultimate,"Live ultimate has gold four-ring prompt")
		var en:=GameState.member_en(0)
		for ring in range(4):
			b.attack_timing.release();b.advance_attack_timing(0.8)
			if mode not in ["auto","miss"]:b.attack_timing.press_button(b.attack_timing.button)
			b.advance_attack_timing(0.4)
			if ring<3:
				check(GameState.ultimate_charge[0]==100 and b.foes[0].hp==500,"No early payment/damage")
				b.advance_attack_timing(0.13)
		check(GameState.ultimate_charge[0]==0 and b.foes[0].hp<500 and GameState.member_en(0)==en,"One final blow/payment, zero EN, guaranteed Miss effect")
		var hp:int=b.foes[0].hp;b.advance_attack_timing(5)
		check(b.foes[0].hp==hp,"Finished chain cannot repeat effect")
		check(b.ultimate_ledger.pending.is_empty(),"Ultimate rings earn no meter")
	# Cancel a targeted ultimate and verify complete menu/caption and meter layout.
	GameState.new_game(1);GameState.join_waterys();GameState.join_gamersnacks();GameState.ultimate_charge={0:100,1:62,2:100}
	b.begin_battle_group(["mossling"],2);b.step_confirm()
	b.choose_menu_index(1);b.choose_menu_index(b.menu_list.find(b.ULTIMATE_CODE));check(b.bstate=="target","Single-target ultimate asks target")
	b._cancel_current();check(GameState.ultimate_charge[0]==100 and b.bstate=="menu","Target cancel free")
	b.actor_mid=2;b._show_menu();b.choose_menu_index(1);b.menu_sel=b.menu_list.find(b.ULTIMATE_CODE);b._refresh_ui()
	check("Mega Munchy Madness" in b._ultimate_caption.text,"Approved name in live UI")
	check(b.get_layout_audit().ok,"Menu grid remains inside panel without overlaps")
	check(b._ultimate_stats[2].text.begins_with(">"),"Acting party member remains visibly marked")
	check(b._panel.position==Vector2(10,114),"Meters do not cover the battle stage")
	for stats in b._ultimate_stats:
		check(UiTheme.get_pixel_font().get_string_size(stats.text,HORIZONTAL_ALIGNMENT_LEFT,-1,8).x<=stats.size.x,"Party stat text fits meter column")
	check(b._ultimate_meters[1].value==62 and b._ultimate_labels[2].text.ends_with("READY"),"Separate visible meters")
	b.actor_mid=1;b._show_menu();b.choose_menu_index(2);b.menu_sel=b.menu_list.find(b.ULTIMATE_CODE);b._refresh_ui()
	var found:=false
	for label in b._opt_labels:
		if label.visible and "ULT 62/100" in label.text:found=true
	check(found,"Unready menu shows exact charge")
	b.ultimate_ledger.record(1,"visual",true,0,false);b._refresh_ui()
	check(b._ultimate_meters[1].value==62 and b._ultimate_pending[1].value==66,"Provisional meter visibly distinct")
	# Check actual post-layout bounds, not the requested size of a themed bar.
	b.show()
	await get_tree().process_frame
	for charge in [0,62,100]:
		for provisional in [0,18,100]:
			for mid in b.party_ids:
				b.ultimate_ledger.bank[mid]=charge;b.ultimate_ledger.pending[mid]=provisional
			b._refresh_ui()
			await get_tree().process_frame
			for i in range(3):
				var meter:Control=b._ultimate_meters[i]
				var pending:Control=b._ultimate_pending[i]
				var label:Control=b._ultimate_labels[i]
				var stats:Control=b._ultimate_stats[i]
				if charge==0 and provisional==0 and i==0: print("METER_BOUNDS stats=",stats.get_rect()," label=",label.get_rect()," meter=",meter.get_rect()," font_height=",UiTheme.get_pixel_font().get_height(8))
				check(meter.size==Vector2(48,3) and pending.size==Vector2(48,3),"Actual meter stays 48x3 after layout/value updates")
				check(label.size.y==12 and UiTheme.get_pixel_font().get_height(8)<=label.size.y,"Caption fits actual fixed text height")
				check(meter.get_combined_minimum_size()==Vector2.ZERO,"No theme-imposed bar minimum")
				check(not meter.get_rect().intersects(stats.get_rect()) and not label.get_rect().intersects(stats.get_rect()),"Sliver and READY/+N never cover HP/EN")
				check(not label.get_rect().intersects(meter.get_rect()),"Meter label remains beside sliver")
				check(Rect2(Vector2.ZERO,b._panel.size).encloses(meter.get_rect()) and Rect2(Vector2.ZERO,b._panel.size).encloses(label.get_rect()),"Meter and label stay inside panel")
				check(pending.fill_rect().size.x<=48 and meter.fill_rect().size.x<=48,"Overflow values clamp within thin track")
				check(UiTheme.get_pixel_font().get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,8).x<=label.size.x,"READY/+N text fits")
	b.free();SettingsManager.attack_timing="normal"
	var main=load("res://scenes/main.tscn").instantiate();add_child(main)
	await get_tree().process_frame
	main.set_process(false)
	GameState.new_game(0);GameState.ultimate_charge[0]=100;GameState.save_game()
	GameState.ultimate_charge[0]=0
	main._on_battle_ended("lose",2)
	check(GameState.ultimate_charge[0]==0,"Checkpoint retry cannot refund spent ultimate")
	GameState.load_game();check(GameState.ultimate_charge[0]==0,"Retry spend remains saved")
	main.free()
	print("ULTIMATE_UI_OK checks=%d"%checks if failures.is_empty() else str(failures))
	get_tree().quit(0 if failures.is_empty() else 1)
