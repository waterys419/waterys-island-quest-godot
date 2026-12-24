extends Node
## Water shows no tile grid: sheets wrap, neighbouring cells join at any time, and edges at tile borders are no
## stronger than anywhere else. The old beach tile is the control. Prints WATER_SEAMLESS checks=N failures=0.

const WATER := preload("res://scripts/water_tiles.gd")
const KINDS := ["coast", "past", "frozen", "library-past", "library-present", "library-future"]
var checks := 0
var fails := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		push_error("WATER_FAIL " + label)


func sheet(path: String) -> Image:
	var tex := AssetStore.get_v2_tex(path)
	if tex == null: return null
	var img := tex.get_image()
	if img.is_compressed(): img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	return img


func wraps(img: Image, at: Vector2i, period: Vector2i) -> bool:
	for y in period.y + WATER.PAD:
		for x in WATER.PAD:
			if not same(img.get_pixel(at.x + x, at.y + y), img.get_pixel(at.x + period.x + x, at.y + y)): return false
	for x in period.x + WATER.PAD:
		for y in WATER.PAD:
			if not same(img.get_pixel(at.x + x, at.y + y), img.get_pixel(at.x + x, at.y + period.y + y)): return false
	return true


## How far the brightness step on tile borders falls outside the range of every other line position in a tile,
## across and down (0 = an ordinary line, so no grid shows).
func grid(img: Image, tile: int) -> float:
	var worst := 0.0
	for k in 2:
		var sums: Array[float] = []
		sums.resize(tile)
		sums.fill(0.0)
		for y in range(tile, img.get_height()):
			for x in range(tile, img.get_width()):
				var before := img.get_pixel(x - 1, y) if k == 0 else img.get_pixel(x, y - 1)
				sums[(x if k == 0 else y) % tile] += absf(img.get_pixel(x, y).get_luminance() - before.get_luminance())
		var others := sums.slice(1)
		var low: float = others.min()
		var high: float = others.max()
		worst = maxf(worst, maxf(sums[0] / high - 1.0, 1.0 - sums[0] / low))
	return maxf(0.0, worst)


func same(a: Color, b: Color) -> bool:
	return a == b or (a.a == 0.0 and b.a == 0.0)


## A 192 px patch of water put together cell by cell, as the maps draw it.
func patch(kind: String, cell: int, t: float) -> Image:
	var base := sheet("water/%s.png" % kind)
	var crests := sheet("water/crests.png")
	var out := Image.create(192, 192, false, Image.FORMAT_RGBA8)
	for y in range(0, 192, cell):
		for x in range(0, 192, cell):
			var world := Vector2(x + 4096, y + 800)
			out.blit_rect(base, Rect2i(Vector2i(WATER.base_at(kind, world, t)), Vector2i(cell, cell)), Vector2i(x, y))
			if not kind in WATER.STILL:
				out.blend_rect(crests, Rect2i(Vector2i(WATER.crest_at(world, t)), Vector2i(cell, cell)), Vector2i(x, y))
	return out


func _ready() -> void:
	for kind: String in KINDS:
		var img := sheet("water/%s.png" % kind)
		check(img != null and img.get_size() == WATER.BASE + Vector2i(WATER.PAD, WATER.PAD), kind + " sheet size")
		if img == null: continue
		check(wraps(img, Vector2i.ZERO, WATER.BASE), kind + " wraps")
		var cell := 32 if kind.begins_with("library") else 16
		for t: float in [0.0, 1.37, 7.9, 61.3]:
			var g := grid(patch(kind, cell, t), cell)
			check(g < 0.1, "%s shows no grid at %.1f s (%.2f)" % [kind, t, g])
			for step: Vector2 in [Vector2(cell, 0), Vector2(0, cell)]:
				var a: Vector2 = WATER.base_at(kind, Vector2(720, 496), t)
				check((a + step).posmodv(Vector2(WATER.BASE)) == WATER.base_at(kind, Vector2(720, 496) + step, t), kind + " cells join")
	var crests := sheet("water/crests.png")
	check(crests != null, "crest sheet")
	for f in WATER.FRAMES:
		check(wraps(crests, Vector2i((f % 4) * (WATER.CRESTS.x + WATER.PAD), (f / 4) * (WATER.CRESTS.y + WATER.PAD)), WATER.CRESTS), "crest frame %d wraps" % f)
	check(WATER.base_at("frozen", Vector2(64, 64), 0.0) == WATER.base_at("frozen", Vector2(64, 64), 9.0), "ice lies still")
	# Control: the old beach tile had a frame painted round it. This measure must see that.
	var old := sheet("coast/water-variants.png")
	var tiled := Image.create(192, 192, false, Image.FORMAT_RGBA8)
	for y in range(0, 192, 32):
		for x in range(0, 192, 32): tiled.blit_rect(old, Rect2i(0, 0, 32, 32), Vector2i(x, y))
	var was := grid(tiled, 32)
	check(was > 0.3, "the old tile's grid is measurable (%.2f)" % was)
	print("WATER_GRID old beach tile %.2f" % was)
	print("WATER_SEAMLESS checks=%d failures=%d" % [checks, fails])
	get_tree().quit(int(fails > 0))
