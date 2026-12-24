extends Node

var failures := 0
var checks := 0
var main: MainController
var player: AudioStreamPlayer
const TRACK := "res://assets/audio/unpaid_god.ogg"


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


func check_loop() -> void:
	var track := load(TRACK) as AudioStreamOggVorbis
	check(track.loop and absf(track.loop_offset - 63.34) < 0.0001, "Skip opening on repeat")
	check(absf(track.get_length() - track.loop_offset - 72 * 240.0 / 150) < 0.01, "72 bars")
	var decoder := track.instantiate_playback()
	decoder.start(track.get_length() - 0.25)
	var frames := int(AudioServer.get_mix_rate() / 2)
	var mix := decoder.mix_audio(1.0, frames)
	check(mix.size() == frames and decoder.get_loop_count() == 1, "Crossed the seam")
	check(absf(decoder.get_playback_position() - track.loop_offset - 0.25) < 0.01, "Returned to phrase")
	decoder.stop()


func check_phase(playback: AudioStreamPlayback) -> void:
	var fade := AudioManager._phase_fade
	check(fade != null and fade.is_valid(), "Phase triggers fade")
	if not fade or not fade.is_valid(): return
	fade.pause()
	fade.custom_step(0.2)
	check(is_equal_approx(player.volume_db, linear_to_db(0.8) - 13.0), "Phase dip")
	AudioManager.set_music_volume(0)
	fade.custom_step(0.2)
	check(player.volume_db <= -79, "Mute during recovery")
	AudioManager.set_music_volume(50)
	fade.custom_step(0.41)
	check(is_equal_approx(player.volume_db, linear_to_db(0.5) - 4.0), "Recover to new volume")
	check(player.playing and player.get_stream_playback() == playback, "Continuous song")
	AudioManager.set_music_volume(80)


func boss(map_id: String, id: String) -> void:
	main.enter_world(map_id, Vector2(-1,-1))
	main._begin_boss_from_map(id)
	check(main.battle_view.active and main.battle_view.active_boss_id == id, "Encounter " + id)
	check(AudioManager.get_current_track_path() == TRACK and player.playing and player.stream.resource_path == TRACK, "Boss song " + id)


func check_roster() -> void:
	var battle := main.battle_view
	var bodies := {"frostbyte_ex": true, "the_winter_root": true}
	var ids := {}
	for map_id in DataStore.maps:
		for encounter in DataStore.maps[map_id].get("bosses", []):
			ids[encounter.id] = true
			bodies[encounter.enemy] = true
			boss(map_id, encounter.id)
	check(ids.size() == 23 and bodies.size() == 25, "All encounters and transformed bodies loaded")
	# Direct starts use no encounter ID. Derive expectations from the map roster,
	# independently of the enemy definition used by BattleView.
	for key in DataStore.enemies:
		battle.begin_battle(key, 254)
		if bodies.has(key):
			check(player.playing and player.stream.resource_path == TRACK, "Direct boss " + key)
		else:
			check(player.playing and player.stream.resource_path in AudioManager.BATTLE_MUSIC_FILES, "Regular " + key)
	battle.begin_battle_group(["bat", "kingbat"], 254)
	check(player.stream.resource_path == TRACK, "Boss behind an escort")
	battle.begin_battle("bat", 255)
	check(battle.no_run and player.stream.resource_path in AudioManager.BATTLE_MUSIC_FILES, "Forced regular fight")
	print("Music roster ", ids.size(), " encounters, ", bodies.size(), " bodies, ", DataStore.enemies.size() - bodies.size(), " regular foes")


func victory(song: String) -> void:
	var battle := main.battle_view
	for foe in battle.foes: foe.hp = 0
	battle._after_ally()
	for i in battle._victory_card.pages.size():
		check(battle.active and battle._victory_card.page==i,"Boss results stay open until last page")
		battle.step_confirm()
	check(not battle.active and AudioManager.get_current_song() == song, "Return to " + song)
	check(player.playing and player.stream.resource_path == AudioManager.SONG_FILES[song], "Map stream")
	check(is_equal_approx(player.volume_db, linear_to_db(0.8) - 4.0), "Map gain restored")
	for i in 150:
		if not main.dialogue_box.active: break
		main.dialogue_box.advance()


func _ready() -> void:
	GameState.save_path = "user://boss_music_%d.json" % Time.get_ticks_usec()
	AudioManager._headless = false
	main = preload("res://scenes/main.tscn").instantiate()
	add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	GameState.new_game(0, false)
	GameState.lv = 30
	GameState.heal_all()
	player = AudioManager._music_player
	AudioManager.set_music_volume(80)
	check_loop()
	main.enter_world("spire_f25_arena", Vector2(-1,-1))
	AudioManager._title_fade.pause()
	AudioManager._title_fade.custom_step(0.81)
	check_roster()
	var battle := main.battle_view
	boss("cave_d_b4", "kingbat")
	var playback := player.get_stream_playback()
	battle._damage_foe(0, 9999, false)
	battle._after_ally()
	check(battle.foes[0].name == "Vampire Lord", "King Bat reveal")
	check_phase(playback)
	boss("boardroom", "exec")
	playback = player.get_stream_playback()
	battle.foes[0].hp = 0
	battle._after_ally()
	battle.step_confirm()
	check(battle.foes[0].key == "frostbyte_ex", "VP transformation")
	check_phase(playback)
	boss("spire_f30_arena", "boss_the_patch_notes")
	playback = player.get_stream_playback()
	battle._damage_foe(0,9999,false)
	check(battle.workshop.phase == 2, "v3.1")
	check_phase(playback)
	battle.workshop.guard()
	battle._damage_foe(0,9999,false)
	check(battle.workshop.phase == 3, "v3.2")
	check_phase(playback)
	victory("dungeon")
	boss("hollow_b3", "founder")
	playback = player.get_stream_playback()
	battle.foes[0].hp = 0
	battle._after_ally()
	battle.step_confirm()
	check(battle.foes[0].key == "the_winter_root", "Founder transformation")
	check_phase(playback)
	victory("hollow")
	check(main.finale_card.visible and AudioManager.get_current_song() == "finale", "Ending cue preserved")
	main._close_finale()
	check(AudioManager.get_current_song() == main.world_view.map_data.song, "Village music after ending")

	GameState.save_game()
	boss("spire_f30_arena", "boss_the_patch_notes")
	battle._damage_foe(0,9999,false)
	var interrupted := AudioManager._phase_fade
	interrupted.pause()
	interrupted.custom_step(0.1)
	battle._lose_battle()
	battle.step_confirm()
	check(not interrupted.is_valid() and GameState.map_id == "village_a", "Defeat cancels transition")
	check(player.stream.resource_path == AudioManager.SONG_FILES[main.world_view.map_data.song], "Checkpoint music")
	check(is_equal_approx(player.volume_db, linear_to_db(0.8) - 4.0), "No fade leaks into checkpoint")
	AudioManager.stop_music()
	AudioManager.stop_effects()
	AudioManager._headless = true
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameState.save_path))
	await get_tree().create_timer(0.4).timeout
	print("BOSS_MUSIC checks=", checks, " failures=", failures)
	get_tree().quit(int(failures > 0))
