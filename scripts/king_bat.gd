extends RefCounted
## The king keeps one enemy slot, reward and HP bar throughout the duel.
const SHEET := preload("res://assets/art_v2/battle/kingbat_lord.png")
const FIELD := preload("res://assets/art_v2/field/kingbat_lord.png")
# The hero can stand on the fight trigger. Bow on the open ledge to its left.
const BOW_OFFSET := Vector2(-40, 15)
const REVEAL_HP := 40
const DURATION := 0.85
enum Pose { IDLE, BITE, HIT, CAPE }
static var frames: Array[AtlasTexture] = []


# Cape absorbs the first hit of a skill. Ultimates apply it once before splitting damage.
static func limit_damage(foe: Dictionary, amount: int) -> int:
	if foe.get("key", "") != "kingbat" or amount <= 0: return amount
	if foe.get("vampire", false):
		if foe.erase("cape"):
			return maxi(1, amount - 3)
	elif foe.hp > REVEAL_HP and foe.hp - amount <= REVEAL_HP:
		foe.vampire = true
		foe.reveal = true
		return foe.hp - REVEAL_HP
	return amount


static func frame(foe: Dictionary, hit: bool) -> Texture2D:
	if frames.is_empty():
		for i in 4:
			var tile := AtlasTexture.new()
			tile.atlas = SHEET
			tile.region = Rect2(i * 80, 0, 80, 80)
			frames.append(tile)
	var left := float(foe.get("swirl", 0.0))
	if left > DURATION * 0.76:
		return AssetStore.get_v2_battle_foe_frame("kingbat", false)
	if left > DURATION * 0.36: return frames[Pose.CAPE]
	if hit: return frames[Pose.HIT]
	if foe.get("cape", false): return frames[Pose.CAPE]
	if foe.get("lunging", false): return frames[Pose.BITE]
	return frames[Pose.IDLE]


static func draw_swarm(canvas: CanvasItem, center: Vector2, span: float, left: float) -> void:
	var t := 1.0 - left / DURATION
	var bat := AssetStore.get_v2_battle_foe_frame("bat", false)
	for i in 7:
		var angle := TAU * (float(i) / 7 + t * 1.3)
		var radius := span * (0.53 - 0.28 * sin(PI * t))
		var at := center + Vector2(cos(angle) * radius, sin(angle) * radius * 0.48 + (0.5 - t) * span)
		var side := span * (0.30 + 0.07 * sin(angle)) * sin(PI * t)
		var size := Vector2(side, side * (0.75 + 0.25 * cos(t * TAU * 6 + i)))
		canvas.draw_texture_rect(bat, Rect2(at - size * 0.5, size), false)


# The field farewell starts at the exact centre of the bowing lord's sprite.
const PUFF := 0.32
const CIRCLE_START := 0.56
const FLY_AWAY := 1.62
const EXIT_DURATION := 2.32


static func exit_position(start: Vector2, t: float) -> Vector2:
	var perch := Vector2(clampf(start.x-12,52,332),clampf(start.y-48,18,150))
	if t < CIRCLE_START:
		return start.lerp(perch,smoothstep(0.08,CIRCLE_START,t))
	if t < FLY_AWAY:
		var angle := TAU*(t-CIRCLE_START)/(FLY_AWAY-CIRCLE_START)
		return perch+Vector2(36*sin(angle),17*(1.0-cos(angle)))
	var u := clampf((t-FLY_AWAY)/(EXIT_DURATION-FLY_AWAY),0,1)
	return perch.bezier_interpolate(perch+Vector2(56,0),Vector2(304,perch.y-20),Vector2(414,-16),u)


static func draw_exit(canvas: CanvasItem, start: Vector2, t: float) -> void:
	var center := exit_position(start,t).round()
	if t < PUFF:
		var side := roundf(32.0-23.0*smoothstep(0.05,PUFF,t))
		canvas.draw_texture_rect(FIELD,Rect2(center-Vector2.ONE*floorf(side/2),Vector2.ONE*side),false)
	else:
		var beat := int((t-PUFF)*18)
		var lap := inverse_lerp(CIRCLE_START,FLY_AWAY,t)
		var wing := AssetStore.get_v2_foe_frame("kingbat",beat%4,lap<0.25 or lap>=0.75)
		canvas.draw_texture_rect(wing,Rect2(center-Vector2(16,14+beat%2),Vector2(32,32)),false)
	# A fixed pattern keeps cosmetic particles out of the combat RNG.
	var puff := clampf((t-0.08)/0.59,0,1)
	if puff<=0 or puff>=1: return
	var cloud := exit_position(start,PUFF)
	for i in 12:
		var direction := Vector2.from_angle(i*TAU/12+0.5*puff)
		var pos := (cloud+direction*(4+17*puff)+Vector2(0,-9*puff)).round()
		var radius := roundf((4+i%4)*sin(PI*puff))
		if radius>0:
			canvas.draw_circle(pos,radius,Color("241534") if i%2 else Color("462857"))
		if i%3==0 and puff>0.22 and puff<0.85:
			var spark := pos+(direction*6).round()
			canvas.draw_rect(Rect2(spark-Vector2(0,2),Vector2(1,5)),Color("f5d451"))
			canvas.draw_rect(Rect2(spark-Vector2(2,0),Vector2(5,1)),Color("fff3ca"))
