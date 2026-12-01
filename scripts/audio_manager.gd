extends Node
## AudioManager: plays DeepSeek's real SNES recorded WAV music from res://assets/audio/
## (looping town/forest/battle; title one-shot per export/CONTRACT.md) plus retro SFX.

var _music_player: AudioStreamPlayer
var _sfx_player: AudioStreamPlayer
var _current_song: String = ""
var _current_track_path: String = ""
var _loop_current: bool = false
var _sfx_cache: Dictionary = {}
var _headless: bool = false
var _music_vol_pct: int = 80
var _sfx_vol_pct: int = 80

const SONG_FILES := {
	"finale": "res://assets/audio/finale.wav",
	"hollow": "res://assets/audio/hollow.wav",
	"past": "res://assets/audio/past.wav",
	"tower": "res://assets/audio/tower.wav",
	"future": "res://assets/audio/future.wav",
	"title": "res://assets/audio/title.wav",
	"town": "res://assets/audio/town.wav",
	"field": "res://assets/audio/forest.wav",
	"forest": "res://assets/audio/forest.wav",
	"world": "res://assets/audio/world.wav",
	"dungeon": "res://assets/audio/dungeon.wav",
}

# Audrey's chosen battle tracks: random G or I per battle (old battle.wav kept on disk, unused; never A-F).
const BATTLE_MUSIC_FILES: Array[String] = [
	"res://assets/audio/battle-G.wav",
	"res://assets/audio/battle-I.wav",
]


func _ready() -> void:
	_headless = DisplayServer.get_name() == "headless"
	_music_player = AudioStreamPlayer.new()
	_music_player.finished.connect(_on_music_finished)
	add_child(_music_player)

	_sfx_player = AudioStreamPlayer.new()
	add_child(_sfx_player)
	set_music_volume(_music_vol_pct)
	set_sfx_volume(_sfx_vol_pct)


func set_music_volume(pct: int) -> void:
	_music_vol_pct = clampi(pct, 0, 100)
	if _music_player == null:
		return
	if _music_vol_pct <= 0:
		_music_player.volume_db = -80.0
	else:
		_music_player.volume_db = linear_to_db(float(_music_vol_pct) / 100.0) - 4.0


func set_sfx_volume(pct: int) -> void:
	_sfx_vol_pct = clampi(pct, 0, 100)
	if _sfx_player == null:
		return
	if _sfx_vol_pct <= 0:
		_sfx_player.volume_db = -80.0
	else:
		_sfx_player.volume_db = linear_to_db(float(_sfx_vol_pct) / 100.0) - 2.0


func _on_music_finished() -> void:
	if _loop_current and not _headless and _music_player.stream != null:
		_music_player.play()


func get_current_song() -> String:
	return _current_song


func get_current_track_path() -> String:
	return _current_track_path


func pick_battle_track_from(candidates: Array[String]) -> String:
	var available: Array[String] = []
	for path in candidates:
		if ResourceLoader.exists(path):
			available.append(path)
	if available.is_empty():
		return ""
	return available[randi() % available.size()]


func pick_battle_track() -> String:
	return pick_battle_track_from(BATTLE_MUSIC_FILES)


func play_music(song_key: String) -> void:
	if song_key != "battle" and song_key == _current_song:
		return
	var path := ""
	if song_key == "battle":
		path = pick_battle_track()
	else:
		path = str(SONG_FILES.get(song_key, "res://assets/audio/%s.wav" % song_key))
	_current_song = song_key
	_current_track_path = path
	_loop_current = (song_key != "title")
	if _headless:
		return
	if path != "" and ResourceLoader.exists(path):
		var stream := load(path)
		if stream is AudioStream:
			_music_player.stream = stream
			_music_player.play()
			return
	_music_player.stop()


func stop_music() -> void:
	_current_song = ""
	_current_track_path = ""
	_loop_current = false
	if _music_player:
		_music_player.stop()


func play_sfx(sfx_key: String) -> void:
	if _headless:
		return
	if _sfx_cache.has(sfx_key):
		_sfx_player.stream = _sfx_cache[sfx_key]
		_sfx_player.play()
		return
	var synth := _make_blip(sfx_key)
	_sfx_cache[sfx_key] = synth
	_sfx_player.stream = synth
	_sfx_player.play()


func _make_blip(sfx_key: String) -> AudioStreamWAV:
	var rate := 22050
	var freq := 520.0
	var freq_end := 520.0
	var dur := 0.08
	match sfx_key:
		"move": freq = 440.0; freq_end = 520.0; dur = 0.045
		"confirm": freq = 587.0; freq_end = 880.0; dur = 0.08
		"cancel": freq = 440.0; freq_end = 260.0; dur = 0.09
		"hit": freq = 220.0; freq_end = 90.0; dur = 0.12
		"heal": freq = 523.0; freq_end = 1046.0; dur = 0.18
		"chest", "levelup": freq = 523.0; freq_end = 1174.0; dur = 0.24
		"door": freq = 300.0; freq_end = 220.0; dur = 0.14
	var samples := int(rate * dur)
	var data := PackedByteArray()
	data.resize(samples * 2)
	var phase := 0.0
	for i in range(samples):
		var t := float(i) / float(maxi(1, samples - 1))
		var f := lerpf(freq, freq_end, t)
		phase += TAU * f / float(rate)
		var env := (1.0 - t) * 0.26
		var s := (1.0 if sin(phase) >= 0.0 else -1.0) * env
		var val := clampi(int(s * 32767.0), -32768, 32767)
		data[i * 2] = val & 0xFF
		data[i * 2 + 1] = (val >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	return wav
