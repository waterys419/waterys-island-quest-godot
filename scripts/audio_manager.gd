extends Node
## The title has a native Vorbis loop and a separate voice for transitions.
## Field and battle tracks restart through the music player's finished signal.

signal sfx_requested(key: String)
const QTE_SFX := ["qte_miss", "qte_good", "qte_perfect", "qte_crit"]
var _qte_players: Array[AudioStreamPlayer] = []
var _audio_random := RandomNumberGenerator.new()
const PERFECT_STEPS := [0, 2, 4, 7, 9, 12] # C major pentatonic, capped at an octave.

var _music_player: AudioStreamPlayer
var _victory_player: AudioStreamPlayer
var _victory_fade: Tween
var _victory_mix := 0.0
var _victory_on_card := false
var _title_player: AudioStreamPlayer
# Title and story share the outgoing side of the crossfade.
var _intro_on_title_player := false
var _island_resume := 0.0
var _title_gain := 0.0
var _title_fade: Tween
var _phase_fade: Tween
var _phase_db := 0.0
const BATTLE_PATH := "res://assets/audio/battle_sfx/%s.wav"
var _battle_players: Array[AudioStreamPlayer] = []
var _next_battle := 0
var _sfx_player: AudioStreamPlayer
var _current_song: String = ""
var _current_track_path: String = ""
var _loop_current: bool = false
var _sfx_cache: Dictionary = {}
var _headless: bool = false
var _music_vol_pct: int = 80
var _sfx_vol_pct: int = 80

const INTRO_CUE := "title" # "title", "town" or "hollow"
const INTRO_TRIM_DB := {"title": -8.0, "town": -2.0, "hollow": 0.0}
const VICTORY_TRACK := "res://assets/audio/victory.ogg"
const SONG_FILES := {
	"final_boss": "res://assets/audio/unpaid_god.ogg",
	"finale": "res://assets/audio/finale.wav",
	"hollow": "res://assets/audio/hollow.wav",
	"past": "res://assets/audio/past.wav",
	"tower": "res://assets/audio/tower.wav",
	"future": "res://assets/audio/future.wav",
	"title": "res://assets/audio/title_island.ogg",
	"town": "res://assets/audio/town.wav",
	"field": "res://assets/audio/sail_on.ogg",
	"forest": "res://assets/audio/forest.wav",
	"world": "res://assets/audio/sail_on.ogg",
	"dungeon": "res://assets/audio/dungeon.wav",
}

# Audrey's chosen battle tracks: random G or I per battle (old battle.wav kept on disk, unused; never A-F).
const BATTLE_MUSIC_FILES: Array[String] = [
	"res://assets/audio/battle-G.wav",
	"res://assets/audio/battle-I.wav",
]


func _ready() -> void:
	_headless = DisplayServer.get_name() == "headless"
	_audio_random.randomize()
	_music_player = AudioStreamPlayer.new()
	_music_player.finished.connect(_on_music_finished)
	add_child(_music_player)
	_victory_player = AudioStreamPlayer.new()
	add_child(_victory_player)
	_victory_player.finished.connect(_fade_victory)
	_title_player = AudioStreamPlayer.new()
	add_child(_title_player)
	# The title Ogg loops natively. Repeat the alternate WAVs for slow readers.
	_title_player.finished.connect(func():
		if _current_song == "intro": _title_player.play()
	)

	_sfx_player = AudioStreamPlayer.new()
	add_child(_sfx_player)
	# Two tails may ring under the next action. Keep menu and QTE voices independent.
	for i in range(3):
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_battle_players.append(voice)
	for i in range(4):
		_new_qte_player()
	set_music_volume(_music_vol_pct)
	set_sfx_volume(_sfx_vol_pct)
	if not _headless: prepare_qte_sounds()


func set_music_volume(pct: int) -> void:
	_music_vol_pct = clampi(pct, 0, 100)
	if _music_player == null:
		return
	_apply_music_gain(_title_gain)


func _apply_music_gain(title_gain: float) -> void:
	_title_gain = title_gain
	var volume := _music_vol_pct / 100.0
	var trim := float(INTRO_TRIM_DB[INTRO_CUE]) if _intro_on_title_player else 0.0
	_victory_player.volume_db = maxf(-80.0, linear_to_db(volume * _victory_mix) - 4.0)
	if _victory_on_card:
		volume *= 1.0 - _victory_mix
	_title_player.volume_db = maxf(-80.0, linear_to_db(volume * title_gain) - 4.0 + trim)
	_music_player.volume_db = maxf(-80.0, linear_to_db(volume * (1.0 - title_gain)) - 4.0 + _phase_db)


# Keep the underlying score running so a long reward screen can return to it
# and the island's saved playback position survives a victory.
func play_victory() -> void:
	if _headless: return
	if _victory_fade and _victory_fade.is_valid():
		_victory_fade.kill()
	_victory_player.stream = load(VICTORY_TRACK)
	_victory_on_card = true
	_set_victory_mix(1.0)
	_victory_player.play()


func _set_victory_mix(value: float) -> void:
	_victory_mix = value
	_apply_music_gain(_title_gain)


func _fade_victory() -> void:
	if _victory_fade and _victory_fade.is_valid():
		_victory_fade.kill()
	_victory_fade = create_tween()
	_victory_fade.tween_method(_set_victory_mix, _victory_mix, 0.0, 0.3)
	_victory_fade.tween_callback(_victory_player.stop)


func leave_victory() -> void:
	if not _victory_on_card: return
	# Silence the old score before restoring gain. Saving can take time
	# between card dismissal and the map's music request.
	_music_player.stop()
	_victory_on_card = false
	_apply_music_gain(_title_gain)
	if _victory_player.playing:
		_fade_victory()


func _set_phase_db(db: float) -> void:
	_phase_db = db
	_apply_music_gain(_title_gain)


func _clear_phase_fade() -> void:
	if _phase_fade and _phase_fade.is_valid():
		_phase_fade.kill()
	_phase_fade = null
	_set_phase_db(0.0)


func fade_boss_phase() -> void:
	# Dip under the phase transition without losing the song's beat.
	if _headless or _current_song != "final_boss": return
	if _phase_fade and _phase_fade.is_valid():
		_phase_fade.kill()
	_phase_fade = create_tween().set_trans(Tween.TRANS_SINE)
	_phase_fade.tween_method(_set_phase_db, _phase_db, -9.0, 0.2)
	_phase_fade.tween_method(_set_phase_db, -9.0, 0.0, 0.6)


func _fade_title(target: float, seconds: float) -> void:
	if _title_fade and _title_fade.is_valid():
		_title_fade.kill()
	_title_fade = create_tween()
	_title_fade.tween_method(_apply_music_gain, _title_gain, target, seconds)
	if target == 0.0:
		_title_fade.tween_callback(_title_player.stop)


func leave_opening() -> void:
	if _current_song not in ["title", "intro"]:
		return
	var duration := 1.5 if _current_song == "intro" else 0.8
	_current_song = ""
	_current_track_path = ""
	if not _headless:
		_fade_title(0.0, duration)


func set_sfx_volume(pct: int) -> void:
	_sfx_vol_pct = clampi(pct, 0, 100)
	if _sfx_player == null:
		return
	var volume := -80.0 if _sfx_vol_pct <= 0 else linear_to_db(float(_sfx_vol_pct) / 100.0) - 2.0
	_sfx_player.volume_db = volume
	if _sfx_vol_pct <= 0: _sfx_player.stop()
	for player in _battle_players:
		player.volume_db = -80.0 if pct <= 0 else volume - 6.0
		if pct <= 0: player.stop()
	for player in _qte_players:
		player.volume_db = volume
		if _sfx_vol_pct <= 0: player.stop()


func _on_music_finished() -> void:
	if _loop_current and not _headless and _music_player.stream != null:
		_music_player.play()


func get_current_song() -> String:
	if _victory_on_card and _victory_player.playing: return "victory"
	return _current_song


func get_current_track_path() -> String:
	if _victory_on_card and _victory_player.playing: return VICTORY_TRACK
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
	leave_victory()
	# Walking between the island map and its fields keeps the same playback.
	if song_key in ["world", "field"] and _current_track_path == SONG_FILES[song_key]:
		_current_song = song_key
		return
	if song_key not in ["battle", "final_boss"] and song_key == _current_song:
		return
	if _phase_fade: _clear_phase_fade()
	# Resume the island track after combat, including a checkpoint retry.
	var start_at := _island_resume if _current_song == "battle" and song_key == "intro" else 0.0
	_island_resume = 0.0
	if song_key == "battle" and _current_song == "intro" and _title_player.playing:
		_island_resume = _title_player.get_playback_position()
	leave_opening()
	var path := ""
	if song_key == "battle":
		path = pick_battle_track()
	elif song_key == "intro":
		path = SONG_FILES[INTRO_CUE]
	else:
		path = str(SONG_FILES.get(song_key, "res://assets/audio/%s.wav" % song_key))
	_current_song = song_key
	_current_track_path = path
	_loop_current = song_key not in ["title", "intro"]
	if _headless:
		return
	if song_key in ["title", "intro"]:
		_music_player.stop()
		var intro := song_key == "intro"
		# Reverse a quick title cancel, but always restart a new story.
		if intro or _intro_on_title_player or not _title_player.playing:
			_title_player.stop()
			_intro_on_title_player = intro
			_title_player.pitch_scale = 0.890899 if intro and INTRO_CUE == "title" else 1.0
			_apply_music_gain(0.0)
			var opening := load(path) as AudioStream
			if intro and opening is AudioStreamOggVorbis:
				# Share the compressed audio but keep the title's loop point intact.
				var whole_song := opening.duplicate() as AudioStreamOggVorbis
				whole_song.loop = true
				whole_song.loop_offset = 0.0
				opening = whole_song
			_title_player.stream = opening
			_title_player.play(start_at)
		_fade_title(1.0, 1.5 if intro else 1.0)
		return
	if path != "" and ResourceLoader.exists(path):
		var stream := load(path)
		if stream is AudioStream:
			_music_player.stream = stream
			_music_player.play()
			return
	_music_player.stop()


func stop_effects() -> void:
	_sfx_player.stop()
	for player in _battle_players:
		player.stop()
	for player in _qte_players:
		player.stop()


func stop_music() -> void:
	if _victory_fade and _victory_fade.is_valid():
		_victory_fade.kill()
	_victory_on_card = false
	_victory_player.stop()
	_set_victory_mix(0.0)
	if _phase_fade: _clear_phase_fade()
	leave_opening()
	_current_song = ""
	_current_track_path = ""
	_loop_current = false
	if _music_player:
		_music_player.stop()


func _new_qte_player() -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	add_child(player)
	player.volume_db = -80.0 if _sfx_vol_pct <= 0 else linear_to_db(float(_sfx_vol_pct) / 100.0) - 2.0
	_qte_players.append(player)
	return player


func prepare_qte_sounds() -> void:
	# Synthesize once at startup, never on the timing-sensitive first judgment.
	for key in QTE_SFX:
		if not _sfx_cache.has(key): _sfx_cache[key] = _make_blip(key)


func play_battle(key: String) -> void:
	if _sfx_vol_pct <= 0: return
	sfx_requested.emit(key)
	if _headless: return
	if not _sfx_cache.has(key):
		_sfx_cache[key] = load(BATTLE_PATH % key)
	var voice := _battle_players[_next_battle]
	_next_battle = (_next_battle + 1) % _battle_players.size()
	voice.stream = _sfx_cache[key]
	voice.play()


func play_sfx(sfx_key: String, perfect_step: int = 0) -> void:
	if _sfx_vol_pct <= 0: return
	sfx_requested.emit(sfx_key)
	if _headless: return
	if not _sfx_cache.has(sfx_key): _sfx_cache[sfx_key] = _make_blip(sfx_key)
	var player := _sfx_player
	if sfx_key in QTE_SFX:
		player = null
		for candidate in _qte_players:
			if not candidate.playing:
				player = candidate
				break
		# Normally four is ample; never steal an audible cue even during a burst.
		if player == null: player = _new_qte_player()
	player.pitch_scale = qte_pitch(sfx_key, perfect_step, _audio_random.randf_range(-2.0, 2.0)) if sfx_key in QTE_SFX else 1.0
	player.stream = _sfx_cache[sfx_key]
	player.play()


func _make_blip(sfx_key: String) -> AudioStreamWAV:
	if sfx_key in QTE_SFX: return _make_qte_blip(sfx_key)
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
	if sfx_key == "rustle": return _make_rustle(rate)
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

## Leaves swinging aside on a long breath: soft low-passed noise in three overlapping swells.
static func _make_rustle(rate: int) -> AudioStreamWAV:
	var random := RandomNumberGenerator.new()
	random.seed = 4
	var samples := int(rate * 0.9)
	var data := PackedByteArray()
	data.resize(samples * 2)
	var low := 0.0
	var lower := 0.0
	for i in samples:
		var t := float(i) / float(samples)
		low = lerpf(low, random.randf_range(-1.0, 1.0), 0.34)
		lower = lerpf(lower, low, 0.06)
		var env := 0.0
		for swell in [[0.12, 0.10, 0.7], [0.34, 0.14, 1.0], [0.62, 0.20, 0.55]]:
			env += exp(-pow((t - swell[0]) / swell[1], 2.0)) * swell[2]
		env *= minf(1.0, t * 20.0) * minf(1.0, (1.0 - t) * 8.0)
		data.encode_s16(i * 2, clampi(int((low - lower) * env * 0.5 * 32767.0), -32768, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	return wav


static func qte_pitch(key: String, step: int, cents: float) -> float:
	var semitones: int = PERFECT_STEPS[clampi(step, 0, PERFECT_STEPS.size()-1)] if key == "qte_perfect" else 0
	return pow(2.0, (float(semitones) + clampf(cents, -2.0, 2.0)/100.0)/12.0)


static func perfect_step(previous: Array) -> int:
	# Only consecutive Perfects in this command climb; Good/Miss breaks the run.
	var streak := 0
	for i in range(previous.size()-1, -1, -1):
		if previous[i] != "Perfect": break
		streak += 1
	return mini(streak, PERFECT_STEPS.size()-1)


static func _brass(t: float, hz: float, length: float) -> float:
	if t < 0.0 or t >= length: return 0.0
	# Band-limited saw/pulse partials, two detuned voices. Bright attack closes
	# toward a darker body (a harmonic low-pass sweep), with a short release.
	var bite := 1.0 + 5.0*exp(-t*16.0)
	var value := 0.0
	for h in range(1, 11):
		var harmonic := float(h)
		var weight := exp(-harmonic/bite)/harmonic
		if h % 2 == 1: weight *= 1.20
		value += weight*(sin(TAU*hz*harmonic*t) + 0.42*sin(TAU*hz*1.003*harmonic*t))
	var envelope := minf(t/0.006, 1.0)*minf((length-t)/0.055, 1.0)*exp(-t*3.0)
	return tanh(value*1.8)*envelope


static func _shine(t: float, hz: float) -> float:
	if t < 0.0: return 0.0
	return minf(t/0.002,1.0)*exp(-t*24.0)*(sin(TAU*hz*t) + 0.30*sin(TAU*hz*2.41*t))


static func _qte_flair(key: String, t: float, duration: float) -> float:
	if key == "qte_miss": return 0.0
	# A brief upward trumpet scoop sits above the untouched low brass/impact.
	var scoop_time := 0.82*t + 0.18*(t-(1.0-exp(-45.0*t))/45.0)
	var flair := 0.20*_brass(scoop_time, 1046.5, 0.09)
	if key == "qte_good":
		flair += 0.48*_shine(t-0.19, 2093.0) + 0.22*_shine(t-0.225, 2637.0)
	else:
		var large := key == "qte_crit"
		var start := 0.34 if large else 0.16
		var gap := 0.065 if large else 0.042
		var notes: Array = [1569.98, 1760.0, 2093.0, 2637.0, 3135.96, 3520.0] if large else [1569.98, 2093.0, 2637.0, 3135.96]
		for j in range(notes.size()):
			flair += (0.95 if large else 0.70)*_shine(t-start-j*gap, notes[j])
		var u := t-start
		if u >= 0.0:
			# Continuous upward glissando and an inharmonic cymbal shimmer.
			var env := minf(u/0.018,1.0)*exp(-u*(5.5 if large else 10.0))
			flair += 0.30*sin(TAU*(1600.0*u+2100.0*u*u))*env
			flair += 0.19*(sin(TAU*3917.0*u)+sin(TAU*5183.0*u)+sin(TAU*6733.0*u))*env
		if large:
			# Tiny high-register ta-da/chime cluster over the final brass note.
			flair += 0.65*_shine(t-0.88,2093.0) + 0.52*_shine(t-0.92,2637.0) + 0.46*_shine(t-0.92,3135.96)
	return flair*clampf((duration-t-1.0/22050.0)/0.035,0.0,1.0)


func _make_qte_blip(key: String) -> AudioStreamWAV:
	# Brass section, drum transient and filtered cymbal noise; no gameplay RNG.
	var rate := 22050
	var duration: float = {"qte_miss":0.36, "qte_good":0.46, "qte_perfect":0.58, "qte_crit":1.18}[key]
	var count := int(rate * duration)
	var dry := PackedFloat32Array()
	dry.resize(count)
	var noise := RandomNumberGenerator.new()
	noise.seed = 90217
	var low_noise := 0.0
	for i in range(count):
		var t := float(i)/rate
		var n := noise.randf_range(-1.0, 1.0)
		low_noise = lerpf(low_noise, n, 0.16)
		var kick := sin(TAU*(58.0*t + 105.0*(1.0-exp(-42.0*t))/42.0))*exp(-t*34.0)
		var sample := 0.0
		match key:
			"qte_miss":
				# Muted falling trombone: bend phase continuously, dull thud underneath.
				var bent_time := 0.67*t + 0.33*(1.0-exp(-12.0*t))/12.0
				sample = 0.65*_brass(bent_time, 146.83, 0.24) + 0.30*kick
			"qte_good", "qte_perfect", "qte_crit":
				var strength := 1.0 if key == "qte_good" else (1.3 if key == "qte_perfect" else 1.65)
				# Sustained 60 Hz chest thump, not just a high attack click.
				var boom := sin(TAU*(60.0*t + 70.0*(1.0-exp(-35.0*t))/35.0))*exp(-t*7.0)
				sample = 1.25*strength*boom + 0.35*kick
				var length := 0.32 if key == "qte_good" else (0.41 if key == "qte_perfect" else 0.52)
				# Trombones/tuba, horns and trumpets span three registers.
				sample += 0.95*_brass(t, 130.81, length) + 0.75*_brass(t, 261.63, length) + 0.38*_brass(t, 523.25, length*0.85)
				sample += 0.22*(n-low_noise)*exp(-t*65.0)
				if key != "qte_good":
					sample += 0.65*_brass(t, 196.0, length) + 0.50*_brass(t, 392.0, length) + 0.28*_brass(t, 1046.5, length*0.75)
					# Snare crack followed by a swelling, filtered cymbal wash.
					sample += 0.48*(n-low_noise)*exp(-t*24.0) + 0.26*(n-low_noise)*minf(t/0.035,1.0)*exp(-t*5.0)
				if key == "qte_crit":
					sample += 0.60*_brass(t, 164.81, length) + 0.48*_brass(t, 329.63, length) + 0.32*_brass(t, 659.25, length)
					sample += 0.60*sin(TAU*50.0*t)*exp(-t*5.5)
					for j in range(4):
						var hz: float = [329.63, 392.0, 440.0, 523.25][j]
						var u := t-0.34-j*0.13
						sample += 0.95*_brass(u, hz, 0.30) + 0.50*_brass(u, hz*0.5, 0.31) + 0.25*_brass(u, hz*2.0, 0.25)
					sample += 0.30*(n-low_noise)*minf(t/0.015,1.0)*exp(-t*3.0)
		dry[i] = tanh(sample*1.3) * minf(t/0.002, 1.0)
	var wet := PackedFloat32Array()
	wet.resize(count)
	var peak := 0.001
	for i in range(count):
		var sample := dry[i]
		var reflections: Array = [[0.031, 0.18], [0.067, 0.11], [0.109, 0.06]] if key == "qte_miss" else [[0.031, 0.28], [0.067, 0.22], [0.109, 0.17], [0.173, 0.12], [0.229, 0.08]]
		for reflection in reflections:
			var earlier := i-int(float(reflection[0])*rate)
			if earlier >= 0: sample += dry[earlier]*float(reflection[1])
		if key != "qte_miss": sample = tanh(sample*2.0) # Soft-limit dense section/room sum.
		sample *= clampf(float(count-1-i)/(rate*0.035), 0.0, 1.0)
		wet[i] = sample
		peak = maxf(peak, absf(sample))
	# Controlled per-cue peaks; Miss preserves its approved waveform exactly.
	var ceiling := 0.90 if key == "qte_crit" else (0.32 if key == "qte_miss" else (0.86 if key == "qte_perfect" else 0.78))
	var data := PackedByteArray()
	data.resize(count*2)
	for i in range(count):
		var value := wet[i]*ceiling/peak
		if key != "qte_miss":
			# Add shine only in remaining headroom: never turn down the round-4
			# brass/boom or normalize it away to fit a new sparkle transient.
			value += (0.90-absf(value))*tanh(_qte_flair(key, float(i)/rate, duration))
		data.encode_s16(i*2, int(value*32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	return wav
