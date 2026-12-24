extends Node

var checks := 0
var failures := 0
var main

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


func step(seconds: float) -> void:
	var fade := AudioManager._title_fade
	fade.pause()
	fade.custom_step(seconds)


func advance_all() -> void:
	for i in 100:
		if not main.dialogue_box.active: return
		main.dialogue_box.advance()
	check(false, "Dialogue did not finish")


func check_intro_loop(track: AudioStreamOggVorbis, title: AudioStreamOggVorbis, pitch: float) -> void:
	check(track != title and track.packet_sequence == title.packet_sequence, "Independent loops share the same song")
	check(track.loop and track.loop_offset == 0.0, "Intro repeats from zero")
	check(title.loop and absf(title.loop_offset - 1185184.0 / 44100.0) < 0.0001, "Title keeps its phrase loop")
	var decoder := track.instantiate_playback()
	decoder.start(track.get_length() - 0.25)
	var frames := int(AudioServer.get_mix_rate() / 2)
	var mixed := decoder.mix_audio(pitch, frames)
	check(mixed.size() == frames and decoder.get_loop_count() == 1, "Intro crosses the end at story speed")
	check(absf(decoder.get_playback_position() - (0.5 * pitch - 0.25)) < 0.015, "Decoder returns to the opening")
	decoder.stop()


func _ready() -> void:
	GameState.save_path = "user://intro_music_%d.json" % Time.get_ticks_usec()
	AudioManager._headless = false # Exercise real playback on the dummy driver.
	main = preload("res://scenes/main.tscn").instantiate()
	add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var story := AudioManager._title_player
	var title := story.stream as AudioStreamOggVorbis
	var field := AudioManager._music_player
	var world = main.world_view
	var cue := AudioManager.INTRO_CUE
	var trim := float(AudioManager.INTRO_TRIM_DB[cue])
	AudioManager.set_music_volume(80)
	for fast in [false, true]:
		main._on_new_game_requested(2)
		if not fast: step(0.81)
		main._on_class_chosen(0)
		check(AudioManager.get_current_song() == "intro" and story.playing and not field.playing, "Wash-up music")
		if cue == "title":
			check_intro_loop(story.stream, title, story.pitch_scale)
		else:
			check(story.stream.resource_path == AudioManager.SONG_FILES[cue], "Selected track")
		check(is_equal_approx(story.pitch_scale, 0.890899 if cue == "title" else 1.0), "Story pitch")
		check(world.paused and world.secret.surf.playing and story.volume_db <= -79, "Surf and fade start")
		step(0.15 if fast else 1.51)
		if not fast:
			check(is_equal_approx(story.volume_db, linear_to_db(0.8) - 4 + trim), "Story gain")
			AudioManager.set_music_volume(0)
			check(story.volume_db <= -79, "Muted intro")
			AudioManager.set_music_volume(80)
			world.secret.tick(world, 4.7)
			advance_all()
			main.hero_name_entry.cancelled.emit()
			step(1.51)
			check(main.class_select.visible and not story.playing and not world.secret.surf.playing, "Cancel cleanup")
			main._on_class_chosen(0)
			step(1.51)
		var playback := story.get_stream_playback()
		world.secret.tick(world, 4.7)
		check(main.dialogue_box.active and AudioManager.get_current_song() == "intro", "Wake dialogue")
		advance_all()
		check(main.hero_name_entry.visible and story.playing, "Name prompt")
		main.hero_name_entry.submit()
		check(world.paused and main.dialogue_box.active and not field.playing, "Join waits for control")
		check(story.get_stream_playback() == playback, "No restart across map reload")
		advance_all()
		check(not world.paused and AudioManager.get_current_song() == "intro", "Control keeps island theme")
		check(story.playing and story.get_stream_playback() == playback and not field.playing, "No control handoff")
		world.secret.row()
		world.secret.tick(world, world.secret.CROSSING - 0.1)
		check(AudioManager.get_current_song() == "intro" and story.playing, "Music while rowing")
		world.secret.tick(world, 0.2)
		check(GameState.map_id == "coast_g" and AudioManager.get_current_song() == "field", "Coast starts map song")
		check(story.playing and field.playing and field.stream.resource_path == AudioManager.SONG_FILES.field, "Overlap")
		step(0.75)
		if not fast:
			check(is_equal_approx(story.volume_db - trim, field.volume_db), "Midpoint balance")
		AudioManager.set_music_volume(0)
		check(story.volume_db <= -79 and field.volume_db <= -79, "Mute both during handoff")
		AudioManager.set_music_volume(80)
		step(0.76)
		check(not story.playing and field.playing and is_equal_approx(field.volume_db,linear_to_db(0.8)-4), "Field only")
		main._return_to_title()
		step(1.01)
		check(story.stream == title, "Original title stream restored")
		check(story.pitch_scale == 1.0 and is_equal_approx(story.volume_db,linear_to_db(0.8)-4), "Normal title restored")
	AudioManager.stop_music()
	step(0.81)
	AudioManager.stop_effects()
	AudioManager._headless = true
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameState.slot_path(2)))
	await get_tree().create_timer(0.4).timeout
	print("INTRO_MUSIC ", cue, " checks=", checks, " failures=", failures)
	get_tree().quit(int(failures > 0))
