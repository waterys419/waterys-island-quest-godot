extends Node

var checks := 0
var failures := 0
var main: MainController
var heard: Array[String] = []
const TRACK := "res://assets/audio/victory.ogg"

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


func win(level_up: bool) -> void:
	var battle := main.battle_view
	battle.begin_battle("mossling", 0)
	battle.foes[0].hp = 0
	battle.foes[0].xp = GameState.need_xp(0) if level_up else 0
	battle.foes[0].gold = 6
	battle.foes[0].drop_pct = 0
	var before := GameState.lv
	heard.clear()
	battle._after_ally()
	check(battle.bstate == "win" and battle._victory_card.visible, "Reward card")
	check((GameState.lv > before) == level_up, "Level reward")
	check("levelup" not in heard and "confirm" not in heard, "No old sting")
	check(AudioManager.get_current_song() == "victory" and AudioManager.get_current_track_path() == TRACK, "Fanfare")
	check(AudioManager._victory_player.playing and AudioManager._music_player.volume_db <= -79, "Battle score suppressed")


func _ready() -> void:
	GameState.save_path = "user://victory_music_%d.json" % Time.get_ticks_usec()
	AudioManager._headless = false
	main = preload("res://scenes/main.tscn").instantiate()
	add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	GameState.new_game(0, false)
	main.enter_world("forest_b", Vector2(-1,-1))
	AudioManager._title_fade.pause()
	AudioManager._title_fade.custom_step(0.81)
	var record := func(key): heard.append(key)
	AudioManager.sfx_requested.connect(record)
	AudioManager.set_music_volume(80)
	var voice := AudioManager._victory_player
	var score := AudioManager._music_player
	var battle := main.battle_view
	win(false)
	var track := voice.stream as AudioStreamOggVorbis
	check(track.resource_path == TRACK and not track.loop, "One-shot Vorbis")
	check(absf(track.get_length() - 27.0) < 0.01, "Uncut take")
	AudioManager.set_music_volume(0)
	check(voice.volume_db <= -79 and score.volume_db <= -79, "Mute both voices")
	AudioManager.set_music_volume(80)
	check(is_equal_approx(voice.volume_db, linear_to_db(0.8)-4.0), "Music slider")
	battle.step_confirm()
	check(not battle.active and AudioManager.get_current_song() == "field", "Dismiss returns to field")
	check(score.playing and score.stream.resource_path == AudioManager.SONG_FILES.field, "Map music resumes")
	var fade := AudioManager._victory_fade
	fade.pause()
	fade.custom_step(0.15)
	check(voice.playing and is_equal_approx(AudioManager._victory_mix, 0.5), "Halfway through quick fade")
	fade.custom_step(0.16)
	check(not voice.playing and score.playing, "Only map after 0.3 seconds")

	win(true)
	var fanfare := voice.get_stream_playback()
	battle.step_confirm()
	check(battle.active and battle._victory_card.page==1 and voice.playing and voice.get_stream_playback()==fanfare, "Same fanfare on gold page")
	fanfare = null
	var backing := score.get_stream_playback()
	voice.seek(track.get_length() - 0.15)
	for tick in 90:
		if not voice.playing: break
		await get_tree().create_timer(0.025).timeout
	check(not voice.playing and battle.bstate == "win", "Natural end leaves card open")
	await get_tree().create_timer(0.45).timeout
	check(not voice.playing and AudioManager.get_current_song() == "battle", "No replay")
	check(score.get_stream_playback() == backing and is_equal_approx(score.volume_db, linear_to_db(0.8)-4.0), "Existing score fades back in")
	battle.step_confirm()
	check(AudioManager.get_current_song() == "field", "Late dismissal")

	win(false)
	battle.step_confirm()
	var interrupted := AudioManager._victory_fade
	win(false)
	check(not interrupted.is_valid(), "New win cancels stale fade")
	await get_tree().create_timer(0.4).timeout
	check(voice.playing and voice.get_playback_position() < 2, "Fresh playback survives previous fade")
	battle.step_confirm()
	AudioManager.stop_music()
	check(not voice.playing and not score.playing, "Stop clears both voices")
	battle.begin_battle("mossling", 0)
	battle._lose_battle()
	check(not voice.playing and AudioManager.get_current_song()=="battle", "No fanfare on loss")
	AudioManager.stop_music()
	AudioManager.stop_effects()
	AudioManager.sfx_requested.disconnect(record)
	backing = null
	track = null
	for player in [voice, score, AudioManager._title_player, AudioManager._sfx_player]:
		player.stop()
		player.stream = null
	main.queue_free()
	AudioManager._headless = true
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameState.save_path))
	await get_tree().create_timer(0.4).timeout
	print("VICTORY_MUSIC checks=", checks, " failures=", failures)
	get_tree().quit(int(failures > 0))
