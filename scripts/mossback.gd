extends RefCounted
## Mossback Woods: The Sleeping Giant. Rhythms and puzzle rules shared by the field, the renderer and tests.
## One instance lives on WorldView (w.moss); the clock only runs on Mossback floors, outside dialogue and battle.
##
## Breathing (F1-F2): in 4 s, out 3 s, three times; then the 4th breath in is HELD for 15 s, out 3 s (39 s cycle).
##  - "=" bark ridges rise on every breath in and sink on the breath out. Standing on one as it sinks drops you
##    into the soft moss below: no damage, you climb back out at the bank ("falls" in the map).
##  - "F" fern curtains are sucked open while it breathes in and close on the breath out.
##  - Local gusts every 3 s send rafts and lift riders. The next gust drops anyone still on a perch.
##  - Moss bells ("bells") ring once on every breath in and twice just before the long held breath.
##
## Heartbeat (F3-F4, map "rhythm": "heart"): lub-dub every 1.6 s; every 1.0 s while it races.
##  - "M" membrane gates open just after the dub for 0.6 s, then close. They stay shut on racing beats.
##  - The heart races while a foe is close (within 72 px) and calms down when you stand still.
##  - "D" Echo Drums: strike them (Confirm) on three beats in a row, each a different drum, to open the
##    sealed membrane "W" (map "drum_flag").
##  - "V" valve flaps steer the sap one chamber per beat (map "pump"). Through all four chambers and out,
##    it pushes the root door "R" open.
## Tremors (F4, map "tremor": seconds): a rumble 1 s ahead, then every seed boulder rolls downhill (south)
## until something stops it. A seed that rolls or is pushed into a cold vent / the pit ("o" / "p", map
## "holes") plugs it. With both vents plugged the ice "I" round the way down melts. "K" seed tree: resets.
## F5 (the Heart Chamber): tremors every 20 s, 12 s, then 6 s nearer the heart (map "tremor_zones").
##  - Bark falls on the shadow-marked floor "x" on every tremor: be in an alcove "a" (or off the marks), or
##    lose a little HP (never the last point) and land back at the last shelter.
##  - Rib bridges (map "ribs"): a 2x2 pivot "P" and a 2-wide, 3-long arm over the chasm "~". Each tremor swings
##    every arm a quarter turn anticlockwise and carries whoever stands on it.

const IN := 4.0
const OUT := 3.0
const HELD := 15.0         # at least twice the walk of the longest way (test_moss_reach checks every crossing)
const CYCLE := IN * 3.0 + OUT * 4.0 + HELD
const RISE := 0.27          # a ridge is walkable from here into the breath in...
const SINK := 0.1           # ...until this long into the breath out
const CURTAIN_OPEN := 0.3
const PUFF := 3.0
const GUST := 1.5
const RAFT_SPEED := 150.0   # px/s
const LIFT_TIME := 0.7

var clock := 0.0
var puff_time := 0.0
var toast := ""
var toast_time := 0.0
var ride: Dictionary = {}   # {"path": Array[Vector2], "t": float, "len": float, "speed": float, "kind": String}
var last_safe := Vector2(-1, -1)
var bell_ring := 0.0        # seconds left of the bell swing (visual)
var bell_double := false
var told_fall := false

const BEAT_CALM := 1.6
const BEAT_FAST := 1.0
const DUB := 0.22
const GATE_OPEN := 0.6
const HIT_EARLY := 0.15     # a drum strike this long before the lub still counts...
const HIT_LATE := 0.32      # ...and this long after it
const NEAR_FOE := 72.0
const ROLL_TIME := 0.45

var heart_floor := false
var has_gates := false
var beat_t := 0.0
var beats := 0
var heat := 0.0             # 0..2; above 1 the heart races
var drum_hits: Array = []   # [[drum index, beat], ...]
var drum_flash: Dictionary = {}
var sap := ""
var sap_from := ""
var sap_seen: Array = []
var sap_told := 0.0
var seeds: Array = []       # [{"i": start index, "at": Vector2i, "from": Vector2i, "roll": float}]
var tremor_t := 0.0
var tremor_warned := false
var ribs: Array = []          # [{pivot: Vector2i, dir: 0..3 (E S W N), from, swing}]
var rib_len := 3
var _rib_cells: Dictionary = {}
var told_rib := false
var shelter := Vector2(-1, -1)  # the last spot off the shadow-marked floor
var bark_t := 0.0
var bark_hits := 0
const RIB_SWING := 0.4
const OW_RETURN := Vector2(356, 198)   # Present overworld, just east of the Mossback Woods pad
var shake := 0.0
var told_tremor := false
var told_race := false
var push_cool := 0.0


## Breath state at clock time t: breath index 0..3 (3 = held), inhale?, seconds into this half, its length.
static func phase_at(t: float) -> Dictionary:
	var u := fposmod(t, CYCLE)
	for k in 4:
		var din := HELD if k == 3 else IN
		if u < din:
			return {"breath": k, "inhale": true, "tin": u, "dur": din, "held": k == 3}
		u -= din
		if u < OUT:
			return {"breath": k, "inhale": false, "tin": u, "dur": OUT, "held": false}
		u -= OUT
	return {"breath": 0, "inhale": true, "tin": 0.0, "dur": IN, "held": false}


func phase() -> Dictionary:
	return phase_at(clock)


## 0..1: how full the giant's lungs are (eases over the first second of each half).
func fullness() -> float:
	var p := phase()
	var e := clampf(float(p.tin) / 1.0, 0.0, 1.0)
	e = e * e * (3.0 - 2.0 * e)
	return e if p.inhale else 1.0 - e


## Ridge art frame 0 (sunk) .. 3 (up).
func ridge_frame_now() -> int:
	var p := phase()
	if p.inhale:
		return 1 if p.tin < 0.13 else (2 if p.tin < RISE else 3)
	return 2 if p.tin < SINK else (1 if p.tin < 0.2 else 0)


func ridge_up() -> bool:
	var p := phase()
	return float(p.tin) >= RISE if p.inhale else float(p.tin) < SINK


func curtain_open() -> bool:
	var p := phase()
	return p.inhale and float(p.tin) >= CURTAIN_OPEN


## 0..1: how far the fern fronds are bent aside. They waver just before they close.
func curtain_part() -> float:
	var p := phase()
	if p.inhale:
		return minf(smoothstep(0.0, 0.45, float(p.tin)), 1.0 - 0.3 * smoothstep(0.8, 0.1, float(p.dur) - float(p.tin)))
	return 0.7 * (1.0 - smoothstep(0.0, 0.35, float(p.tin)))


## Does this ridge or fern tile answer only to the held breath (map "held_only": rects)? The long ways are:
## an ordinary breath would let you in and then catch you halfway, so they never open for one.
static func held_path(md: Dictionary, x: int, y: int) -> bool:
	for r in md.get("held_only", []):
		if x >= int(r[0]) and y >= int(r[1]) and x < int(r[0]) + int(r[2]) and y < int(r[1]) + int(r[3]):
			return true
	return false


## What you see when you examine a tile here. The generic looks (water, house, locked door) never fit these floors.
func look_scene(md: Dictionary, x: int, y: int, ch: String) -> String:
	match ch:
		"~": return "moss_look_chasm" if heart_floor else "moss_look_seam"
		"=": return "moss_look_spiral" if held_path(md, x, y) else "moss_look_ridge"
		"S": return "moss_look_sea"
		"T": return "moss_look_tree"
		"F": return "moss_look_longfern" if held_path(md, x, y) else "moss_look_fern"
		"H": return "moss_look_heart"
		"R": return "moss_look_rootdoor"
		"M": return "moss_look_gate"
		"W": return "moss_look_seal"
		"o": return "moss_look_vent"
		"p": return "moss_look_pit"
		"I": return "moss_look_ice"
		"#": return "moss_look_wall"
	return ""


## Seconds until the ridges sink (0 when they are down).
func ridge_time_left() -> float:
	var p := phase()
	if not ridge_up(): return 0.0
	return float(p.dur) - float(p.tin) + SINK if p.inhale else SINK - float(p.tin)


static func ridge_frame(w) -> int:
	return w.moss.ridge_frame_now() if w.moss != null else 3


## Collision for Mossback floors (WorldView._solid_tile).
func is_solid(ch: String) -> bool:
	match ch:
		"=":
			return not ridge_up()
		"F":
			return not curtain_open()
		"M":
			return not gates_open()
		"W":
			return not GameState.flags.has(_drum_flag)
		"R":
			return not GameState.flags.has(_door_flag)
		"I":
			return not ice_melted()
		"#", "D", "V", "K", "o", "p", "~", "H":
			return true
		".", ",", ":", "_", "q", "x", "a", "P":
			return false
	return DataStore.is_tile_solid(ch)


var _drum_flag := "MOSS_DRUMS"
var _door_flag := "MOSS_ROOTDOOR"
var _holes: Dictionary = {}   # Vector2i -> flag
var _md: Dictionary = {}      # the current map
var long_doors: Array = []    # map px: the ends of every way that only the long breath opens
var long_ferns := false       # ...and whether they are ferns
var bumped := ""              # what the hero last ran into shut ("" again once clear of it)


## Collision with the tile position known: seeds are solid, filled holes are floor.
func is_solid_at(tx: int, ty: int, ch: String) -> bool:
	if heart_floor:
		var c := Vector2i(tx, ty)
		if seed_at(c) >= 0:
			return true
		if _holes.has(c):
			return not GameState.flags.has(str(_holes[c]))
		if ch == "~" and rib_at(c) >= 0:
			return false
	elif ch in ["=", "F"] and int(phase().breath) != 3 and held_path(_md, tx, ty):
		return true
	return is_solid(ch)


## Put the clock at a given breath/half and time into it (tests, captures).
func set_phase(breath: int, inhale: bool, tin: float) -> void:
	var t := 0.0
	for k in breath:
		t += (HELD if k == 3 else IN) + OUT
	if not inhale:
		t += HELD if breath == 3 else IN
	clock = t + tin


func enter(w) -> void:
	puff_time = 0.0
	ride = {}
	toast_time = 0.0
	last_safe = Vector2(GameState.px, GameState.py)
	var md: Dictionary = w.map_data
	_md = md
	bumped = ""
	_find_long_doors(w)
	heart_floor = str(md.get("rhythm", "")) == "heart"
	has_gates = heart_floor and _has_tile(w, "M")
	_drum_flag = str(md.get("drum_flag", "MOSS_DRUMS"))
	_door_flag = str(md.get("pump", {}).get("flag", "MOSS_ROOTDOOR"))
	_holes = {}
	for f in md.get("holes", {}):
		var t: Array = md.holes[f]
		_holes[Vector2i(int(t[0]), int(t[1]))] = f
	beat_t = 0.0
	heat = 0.0
	drum_hits = []
	drum_flash = {}
	sap = ""
	sap_seen = []
	tremor_t = 0.0
	tremor_warned = false
	shake = 0.0
	reset_seeds(w, false)
	ribs = []
	rib_len = int(md.get("rib_len", 3))
	for r in md.get("ribs", []):
		ribs.append({"pivot": Vector2i(int(r.pivot[0]), int(r.pivot[1])), "dir": int(r.dir), "swing": 0.0, "from": int(r.dir)})
	_rib_cells = {}
	_index_ribs()
	shelter = last_safe
	bark_t = 0.0


static func _feet(w) -> Rect2:
	return w._hero_feet_rect()


static func _tiles_rect(a: Array) -> Rect2:
	return Rect2(float(a[0]) * 8.0, float(a[1]) * 8.0, float(a[2]) * 8.0, float(a[3]) * 8.0)


func say(text: String, seconds: float = 2.6) -> void:
	toast = text
	toast_time = seconds


## Advance the rhythm. Returns true when it moved the hero itself this frame (a ride), so input is skipped.
func tick(w, delta: float) -> bool:
	if heart_floor:
		_tick_heart(w, delta)
		return false
	puff_time += delta
	var puff := puff_time >= PUFF - 0.000001
	if puff:
		puff_time = fposmod(maxf(0.0, puff_time - PUFF), PUFF)
	var before := phase()
	clock += delta
	toast_time = maxf(0.0, toast_time - delta)
	bell_ring = maxf(0.0, bell_ring - delta)
	var now := phase()
	if not ride.is_empty():
		_advance_ride(w, delta)
		return true
	if not bumped.is_empty() and not _by_shut_way(w, 14.0):
		bumped = ""
	if now.inhale != before.inhale or now.breath != before.breath:
		_on_turn(w, now)
	if puff:
		_on_puff(w)
		if not ride.is_empty():
			return true
	_settle(w)
	return false


## Where do the long ways ("held_only") begin and end? One spot per opening, in map pixels.
func _find_long_doors(w) -> void:
	long_doors = []
	long_ferns = false
	var ends: Array = []
	for r in _md.get("held_only", []):
		for y in range(int(r[1]), int(r[1]) + int(r[3])):
			for x in range(int(r[0]), int(r[0]) + int(r[2])):
				var ch: String = w._raw_tile_char(x, y)
				if not ch in ["=", "F"]: continue
				if ch == "F": long_ferns = true
				for d: Vector2i in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
					if w._raw_tile_char(x + d.x, y + d.y) in [".", ","]:
						ends.append(Vector2(x * 8 + 4, y * 8 + 4))
						break
	for e: Vector2 in ends:
		var joined := false
		for k in long_doors.size():
			if (long_doors[k][0] as Vector2).distance_to(e) <= 20.0:
				long_doors[k].append(e)
				joined = true
				break
		if not joined: long_doors.append([e])
	for k in long_doors.size():
		var mid := Vector2.ZERO
		for e: Vector2 in long_doors[k]: mid += e
		long_doors[k] = mid / float(long_doors[k].size())


func near_long_door(w, reach: float) -> bool:
	var me := _feet(w).get_center()
	for d: Vector2 in long_doors:
		if d.distance_to(me) < reach: return true
	return false


## 0..1 through the third short breath, in and out: the long breath is coming.
func gathering() -> float:
	var p := phase()
	if int(p.breath) != 2: return 0.0
	return (float(p.tin) if p.inhale else IN + float(p.tin)) / (IN + OUT)


## Shut ferns or a sunk path within reach: the tile char, or "".
func _by_shut_way(w, reach: float) -> String:
	var f := _feet(w).grow(reach)
	for y in range(int(f.position.y) >> 3, (int(f.end.y) >> 3) + 1):
		for x in range(int(f.position.x) >> 3, (int(f.end.x) >> 3) + 1):
			var ch: String = w._raw_tile_char(x, y)
			if ch in ["F", "="] and is_solid_at(x, y, ch): return ch
	return ""


## The hero walked into something (WorldView): say once per approach why shut ferns will not give.
func _bump(w, dir: Vector2i) -> void:
	var f := _feet(w)
	f.position += Vector2(dir) * 4.0
	for y in range(int(f.position.y) >> 3, (int(f.end.y) - 1 >> 3) + 1):
		for x in range(int(f.position.x) >> 3, (int(f.end.x) - 1 >> 3) + 1):
			var ch: String = w._raw_tile_char(x, y)
			if not ch in ["F", "="] or not is_solid_at(x, y, ch): continue
			var long_way := held_path(_md, x, y)
			if bumped == ch + str(long_way): return
			bumped = ch + str(long_way)
			if ch == "F":
				say("The ferns are clenched shut. Wait for the long breath..." if long_way else "The ferns are shut. Wait for the breath in.", 4.0)
			else:
				say("The path has sunk. Wait for the long breath..." if long_way else "The path has sunk. Wait for the breath in.", 4.0)
			return


## The bell and long passages stay on the slow breath.
func _on_turn(w, now: Dictionary) -> void:
	var md: Dictionary = w.map_data
	if now.inhale:
		if not md.get("bells", []).is_empty():
			bell_ring = 0.9
			bell_double = false
			AudioManager.play_sfx("move")
		if now.held and near_long_door(w, 150.0):
			AudioManager.play_sfx("rustle")
			say("The long breath! %s" % ("The ferns open wide. Go!" if long_ferns else "The path rises. Go!"), 3.0)
			bumped = ""
		return
	# Breath out. Before the held breath the bell rings twice.
	if int(now.breath) == 2 and not md.get("bells", []).is_empty():
		bell_ring = 1.4
		bell_double = true
		AudioManager.play_sfx("chest")


func _on_puff(w) -> void:
	var md: Dictionary = w.map_data
	var feet := _feet(w)
	for lift in md.get("lifts", []):
		if feet.intersects(_tiles_rect(lift.perch)):
			_start_ride(w, [Vector2(GameState.px, GameState.py), Vector2(lift.down[0], lift.down[1])], LIFT_TIME, "drop")
			return
	for raft in md.get("rafts", []):
		if feet.intersects(_tiles_rect(raft.rect)):
			var pts: Array = [Vector2(GameState.px, GameState.py)]
			for p in raft.path:
				pts.append(Vector2(p[0], p[1]))
			_start_ride(w, pts, -1.0, "raft")
			ride["id"] = str(raft.get("id", ""))
			AudioManager.play_sfx("heal")
			return
	for lift in md.get("lifts", []):
		if feet.intersects(_tiles_rect(lift.rect)):
			_start_ride(w, [Vector2(GameState.px, GameState.py), Vector2(lift.to[0], lift.to[1])], LIFT_TIME, "lift")
			AudioManager.play_sfx("heal")
			return


## Only pushing into the west edge of the high bank launches a hop.
## The ravine stays solid from the low bank, even during the long breath.
func try_lookout_hop(w) -> bool:
	var hop: Dictionary = w.map_data.get("lookout_hop", {})
	if hop.is_empty() or not _tiles_rect(hop.lip).has_point(_feet(w).get_center()):
		return false
	var landing := Vector2(hop.to[0], hop.to[1])
	if not w.can_stand(landing.x, landing.y): return false
	_start_ride(w, [Vector2(GameState.px, GameState.py), landing], 0.4, "hop")
	AudioManager.play_sfx("rustle")
	return true


func _start_ride(w, pts: Array, seconds: float, kind: String) -> void:
	var length := 0.0
	for i in range(1, pts.size()):
		length += (pts[i] as Vector2).distance_to(pts[i - 1])
	var speed := RAFT_SPEED if seconds <= 0.0 else maxf(1.0, length / seconds)
	ride = {"path": pts, "t": 0.0, "len": maxf(1.0, length), "speed": speed, "kind": kind}
	w.moving = false


func _advance_ride(w, delta: float) -> void:
	ride.t = minf(float(ride.len), float(ride.t) + float(ride.speed) * delta)
	var pos := ride_pos()
	GameState.px = pos.x
	GameState.py = pos.y
	if ride.kind in ["raft", "hop"]:
		GameState.reset_trail() # keep the whole party together over the chasm
	else:
		GameState.push_trail(pos)
	if float(ride.t) >= float(ride.len):
		ride = {}
		last_safe = pos
		w._latch_overlapping_pads()


func ride_pos() -> Vector2:
	var pts: Array = ride.path
	var left := float(ride.t)
	if ride.kind == "hop":
		var t := left / float(ride.len)
		return (pts[0] as Vector2).lerp(pts[1], t) + Vector2.UP * (40.0 * t * (1.0 - t))
	for i in range(1, pts.size()):
		var a: Vector2 = pts[i - 1]
		var b: Vector2 = pts[i]
		var seg := a.distance_to(b)
		if left <= seg:
			return a.lerp(b, 0.0 if seg <= 0.0 else left / seg)
		left -= seg
	return pts[pts.size() - 1]


## The ground changed under the hero: off a sinking ridge into the moss, out of a closing curtain.
func _settle(w) -> void:
	if w.can_stand(GameState.px, GameState.py):
		if not _touches(w, ["=", "F"]):
			last_safe = Vector2(GameState.px, GameState.py)
		return
	if _touches(w, ["="]):
		fall(w)
	elif _touches(w, ["F"]) and last_safe.x >= 0:
		GameState.px = last_safe.x
		GameState.py = last_safe.y
		say("The ferns close and push you back.")


func _touches(w, chars: Array) -> bool:
	var f := _feet(w)
	for x in range(int(f.position.x) >> 3, (int(f.end.x) - 1 >> 3) + 1):
		for y in range(int(f.position.y) >> 3, (int(f.end.y) - 1 >> 3) + 1):
			if w._raw_tile_char(x, y) in chars:
				return true
	return false


## Drop off a sunk ridge onto the bank it started from. Cozy: no damage.
func fall(w) -> void:
	var feet := _feet(w).get_center()
	var to: Array = w.map_data.get("spawn_px", [GameState.px, GameState.py])
	for f in w.map_data.get("falls", []):
		if _tiles_rect(f.rect).has_point(feet):
			to = f.to
			break
	GameState.px = float(to[0])
	GameState.py = float(to[1])
	GameState.reset_trail()
	last_safe = Vector2(GameState.px, GameState.py)
	AudioManager.play_sfx("cancel")
	say("You tumble into the soft moss below... and climb back out." if not told_fall else "Into the moss again!")
	told_fall = true


## Dialogue actions "moss:<name>" (main.gd _on_dialogue_finished).
static func on_action(main, name: String) -> void:
	match name:
		"open":
			GameState.flags["MOSS_OPEN"] = true
		"inside":
			GameState.flags["MOSS_INSIDE"] = true
		"borer":
			GameState.flags["MOSS_BORER"] = true
			if not GameState.flags.has("MOSS_BORER_GEAR"):
				GameState.flags["MOSS_BORER_GEAR"] = true
				GameState.give_gear(35)
		"giant":
			# Old Mossback is calm: Shell Ward for the whole party, the waystone, and up into the light.
			GameState.flags["MOSS_GIANT"] = true
			GameState.flags["SHELL_WARD"] = true
			main.world_view.load_map("ow_present", OW_RETURN)
	GameState.save_game()
	main.world_view.paused = false



# ---- Heartbeat --------------------------------------------------------------------------------------

func racing() -> bool:
	return heat > 1.0


func beat_period() -> float:
	return BEAT_FAST if racing() else BEAT_CALM


func gates_open() -> bool:
	return not racing() and beat_t >= DUB and beat_t < DUB + GATE_OPEN


## 0..1 pulse of the floor glow: a strong lub and a softer dub.
func pulse() -> float:
	var a := maxf(0.0, 1.0 - beat_t / 0.18)
	var b := maxf(0.0, 1.0 - absf(beat_t - DUB - 0.06) / 0.14) * 0.6
	return maxf(a, b)


func _foe_near(w) -> bool:
	var me := Vector2(GameState.px, GameState.py)
	for f in w.map_data.get("foes", []):
		if not w._cave_foe_cleared(f) and me.distance_to(w._foe_patrol_pos(f)) < NEAR_FOE:
			return true
	return false


func _tick_heart(w, delta: float) -> void:
	clock += delta
	toast_time = maxf(0.0, toast_time - delta)
	shake = maxf(0.0, shake - delta)
	push_cool = maxf(0.0, push_cool - delta)
	sap_told = maxf(0.0, sap_told - delta)
	for k in seeds:
		k.roll = maxf(0.0, float(k.roll) - delta)
	for d in drum_flash.keys():
		drum_flash[d] = float(drum_flash[d]) - delta
		if float(drum_flash[d]) <= 0.0:
			drum_flash.erase(d)
	var was_racing := racing()
	if _foe_near(w):
		heat = minf(2.0, heat + delta * 1.2)
	else:
		heat = maxf(0.0, heat - delta * (0.5 if w.moving else 1.2))
	if racing() and not was_racing and not told_race and has_gates:
		told_race = true
		say("Its heart races while foes are near. The gates stay shut.", 3.2)
	beat_t += delta
	var period := beat_period()
	while beat_t >= period:
		beat_t -= period
		beats += 1
		_on_beat(w)
	bark_t = maxf(0.0, bark_t - delta)
	for r in ribs:
		r.swing = maxf(0.0, float(r.swing) - delta)
	var every := tremor_every(w)
	if every > 0.0:
		tremor_t += delta
		if tremor_t >= every - 1.0 and not tremor_warned:
			tremor_warned = true
			shake = maxf(shake, 0.35)
			AudioManager.play_sfx("door")
			if not told_tremor:
				told_tremor = true
				say("The giant stirs...", 2.4)
		if tremor_t >= every:
			tremor_t -= every
			tremor_warned = false
			tremor(w)
	_settle_heart(w)


func _has_tile(w, ch: String) -> bool:
	for r in w.map_data.get("rows", []):
		if ch in str(r):
			return true
	return false


## Put the heart at a time into the current beat (tests, captures).
func set_beat(t: float, hot: float = 0.0) -> void:
	beat_t = t
	heat = hot


func _on_beat(w) -> void:
	if not drum_hits.is_empty() and beats >= int(drum_hits[-1][1]) + 2 and not GameState.flags.has(_drum_flag):
		drum_hits = []
		say("The drums fall silent. Strike them on the heartbeat, one after another.", 2.6)
	if w.map_data.has("pump"):
		sap_step(w)


func _settle_heart(w) -> void:
	if w.can_stand(GameState.px, GameState.py):
		if not _touches(w, ["M"]):
			last_safe = Vector2(GameState.px, GameState.py)
		if not _touches(w, ["x"]):
			shelter = Vector2(GameState.px, GameState.py)
		return
	if last_safe.x >= 0:
		var gate := _touches(w, ["M"])
		GameState.px = last_safe.x
		GameState.py = last_safe.y
		if gate:
			say("The membrane closes and nudges you back.")


## Confirm next to a drum, a valve flap or the seed tree. Returns true when it handled the press.
func interact(w) -> bool:
	if not heart_floor:
		return false
	var feet: Rect2 = _feet(w).grow(6.0)
	for x in range(int(feet.position.x) >> 3, (int(feet.end.x) >> 3) + 1):
		for y in range(int(feet.position.y) >> 3, (int(feet.end.y) >> 3) + 1):
			match str(w._raw_tile_char(x, y)):
				"D":
					strike_drum(w, Vector2i(x, y))
					return true
				"V":
					turn_valve(w, Vector2i(x, y))
					return true
				"K":
					reset_seeds(w, true)
					return true
	return false


# ---- Echo Drums ----

func strike_drum(w, tile: Vector2i) -> void:
	var drums: Array = w.map_data.get("drums", [])
	var idx := -1
	for i in drums.size():
		if int(drums[i][0]) == tile.x and int(drums[i][1]) == tile.y:
			idx = i
	drum_flash[idx] = 0.35
	if GameState.flags.has(_drum_flag):
		AudioManager.play_sfx("move")
		say("The drum hums. The way is already open.")
		return
	var beat := beats if beat_t <= HIT_LATE else (beats + 1 if beat_t >= beat_period() - HIT_EARLY else -1)
	if beat < 0:
		drum_hits = []
		AudioManager.play_sfx("cancel")
		say("Thud... off the beat. Strike on the heartbeat.")
		return
	AudioManager.play_sfx("hit")
	var fresh := drum_hits.is_empty() or int(drum_hits[-1][1]) != beat - 1
	for h in drum_hits:
		if int(h[0]) == idx:
			fresh = true
	if fresh:
		drum_hits = []
	drum_hits.append([idx, beat])
	if drum_hits.size() >= 3:
		GameState.flags[_drum_flag] = true
		GameState.save_game()
		AudioManager.play_sfx("chest")
		say("BOOM. BOOM. BOOM. The sealed membrane peels open!", 3.4)
	else:
		say(["BOOM!", "BOOM! BOOM!"][drum_hits.size() - 1] + "  (next drum, next beat)", 1.4)


func drum_lit(i: int) -> bool:
	if GameState.flags.has(_drum_flag):
		return true
	for h in drum_hits:
		if int(h[0]) == i:
			return true
	return false


# ---- The four chambers ----

func valve_index(w, tile: Vector2i) -> int:
	var vs: Array = w.map_data.get("pump", {}).get("valves", [])
	for i in vs.size():
		if int(vs[i].tile[0]) == tile.x and int(vs[i].tile[1]) == tile.y:
			return i
	return -1


func valve_state(i: int) -> int:
	return 1 if GameState.flags.has("MOSS_VALVE_%d" % (i + 1)) else 0


func valve_target(w, i: int) -> String:
	var v: Dictionary = w.map_data.pump.valves[i]
	return str(v.to[valve_state(i)])


func turn_valve(w, tile: Vector2i) -> void:
	var i := valve_index(w, tile)
	if i < 0:
		return
	var key := "MOSS_VALVE_%d" % (i + 1)
	if GameState.flags.has(key):
		GameState.flags.erase(key)
	else:
		GameState.flags[key] = true
	AudioManager.play_sfx("door")
	var v: Dictionary = w.map_data.pump.valves[i]
	say("The flap swings. From %s the sap now flows to %s." % [_chamber_name(str(v.at)), _chamber_name(valve_target(w, i))], 2.8)


static func _chamber_name(c: String) -> String:
	return {"RA": "the upper right chamber", "RV": "the lower right chamber", "LV": "the lower left chamber", "LA": "the upper left chamber", "out": "the root door"}.get(c, c)


## One beat: the sap glow moves one chamber on.
func sap_step(w) -> void:
	var pump: Dictionary = w.map_data.pump
	var start := str(pump.start)
	if sap == "" or sap == "out":
		sap_from = sap
		sap = start
		sap_seen = [start]
		return
	var nxt := "out"
	if sap != str(pump.out_from):
		for i in pump.valves.size():
			if str(pump.valves[i].at) == sap:
				nxt = valve_target(w, i)
	sap_from = sap
	sap = nxt
	if nxt != "out":
		if nxt not in sap_seen:
			sap_seen.append(nxt)
		return
	if GameState.flags.has(_door_flag):
		return
	var near_door: bool = Vector2(GameState.px, GameState.py).distance_to(Vector2(float(pump.door[0]) * 8.0, float(pump.door[1]) * 8.0)) < 200.0
	if sap_seen.size() >= 4:
		GameState.flags[_door_flag] = true
		GameState.save_game()
		AudioManager.play_sfx("chest")
		say("The sap surges through all four chambers. The root door groans open!", 3.4)
	elif near_door and sap_told <= 0.0:
		sap_told = 6.0
		say("The sap is too thin to push the root door. It must pass all four chambers.", 3.0)


# ---- Seeds and tremors ----

func seed_at(c: Vector2i) -> int:
	for i in seeds.size():
		if seeds[i].at == c:
			return i
	return -1


func ice_melted() -> bool:
	return GameState.flags.has("MOSS_VENT_A") and GameState.flags.has("MOSS_VENT_B")


## Seeds not yet used go back to the top of the slope (on entering, or from the seed tree).
func reset_seeds(w, told: bool) -> void:
	seeds = []
	var starts: Array = w.map_data.get("seeds", [])
	var hero := Vector2i(w.feet_tile_x(), w.feet_tile_y())
	for i in starts.size():
		if GameState.flags.has("MOSS_SEED_%d" % i):
			continue
		var c := Vector2i(int(starts[i][0]), int(starts[i][1]))
		seeds.append({"i": i, "at": c, "from": c, "roll": 0.0, "dur": ROLL_TIME})
	if told:
		AudioManager.play_sfx("heal")
		if seeds.is_empty():
			say("The seed tree rustles. Its seeds have all found a home.")
		else:
			say("The seed tree drops fresh seeds at the top of the slope.")
		if seed_at(hero) >= 0:
			seeds.remove_at(seed_at(hero))


func _hero_on(w, c: Vector2i) -> bool:
	return _feet(w).intersects(Rect2(c.x * 8, c.y * 8, 8, 8))


## The way a seed can move to (not a wall, rock, another seed or the hero). Unfilled holes count as open.
func _seed_free(w, c: Vector2i) -> bool:
	if _holes.has(c):
		return true
	if seed_at(c) >= 0 or _hero_on(w, c):
		return false
	return not is_solid_at(c.x, c.y, w._raw_tile_char(c.x, c.y))


func _seed_lands(w, i: int) -> bool:
	var c: Vector2i = seeds[i].at
	if not _holes.has(c) or GameState.flags.has(str(_holes[c])):
		return false
	var flag := str(_holes[c])
	GameState.flags[flag] = true
	GameState.flags["MOSS_SEED_%d" % int(seeds[i].i)] = true
	seeds.remove_at(i)
	GameState.save_game()
	AudioManager.play_sfx("chest")
	if flag == "MOSS_PIT":
		say("The seed drops into the pit and wedges tight: a bridge!", 3.0)
	elif ice_melted():
		say("Both cold vents are plugged. The ice round the way down melts away.", 3.4)
	else:
		say("The seed plugs a cold vent. The icy draught stops.", 3.0)
	return true


## Every seed rolls downhill (south) until something stops it.
func tremor(w) -> void:
	shake = 0.9
	AudioManager.play_sfx("hit")
	_turn_ribs(w)
	_bark(w)
	var order := range(seeds.size())
	order.sort_custom(func(a, b): return seeds[a].at.y > seeds[b].at.y)
	var gone: Array = []
	for i in order:
		var k: Dictionary = seeds[i]
		k.from = k.at
		while true:
			var nxt: Vector2i = k.at + Vector2i(0, 1)
			if not _seed_free(w, nxt):
				break
			k.at = nxt
			if _holes.has(nxt):
				break
		k.dur = ROLL_TIME
		k.roll = ROLL_TIME if k.at != k.from else 0.0
		if _holes.has(k.at) and not GameState.flags.has(str(_holes[k.at])):
			gone.append(k)
	for k in gone:
		_seed_lands(w, seeds.find(k))


## Walking into a seed pushes it one tile. Returns true when it moved.
func try_push(w, tile: Vector2i, dir: Vector2i) -> bool:
	_bump(w, dir)
	if not heart_floor or push_cool > 0.0:
		return false
	var i := seed_at(tile)
	if i < 0:
		return false
	var to: Vector2i = tile + dir
	if not _seed_free(w, to):
		return false
	seeds[i].from = tile
	seeds[i].at = to
	seeds[i].roll = 0.16
	seeds[i].dur = 0.16
	push_cool = 0.22
	AudioManager.play_sfx("move")
	_seed_lands(w, i)
	return true


## Drawn position of a seed (tile units, eased while it rolls).
func seed_pos(k: Dictionary) -> Vector2:
	var a := Vector2(k.from)
	var b := Vector2(k.at)
	var dur := maxf(0.01, float(k.get("dur", ROLL_TIME)))
	var t := 1.0 - clampf(float(k.roll) / maxf(0.01, dur), 0.0, 1.0)
	return a.lerp(b, t)


# ---- F5: the Long Hall and the rib bridges ----------------------------------------------------------

## Seconds between tremors here: F5 speeds up as you get nearer the heart (tremor_zones [[from_x, s], ...]).
func tremor_every(w) -> float:
	var zones: Array = w.map_data.get("tremor_zones", [])
	if zones.is_empty():
		return float(w.map_data.get("tremor", 0.0))
	var tx: int = int(_feet(w).get_center().x) >> 3
	var every := float(zones[0][1])
	for z in zones:
		if tx >= int(z[0]):
			every = float(z[1])
	return every


const ARM := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]   # E S W N


## Tile of a rib arm: d = 1..rib_len out from the 2x2 pivot, l = 0/1 across the arm.
func rib_cell(r: Dictionary, dir: int, d: int, l: int) -> Vector2i:
	var p: Vector2i = r.pivot
	match dir:
		0: return Vector2i(p.x + 1 + d, p.y + l)
		1: return Vector2i(p.x + l, p.y + 1 + d)
		2: return Vector2i(p.x - d, p.y + l)
	return Vector2i(p.x + l, p.y - d)


func _index_ribs() -> void:
	_rib_cells = {}
	for i in ribs.size():
		for d in range(1, rib_len + 1):
			for l in 2:
				_rib_cells[rib_cell(ribs[i], int(ribs[i].dir), d, l)] = i


## Index of the rib whose arm covers a tile, or -1.
func rib_at(c: Vector2i) -> int:
	return int(_rib_cells.get(c, -1))


## The next direction of a rib: a quarter turn anticlockwise (E -> N -> W -> S).
static func rib_next(dir: int) -> int:
	return (dir + 3) % 4


func _hero_tile(w) -> Vector2i:
	var c: Vector2 = _feet(w).get_center()
	return Vector2i(int(c.x) >> 3, int(c.y) >> 3)


static func _stand_px(c: Vector2i) -> Vector2:
	return Vector2(c.x * 8 - 4, c.y * 8 - 10)


## Every tremor swings each rib a quarter turn. Whoever stands on an arm swings with it.
func _turn_ribs(w) -> void:
	if ribs.is_empty():
		return
	var me := _hero_tile(w)
	var carry := Vector2i(-1, -1)
	for r in ribs:
		var old := int(r.dir)
		for d in range(1, rib_len + 1):
			for l in 2:
				if rib_cell(r, old, d, l) == me:
					carry = rib_cell(r, rib_next(old), d, l)
		r.from = old
		r.dir = rib_next(old)
		r.swing = RIB_SWING
	_index_ribs()
	if carry.x >= 0:
		var p := _stand_px(carry)
		GameState.px = p.x
		GameState.py = p.y
		last_safe = p
		GameState.reset_trail()   # the party rides along: followers gather on the rib
		if not told_rib:
			told_rib = true
			say("The rib swings round, and you with it!", 2.6)
	elif not w.can_stand(GameState.px, GameState.py):
		# Half on an arm as it swung away: step onto the tile under your feet.
		var p := _stand_px(me)
		if w.can_stand(p.x, p.y):
			GameState.px = p.x
			GameState.py = p.y
		else:
			GameState.px = last_safe.x
			GameState.py = last_safe.y


## Bark falls on the shadow-marked floor: anyone out in the open is knocked back to the last shelter.
func _bark(w) -> void:
	if not _touches(w, ["x"]):
		return
	bark_t = 0.8
	var hurt := 0
	for mid in GameState.active_party_ids():
		if GameState.member_alive(mid):
			var hp := GameState.member_hp(mid)
			var loss := mini(hp - 1, maxi(1, GameState.member_max_hp(mid) / 12))
			GameState.member_set_hp(mid, hp - loss)
			hurt += loss
	if shelter.x >= 0:
		GameState.px = shelter.x
		GameState.py = shelter.y
		GameState.reset_trail()
	bark_hits += 1
	say("Bark crashes down! (-%d HP) Wait out the shakes in an alcove." % hurt if bark_hits == 1 else "Bark! (-%d HP) Back to cover." % hurt, 2.8)
