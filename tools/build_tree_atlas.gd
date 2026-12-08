extends SceneTree

const TREES: Array[String] = ["oak", "birch", "maple", "pine", "spruce", "fir", "palm", "tropical", "kapok"]
const PLANTS: Array[String] = ["shrub_temperate_01", "shrub_tropical_01", "shrub_dry_01",
	"plant_berries_red_01", "plant_berries_blue_01", "plant_edible_herbs_01"]
const GROUND: Array[String] = ["branches_01", "branches_02", "stones_01", "stones_02", "boulder_01"]


func _initialize() -> void:
	var with_ground: bool = "ground" in OS.get_cmdline_user_args()
	var with_plants: bool = with_ground or "plants" in OS.get_cmdline_user_args()
	var height: int = 1344 if with_ground else (1280 if with_plants else 1024)
	var atlas := Image.create_empty(1024, height, false, Image.FORMAT_RGBA8)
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
	if with_plants:
		for index in range(PLANTS.size()):
			var image: Image = Image.load_from_file("res://assets/nature/%s.png" % PLANTS[index])
			if image == null or image.is_empty() or maxi(image.get_width(), image.get_height()) > 128:
				quit(1)
				return
			var origin := Vector2i(16 + index * 168, 1024)
			atlas.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), origin)
			print(PLANTS[index], " rect=", Rect2i(origin, image.get_size()))
	var filename: String = "nature_atlas" if with_plants else "trees_atlas"
	if with_ground:
		filename = "nature_ground_atlas"
		for index in range(GROUND.size()):
			var image: Image = Image.load_from_file("res://assets/nature/%s.png" % GROUND[index])
			if image == null or image.is_empty() or maxi(image.get_width(), image.get_height()) > 128:
				quit(1)
				return
			var origin := Vector2i(16 + index * 192, 1192)
			atlas.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), origin)
	quit(0 if atlas.save_png("res://assets/nature/%s.png" % filename) == OK else 1)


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
