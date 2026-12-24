extends Node

const Ultimates = preload("res://scripts/ultimate_charge.gd")
var failures := 0
var heard: Array[String] = []

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _ready() -> void:
	var keys: Array[String] = []
	for id in DataStore.skills:
		keys.append("skill_%d" % id)
	for id in DataStore.items:
		keys.append("item_%d" % id)
	for role in Ultimates.data.abilities:
		keys.append("ultimate_" + role)
	check(DataStore.skills.size() >= 81, "Include companions and learned skills")
	for file in ResourceLoader.list_directory(AudioManager.BATTLE_PATH.get_base_dir()):
		if file.ends_with(".wav") and file.get_basename() not in keys:
			keys.append(file.get_basename())
	check(keys.size() == 198, "Complete battle library")
	var approved := {"skill_25":2.5, "skill_14":2.4, "skill_1000":1.7, "skill_6":1.6, "skill_13":2.08}
	for key in keys:
		var stream := load(AudioManager.BATTLE_PATH % key) as AudioStreamWAV
		check(stream != null, "Missing " + key)
		if stream == null: continue
		check(stream.mix_rate == 44100 and stream.stereo, key + " format")
		if approved.has(key):
			check(absf(stream.get_length() - float(approved[key])) < 0.01, key + " approved length")
		else:
			check(stream.get_length() >= 0.299 and stream.get_length() <= 1.5, key + " length")

	AudioManager._headless = true
	AudioManager.set_sfx_volume(60)
	AudioManager.sfx_requested.connect(func(key): heard.append(key))
	AudioManager.play_battle("skill_14")
	check(heard == ["skill_14"] and not AudioManager._sfx_cache.has("skill_14"), "Headless cheer")
	# Exercise actual streams on the dummy driver.
	AudioManager._headless = false
	for key in ["skill_14", "skill_6", "item_1", "ultimate_gamer"]:
		AudioManager.play_battle(key)
	var voices := AudioManager._battle_players
	check(voices.size() == 3 and voices[0].stream == AudioManager._sfx_cache.ultimate_gamer, "Bounded voices")
	var before := voices[0].volume_db
	AudioManager.set_sfx_volume(30)
	check(is_equal_approx(voices[0].volume_db - before, linear_to_db(0.5)), "Live volume")
	AudioManager.set_sfx_volume(0)
	AudioManager.play_battle("skill_14")
	check(heard.size() == 5 and voices.all(func(v): return not v.playing), "Mute stops and suppresses")
	# Give the dummy mixer time to release stopped stereo streams on shutdown.
	for voice in voices:
		voice.stream = null
	await get_tree().create_timer(0.4).timeout
	print("Battle sounds checked ", keys.size(), " failures ", failures)
	get_tree().quit(1 if failures else 0)
