extends RefCounted
## Optional CPU contact sheet for display-less QA. The stage supplies all
## camera positions, poses, effects, type, timing and draw order.
var frame := Image.create(768,432,false,Image.FORMAT_RGBA8)
var images := {}

func sprite(tex: Texture2D, rect: Rect2, tint := Color.WHITE) -> void:
	if not images.has(tex):
		var src := tex.get_image()
		if src.is_compressed(): src.decompress()
		src.convert(Image.FORMAT_RGBA8)
		images[tex] = src
	var img: Image = images[tex].duplicate()
	var size := Vector2i(rect.size.round())
	if size.x<=0 or size.y<=0: return
	img.resize(size.x,size.y,Image.INTERPOLATE_NEAREST)
	if tint!=Color.WHITE:
		for y in size.y:
			for x in size.x: img.set_pixel(x,y,img.get_pixel(x,y)*tint)
	frame.blend_rect(img,Rect2i(Vector2i.ZERO,size),Vector2i(rect.position))

func box(rect: Rect2, color: Color) -> void:
	var r := Rect2i(rect).intersection(Rect2i(0,0,768,432))
	if not r.has_area(): return
	if color.a==1:
		frame.fill_rect(r,color)
	else:
		var patch := Image.create(r.size.x,r.size.y,false,Image.FORMAT_RGBA8)
		patch.fill(color)
		frame.blend_rect(patch,Rect2i(Vector2i.ZERO,r.size),r.position)

func caption(text: String, y: int, color: Color) -> void:
	var font := UiTheme.get_pixel_font()
	var sheet := font.get_texture_image(0,Vector2i(8,0),0)
	var x := 384-font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,8).x
	for ch in text:
		var code := ch.unicode_at(0)
		var uv := font.get_glyph_uv_rect(0,Vector2i(8,0),code)
		var off := font.get_glyph_offset(0,Vector2i(8,0),code)
		for dy in 12:
			for dx in 8:
				if sheet.get_pixel(int(uv.position.x)+dx,int(uv.position.y)+dy).a>0.1:
					box(Rect2(x+2*(off.x+dx),y+2*(off.y+dy),2,2),color)
		x += 2*font.get_glyph_advance(0,8,code).x

func save(player, folder: String) -> Error:
	var sheet := Image.create(1536,864,false,Image.FORMAT_RGBA8)
	for i in 4:
		player.elapsed = player.film.duration * [0.16,0.39,0.62,0.86][i]
		player.paint(self)
		sheet.blit_rect(frame,Rect2i(0,0,768,432),Vector2i(i%2*768,i/2*432))
	return sheet.save_png(folder.path_join(player.id.replace(":","-")+".png"))
