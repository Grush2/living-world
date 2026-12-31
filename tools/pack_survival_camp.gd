extends "res://tools/pack_survival.gd"

# New source sheets use columns for directions / gestures, rows for appearances.
func _initialize() -> void:
	var camp := Image.load_from_file(INPUT + "hut.png")
	if camp == null:
		quit(1)
		return
	print(camp.get_size())
	var regions := {
		"shelter": Rect2i(0, 0, 628, 608),
		"coals": Rect2i(640, 175, 614, 414),
		"flame_a": Rect2i(60, 612, 534, 642),
		"flame_b": Rect2i(654, 612, 537, 642)
	}
	for key: String in regions:
		var part := camp.get_region(regions[key])
		part.resize(roundi(part.get_width()*0.5), roundi(part.get_height()*0.5), Image.INTERPOLATE_LANCZOS)
		if part.save_png(TARGET + key + ".png") != OK:
			quit(1)
			return
	for key: String in ["idle","build","stride_a","stride_b"]:
		if not _pack_sheet(key):
			quit(1)
			return
	quit(0)


func _pack_sheet(key: String) -> bool:
	var src := Image.load_from_file(INPUT + key + ".png")
	if src == null:
		return false
	var atlas := Image.create_empty(800, 768, false, Image.FORMAT_RGBA8)
	for y in 4:
		for x in 5:
			var tile := Vector2(src.get_size()) / Vector2(5, 4)
			var origin := Vector2i((tile * Vector2(x, y)).round())
			var end := Vector2i((tile * Vector2(x+1, y+1)).round())
			var frame := src.get_region(Rect2i(origin, end-origin))
			var bounds := Rect2i()
			for v in frame.get_height():
				for u in frame.get_width():
					if frame.get_pixel(u,v).a > 0.6:
						var point := Vector2i(u,v)
						bounds = bounds.merge(Rect2i(point, Vector2i.ONE)) if bounds.has_area() else Rect2i(point, Vector2i.ONE)
			if not bounds.has_area():
				return false
			frame = frame.get_region(bounds.grow(1).intersection(Rect2i(Vector2i.ZERO,frame.get_size())))
			var target := 180 if key != "build" else [174, 170, 185, 185, 177][x] as int
			var width := roundi(float(frame.get_width()) * target / frame.get_height())
			if width > 160:
				return false
			frame.resize(width, target, Image.INTERPOLATE_LANCZOS)
			var anchor := Vector2i(80 - floori(width*0.5), 186-target)
			atlas.blit_rect(frame,Rect2i(Vector2i.ZERO,frame.get_size()),Vector2i(x,y)*CELL+anchor)
	return _palettes(atlas, key) and atlas.save_png(TARGET + key + ".png") == OK
