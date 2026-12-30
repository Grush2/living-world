extends SceneTree

# Input sheets contain six side views per row. Keep relative crouch heights.
const CELL := Vector2i(160, 192)

func _initialize() -> void:
	for name in OS.get_cmdline_user_args():
		var src := Image.load_from_file("res://art_sources/first_night/" + name + ".png")
		var atlas := Image.create(960, 576, false, Image.FORMAT_RGBA8)
		var scale := 1.0
		for i in 18:
			var row := floori(i / 6.0)
			var col := i % 6
			var y1 := [0, 334, 662][row] as int
			var y2 := [334, 662, 1024][row] as int
			var bounds := Rect2i(256 * col, y1, 256, y2 - y1)
			if name == "woman2" and row == 2:
				if col == 2:
					bounds.size.x -= 24
				if col == 3:
					bounds.position.x -= 24
					bounds.size.x += 24
			var frame := src.get_region(bounds)
			var left := 256
			var right := 0
			var top := 400
			var bottom := 0
			for y in frame.get_height():
				for x in frame.get_width():
					if frame.get_pixel(x, y).a > 0.55:
						left = mini(left, x)
						right = maxi(right, x)
						top = mini(top, y)
						bottom = maxi(bottom, y)
			if left >= right or top >= bottom:
				quit(1)
				return
			print(name, " ", i, " bounds ", [left, top, right, bottom])
			frame = frame.get_region(Rect2i(left, top, right-left+1, bottom-top+1).grow(2).intersection(Rect2i(Vector2i.ZERO, frame.get_size())))
			if i == 0:
				scale = 180.0 / frame.get_height()
			frame.resize(roundi(frame.get_width()*scale), roundi(frame.get_height()*scale), Image.INTERPOLATE_LANCZOS)
			var pos := Vector2i(col, row) * CELL + Vector2i(80 - floori(frame.get_width()*0.5), 186 - frame.get_height())
			atlas.blit_rect(frame, Rect2i(Vector2i.ZERO, frame.get_size()), pos)
		if atlas.save_png("res://assets/characters/first_night/" + name + ".png") != OK:
			quit(1)
			return
	quit(0)
