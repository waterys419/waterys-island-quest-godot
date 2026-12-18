extends Node

var failures := 0
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func check_loop(track: AudioStreamOggVorbis) -> void:
	# The opening plays once, then 100 bars at 116 BPM repeat.
	var offset := 1185184.0 / 44100.0
	check(track.loop and absf(track.loop_offset - offset) < 0.0001, "Native loop point")
	check(absf(track.get_length() - offset - 100 * 240.0 / 116) < 0.005, "Musical loop length")
	var playback := track.instantiate_playback()
	playback.start(track.get_length() - 0.25)
	var frames := AudioServer.get_mix_rate() / 2
	var mixed := playback.mix_audio(1.0, int(frames))
	check(mixed.size() == int(frames) and playback.get_loop_count() == 1, "Decoder crossed the seam")
	check(absf(playback.get_playback_position() - offset - 0.25) < 0.015, "Decoder resumed on the phrase")
	playback.stop()


func step_fade(seconds: float) -> void:
	# Advance the actual transition deterministically without waiting on the OS.
	var fade := AudioManager._title_fade
	fade.pause()
	fade.custom_step(seconds)


func _ready() -> void:
	AudioManager._headless = false # Dummy driver in headless runs
	SettingsManager.music_volume = 80
	SettingsManager.apply_audio()
	GameState.save_path = "user://title_music_%d.json" % Time.get_ticks_usec()
	var main := preload("res://scenes/main.tscn").instantiate()
	add_child(main)
	var title := AudioManager._title_player
	var field := AudioManager._music_player
	check(title.playing and title.stream is AudioStreamOggVorbis, "Title started Vorbis")
	check(AudioManager.get_current_track_path() == "res://assets/audio/title_island.ogg", "Title track")
	if title.stream is AudioStreamOggVorbis:
		check_loop(title.stream)
	check(title.volume_db <= -79, "Silent at open")
	step_fade(0.5)
	check(is_equal_approx(title.volume_db, linear_to_db(0.4) - 4), "One second fade in")
	SettingsManager.music_volume = 0
	SettingsManager.apply_audio()
	step_fade(0.25)
	check(title.volume_db <= -79 and field.volume_db <= -79, "Mute during fade")
	SettingsManager.music_volume = 50
	SettingsManager.apply_audio()
	step_fade(0.26)
	check(is_equal_approx(title.volume_db, linear_to_db(0.5) - 4), "Music volume after fade")

	main.title_screen.select_option_by_name("NEW GAME")
	check(main.slot_menu.visible and title.playing, "Slot selection stays on title music")
	main.slot_menu.accept()
	step_fade(0.4)
	check(main.class_select.visible and is_equal_approx(AudioManager._title_gain, 0.5), "New Game exit fade")
	main.class_select.cancelled.emit()
	step_fade(1.01)
	check(title.playing and is_equal_approx(AudioManager._title_gain, 1), "Quick cancel reverses fade")
	main.title_screen.select_option_by_name("NEW GAME")
	main.slot_menu.accept()
	step_fade(0.81)
	check(not title.playing and not field.playing, "Class selection after fade")

	GameState.new_game(1, false)
	check(GameState.save_to_slot(1), "Save fixture")
	main.class_select.cancelled.emit()
	step_fade(1.01)
	main.title_screen.select_option_by_name("CONTINUE")
	main.slot_menu.accept()
	step_fade(0.4)
	check(title.playing and field.playing and is_equal_approx(title.volume_db, field.volume_db), "Load crossfade")
	step_fade(0.41)
	check(not title.playing and field.playing and AudioManager.get_current_song() == "town", "Town takes over")
	check(is_equal_approx(field.volume_db, linear_to_db(0.5) - 4), "Field volume restored")
	AudioManager.stop_music()
	AudioManager.stop_effects()
	AudioManager._headless = true
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameState.save_path))
	await get_tree().create_timer(0.4).timeout
	print("TITLE_MUSIC checks=", checks, " failures=", failures)
	get_tree().quit(int(failures > 0))
