extends RefCounted
## Logical moves commit immediately. Only the sprite, camera and party trail interpolate.
const GLIDE := 0.13
const FIRST := 0.16
var remaining := 0.0
var repeat_in := 0.0
var held := ""
var queued := ""
var origin := Vector2.ZERO
var via := Vector2.ZERO
var dest := Vector2.ZERO
var trail: Array[Vector2] = []
var last_position := Vector2.ZERO

func regroup() -> void:
	remaining = 0.0
	repeat_in = 0.0
	held = ""
	queued = ""
	via = dest
	last_position = Vector2(GameState.px, GameState.py)
	trail.assign([last_position])

func visual() -> Vector2:
	var pos := Vector2(GameState.px, GameState.py)
	if remaining <= 0 or pos != dest:
		return pos
	var t := 1.0 - remaining / GLIDE
	if via == dest:
		return origin.lerp(dest, t)
	return origin.lerp(via, t * 2) if t < 0.5 else via.lerp(dest, t * 2 - 1)

# Belts can carry a crate even when the hero walks away.
func needs_step(world, axis := Vector2.ZERO) -> bool:
	var room: SpireRoom = world.spire_room
	if last_position != Vector2(GameState.px, GameState.py):
		regroup()
	if not room.has_puzzle or room.floor_num < 21 or room.floor_num > 30:
		return false
	var hc := room.hero_cell(world)
	var era := room.current_era()
	for belt in room.conveyors:
		if era in belt.eras and room.block_at_cell(belt.at) >= 0:
			return true
	# Finish walking into the approach cell before starting a push or belt ride.
	var heading := Vector2i(signf(axis.x), signf(axis.y))
	if (room.cell_center_px(hc) - last_position).dot(axis) > 0.01:
		return false
	# Moving alongside machinery is free. Guard both axes of diagonal input.
	for offset in [heading, Vector2i(heading.x, 0), Vector2i(0, heading.y)]:
		var target: Vector2i = hc + offset
		if room.block_at_cell(target, era) >= 0 or room.belt_map.has("%d:%d,%d" % [era,target.x,target.y]):
			return true
	return false

func move(world, direction: String) -> bool:
	var room: SpireRoom = world.spire_room
	GameState.face = ["down","up","left","right"].find(direction)
	var had_key := room.room_key_taken
	var cell := room.hero_cell(world)
	var result := room.apply_action("move " + direction, cell)
	if not result.ok:
		return false
	origin = Vector2(GameState.px, GameState.py)
	via = room.cell_center_px(cell + room.DIRS[direction])
	dest = room.cell_center_px(result.hero)
	remaining = GLIDE
	GameState.px = dest.x
	GameState.py = dest.y
	last_position = dest
	room.persist_room_state()
	if room.room_key_taken and not had_key:
		AudioManager.play_sfx("chest")
		if room.awards_floor_key:
			world.trigger_scenes.emit(["spire_key_got"], "")
		else:
			room.show_toast("Inspection pass collected!")
	world.queue_redraw()
	return true

func travel(world, dx: float, dy: float, delta: float) -> bool:
	var direction := ""
	if absf(dx) > 0.2:
		direction = "right" if dx > 0 else "left"
	elif absf(dy) > 0.2:
		direction = "down" if dy > 0 else "up"
	var pressed := ""
	for key in FACING:
		if Input.is_action_pressed("move_" + key) and Input.is_action_just_pressed("move_" + key):
			pressed = key
			break
	if pressed.is_empty() and direction != held:
		pressed = direction
	held = direction
	if not pressed.is_empty() and queued.is_empty():
		queued = pressed
	remaining = maxf(0, remaining - delta)
	repeat_in -= delta
	if remaining > 0.00001:
		return true
	remaining = 0
	record(world.spire_room.cell_scale * 8.0)
	if queued.is_empty() and not needs_step(world, Vector2(dx, dy)):
		held = ""
		return false
	if queued.is_empty() and (direction.is_empty() or repeat_in > 0.00001):
		return false
	var first := not queued.is_empty()
	var next := queued if first else direction
	queued = ""
	var carry := 0.0 if first else clampf(-repeat_in, 0.0, delta)
	repeat_in = (FIRST if first else GLIDE) - carry
	if not move(world, next):
		return false
	remaining = maxf(0, GLIDE - carry)
	return true

# Sample the drawn path by distance, independent of frame rate and room cell scale.
func record(spacing: float) -> void:
	last_position = Vector2(GameState.px, GameState.py)
	var pos := visual()
	if via != dest:
		trail.clear()
		if remaining <= 0:
			via = dest
	if not trail.is_empty() and trail[0] == pos:
		return
	if not trail.is_empty() and trail[0].distance_to(pos) > spacing * 1.5:
		trail.clear()
	trail.push_front(pos)
	var length := 0.0
	for i in range(1, trail.size()):
		length += trail[i-1].distance_to(trail[i])
		if length >= spacing * 3:
			trail.resize(i + 1)
			break

func follower(room: SpireRoom, slot: int) -> Vector2:
	var gap := float(slot * room.cell_scale * 8)
	for i in range(1, trail.size()):
		var length := trail[i-1].distance_to(trail[i])
		if gap <= length:
			return trail[i-1].move_toward(trail[i], gap)
		gap -= length
	return Vector2.INF

func visible_slots(room: SpireRoom) -> int:
	# Tuck the rest of the line away before a follower could cover a mechanism.
	for slot in range(1, 4):
		var pos := follower(room, slot)
		if pos == Vector2.INF or pos.distance_squared_to(visual()) < 1.0:
			return slot - 1
		var cell := room.tile_to_cell(int(pos.x + 8) >> 3, int(pos.y + 13) >> 3)
		if not _clear_for_follower(room, cell):
			return slot - 1
	return 3


func _clear_for_follower(room: SpireRoom, cell: Vector2i) -> bool:
	if cell in [room.stairs_at, room.reset_at, room.key_at, room.lens_at]:
		return false
	if room.block_at_cell(cell) >= 0 or room.terrain_at(cell, room.current_era()) != ".":
		return false
	for group in [room.plates, room.doors, room.switches, room.mirrors, room.conveyors,
			room.valves, room.emitters, room.receivers, room.cables, room.seeds, room.chests]:
		for item in group:
			if item.at == cell:
				return false
	return true


# Seed a short walking trail on entry instead of reusing positions from the
# previous floor. Try a straight line first, then bend around walls and props.
func arrive(world) -> void:
	var room: SpireRoom = world.spire_room
	var path: Array[Vector2] = [last_position]
	_arrival_path(world, room, path)
	if room.has_puzzle:
		trail.assign(path)
	else:
		for i in GameState.trail.size():
			var t := minf(i / 6.0, path.size() - 1)
			var k := floori(t)
			GameState.trail[i] = path[k].lerp(path[mini(k+1, path.size()-1)], t-k)


func _arrival_path(world, room: SpireRoom, path: Array[Vector2]) -> bool:
	if path.size() == 4:
		return true
	for direction in [Vector2.LEFT, Vector2.DOWN, Vector2.UP, Vector2.RIGHT]:
		var pos: Vector2 = path.back() + direction * 16
		if pos in path or not world.can_stand(pos.x, pos.y):
			continue
		var cell := room.tile_to_cell(int(pos.x+8) >> 3, int(pos.y+13) >> 3)
		if room.has_puzzle and not _clear_for_follower(room, cell):
			continue
		var occupied := false
		for foe in world.map_data.foes:
			if world._entity_px(foe).distance_to(pos) < 14:
				occupied = true
		for pad in world.map_data.pads:
			if world._pad_rect_px(pad).has_point(pos + Vector2(8,13)):
				occupied = true
		if occupied: continue
		path.append(pos)
		if _arrival_path(world, room, path): return true
		path.pop_back()
	return false



const FACING := ["up","right","down","left"]

static func tile(w, name: String, pos: Vector2, col: int, row := 0) -> void:
	var sheet := AssetStore.get_v2_tex("spire/wing3-%s.png" % name)
	w.draw_texture_rect_region(sheet, Rect2(pos,Vector2(32,32)), Rect2(32*col,32*row,32,32))

static func machines(w, sr: SpireRoom, tag: String, origin: Vector2) -> void:
	var e := sr.current_era()
	var hc := sr.hero_cell(w)
	for belt in sr.conveyors:
		if e in belt.eras:
			tile(w,"conveyor-"+tag,origin+Vector2(belt.at)*32,int(w.anim_t*8)%4,FACING.find(belt.dir))
	for cb in sr.cables:
		var live := e == 2 and sr.eval_cond(cb.enabled_when,hc,e)
		tile(w,"cable",origin+Vector2(cb.at)*32,3 if live else e)
	var mirrors := {}
	for m in sr.mirrors:
		if e in m.eras:
			mirrors[m.at] = m.timeline[e]
			tile(w,"mirror-"+tag,origin+Vector2(m.at)*32,int(m.timeline[e]))
	var lit := sr.compute_light(e,hc)
	for i in sr.receivers.size():
		var rec: Dictionary = sr.receivers[i]
		if e in rec.eras:
			tile(w,"receiver-"+tag,origin+Vector2(rec.at)*32,int(lit.has(i)))
	for lamp in sr.emitters:
		if e not in lamp.eras: continue
		var p: Vector2i = lamp.at
		var dir: Vector2i = sr.DIRS[lamp.dir]
		var on := sr.eval_cond(lamp.enabled_when,hc,e)
		tile(w,"emitter-"+tag,origin+Vector2(p)*32,FACING.find(lamp.dir)+4*int(on))
		var seen := {}
		while on:
			var token := Vector4i(p.x,p.y,dir.x,dir.y)
			if seen.has(token): break
			seen[token] = true
			var q := p + dir
			if sr.terrain_at(q,e) == "#" or sr.block_at_cell(q,e) >= 0: break
			var face := FACING.find(sr.DIRS.find_key(dir))
			tile(w,"beam",origin+Vector2(p)*32,2+face)
			tile(w,"beam",origin+Vector2(q)*32,2+(face+2)%4)
			p = q
			if mirrors.has(p):
				dir = Vector2i(dir.y,dir.x) * (1 if mirrors[p] else -1)
