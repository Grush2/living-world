extends SceneTree

const CELL := Vector2i(160, 192)
const TARGET := "res://assets/characters/survival/"
const INPUT := "res://art_sources/survival/"

func _initialize() -> void:
	for key: String in ["walk_m", "walk_m2", "walk_f", "walk_f2", "action", "action2"]:
		var moving := key.begins_with("walk")
		var grid := Vector2i(5, 4) if moving else Vector2i(6, 2)
		var src := Image.load_from_file(INPUT + key + ".png")
		var size := CELL * grid
		var atlas := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
		for y in grid.y:
			for x in grid.x:
				var pos := Vector2i(x, y)
				var tile := Vector2(src.get_size()) / Vector2(grid)
				var origin := Vector2i((tile * Vector2(pos)).round())
				var end := Vector2i((tile * Vector2(pos + Vector2i.ONE)).round())
				var frame := src.get_region(Rect2i(origin, end-origin))
				var factor := (180.0 / 310.0) if moving else (180.0 / 422.0)
				var top := frame.get_height()
				var left := frame.get_width()
				var right := 0
				var bottom := 0
				for v in frame.get_height():
					for u in frame.get_width():
						if frame.get_pixel(u,v).a > 0.6:
							top = mini(v,top)
							left = mini(u,left)
							bottom = maxi(v,bottom)
							right = maxi(u,right)
				if top >= bottom or right <= left:
					quit(1)
					return
				frame = frame.get_region(Rect2i(left,top,right-left+1,bottom-top+1).grow(1).intersection(Rect2i(Vector2i.ZERO,frame.get_size())))
				frame.resize(roundi(frame.get_width()*factor),roundi(frame.get_height()*factor),Image.INTERPOLATE_LANCZOS)
				var anchor := Vector2i(80 - floori(frame.get_width()*0.5), 186-frame.get_height())
				atlas.blit_rect(frame,Rect2i(Vector2i.ZERO,frame.get_size()),pos*CELL+anchor)
		if not _palettes(atlas, key):
			quit(1)
			return
		if atlas.save_png(TARGET + key + ".png") != OK:
			quit(1)
			return
	for key: String in ["man", "man2", "woman", "woman2"]:
		if not _palettes(Image.load_from_file("res://assets/characters/first_night/" + key + ".png"), key):
			quit(1)
			return
	quit(0)


# Two tint masks, packed side by side. Keep the original value gradients.
func _palettes(atlas: Image, key: String) -> bool:
	var w := atlas.get_width()
	var masks := Image.create(w * 2, atlas.get_height(), false, Image.FORMAT_RGBA8)
	for row in floori(atlas.get_height() / 192.0):
		for col in floori(w / 160.0):
			var top := 192
			for y in 192:
				for x in 160:
					var u := col*160+x
					var v := row*192+y
					var p := atlas.get_pixel(u, v)
					if p.a < 0.6:
						continue
					top = mini(top, y)
					var is_hair := y-top < 27 and p.r < 0.52 and p.b < 0.4 and p.g < 0.39
					var is_skin := p.r > 0.38 and p.r > p.g*1.12 and p.b > p.g*0.52 and p.g > p.b*1.05 and p.h < 0.092
					if not is_hair and not is_skin:
						continue
					var value := minf(1, p.v * (1.45 if is_hair else 1.0))
					masks.set_pixel(u + (w if is_hair else 0), v, Color(value, value, value, p.a))
	return masks.save_png(TARGET + key + "_mask.png") == OK
