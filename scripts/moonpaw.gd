extends RefCounted
## The paw trail ends under the trees, west of the vine gate.
const ID := "moonpaw"
const WON := "MOONPAW_WON"
const BELLS := [Vector2(112,224), Vector2(656,224)]
const NOTES := ["MOONPAW_SUN", "MOONPAW_TIDE"]
const ROOT := Vector2(100,191)
const DOG := Vector2(384,94)

const WAKE_BEAT := 0.85
const WAKE_CUE := 0.42
const STIR_BEAT := 0.70
const SNORE_BEAT := 1.10

const FIELD_FRAMES := {
	"sleep": "moonpaw/sleep.png",
	"stir": "moonpaw/stir.png",
	"awake": "moonpaw/awake.png",
	"pup": "moonpaw/pup.png",
}

const BATTLE_FRAMES := {
	"idle": "moonpaw/idle.png",
	"attack": "moonpaw/attack.png",
	"inhale": "moonpaw/inhale.png",
	"howl": "moonpaw/howl.png",
	"hit": "moonpaw/hit.png",
}

static func bells_rung() -> int:
	return int(GameState.flags.has(NOTES[0])) + int(GameState.flags.has(NOTES[1]))

static func pose() -> String:
	if GameState.flags.has(WON): return "pup"
	var rung := bells_rung()
	if rung >= 2: return "awake"
	if rung == 1: return "stir"
	return "sleep"

static func field_frame(state: String, blink := false) -> Texture2D:
	var rel := str(FIELD_FRAMES.get(state, ""))
	if not rel.is_empty():
		var tex := AssetStore.get_v2_tex(rel)
		if tex != null:
			return tex
	return AssetStore.get_v2_battle_foe_frame(ID, state == "pup" or blink)

static func battle_frame(pose_name: String) -> Texture2D:
	var rel := str(BATTLE_FRAMES.get(pose_name, ""))
	if not rel.is_empty():
		var tex := AssetStore.get_v2_tex(rel)
		if tex != null:
			return tex
	return AssetStore.get_v2_battle_foe_frame(ID, pose_name == "hit")

static func blocks(pos: Vector2) -> bool:
	var foot := pos * 2 + Vector2(16,30)
	for bell in BELLS:
		if foot.distance_to(bell) < 18: return true
	return foot.distance_to(DOG) < 24

static func tick(w, delta: float) -> bool:
	if w.moonpaw_snore_t > 0.0:
		w.moonpaw_snore_t = maxf(0.0, w.moonpaw_snore_t - delta)
	if w.moonpaw_stir_t > 0.0:
		w.moonpaw_stir_t = maxf(0.0, w.moonpaw_stir_t - delta)
	if w.moonpaw_wake_t < 0.0:
		return false
	var prev: float = w.moonpaw_wake_t
	w.moonpaw_wake_t = maxf(0.0, w.moonpaw_wake_t - delta)
	if prev > WAKE_CUE and w.moonpaw_wake_t <= WAKE_CUE:
		AudioManager.play_battle("enemy_inhale")
	if w.moonpaw_wake_t <= 0.0:
		w.moonpaw_wake_t = -1.0
		w.challenge.emit(ID)
	return true

static func interact(w) -> bool:
	var pos := Vector2(GameState.px, GameState.py)
	if GameState.map_id == "forest_b" and pos.distance_to(ROOT) <= 14:
		AudioManager.play_sfx("door")
		w.load_map(ID, Vector2(184,171))
		GameState.save_game()
		return true
	if GameState.map_id != ID:
		return false
	if w.moonpaw_wake_t >= 0.0:
		return true
	var foot := pos * 2 + Vector2(16,30)
	for i in BELLS.size():
		if foot.distance_to(BELLS[i]) <= 44:
			if GameState.flags.has(NOTES[i]):
				AudioManager.play_sfx("heal")
				return true
			var before := bells_rung()
			GameState.flags[NOTES[i]] = true
			AudioManager.play_sfx("heal")
			GameState.save_game()
			if not GameState.flags.has(WON):
				if before == 0:
					w.moonpaw_stir_t = STIR_BEAT
				elif bells_rung() >= 2:
					w.moonpaw_snore_t = 0.0
					w.moonpaw_stir_t = 0.0
					w.moonpaw_wake_t = WAKE_BEAT
			return true
	if foot.distance_to(DOG) <= 50:
		match pose():
			"pup":
				AudioManager.play_sfx("heal")
			"awake":
				w.challenge.emit(ID)
			_:
				w.moonpaw_snore_t = SNORE_BEAT
				AudioManager.play_sfx("rustle")
		return true
	return false

static func trail(w) -> void:
	if GameState.map_id == "forest_b":
		var at: Vector2 = (ROOT - w.cam_offset) * 2 + Vector2(-10,-2)
		w.draw_texture(AssetStore.get_v2_tex("moonpaw/tracks.png"), at)

# The same ordered layers also drive the headless art proofs.
static func layers(w) -> Array:
	var t: float = w.anim_t
	var result := [{"tex":AssetStore.get_v2_tex("moonpaw/grove.png"), "pos":Vector2.ZERO, "size":Vector2(768,432)}]
	var actors := []
	var bells := AssetStore.get_v2_tex("moonpaw/bells.png")
	for i in BELLS.size():
		var lit := GameState.flags.has(NOTES[i])
		var bell := AtlasTexture.new()
		bell.atlas = bells
		bell.region = Rect2(64*(i+1 if lit else 0),0,64,64)
		actors.append({"tex":bell, "pos":BELLS[i]-Vector2(32,53), "size":Vector2(64,64), "y":BELLS[i].y})
		actors.append({"tex":bell, "pos":DOG+Vector2(-73 if i==0 else 41,-31), "size":Vector2(32,32), "y":DOG.y})
	var state := pose()
	var size := Vector2(40,36) if state == "pup" else Vector2(80,72)
	var bob := 0.0
	if w.moonpaw_wake_t >= 0.0:
		var prog := clampf(1.0 - w.moonpaw_wake_t / WAKE_BEAT, 0.0, 1.0)
		bob = roundf(5.0 * sin(prog * PI))
	elif w.moonpaw_stir_t > 0.0:
		var prog := clampf(1.0 - w.moonpaw_stir_t / STIR_BEAT, 0.0, 1.0)
		bob = roundf(3.0 * sin(prog * PI))
	elif state == "sleep":
		var sigh := roundf(1.5 * sin((1.0 - w.moonpaw_snore_t / SNORE_BEAT) * PI)) if w.moonpaw_snore_t > 0.0 else 0.0
		bob = roundf(0.8 * sin(t * 2.0)) + sigh
	elif state == "stir":
		bob = roundf(1.0 * sin(t * 2.6))
	else:
		bob = roundf(1.6 * sin(t * 4.0))
	var pup := field_frame(state, state == "awake" and fmod(t, 3.2) < 0.15)
	actors.append({"tex":pup, "pos":DOG-Vector2(size.x/2,size.y+bob), "size":size, "y":DOG.y})
	w._append_party_v2(actors,0,0,false)
	actors.sort_custom(func(a,b): return a.y < b.y)
	result.append_array(actors)
	return result

static func draw(w) -> void:
	for part in layers(w):
		w.draw_texture_rect(part.tex, Rect2(part.pos,part.size),false)
	var state := pose()
	if w.moonpaw_snore_t > 0.0 and state in ["sleep", "stir"]:
		var prog := clampf(1.0 - w.moonpaw_snore_t / SNORE_BEAT, 0.0, 1.0)
		for k in 3:
			var f := clampf(prog * 1.35 - float(k) * 0.22, 0.0, 1.0)
			if f <= 0.0 or f >= 1.0: continue
			var p := DOG + Vector2(14.0 + f * 18.0 + float(k) * 4.0, -34.0 - f * 26.0)
			var a := sin(f * PI) * 0.75
			w.draw_circle(p, 2.5 + float(k) * 1.1, Color(0.85, 0.96, 1.0, a * 0.45))
			w.draw_arc(p, 2.5 + float(k) * 1.1, 0.0, TAU, 12, Color(1.0, 1.0, 0.9, a), 1.0)
	if w.moonpaw_stir_t > 0.0:
		var prog := clampf(1.0 - w.moonpaw_stir_t / STIR_BEAT, 0.0, 1.0)
		var r := 12.0 + prog * 34.0
		w.draw_arc(DOG + Vector2(0, -30), r, 0.0, TAU, 24, Color(1.0, 0.92, 0.62, (1.0 - prog) * 0.7), 1.5)
	if w.moonpaw_wake_t >= 0.0:
		var prog := clampf(1.0 - w.moonpaw_wake_t / WAKE_BEAT, 0.0, 1.0)
		var r := 16.0 + prog * 72.0
		w.draw_arc(DOG + Vector2(0, -32), r, 0.0, TAU, 32, Color(0.75, 0.95, 1.0, (1.0 - prog) * 0.85), 2.5)
		w.draw_arc(DOG + Vector2(0, -32), r * 0.62, 0.0, TAU, 24, Color(1.0, 0.95, 0.72, (1.0 - prog) * 0.7), 1.5)
	for i in 32:
		var a: float = i*2.4+w.anim_t*0.08
		var p := Vector2(384+cos(a)*(184+i%5*12),216+sin(a)*98)
		var glint: float = 0.5+0.5*sin(w.anim_t*2+i)
		w.draw_circle(p,4,Color(0.6,1,0.87,glint*0.2))
		w.draw_circle(p,1.5,Color(1,1,0.74,glint))
