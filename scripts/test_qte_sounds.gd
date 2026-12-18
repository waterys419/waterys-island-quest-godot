extends Node
const Timing = preload("res://scripts/attack_timing.gd")
var checks := 0
var failures: Array[String] = []
var cues: Array[String] = []
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label);push_error(label)
func _ready() -> void: call_deferred("run")
func heard(key: String) -> void:
	if key.begins_with("qte_") or key.begins_with("skill_") or key=="hit": cues.append(key)
func run() -> void:
	# Pin the non-crit baseline; dedicated crit fixtures cover chance/damage.
	for skill in DataStore.skills.values():
		if int(skill.get("kind",0)) in [0,3,7]: skill["crit_chance"] = 0.0
	AudioManager._headless=true
	AudioManager.set_sfx_volume(80)
	GameState.save_path="user://qte-sounds-test.json"
	for row in [["Miss","qte_miss"],["Good","qte_good"],["Perfect","qte_perfect"]]:
		check(Timing.sound_key(row[0],[],false,false)==row[1],"Ring mapping "+row[0])
		check(Timing.sound_key(row[0],[],false,true)=="","Automatic Good silent mapping "+row[0])
	for state in [[],["Perfect"],["Good","Perfect"],["Perfect","Miss","Perfect"]]:
		check(Timing.sound_key("Perfect",state,true,false)=="","Not critical: "+str(state))
	for state in [["Perfect","Perfect"],["Perfect","Perfect","Perfect"]]:
		check(Timing.sound_key("Perfect",state,true,false)=="","Full Perfect alone is not critical")
		check(Timing.sound_key("Perfect",state,true,true)=="","Automatic never critical")
	check(Timing.sound_key("Miss",[],true,false,true)=="qte_crit","Real crit sound independent of ring grade")
	check(Timing.sound_key("Good",[],true,true,true)=="qte_crit","Real crit remains audible in Automatic Good")
	var streams: Array = []
	seed(428);var expected := randi();seed(428)
	for key in AudioManager.QTE_SFX:
		var sound: AudioStreamWAV=AudioManager._make_blip(key)
		check(sound.data.size()>100 and sound.mix_rate==22050 and sound.format==AudioStreamWAV.FORMAT_16_BITS,"PCM exists "+key)
		var nonzero := false
		for byte in sound.data:
			if byte!=0: nonzero=true;break
		check(nonzero,"Audible waveform "+key)
		check(sound.data[0]==0 and sound.data[1]==0 and sound.data[-1]==0 and sound.data[-2]==0,"Click-free endpoints "+key)
		for previous in streams: check(previous.data!=sound.data,"Distinct sample data "+key)
		var peak := 0
		var energy := 0.0
		for i in range(sound.data.size()/2):
			var sample := sound.data.decode_s16(i*2)
			peak = maxi(peak, absi(sample))
			energy += float(sample)*sample
		check(peak > 3000 and peak <= 29491, "Controlled brass peaks/headroom " + key)
		check(sqrt(energy/(sound.data.size()/2))/32767.0 > 0.008, "Percussion has audible body " + key)
		check(sound.get_length() <= (1.2 if key == "qte_crit" else 0.6), "Short cue " + key)
		if key != "qte_miss": check(sqrt(energy/(sound.data.size()/2))/32767.0 > 0.30, "Power cue density " + key)
		check(sound.data == AudioManager._make_blip(key).data, "Stable cached source waveform " + key)
		streams.append(sound)
	check(randi()==expected,"Sound synthesis does not consume combat RNG")
	for step in range(6):
		check(is_equal_approx(AudioManager.qte_pitch("qte_perfect", step, 0), pow(2.0, float([0,2,4,7,9,12][step])/12.0)), "Pentatonic rung " + str(step))
	check(AudioManager.qte_pitch("qte_perfect", 100, 0)==2.0, "Perfect ladder capped at octave")
	check(AudioManager.perfect_step(["Perfect","Perfect"])==2, "Consecutive Perfect climb")
	check(AudioManager.perfect_step(["Perfect","Good","Perfect"])==1, "Good breaks streak")
	check(AudioManager.perfect_step(["Perfect","Miss"])==0 and AudioManager.perfect_step([])==0, "Miss/new command reset streak")
	check(AudioManager.qte_pitch("qte_good", 5, 0)==1.0, "Other grades do not climb")
	check(AudioManager._qte_flair("qte_miss",0.2,0.36)==0.0, "Miss receives no flair")
	for key in ["qte_good","qte_perfect","qte_crit"]:
		var flair_peak := 0.0
		for i in range(100): flair_peak = maxf(flair_peak, absf(AudioManager._qte_flair(key,float(i)/100.0,1.18)))
		check(flair_peak>0.1, "Flair exists " + key)
	var judged: Array = []
	var t:=Timing.new();t.ring_judged.connect(func(grade): judged.append(grade))
	t.release();t.advance(0.8);t.press_button(1)
	check(judged==["Miss"],"Wrong-button cue is immediate")
	t.press();t.advance(1.0)
	check(judged==["Miss"],"No duplicate at ring deadline")
	t=Timing.new();judged.clear();t.ring_judged.connect(func(grade): judged.append(grade))
	t.advance(1.0);t.advance(2.0)
	check(judged==["Miss"],"No-press timeout sounds once")
	# Exercise actual battle wiring, not just the pure mapping.
	AudioManager.sfx_requested.connect(heard)
	var b=load("res://scripts/battle_view.gd").new();add_child(b);b.set_process(false)
	for spec in [[3,["Perfect","Perfect"],"normal"],[3,["Good","Miss"],"normal"],[0,["Perfect"],"normal"],[3,["Good","Good"],"auto"]]:
		GameState.new_game(0)
		SettingsManager.attack_timing=spec[2]
		b.begin_battle_group(["mossling"],7);b.step_confirm();b.foes[0].hp=500;b.foes[0].max_hp=500
		cues.clear();b._queue_skill(DataStore.get_skill(spec[0]),0)
		for ring in range(spec[1].size()):
			var grade: String=spec[1][ring]
			b.attack_timing.release()
			b.advance_attack_timing(0.7 if grade=="Good" else 0.8)
			if spec[2]!="auto":
				b.attack_timing.press_button((b.attack_timing.button+1)%4 if grade=="Miss" else b.attack_timing.button)
				check(cues[-1]==Timing.sound_key(grade,[],false,false),"Each live ring sounds immediately")
			b.advance_attack_timing(0.4)
			if ring<spec[1].size()-1: b.advance_attack_timing(0.13)
		var wanted: Array = []
		if spec[2] != "auto":
			for grade in spec[1]:
				wanted.append(Timing.sound_key(grade,[],false,false))
		wanted.append("skill_%d" % spec[0])
		check(cues==wanted,"Exactly the intended cues at damage: "+str(spec))
		var before:=cues.size();b.advance_attack_timing(5)
		check(cues.size()==before,"Critical/hit cannot replay")
	b.free();AudioManager.sfx_requested.disconnect(heard)
	# Dummy audio backend only: inspect actual player routing without audible output.
	var manager=load("res://scripts/audio_manager.gd").new();add_child(manager)
	manager.prepare_qte_sounds()
	check(manager.QTE_SFX.all(func(key): return manager._sfx_cache.has(key)), "All cues ready before first judgment")
	manager._headless=false
	manager.set_sfx_volume(65)
	manager.play_sfx("qte_perfect");manager.play_sfx("qte_crit");manager.play_sfx("hit")
	check(manager._qte_players[0].stream==manager._sfx_cache["qte_perfect"] and manager._qte_players[1].stream==manager._sfx_cache["qte_crit"],"Separate voices preserve Perfect and critical overlap")
	check(manager._sfx_player.stream==manager._sfx_cache["hit"],"Hit has independent voice")
	check(manager._qte_players[0].playing and manager._qte_players[1].playing,"QTE voices not stolen")
	check(is_equal_approx(manager._qte_players[0].volume_db,manager._sfx_player.volume_db),"QTE respects same SFX volume")
	manager.play_sfx("qte_perfect", 2)
	check(absf(manager._qte_players[2].pitch_scale-pow(2.0,4.0/12.0))<0.004, "Live Perfect ladder with bounded cents")
	manager._audio_random.seed=928
	manager.play_sfx("qte_good")
	var first_pitch: float=manager._qte_players[3].pitch_scale
	manager.play_sfx("qte_good")
	check(first_pitch != manager._qte_players[4].pitch_scale and absf(first_pitch-1.0)<0.0012 and absf(manager._qte_players[4].pitch_scale-1.0)<0.0012, "Repeated sounds vary by a few cents on separate voices")
	manager.set_sfx_volume(0)
	manager.play_sfx("qte_good")
	check(not manager._sfx_player.playing and manager._qte_players.all(func(player): return not player.playing and player.volume_db==-80.0),"Volume zero stops and suppresses all SFX voices")
	# Let the dummy audio mixer release stopped playback objects before shutdown.
	await get_tree().create_timer(0.15).timeout
	manager.free()
	await get_tree().create_timer(0.25).timeout
	SettingsManager.attack_timing="normal"
	print("QTE_SOUNDS_OK checks=%d"%checks if failures.is_empty() else "QTE_SOUNDS_FAILED "+str(failures))
	get_tree().quit(0 if failures.is_empty() else 1)
