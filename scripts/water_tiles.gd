extends RefCounted
## Water without a grid (art: tools/water.cjs). A cell of water is a window onto one large wrapping surface fixed
## to the world, with a second layer of wave crests over it. The layers repeat after different distances and
## drift on their own, so neither tile edges nor a short repeat show. Positions are map pixels x 2.

const BASE := Vector2i(256, 256)
const CRESTS := Vector2i(320, 224)
const PAD := 32              # both sheets repeat their first 32 px past the edge: a cell never has to wrap
const FRAMES := 8
const FRAME_TIME := 0.28
const STILL := ["frozen"]    # ice: no drift, no crests
const CREST_TINT := {"coast": Color(0.55, 1.0, 0.92, 0.85), "past": Color(0.62, 0.80, 0.72, 0.6),
	"library-past": Color(0.5, 0.85, 1.0, 0.55), "library-present": Color(0.5, 0.82, 0.95, 0.5), "library-future": Color(0.6, 0.82, 1.0, 0.55)}


## Where a world position falls on the surface sheet at time t.
static func base_at(kind: String, world: Vector2, t: float) -> Vector2:
	var drift := Vector2.ZERO if kind in STILL else Vector2(t * 4.0, sin(t * 0.5) * 3.0)
	return (world - drift).floor().posmodv(Vector2(BASE))


static func crest_at(world: Vector2, t: float) -> Vector2:
	var f := int(t / FRAME_TIME) % FRAMES
	var drift := Vector2(-t * 2.5, sin(t * 0.37 + 1.0) * 4.0)
	return (world - drift).floor().posmodv(Vector2(CRESTS)) + Vector2((f % 4) * (CRESTS.x + PAD), (f / 4) * (CRESTS.y + PAD))


## Draw one cell (at most 32 px a side) at screen rect `rect`; `world` is its top left on the map.
static func draw(canvas: CanvasItem, kind: String, rect: Rect2, world: Vector2, t: float) -> void:
	draw_base(canvas, kind, rect, world, t)
	draw_crests(canvas, kind, rect, world, t)


## The two layers on their own: for a whole sea, draw all of one and then all of the other (far fewer draw calls).
static func draw_base(canvas: CanvasItem, kind: String, rect: Rect2, world: Vector2, t: float) -> void:
	var base := AssetStore.get_v2_tex("water/%s.png" % kind)
	if base == null: canvas.draw_rect(rect, Color("#1f8cc7"))
	else: canvas.draw_texture_rect_region(base, rect, Rect2(base_at(kind, world, t), rect.size))


static func draw_crests(canvas: CanvasItem, kind: String, rect: Rect2, world: Vector2, t: float) -> void:
	if kind in STILL: return
	var crests := AssetStore.get_v2_tex("water/crests.png")
	if crests != null: canvas.draw_texture_rect_region(crests, rect, Rect2(crest_at(world, t), rect.size), CREST_TINT[kind])


## Foam where the sea laps at the land: one wandering line along the whole shore, not one step per tile.
## `land`: is there land above, right, below, left of this 16 px cell?
static func foam(canvas: CanvasItem, pos: Vector2, world: Vector2, land: Array, t: float) -> void:
	for side in 4:
		if not land[side]: continue
		var along := world.x if side % 2 == 0 else world.y
		var steps: Array = []   # [start, length, reach]: equal neighbours are drawn as one
		for i in range(0, 16, 2):
			var s := along + float(i)
			var r := roundf(2.0 * sin(t * 1.6 + s * 0.045) + 1.5 * sin(s * 0.17 - t * 0.9) + 1.0 * sin(s * 0.41 + 2.0))
			if not steps.is_empty() and steps[-1][2] == r: steps[-1][1] += 2
			else: steps.append([i, 2, r])
		for step: Array in steps:
			var i: int = step[0]
			var n: int = step[1]
			var reach: float = step[2]
			for band: Array in [[reach - 4.0, 5.0, Color(0.92, 0.98, 1.0, 0.78)], [reach + 1.0, 3.0, Color(0.62, 0.94, 0.94, 0.5)], [reach + 4.0, 5.0, Color(0.45, 0.88, 0.85, 0.22)]]:
				var r: Rect2
				match side:
					0: r = Rect2(i, band[0], n, band[1])
					1: r = Rect2(16.0 - float(band[0]) - float(band[1]), i, band[1], n)
					2: r = Rect2(i, 16.0 - float(band[0]) - float(band[1]), n, band[1])
					_: r = Rect2(band[0], i, band[1], n)
				canvas.draw_rect(Rect2(pos + r.position, r.size), band[2])
