extends RefCounted

# One bit per 8 px map tile. Save only discovery, never terrain or live puzzle state.
const RADIUS := 6
var size: Vector2i
var radius := RADIUS
var seen: PackedByteArray
var last := Vector2i(-1,-1)
var source: Image
var revealed: Image
var texture: ImageTexture
var dirty := false

func _init(id: String, dimensions: Vector2i, reach := RADIUS) -> void:
	size = dimensions
	radius = reach
	var bytes := (size.x * size.y + 7) >> 3
	seen = GameState.explored.get(id, PackedByteArray())
	if seen.size() != bytes:
		seen = PackedByteArray()
		seen.resize(bytes)
		GameState.explored[id] = seen

func known(cell: Vector2i) -> bool:
	if not Rect2i(Vector2i.ZERO, size).has_point(cell): return false
	var index := cell.y * size.x + cell.x
	return (seen[index >> 3] & (1 << (index & 7))) != 0

func visit(center: Vector2i) -> void:
	if center == last: return
	last = center
	for y in range(maxi(0,center.y-radius),mini(size.y,center.y+radius+1)):
		for x in range(maxi(0,center.x-radius),mini(size.x,center.x+radius+1)):
			var cell := Vector2i(x,y)
			if center.distance_squared_to(cell) > radius*radius or known(cell): continue
			var index := y*size.x+x
			seen[index >> 3] |= 1 << (index & 7)
			if source != null:
				revealed.blit_rect(source, Rect2i(cell*2,Vector2i(2,2)), cell*2)
				dirty = true

func render(terrain: Image) -> Texture2D:
	# Reapply discovery after a gate opens or the Spire changes era.
	if source != terrain:
		source = terrain
		revealed = Image.create(size.x*2,size.y*2,false,Image.FORMAT_RGBA8)
		for i in seen.size():
			if seen[i] == 0: continue
			for bit in 8:
				if not (seen[i] & (1 << bit)): continue
				var index := i*8+bit
				if index >= size.x*size.y: break
				var pos := Vector2i(index%size.x,index/size.x)*2
				revealed.blit_rect(source, Rect2i(pos,Vector2i(2,2)), pos)
		texture = ImageTexture.create_from_image(revealed)
		dirty = false
	elif dirty:
		texture.update(revealed)
		dirty = false
	return texture
