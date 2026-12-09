extends Sprite2D
static var masks: Dictionary = {}
# Static shoreline distance, animated in world space; built once per map entry.
func configure(rows: Array, width: int, height: int) -> void:
	var key := hash(rows)
	if not masks.has(key):
		var mask := Image.create(width * 8, height * 8, false, Image.FORMAT_RGBA8)
		for y in range(height):
			for x in range(width):
				if str(rows[y]).substr(x, 1) != "~": continue
				for py in range(8):
					for px in range(8):
						var distance := 32.0
						var point := Vector2(x * 8 + px + 0.5, y * 8 + py + 0.5)
						for dy in range(-4, 5):
							for dx in range(-4, 5):
								var nx := x + dx
								var ny := y + dy
								if nx < 0 or ny < 0 or nx >= width or ny >= height: continue
								if str(rows[ny]).substr(nx, 1) == "~": continue
								var near := point.clamp(Vector2(nx * 8, ny * 8), Vector2((nx + 1) * 8, (ny + 1) * 8))
								distance = minf(distance, point.distance_to(near))
						mask.set_pixel(x * 8 + px, y * 8 + py, Color(distance / 32.0, 0, 0, 1))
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
