extends Node

const TRACK := "res://assets/audio/sail_on.ogg"
const FIELDS := ["forest_b", "ruins_c", "coast_g", "old_forest", "past_cove",
	"past_shrine", "frozen_forest", "frozen_coast", "buried_ruins", "locked_shrine"]
var checks := 0
var failures := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func check_loop() -> void:
	var track := load(TRACK) as AudioStreamOggVorbis
	check(track.loop and track.loop_offset == 0.0, "Native full-track loop")
	check(absf(track.get_length() - 150.0) < 0.01, "Entire two and a half minutes")
	var decoder := track.instantiate_playback()
	decoder.start(track.get_length() - 0.25)
	var frames := int(AudioServer.get_mix_rate() / 2)
	var mix := decoder.mix_audio(1.0, frames)
	check(mix.size() == frames and decoder.get_loop_count() == 1, "Decoder crosses the end once")
	check(absf(decoder.get_playback_position() - 0.25) < 0.01, "Playback continues from zero")
	decoder.stop()


func _ready() -> void:
	GameState.save_path = "user://overworld_music_%d.json" % Time.get_ticks_usec()
	AudioManager._headless = false
	var main := preload("res://scenes/main.tscn").instantiate()
	add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	GameState.new_game(0, false)
	check_loop()
	var player := AudioManager._music_player
	main.enter_world("ow_present", Vector2(-1,-1))
	check(AudioManager.get_current_song() == "world" and player.playing and player.stream.resource_path == TRACK, "Present Island")
	var playback := player.get_stream_playback()
	for id in FIELDS:
		main.world_view.load_map(id, Vector2(-1,-1))
		check(AudioManager.get_current_song() == "field" and AudioManager.get_current_track_path() == TRACK, id)
		check(player.playing and player.get_stream_playback() == playback, "Continuous playback in " + id)
	main.world_view.load_map("ow_present", Vector2(-1,-1))
	check(AudioManager.get_current_song() == "world" and player.get_stream_playback() == playback, "Continuous return to world")
	AudioManager.set_music_volume(0)
	check(player.volume_db <= -79, "Mute")
	AudioManager.set_music_volume(80)
	check(player.volume_db > -79, "Restore volume")
	for id in ["past_temple", "shrine_f"]:
		main.world_view.load_map(id, Vector2(-1,-1))
		check(player.stream.resource_path == "res://assets/audio/forest.wav", "Keep temple score in " + id)
	for id in ["ow_past", "ow_future"]:
		main.world_view.load_map(id, Vector2(-1,-1))
		check(player.stream.resource_path == AudioManager.SONG_FILES[id.trim_prefix("ow_")], "Era score in " + id)
	for id in ["secret_island", "secret_home", "secret_loft"]:
		main.world_view.load_map(id, Vector2(-1,-1))
		check(AudioManager.get_current_song() == "intro" and AudioManager._title_player.playing, "Island intro in " + id)
	main.world_view.load_map("coast_g", Vector2(-1,-1))
	check(player.playing and player.stream.resource_path == TRACK, "Beach after island")
	# The island voice is still fading for 1.5 s after landing. Finish its
	# tween before shutdown so the mixer releases the duplicated intro stream.
	var fade := AudioManager._title_fade
	fade.pause()
	fade.custom_step(1.51)
	check(not AudioManager._title_player.playing and player.playing, "Island voice released after landing")
	playback = null
	AudioManager.stop_music()
	player.stream = null
	AudioManager._title_player.stream = null
	main.queue_free()
	AudioManager.stop_effects()
	AudioManager._headless = true
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameState.save_path))
	await get_tree().create_timer(0.4).timeout
	print("OVERWORLD_MUSIC checks=", checks, " failures=", failures)
	get_tree().quit(int(failures > 0))
