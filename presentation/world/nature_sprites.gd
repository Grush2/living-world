extends RefCounted

const OAK: Texture2D = preload("res://assets/nature/tree_oak_01.png")
const CELL_SIZE := WorldRenderer.TILE_SIZE
const CHUNK_SIDE := 16
const WIDTH_CELLS: Array[float] = [1.5, 2.5, 3.5]
const PADDING := 3.0

var texture: Texture2D = OAK
var width_cells: float = WIDTH_CELLS[1]
var total: int = 0

var _resources: ResourceData
var _seed: int
var _chunks: Dictionary[Vector2i, PackedVector2Array] = {}
var _shadow: Texture2D


func setup(world: WorldData, resources: ResourceData) -> void:
	_resources = resources
	_seed = world.world_seed
	_chunks.clear()
	total = 0
	for y in range(world.height):
		for x in range(world.width):
			if world.get_biome(x, y) != WorldData.Biome.TEMPERATE_FOREST:
				continue
			var terrain: int = world.get_terrain(x, y)
			if terrain != WorldData.Terrain.PLAINS and terrain != WorldData.Terrain.HILLS:
				continue
			if resources.get_capacity(x, y, ResourceData.ResourceType.WOOD) <= 0.0:
				continue
			if posmod(hash(Vector3i(x, y, _seed)), 5) == 0:
				add_cell(Vector2i(x, y))


func add_cell(cell: Vector2i) -> void:
	var chunk := Vector2i((Vector2(cell) / CHUNK_SIDE).floor())
	if not _chunks.has(chunk):
		_chunks[chunk] = PackedVector2Array()
	var offset: int = hash(Vector3i(cell.x, cell.y, _seed ^ 27943))
	var jitter := Vector2(posmod(offset, 13) - 6, posmod(offset >> 8, 13) - 6)
	var positions: PackedVector2Array = _chunks[chunk]
	positions.append((Vector2(cell) + Vector2(0.5, 0.5)) * CELL_SIZE + jitter)
	_chunks[chunk] = positions
	total += 1


func sprite_rect(foot: Vector2) -> Rect2:
	var image_size: Vector2 = texture.get_size()
	var factor: float = width_cells * CELL_SIZE / (image_size.x - 2.0 * PADDING)
	var base := Vector2(image_size.x * 0.5, image_size.y - PADDING)
	return Rect2(foot - base * factor, image_size * factor)


func visible_trees(view: Rect2) -> Array[Vector2]:
	var extent: Rect2 = sprite_rect(Vector2.ZERO)
	var candidates := Rect2(view.position - extent.end, view.size + extent.size)
	var chunk_size: int = CELL_SIZE * CHUNK_SIDE
	var start := Vector2i((candidates.position / chunk_size).floor())
	var end := Vector2i((candidates.end / chunk_size).floor())
	var trees: Array[Vector2] = []
	for y in range(start.y, end.y + 1):
		for x in range(start.x, end.x + 1):
			var chunk := Vector2i(x, y)
			if not _chunks.has(chunk):
				continue
			for position: Vector2 in _chunks[chunk]:
				if not candidates.has_point(position):
					continue
				var cell := Vector2i((position / CELL_SIZE).floor())
				if _resources == null or _resources.get_amount(cell.x, cell.y, ResourceData.ResourceType.WOOD) > 0.0:
					# Vector2 сортируется движком по X, затем по Y.
					trees.append(Vector2(position.y, position.x))
	trees.sort()
	for index in range(trees.size()):
		var sorted: Vector2 = trees[index]
		trees[index] = Vector2(sorted.y, sorted.x)
	return trees


func draw_shadows(canvas: CanvasItem, trees: Array[Vector2]) -> void:
	if _shadow == null:
		var image := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
		for y in range(32):
			for x in range(32):
				var distance: float = Vector2(x - 15.5, y - 15.5).length() / 15.5
				image.set_pixel(x, y, Color(0.05, 0.06, 0.035, 0.37 * (1.0 - smoothstep(0.18, 1.0, distance))))
		image.generate_mipmaps()
		_shadow = ImageTexture.create_from_image(image)
	var size := Vector2(0.67, 0.29) * width_cells * CELL_SIZE
	for foot: Vector2 in trees:
		canvas.draw_texture_rect(_shadow, Rect2(foot + Vector2(size.x * 0.14, 0) - size * 0.5, size), false)
