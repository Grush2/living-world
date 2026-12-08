extends SceneTree

const TREES: Array[String] = ["oak", "birch", "maple", "pine", "spruce", "fir", "palm", "tropical", "kapok"]


func _initialize() -> void:
	var atlas := Image.create_empty(1024, 1024, false, Image.FORMAT_RGBA8)
	atlas.fill(Color(0.0, 0.0, 0.0, 0.0))
	for index in range(TREES.size()):
		var image: Image = Image.load_from_file("res://assets/nature/tree_%s_01.png" % TREES[index])
		if image == null or image.is_empty():
			quit(1)
			return
		@warning_ignore("integer_division")
		var origin := Vector2i(index % 3, index / 3) * 320 + Vector2i(32, 32)
		atlas.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), origin)
		print(TREES[index], " rect=", Rect2i(origin, image.get_size()), " base=", _trunk_base(image))
	quit(0 if atlas.save_png("res://assets/nature/trees_atlas.png") == OK else 1)


func _trunk_base(image: Image) -> Vector2:
	var bottom: int = -1
	var sum_x: float = 0.0
	var count: int = 0
	for y in range(image.get_height() - 3, 0, -1):
		for x in range(image.get_width()):
			if image.get_pixel(x, y).a >= 0.67:
				if bottom < 0:
					bottom = y
				sum_x += x + 0.5
				count += 1
		if bottom >= 0 and y <= bottom - 4:
			break
	return Vector2(sum_x / maxi(count, 1), bottom + 1)
