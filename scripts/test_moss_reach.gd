extends "res://scripts/test_mossback.gd"
## Can you get everywhere in Mossback Woods, with time to spare, and back again? Flood fills every floor with
## the real collision in every state, walks every timed crossing at the hero's speed, and follows rafts, lifts,
## falls and ribs. Also: no path hidden by foliage, examine texts that fit the art, the minimap fills in.
## MOSS_MAP=1 prints the crossings. Prints MOSS_REACH checks=N failures=0.

const SLACK := 2.0          # every window lasts at least this many times the walk
const STEP := 4
const DIRS: Array[Vector2i] = [Vector2i(STEP, 0), Vector2i(-STEP, 0), Vector2i(0, STEP), Vector2i(0, -STEP)]
const LOOK := {   # what each solid tile is drawn as, and words its text must / must not have
	"~": ["seam", "long way down"], "=": ["sunk"], "S": ["waves"], "T": ["tree"], "F": ["ferns"], "H": ["heart"],
	"R": ["door of knotted roots"], "M": ["membrane"], "W": ["membrane"], "o": ["draught"], "p": ["pit"], "I": ["ice"], "#": ["heartwood"]}

var comp: Dictionary = {}    # standable spot -> component
var comps: Array = []        # component -> Array of spots
var edges: Dictionary = {}   # component -> {component: true}
var looks: Array = []


func ok(p: Vector2i) -> bool:
	return w.can_stand(float(p.x), float(p.y))


func feet(p: Vector2i) -> Rect2:
	return Rect2(p.x + 4, p.y + 10, 8, 6)


## Split everything standable right now into connected components.
func split() -> void:
	comp = {}
	comps = []
	edges = {}
	for y in range(-8, w.map_h * 8, STEP):
		for x in range(-8, w.map_w * 8, STEP):
			var s := Vector2i(x, y)
			if comp.has(s) or not ok(s): continue
			var id := comps.size()
			var q: Array[Vector2i] = [s]
			comp[s] = id
			var head := 0
			while head < q.size():
				var c := q[head]
				head += 1
				for d in DIRS:
					if not comp.has(c + d) and ok(c + d):
						comp[c + d] = id
						q.append(c + d)
			comps.append(q)
			edges[id] = {}


## From every component, the shortest walk over timed ground to each other one while it is open now.
func crossings(window: float, what: String) -> void:
	for a in comps.size():
		var dist := {}
		var q: Array[Vector2i] = []
		for s: Vector2i in comps[a]:
			dist[s] = 0
			q.append(s)
		var head := 0
		while head < q.size():
			var c := q[head]
			head += 1
			for d in DIRS:
				var n := c + d
				if dist.has(n) or not ok(n): continue
				dist[n] = int(dist[c]) + 1
				if comp.has(n):
					var b: int = comp[n]
					if b != a and not edges[a].has(b):
						edges[a][b] = true
						var secs: float = int(dist[n]) * STEP / float(w.WALK_SPEED)
						check(window >= SLACK * secs, "%s %s: %s -> %s takes %.2f s of %.2f" % [GameState.map_id, what, comps[a][0] / 8, comps[b][0] / 8, secs, window])
						if OS.has_environment("MOSS_MAP"): print("%s %s %s -> %s walk %.2f window %.2f (x%.1f)" % [GameState.map_id, what, comps[a][0] / 8, comps[b][0] / 8, secs, window, window / secs])
				else:
					q.append(n)


## From any spot on timed ground, the nearest firm ground is well within the time it stays open.
func firm_near(window: float, what: String) -> void:
	var dist := {}
	var q: Array[Vector2i] = []
	for s: Vector2i in comp:
		dist[s] = 0
		q.append(s)
	var far := 0
	var head := 0
	while head < q.size():
		var c := q[head]
		head += 1
		for d in DIRS:
			if dist.has(c + d) or not ok(c + d): continue
			dist[c + d] = int(dist[c]) + 1
			far = maxi(far, int(dist[c + d]))
			q.append(c + d)
	var secs: float = 2.0 * far * STEP / float(w.WALK_SPEED)
	check(window >= SLACK * secs, "%s %s: in and out of the deepest spot takes %.2f s of %.2f" % [GameState.map_id, what, secs, window])
	if OS.has_environment("MOSS_MAP"): print("%s %s deepest spot, in and out %.2f window %.2f" % [GameState.map_id, what, secs, window])


func comp_at(p: Vector2) -> int:
	var best := -1
	var far := 9.0
	for dy in range(-8, 9, STEP):
		for dx in range(-8, 9, STEP):
			var s := Vector2i(int(p.x) / STEP * STEP + dx, int(p.y) / STEP * STEP + dy)
			var dd := Vector2(s).distance_to(p)
			if comp.has(s) and dd < far:
				far = dd
				best = comp[s]
	return best


func flood(from: int, back := false) -> Dictionary:
	var seen := {from: true}
	var q: Array = [from]
	while not q.is_empty():
		var a: int = q.pop_back()
		for b in comps.size():
			if not seen.has(b) and (edges[b].has(a) if back else edges[a].has(b)):
				seen[b] = true
				q.append(b)
	return seen


## Components with a spot from which the hero touches / can reach this rect.
func touching(r: Rect2) -> Array:
	var out: Array = []
	for s: Vector2i in comp:
		if feet(s).intersects(r) and not comp[s] in out: out.append(comp[s])
	return out


func reached(seen: Dictionary, r: Rect2) -> bool:
	for c in touching(r):
		if seen.has(c): return true
	return false


func tile_box(t: Array, grow := 10.0) -> Rect2:
	return Rect2(float(t[0]) * 8, float(t[1]) * 8, 8, 8).grow(grow)


## Everything on the floor is reachable from the arrival, and you can always get back.
func targets(start: Vector2, skip: Array = []) -> void:
	var id: String = GameState.map_id
	var from := comp_at(start)
	check(from >= 0, id + " arrival is standable")
	if from < 0: return
	var seen := flood(from)
	var home := flood(from, true)
	for c in comps.size():
		if comps[c].size() < 4: continue
		check(seen.has(c), "%s area at %s (%d spots) can be reached" % [id, comps[c][0] / 8, comps[c].size()])
		if seen.has(c): check(home.has(c), "%s area at %s can be left again" % [id, comps[c][0] / 8])
	for p in w.map_data.get("pads", []):
		check(reached(seen, w._pad_rect_px(p)), "%s pad %s" % [id, p.id])
	for kind in ["chests", "signs", "npcs", "foes", "bosses"]:
		for e in w.map_data.get(kind, []):
			var name := "%s %s" % [kind, str(e.get("id", e.get("slot", "")))]
			if name in skip: continue
			check(reached(seen, tile_box(e.tile, float(e.get("radius", 10)))), "%s %s" % [id, name])
	for p in DataStore.maps:   # the arrivals from other floors
		for q in DataStore.get_map(p).get("pads", []):
			if str(q.get("target", "")) == id:
				var c := comp_at(Vector2(q.spawn_px[0], q.spawn_px[1]))
				check(c >= 0 and seen.has(c) and home.has(c), "%s arrival from %s" % [id, p])


func floor_at(n: int) -> Vector2:
	var m: Dictionary = DataStore.get_map("mossback_f%d" % n)
	main.enter_world(m.id, Vector2(m.spawn_px[0], m.spawn_px[1]))
	drain()
	return Vector2(m.spawn_px[0], m.spawn_px[1])


func breath_floor(n: int) -> void:
	var start := floor_at(n)
	var moss = w.moss
	var md: Dictionary = w.map_data
	moss.set_phase(0, false, 1.5)
	split()
	# Ordinary breaths in, then the held one. Whatever opens must leave twice the walk, so a way never half-opens.
	moss.set_phase(1, true, 1.5)
	crossings(minf(MOSS.IN - MOSS.RISE, MOSS.IN - MOSS.CURTAIN_OPEN), "breath in")
	firm_near(MOSS.IN - MOSS.CURTAIN_OPEN, "breath in")
	moss.set_phase(3, true, 1.5)
	crossings(minf(MOSS.HELD - MOSS.RISE, MOSS.HELD - MOSS.CURTAIN_OPEN), "long breath")
	firm_near(MOSS.HELD - MOSS.CURTAIN_OPEN, "long breath")
	# No timed spot off the ordinary ways may be open on an ordinary breath: you would be caught in it.
	moss.set_phase(1, true, 1.5)
	var trapped := 0
	for y in w.map_h:
		for x in w.map_w:
			if MOSS.held_path(md, x, y) and w._raw_tile_char(x, y) in ["=", "F"] and not w._solid_tile(x, y): trapped += 1
	check(trapped == 0, "%s: the long ways stay shut on ordinary breaths" % md.id)
	moss.set_phase(0, false, 1.5)
	# Falling off a sunk ridge lands on firm ground.
	var falls_bad := 0
	for y in w.map_h:
		for x in w.map_w:
			if w._raw_tile_char(x, y) != "=": continue
			GameState.px = x * 8 - 4
			GameState.py = y * 8 - 10
			moss.fall(w)
			if comp_at(Vector2(GameState.px, GameState.py)) < 0 or not w.can_stand(GameState.px, GameState.py): falls_bad += 1
	check(falls_bad == 0, "%s: every fall lands on firm ground (%d bad)" % [md.id, falls_bad])
	# Include timed paths, but never let a previously added ride mask a walkable bypass.
	for route in md.get("rafts", []) + md.get("lifts", []):
		var dest: Array = route.path[-1] if route.has("path") else route.to
		var landing := comp_at(Vector2(dest[0], dest[1]))
		var boards := touching(trect(route.rect))
		check(not boards.is_empty(), "%s boarding spot %s is usable" % [md.id, route.rect])
		for a in boards:
			check(not flood(a).has(landing), "%s ride at %s can be bypassed on foot" % [md.id, route.rect])
	# No ride edges yet. Even the long breath must leave the lookout isolated.
	if n == 1:
		var arrival: Array = md.rafts[0].path[-1]
		var lookout := comp_at(Vector2(arrival[0], arrival[1]))
		var stairs: Rect2 = w._pad_rect_px(pad(md.id, "moss_f1_up"))
		var walking := flood(comp_at(start))
		check(not walking.has(lookout), "only the inbound leaf reaches the lookout")
		for chest in md.chests:
			if chest.id == 9302:
				check(not reached(walking, tile_box(chest.tile)), "lookout chest out of reach on foot")
		var hop: Dictionary = md.get("lookout_hop", {})
		check(not hop.is_empty(), "lookout has a non-raft exit")
		if not hop.is_empty():
			var landing := comp_at(Vector2(hop.to[0],hop.to[1]))
			check(touching(trect(hop.lip)).has(lookout), "hop starts on the lookout")
			check(landing >= 0 and touching(stairs).has(landing), "hop lands on the same firm ground as the F2 ladder")
			check(not flood(landing).has(lookout), "no walk back across the drop")
	for r in md.get("rafts", []):
		var to := comp_at(Vector2(r.path[-1][0], r.path[-1][1]))
		check(to >= 0 and not touching(trect(r.rect)).is_empty(), "%s raft %s boards and lands" % [md.id, r.id])
		for a in touching(trect(r.rect)):
			if to >= 0: edges[a][to] = true
	for l in md.get("lifts", []):
		var up := Vector2(l.to[0], l.to[1])
		var to := comp_at(up)
		var back := comp_at(Vector2(l.down[0], l.down[1]))
		check(to >= 0 and back >= 0, "%s lift %s lands" % [md.id, l.rect])
		for a in touching(trect(l.rect)):
			edges[a][to] = true
		edges[to][back] = true
		var walk := off_rect(up, trect(l.perch)) * STEP / float(w.WALK_SPEED)
		var window: float = MOSS.PUFF - MOSS.LIFT_TIME
		check(walk > 0.0 and window >= SLACK * walk, "%s perch %s: %.2f s to step off, %.2f s given" % [md.id, l.perch, walk, window])
		if OS.has_environment("MOSS_MAP"): print("%s perch %s walk %.2f window %.2f" % [md.id, l.perch, walk, window])
	# Remove each trip in turn. A useful trip enables a reward or an exit, including the way home.
	var goals := []
	for chest in md.chests: goals.append(tile_box(chest.tile))
	for pad_data in md.pads: goals.append(w._pad_rect_px(pad_data))
	var rides: Array = md.get("rafts", []) + md.get("lifts", [])
	check(md.vents.size() == rides.size(), "%s every vent has a ride" % md.id)
	for i in rides.size():
		var r: Dictionary = rides[i]
		var dock := trect(r.rect)
		check(i < md.vents.size() and dock.grow(9).has_point(tile_box(md.vents[i]).get_center()), "%s vent marks its dock %s" % [md.id, r.rect])
		var dest: Array = r.path[-1] if r.has("path") else r.to
		var to := comp_at(Vector2(dest[0], dest[1]))
		var boards := touching(dock)
		for a in boards: edges[a].erase(to)
		var out := flood(comp_at(start))
		var back := flood(comp_at(start), true)
		var needed := false
		for goal in goals:
			if not reached(out, goal) or not reached(back, goal): needed = true
		check(needed, "%s ride %s must serve a chest, exit or return" % [md.id, r.rect])
		for a in boards: edges[a][to] = true
	targets(start)


func off_rect(from: Vector2, r: Rect2) -> int:
	var s := Vector2i(int(from.x) / STEP * STEP, int(from.y) / STEP * STEP)
	var dist := {s: 0}
	var q: Array[Vector2i] = [s]
	var head := 0
	while head < q.size():
		var c := q[head]
		head += 1
		if not feet(c).intersects(r): return dist[c]
		for d in DIRS:
			if not dist.has(c + d) and ok(c + d):
				dist[c + d] = int(dist[c]) + 1
				q.append(c + d)
	return -1


func device(seen: Dictionary, t: Array, what: String) -> void:
	check(reached(seen, tile_box(t, 6.0)), "%s %s in reach before it is solved" % [GameState.map_id, what])


func heart_floor(n: int) -> void:
	var start := floor_at(n)
	var moss = w.moss
	var md: Dictionary = w.map_data
	var window: float = MOSS.GATE_OPEN
	var stages: Array = [[]]
	if n == 3: stages = [[], ["MOSS_DRUMS"], ["MOSS_DRUMS", "MOSS_BORER"]]
	if n == 4: stages = [[], ["MOSS_ROOTDOOR"], ["MOSS_ROOTDOOR", "MOSS_VENT_A", "MOSS_PIT", "MOSS_VENT_B"]]
	for k in stages.size():
		for f in ["MOSS_DRUMS", "MOSS_BORER", "MOSS_ROOTDOOR", "MOSS_VENT_A", "MOSS_PIT", "MOSS_VENT_B"]: GameState.flags.erase(f)
		for f in stages[k]: GameState.flags[f] = true
		start = floor_at(n)
		moss.beat_t = 0.0
		split()
		moss.beat_t = MOSS.DUB + 0.1
		check(moss.gates_open(), "gates open on the dub")
		crossings(window, "membrane")
		moss.beat_t = 0.0
		var seen := flood(comp_at(start))
		var home := flood(comp_at(start), true)
		for c in seen: check(home.has(c), "%s stage %d: area at %s can be left" % [md.id, k, comps[c][0] / 8])
		if n == 3 and k == 0:
			for d in md.drums: device(seen, d, "drum")
		if n == 3 and k == 1: check(reached(seen, tile_box(md.bosses[0].tile, 30.0)), "the Borer is in reach once the drums open the way")
		if n == 4 and k == 0:
			for v in md.pump.valves: device(seen, v.tile, "valve")
		if n == 4 and k == 1:
			for s in md.seeds: device(seen, s, "seed")
			for y in w.map_h:
				for x in w.map_w:
					if w._raw_tile_char(x, y) == "K": device(seen, [x, y], "seed tree")
		if k == stages.size() - 1: targets(start)


## F5: the ribs all turn together, so the state is the spot and the number of turns (0..3), carried hero included.
func rib_floor() -> void:
	var start := floor_at(5)
	var moss = w.moss
	var md: Dictionary = w.map_data
	var all: Array = []           # per turn: {spot: component}
	var sizes: Array = []
	var links: Dictionary = {}    # [turn, comp] -> {[turn, comp]: true}
	for k in 4:
		split()
		all.append(comp.duplicate())
		sizes.append(comps.duplicate())
		for c in comps.size(): links[Vector2i(k, c)] = {}
		moss._turn_ribs(w)
	for k in 4:
		var now: Dictionary = all[k]
		var nxt: Dictionary = all[(k + 1) % 4]
		for s: Vector2i in now:
			var to := s
			var me := Vector2i(int(feet(s).get_center().x) >> 3, int(feet(s).get_center().y) >> 3)
			for r in moss.ribs:
				for d in range(1, moss.rib_len + 1):
					for l in 2:
						if moss.rib_cell(r, int(r.dir), d, l) == me:
							var p: Vector2 = moss._stand_px(moss.rib_cell(r, MOSS.rib_next(int(r.dir)), d, l))
							to = on_grid(nxt, p)
			if to != s: check_quiet(nxt.has(to), "F5 turn %d: carried from %s to firm ground" % [k, s / 8])
			if nxt.has(to): links[Vector2i(k, now[s])][Vector2i((k + 1) % 4, nxt[to])] = true
		moss._turn_ribs(w)
	var from := Vector2i(0, int(all[0][on_grid(all[0], start)]))
	var seen := walk_links(links, from, false)
	var home := walk_links(links, from, true)
	for s: Vector2i in seen: check(home.has(s), "F5 turn %d: area at %s can be left" % [s.x, sizes[s.x][s.y][0] / 8])
	var spots := {}
	for s: Vector2i in seen:
		for p: Vector2i in sizes[s.x][s.y]: spots[p] = true
	var every := {}
	for k in 4:
		for p: Vector2i in all[k]: every[p] = true
	check(spots.size() == every.size(), "F5: every standable spot is reached (%d of %d)" % [spots.size(), every.size()])
	for e in md.chests + md.signs + md.npcs + md.bosses:
		var hit := false
		for p: Vector2i in spots:
			if feet(p).intersects(tile_box(e.tile, float(e.get("radius", 10)))): hit = true
		check(hit, "F5 %s reached" % str(e.id))
	# Bark: from any marked spot, shelter is at most half a tremor away.
	var dist := {}
	var q: Array[Vector2i] = []
	for p: Vector2i in all[0]:
		if not marked(p):
			dist[p] = 0
			q.append(p)
	var head := 0
	while head < q.size():
		var c := q[head]
		head += 1
		for d in DIRS:
			if all[0].has(c + d) and not dist.has(c + d):
				dist[c + d] = int(dist[c]) + 1
				q.append(c + d)
	for p: Vector2i in dist:
		GameState.px = p.x
		GameState.py = p.y
		check_quiet(moss.tremor_every(w) >= SLACK * 2.0 * int(dist[p]) * STEP / float(w.WALK_SPEED), "F5 %s: shelter within reach" % [p / 8])
	# A rib arm rests for the shortest tremor: twice the walk along its whole length and more.
	check(6.0 >= SLACK * (moss.rib_len + 4) * 8.0 / float(w.WALK_SPEED), "F5: time to walk a rib")


var quiet_bad: Dictionary = {}

## One check per message, counted once, for per-spot loops.
func check_quiet(good: bool, text: String) -> void:
	if not good and not quiet_bad.has(text):
		quiet_bad[text] = true
		check(false, text)


func marked(p: Vector2i) -> bool:
	var f := feet(p)
	for x in range(int(f.position.x) >> 3, (int(f.end.x) - 1 >> 3) + 1):
		for y in range(int(f.position.y) >> 3, (int(f.end.y) - 1 >> 3) + 1):
			if w._raw_tile_char(x, y) == "x": return true
	return false


func on_grid(spots: Dictionary, p: Vector2) -> Vector2i:
	var best := Vector2i(-99, -99)
	for dy in range(-4, 5, STEP):
		for dx in range(-4, 5, STEP):
			var s := Vector2i(int(p.x) / STEP * STEP + dx, int(p.y) / STEP * STEP + dy)
			if spots.has(s) and Vector2(s).distance_to(p) < Vector2(best).distance_to(p): best = s
	return best


func walk_links(links: Dictionary, from: Vector2i, back: bool) -> Dictionary:
	var way := links
	if back:
		way = {}
		for a in links: way[a] = {}
		for a in links:
			for b in links[a]: way[b][a] = true
	var seen := {from: true}
	var q: Array = [from]
	while not q.is_empty():
		for b in way[q.pop_back()]:
			if not seen.has(b):
				seen[b] = true
				q.append(b)
	return seen


## Trees and ferns may not cover a way through, and every way through is at least two tiles wide.
func foliage_clear(n: int) -> void:
	floor_at(n)
	if n > 2: return
	var gaps: Dictionary = DRAW.necks(w)
	check(not gaps.is_empty(), "F%d has narrow ways to look after" % n)
	var cover := {}
	for y in w.map_h:
		for x in w.map_w:
			if w._raw_tile_char(x, y) != "T": continue
			var f: Dictionary = DRAW.foliage(w, x, y)
			if f.is_empty(): continue
			var body := Rect2(f.pos + f.size * Vector2(0.12, 0.08), f.size * Vector2(0.76, 0.84))
			for c: Vector2i in gaps:
				var t := Rect2(c.x * 16, c.y * 16, 16, 16)
				if body.intersects(t): cover[c] = float(cover.get(c, 0.0)) + body.intersection(t).get_area() / 256.0
	var hidden: Array = []
	for c: Vector2i in cover:
		if float(cover[c]) > 0.6: hidden.append(c)
	check(hidden.is_empty(), "F%d: ways hidden by foliage: %s" % [n, hidden.slice(0, 12)])


## Press confirm against every kind of solid tile on this floor and read what it says.
func examine_all(n: int) -> void:
	floor_at(n)
	var moss = w.moss
	moss.set_phase(0, false, 1.5)
	moss.beat_t = 0.0
	var ground = AssetStore.get_v2_tex("mossback/f%d-ground.png" % n) if n <= 2 else null
	var img: Image = ground.get_image() if ground != null else null
	if img != null and img.is_compressed(): img.decompress()
	var done := {}
	for y in w.map_h:
		for x in w.map_w:
			var ch: String = w._raw_tile_char(x, y)
			if img != null and ch in ["~", "="]:
				var c := img.get_pixel(x * 16 + 8, y * 16 + 8)
				check_quiet(not (c.b > c.r + 0.04 and c.b > c.g), "F%d %s at %d,%d is drawn blue" % [n, ch, x, y])
			if img != null and ch == "S": check_quiet(img.get_pixel(x * 16 + 8, y * 16 + 8).a < 0.1, "F%d sea at %d,%d shows the sea" % [n, x, y])
			if int(done.get(ch, 0)) >= 6 or not moss.is_solid_at(x, y, ch): continue
			for d: Array in [[0, 0, -1], [1, 0, 1], [2, 1, 0], [3, -1, 0]]:
				var said := press(x, y, d)
				if said.is_empty(): continue
				if not said.begins_with("moss_look") and not said.begins_with("look_"): break   # a sign answered first
				done[ch] = int(done.get(ch, 0)) + 1
				var text := ""
				for box in DataStore.get_scene(said): text += " ".join(box.lines).to_lower() + " "
				var fits := false
				for word in LOOK.get(ch, []):
					if text.contains(word): fits = true
				check(fits and fits_dialogue(said), "F%d '%s' at %d,%d says: %s" % [n, ch, x, y, text])
				break
	for ch in ["~", "=", "S", "T", "F", "H", "R", "M", "W", "I"]:
		if moss._has_tile(w, ch): check(done.has(ch), "F%d: '%s' can be examined" % [n, ch])


## Stand next to a tile, face it and confirm: the scene that plays ("" when nothing does).
func press(x: int, y: int, d: Array) -> String:
	for off in range(-8, 9, STEP):
		for gap in range(0, 9):
			var c := Vector2(x * 8 + 4, y * 8 + 4) + Vector2(int(d[1]), int(d[2])) * (4 + gap)
			var p := c - Vector2(8, 13) + (Vector2(off, 0) if int(d[1]) == 0 else Vector2(0, off)) + Vector2(int(d[1]) * 4, int(d[2]) * 3)
			if not w.can_stand(p.x, p.y): continue
			GameState.px = p.x
			GameState.py = p.y
			GameState.face = int(d[0])
			looks = []
			w.try_interact()
			var said := str(looks[0]) if not looks.is_empty() else ""
			drain()
			var f: Vector2 = Vector2(p.x + 8, p.y + 13) + [Vector2(0, 5), Vector2(0, -6), Vector2(-7, 0), Vector2(6, 0)][int(d[0])]
			if not said.is_empty() and (not said.begins_with("moss_look") and not said.begins_with("look_") or Vector2i(int(f.x) >> 3, int(f.y) >> 3) == Vector2i(x, y)): return said
	return ""


func heard(scenes: Array, _action: String) -> void:
	looks += scenes


## Walking shows the map: what you passed is drawn, and only what you have not seen stays black.
func minimap(n: int) -> void:
	GameState.explored.clear()
	var start := floor_at(n)
	w._fog.visit(Vector2i(w.feet_tile_x(), w.feet_tile_y()))
	var m: Image = w._visible_minimap().get_image()
	var here := Vector2i(w.feet_tile_x(), w.feet_tile_y())
	var black := 0
	var lit := 0
	for y in w.map_h:
		for x in w.map_w:
			var dd := Vector2i(x, y).distance_squared_to(here)
			var a := m.get_pixel(x * 2, y * 2).a
			if dd <= 100 and a < 0.5: black += 1
			if a > 0.5: lit += 1
	check(black == 0, "F%d minimap: %d black tiles around %s" % [n, black, start / 8])
	check(lit > 150 and lit < w.map_w * w.map_h / 2, "F%d minimap starts with the surroundings only (%d)" % [n, lit])


var live_low := 0.0

func live(frames: int) -> void:
	for i in frames: w._process(1.0 / 60.0)


func hold(dir: Vector2) -> void:
	for a: Array in [["move_left", dir.x < 0], ["move_right", dir.x > 0], ["move_up", dir.y < 0], ["move_down", dir.y > 0]]:
		if a[1]: Input.action_press(a[0])
		else: Input.action_release(a[0])


## Steer with the direction keys along the shortest way to a tile. Returns the seconds it took, -1 if it failed.
func walk_keys(goal: Rect2) -> float:
	var s := Vector2i(roundi(GameState.px / STEP) * STEP, roundi(GameState.py / STEP) * STEP)
	for off: Vector2i in [Vector2i.ZERO, Vector2i(0, -STEP), Vector2i(0, STEP), Vector2i(STEP, 0), Vector2i(-STEP, 0)]:
		if ok(s + off):
			s += off
			break
	var from := {s: s}
	var q: Array[Vector2i] = [s]
	var end := Vector2i(-1, -1)
	var head := 0
	while head < q.size() and end.x < 0:
		var c := q[head]
		head += 1
		if goal.encloses(feet(c)): end = c
		for d in DIRS:
			if not from.has(c + d) and ok(c + d) and (ok(c + d + Vector2i(2, 2)) and ok(c + d - Vector2i(2, 2))):   # keep off the edges
				from[c + d] = c
				q.append(c + d)
	if end.x < 0: return -1.0
	var route: Array[Vector2i] = []
	while end != s:
		route.push_front(end)
		end = from[end]
	var t := 0.0
	for n in route:
		var tries := 0
		while Vector2(GameState.px, GameState.py).distance_to(Vector2(n)) > 1.6 and tries < 40:
			var d := Vector2(n) - Vector2(GameState.px, GameState.py)
			hold(Vector2(signf(d.x), 0) if absf(d.x) > 1.0 and (absf(d.x) >= absf(d.y) or absf(d.y) <= 1.0) else Vector2(0, signf(d.y)))
			w._process(1.0 / 60.0)
			t += 1.0 / 60.0
			tries += 1
		if tries >= 40:
			print("MOSS_LIVE stuck at %.1f,%.1f on the way to %s" % [GameState.px, GameState.py, n])
			hold(Vector2.ZERO)
			return -1.0
	hold(Vector2.ZERO)
	return t


## Start on dry ground, then use movement input for the whole route, including both lookout exits.
func live_rides(n: int, onward := false) -> void:
	floor_at(n)
	var moss = w.moss
	var raft := n == 1
	var route: Array = w.map_data.rafts if raft else w.map_data.lifts
	var start := Vector2(420, 264) if raft else Vector2(468, 270)
	GameState.px = start.x
	GameState.py = start.y
	live(30)
	if not raft:
		var first := trect(route[0].rect)
		check(not w._minimap_rect().intersects(Rect2((first.position - w.cam_offset) * 2, first.size * 2)), "the first vent is visible on approach")
	moss.set_phase(3, true, 0.5) # even the 15-second held breath must not delay a trip
	moss.puff_time = 0.0
	for r in route:
		var dock := trect(r.rect)
		var label := "F%d ride %s" % [n, r.rect]
		check(not dock.intersects(w._hero_feet_rect()), label + " starts off the dock")
		var elapsed := walk_keys(dock)
		check(elapsed > 0 and dock.intersects(w._hero_feet_rect()), label + " boarded by walking")
		if elapsed < 0: return
		live(1)
		var waited := 0
		while moss.ride.is_empty() and waited < 180:
			live(1)
			waited += 1
		var launched: bool = moss.ride.get("kind") == ("raft" if raft else "lift") and moss.puff_time < 0.02 and moss.phase().held
		check(launched, label + " leaves on a local puff within three seconds")
		if not launched: return
		var origin := Vector2(GameState.px, GameState.py)
		live(15)
		check(origin.distance_to(Vector2(GameState.px, GameState.py)) > 8 and not moss.ride.is_empty(), label + " in motion")
		for frame in 180:
			if moss.ride.is_empty(): break
			live(1)
		var dest: Array = r.path[-1] if raft else r.to
		check(moss.ride.is_empty() and Vector2(GameState.px, GameState.py).is_equal_approx(Vector2(dest[0], dest[1])) and w.can_stand(GameState.px, GameState.py), label + " lands on firm ground")
		print("MOSS_RIDE ", label, " walk=", elapsed, " waited=", waited / 60.0, " landed=", dest)
		if raft and r.id == "raft_up":
			if onward:
				check(GameState.chests_open.has(9302), "lookout can be left even on a repeat visit")
				live_lookout()
				return
			hold(Vector2.RIGHT)
			live(4)
			hold(Vector2.ZERO)
			check(w.try_interact() and GameState.chests_open.has(9302), "open the lookout chest after landing")
			drain()


## Keep walking west from the leaf. No prompt, wait, teleport or second raft.
func live_lookout() -> void:
	var moss = w.moss
	hold(Vector2.LEFT)
	for frame in 40:
		live(1)
		if not moss.ride.is_empty(): break
	hold(Vector2.ZERO)
	check(moss.ride.get("kind") == "hop", "west ledge launches by walking")
	if moss.ride.is_empty(): return
	live(10)
	check(w.feet_tile_x() in [53,54], "in flight over the gap")
	live(24)
	check(moss.ride.is_empty() and w.feet_tile_x() < 53 and w.can_stand(GameState.px,GameState.py), "land west on the upper rim")
	hold(Vector2.RIGHT)
	live(36)
	hold(Vector2.ZERO)
	check(moss.ride.is_empty() and w.feet_tile_x() == 52, "pushing east cannot climb the ledge")
	hold(Vector2.LEFT)
	for frame in 120:
		live(1)
		if w.feet_tile_x() == 35: break
	hold(Vector2.UP)
	for frame in 60:
		live(1)
		if GameState.map_id != "mossback_f1" or w.fading(): break
	hold(Vector2.ZERO)
	live(35)
	check(GameState.map_id == "mossback_f2", "walk from lookout landing through the F2 ladder")


## The full lip must work without opening the chest, including the north corner.
func lookout_edges() -> void:
	floor_at(1)
	var moss = w.moss
	for y in [9, 10, 11]:
		at_tile(55, y)
		moss.set_phase(0, false, 0.5)
		live(2)
		check(moss.ride.is_empty(), "standing on the lookout edge is safe")
		hold(Vector2.LEFT)
		live(1)
		hold(Vector2.ZERO)
		check(moss.ride.get("kind") == "hop", "hop from lookout row %d" % y)
		live(26)
		check(w.feet_tile_x() < 53 and w.can_stand(GameState.px,GameState.py), "firm landing from row %d" % y)


## Wait out a real puff on each perch without advancing the clock by hand.
func live_drops() -> void:
	floor_at(2)
	var moss = w.moss
	for lift in w.map_data.lifts:
		GameState.px = lift.to[0]
		GameState.py = lift.to[1]
		var label := "F2 perch %s" % [lift.perch]
		check(trect(lift.perch).intersects(w._hero_feet_rect()), label + " catches the rider")
		for frame in 180:
			if moss.puff_time >= MOSS.PUFF - 0.1 or not moss.ride.is_empty(): break
			live(1)
		check(moss.ride.is_empty(), label + " safe through charge")
		live(8)
		check(moss.ride.get("kind") == "drop", label + " drops on the next puff")
		live(45)
		check(moss.ride.is_empty() and Vector2(GameState.px, GameState.py).is_equal_approx(Vector2(lift.down[0], lift.down[1])) and w.can_stand(GameState.px, GameState.py), label + " returns to firm ground")


## Watch a complete heartbeat on the landing, then play the three drums from the same lane.
func live_drums() -> void:
	GameState.flags.erase("MOSS_DRUMS")
	floor_at(3)
	at_tile(53, 32)
	live(100)
	check(not w.moss.racing() and w.can_stand(GameState.px, GameState.py), "safe pocket between the first gate and the pair")
	at_tile(45, 43)
	live(1)
	var ladder: Rect2 = w._pad_rect_px(pad("mossback_f3", "moss_f3_down"))
	var screen := Rect2((ladder.position - w.cam_offset) * 2, ladder.size * 2)
	check(Rect2(0, 0, 768, 432).encloses(screen) and not w._minimap_rect().intersects(screen), "the ladder is visible from the first drum")
	for i in 3:
		if i > 0:
			hold(Vector2.RIGHT)
			live(13)
			hold(Vector2.ZERO)
		for frame in 110:
			live(1)
			if w.moss.beat_t < 0.02: break
		check(w.try_interact() and w.moss.drum_lit(i), "drum %d answers from the clear lane" % (i + 1))
	check(GameState.flags.has("MOSS_DRUMS"), "three consecutive strikes open the seal")
	GameState.flags.erase("MOSS_DRUMS")


## F2 like a player: walk into the shut ferns, read why, see it coming, go in on the long breath and come back.
func live_ferns() -> void:
	floor_at(2)
	var moss = w.moss
	main.process_mode = Node.PROCESS_MODE_DISABLED
	check(moss.long_doors.size() == 2, "the long ferns have two ends (%s)" % [moss.long_doors])
	GameState.px = 26 * 8
	GameState.py = 33 * 8 - 10
	live(30)
	moss.set_phase(1, true, 0.5)
	moss.toast_time = 0.0
	hold(Vector2(0, 1))
	live(60)
	check(GameState.py < 34 * 8 and moss.toast_time > 0.0 and moss.toast.contains("long breath"), "walking into the shut ferns says why: " + moss.toast)
	moss.toast_time = 0.0
	live(60)
	check(moss.toast_time <= 0.0, "...once per approach")
	hold(Vector2(0, -1))
	live(20)
	hold(Vector2(0, 1))
	live(30)
	check(moss.toast_time > 0.0, "...and again on the next approach")
	hold(Vector2.ZERO)
	moss.set_phase(1, true, 1.0)
	check(moss.gathering() == 0.0, "no warning on the second breath")
	moss.set_phase(2, false, MOSS.OUT - 0.05)
	check(moss.gathering() > 0.9, "the warning peaks just before the long breath")
	var sounds: Array = []
	var ear := func(key: String) -> void: sounds.append(key)
	AudioManager.sfx_requested.connect(ear)
	live(6)
	AudioManager.sfx_requested.disconnect(ear)
	check(moss.phase().held and sounds.has("rustle") and moss.toast.contains("The long breath!"), "the long breath opens with a sound and a call")
	live(30)   # half a second to react
	var into := walk_keys(Rect2(31 * 8 + 4, 48 * 8 + 4, 36, 20))
	check(into > 0.0 and GameState.py > 46 * 8, "through the whole passage to the chest glade (%.2f s)" % into)
	live(60)   # a moment at the chest
	var out := walk_keys(Rect2(24 * 8, 32 * 8, 32, 16))
	check(out > 0.0 and GameState.py < 34 * 8, "and back out (%.2f s)" % out)
	check(moss.phase().held and float(moss.phase().dur) - float(moss.phase().tin) > 1.5, "all on one long breath, with %.1f s left" % (float(moss.phase().dur) - float(moss.phase().tin)))
	print("MOSS_LIVE in=%.2f out=%.2f left=%.2f" % [into, out, float(moss.phase().dur) - float(moss.phase().tin)])


const DRAW := preload("res://scripts/mossback_draw.gd")


func run() -> void:
	AudioManager._headless = true
	GameState.save_path = "user://moss_reach_%d.json" % Time.get_ticks_usec()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	w = main.world_view
	GameState.new_game(0, false)
	for f in ["MOSS_OPEN", "MOSS_INSIDE", "FOUNDER"]: GameState.flags[f] = true
	for n in [1, 2]: breath_floor(n)
	for n in [3, 4]: heart_floor(n)
	rib_floor()
	w.trigger_scenes.connect(heard)
	lookout_edges()
	live_rides(1)
	live_rides(1, true)
	live_rides(2)
	live_drops()
	live_drums()
	live_ferns()
	for f in ["MOSS_DRUMS", "MOSS_BORER", "MOSS_ROOTDOOR", "MOSS_VENT_A", "MOSS_PIT", "MOSS_VENT_B"]: GameState.flags.erase(f)
	for n in range(1, 6):
		foliage_clear(n)
		examine_all(n)
		minimap(n)
	for sid: String in DataStore.scenes:
		if sid.begins_with("moss_"): check(fits_dialogue(sid), "dialogue fits: " + sid)
	print("MOSS_REACH checks=%d failures=%d" % [count, fails])
	get_tree().quit(int(fails > 0))
