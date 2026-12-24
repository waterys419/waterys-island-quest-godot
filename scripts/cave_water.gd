extends Sprite2D
static var masks: Dictionary = {}
# Static shoreline distance, animated in world space; built once per map entry.
func configure(rows: Array, width: int, height: int) -> void:
	var key := hash(rows)
	if not masks.has(key):
		var mask := Image.create(width * 8, height * 8, false, Image.FORMAT_RGBA8)
		var stamps := {}
		for y in height:
			for x in width:
				if rows[y][x] != "~": continue
				var banks := _nearby_land(rows,width,height,x,y)
				if not stamps.has(banks):
					stamps[banks] = _depth_stamp(banks)
				mask.blit_rect(stamps[banks],Rect2i(0,0,8,8),Vector2i(x,y)*8)
		masks[key] = ImageTexture.create_from_image(mask)
	texture = masks[key]
	centered = false
	scale = Vector2(2, 2)
	z_index = -1
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var water := ShaderMaterial.new()
	water.shader = load("res://scripts/cave_water.gdshader")
	water.set_shader_parameter("map_size", Vector2(width * 8, height * 8))
	material = water

# Each 8x8 water tile shares a neighbourhood. In each row only the nearest
# land to the left and right can win. Land directly above/below wins that row.
static func _nearby_land(rows: Array,width: int,height: int,x: int,y: int) -> Array:
	var banks := []
	for row in range(maxi(0,y-4),mini(height,y+5)):
		if rows[row][x] != "~":
			banks.append(Vector2(0,row-y))
			continue
		for direction in [-1,1]:
			for distance in range(1,5):
				var col: int = x + distance*direction
				if col < 0 or col >= width: break
				if rows[row][col] != "~":
					banks.append(Vector2(col-x,row-y))
					break
	return banks

static func _depth_stamp(banks: Array) -> Image:
	var stamp := Image.create(8,8,false,Image.FORMAT_RGBA8)
	for y in 8:
		for x in 8:
			var point := Vector2(x+0.5,y+0.5)
			var distance := 32.0
			for bank: Vector2 in banks:
				var corner := bank*8
				distance = minf(distance,point.distance_to(point.clamp(corner,corner+Vector2(8,8))))
			stamp.set_pixel(x,y,Color(distance/32.0,0,0,1))
	return stamp
