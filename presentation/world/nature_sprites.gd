extends RefCounted

const OAK: Texture2D = preload("res://assets/nature/tree_oak_01.png")
const TreeCatalog = preload("res://presentation/world/tree_catalog.gd")
const CELL_SIZE := WorldRenderer.TILE_SIZE
const CHUNK_SIDE := 16
const WIDTH_CELLS: Array[float] = [1.5, 2.5, 3.5]
const PADDING := 3.0

var texture: Texture2D = OAK
var width_cells: float = WIDTH_CELLS[1]
var total: int = 0
var catalog: TreeCatalog
var styles: Dictionary[Vector2, int] = {}

var _resources: ResourceData
var _seed: int
var _chunks: Dictionary[Vector2i, PackedVector2Array] = {}
var _shadow: Texture2D


func setup(world: WorldData, resources: ResourceData) -> void:
	_resources = resources
	_seed = world.world_seed
	_chunks.clear()
	styles.clear()
	total = 0
	var tropical: Array[Vector3i] = []
	for y in range(world.height):
		for x in range(world.width):
			var biome: int = world.get_biome(x, y)
			if biome != WorldData.Biome.TEMPERATE_FOREST and (catalog == null or biome not in [
				WorldData.Biome.TAIGA, WorldData.Biome.TROPICAL_FOREST,
			]):
				continue
			var terrain: int = world.get_terrain(x, y)
			if terrain != WorldData.Terrain.PLAINS and terrain != WorldData.Terrain.HILLS:
				continue
			if resources.get_capacity(x, y, ResourceData.ResourceType.WOOD) <= 0.0:
				continue
			if posmod(hash(Vector3i(x, y, _seed)), 5) == 0:
				var cell := Vector2i(x, y)
				var roll: int = _appearance_hash(cell, 709227)
				if biome == WorldData.Biome.TROPICAL_FOREST:
					# Coastal candidates come first; a separate hash orders each group.
					var priority: int = (roll & 0x3fffffff) + (0 if _near_water(world, cell) else 0x40000000)
					tropical.append(Vector3i(priority, x, y))
				elif biome == WorldData.Biome.TAIGA:
					var pick: int = posmod(roll, 100)
					add_cell(cell, 3 if pick < 40 else (4 if pick < 80 else 5))
				else:
					var pick: int = posmod(roll, 100)
					add_cell(cell, 0 if pick < 40 else (1 if pick < 70 else 2))
	tropical.sort()
	var palms: int = roundi(tropical.size() * 0.15)
	for index in range(tropical.size()):
		var cell := Vector2i(tropical[index].y, tropical[index].z)
		var species: int = 6 if index < palms else (7 if posmod(_appearance_hash(cell, 26339), 85) < 50 else 8)
		add_cell(cell, species)


func _appearance_hash(cell: Vector2i, salt: int) -> int:
	return hash(Vector3i(cell.x, cell.y, _seed ^ salt))


func _near_water(world: WorldData, cell: Vector2i) -> bool:
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var x: int = cell.x + dx
			var y: int = cell.y + dy
			if world.is_inside(x, y) and world.is_water(x, y):
				return true
	return false


func add_cell(cell: Vector2i, species: int = 0) -> void:
	var chunk := Vector2i((Vector2(cell) / CHUNK_SIDE).floor())
	if not _chunks.has(chunk):
		_chunks[chunk] = PackedVector2Array()
	var offset: int = hash(Vector3i(cell.x, cell.y, _seed ^ 27943))
	var jitter := Vector2(posmod(offset, 13) - 6, posmod(offset >> 8, 13) - 6)
	var positions: PackedVector2Array = _chunks[chunk]
	var foot: Vector2 = (Vector2(cell) + Vector2(0.5, 0.5)) * CELL_SIZE + jitter
	positions.append(foot)
	if catalog != null:
		styles[foot] = TreeCatalog.style_id(species, _appearance_hash(cell, 481613))
	_chunks[chunk] = positions
	total += 1


func sprite_rect(foot: Vector2) -> Rect2:
	var image_size: Vector2 = texture.get_size()
	var factor: float = width_cells * CELL_SIZE / (image_size.x - 2.0 * PADDING)
	var base := Vector2(image_size.x * 0.5, image_size.y - PADDING)
	return Rect2(foot - base * factor, image_size * factor)


func visible_trees(view: Rect2) -> Array[Vector2]:
	var extent: Rect2 = catalog.extent if catalog != null else sprite_rect(Vector2.ZERO)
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
				if catalog != null and not view.has_point(position):
					var rect: Rect2 = catalog.rects[styles[position]]
					rect.position += position
					if not rect.intersects(view):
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


func draw_tree(canvas: CanvasItem, foot: Vector2) -> void:
	if catalog == null:
		canvas.draw_texture_rect(texture, sprite_rect(foot), false)
		return
	var style: int = styles[foot]
	var rect: Rect2 = catalog.rects[style]
	rect.position += foot
	if style % 2 == 1:
		rect.size.x = -rect.size.x
	canvas.draw_texture_rect_region(catalog.atlas, rect, TreeCatalog.REGIONS[TreeCatalog.species_for(style)], Color.WHITE, false, false)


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
		var rect: Rect2 = catalog.shadow_rects[styles[foot]] if catalog != null else Rect2(
			Vector2(size.x * 0.14, 0) - size * 0.5, size)
		rect.position += foot
		canvas.draw_texture_rect(_shadow, rect, false)
