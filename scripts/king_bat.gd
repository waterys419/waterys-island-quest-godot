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


# Apply once per action, before dividing an ultimate into its individual strikes.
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
