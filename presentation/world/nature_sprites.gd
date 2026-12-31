extends RefCounted

const OAK: Texture2D = preload("res://assets/nature/tree_oak_01.png")
const TreeCatalog = preload("res://presentation/world/tree_catalog.gd")
const CELL_SIZE := WorldRenderer.TILE_SIZE
const CHUNK_SIDE := 16
const WIDTH_CELLS: Array[float] = [1.5, 2.5, 3.5]
const PADDING := 3.0
const DECOR_DENSITY_DIVISOR := 9
var harvested: Dictionary[Vector2i, int] = {}
enum Detail { CANOPY, SHRUB, SMALL }
const REFERENCE_WIDTHS: Array[float] = [CELL_SIZE * 2.5, CELL_SIZE * 1.25, CELL_SIZE]
const SHRUBS := {
	WorldData.Biome.GRASSLAND: TreeCatalog.Plant.TEMPERATE_SHRUB,
	WorldData.Biome.TEMPERATE_FOREST: TreeCatalog.Plant.TEMPERATE_SHRUB,
	WorldData.Biome.TAIGA: TreeCatalog.Plant.TEMPERATE_SHRUB,
	WorldData.Biome.TROPICAL_FOREST: TreeCatalog.Plant.TROPICAL_SHRUB,
	WorldData.Biome.STEPPE: TreeCatalog.Plant.DRY_SHRUB,
	WorldData.Biome.SAVANNA: TreeCatalog.Plant.DRY_SHRUB,
	WorldData.Biome.DESERT: TreeCatalog.Plant.DRY_SHRUB,
}

var texture: Texture2D = OAK
var width_cells: float = WIDTH_CELLS[1]
var total: int = 0
var catalog: TreeCatalog
var styles: Dictionary[Vector2, int] = {}
var preview_tree_percent: int = 100
var profile_enabled: bool = false
var profile: Dictionary[String, float] = {}
var lod_enabled: bool = false
var detail_level: int = 0
var processed_count: int = 0
var shadow_count: int = 0
var reveal_actors := true
var _actor_chunks: Dictionary[Vector2i, Array] = {}

var _resources: ResourceData
var _seed: int
var _chunks: Dictionary[Vector2i, PackedVector2Array] = {}
var _detail_chunks: Array[Dictionary] = [{}, {}, {}]
var _stock_indices: Dictionary[Vector2, int] = {}
var _detail_opacity: PackedFloat32Array = PackedFloat32Array([1.0, 1.0, 1.0])
var _shadow_opacity: float = 1.0
var _shadow: Texture2D


static func daylight(hour: float) -> Color:
	# Только карта и её дочерние объекты. Интерфейс остаётся читаемым.
	const MOON := Color("#364774")
	const DAWN := Color("#ffcfaa")
	const DUSK := Color("#ffb079")
	if hour >= 21.0 or hour <= 4.5:
		return MOON
	if hour < 6.0:
		return MOON.lerp(DAWN, smoothstep(4.5, 6.0, hour))
	if hour < 12.0:
		return DAWN.lerp(Color.WHITE, smoothstep(6.0, 8.0, hour))
	if hour < 19.0:
		return Color.WHITE.lerp(DUSK, smoothstep(17.0, 19.0, hour))
	return DUSK.lerp(MOON, smoothstep(19.0, 21.0, hour))


func setup(world: WorldData, resources: ResourceData) -> void:
	_resources = resources
	_seed = world.world_seed
	_chunks.clear()
	for chunks: Dictionary in _detail_chunks:
		chunks.clear()
	_stock_indices.clear()
	styles.clear()
	total = 0
	var tropical: Array[Vector3i] = []
	for y in range(world.height):
		for x in range(world.width):
			var terrain: int = world.get_terrain(x, y)
			if world.is_water(x, y):
				continue
			var biome: int = world.get_biome(x, y)
			var cell := Vector2i(x, y)
			if catalog != null and catalog.has_plants:
				_add_plant(cell, biome, resources, terrain)
			if ResourceGenerator.has_tree(world, cell) and (catalog != null or biome == WorldData.Biome.TEMPERATE_FOREST):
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
	if catalog != null and catalog.has_ground:
		_add_ground_objects(world, resources)


func _add_ground_objects(world: WorldData, resources: ResourceData) -> void:
	for y in range(world.height):
		for x in range(world.width):
			if world.is_water(x, y):
				continue
			var cell := Vector2i(x, y)
			var wood := resources.get_capacity(x, y, ResourceData.ResourceType.WOOD)
			var stone := resources.get_capacity(x, y, ResourceData.ResourceType.STONE)
			# Старые сохранения допускают несколько независимых запасов на одной клетке.
			if wood > 0.0:
				add_cell(cell, TreeCatalog.Ground.LARGE_BRANCH if wood >= 3 else TreeCatalog.Ground.BRANCHES)
			if stone > 0.0:
				add_cell(cell, TreeCatalog.Ground.LARGE_STONES if stone >= 2 else TreeCatalog.Ground.STONES)
			if wood > 0 or stone > 0 or resources.get_capacity(x, y, ResourceData.ResourceType.WILD_FOOD) > 0.0:
				continue
			if world.get_terrain(x, y) in [WorldData.Terrain.PLAINS, WorldData.Terrain.HILLS] and world.get_biome(x, y) in [
				WorldData.Biome.TEMPERATE_FOREST, WorldData.Biome.TAIGA, WorldData.Biome.TROPICAL_FOREST,
				WorldData.Biome.GRASSLAND] and not ResourceGenerator.has_tree(world, cell) and posmod(
				_appearance_hash(cell, 126673), DECOR_DENSITY_DIVISOR) != 0 and posmod(_appearance_hash(cell, 90139), 135) == 0:
				add_cell(cell, TreeCatalog.Ground.BOULDER)


func _add_plant(cell: Vector2i, biome: int, resources: ResourceData, terrain: int) -> void:
	var food: float = resources.get_capacity(cell.x, cell.y, ResourceData.ResourceType.WILD_FOOD)
	if food > 0.0:
		var species: int = TreeCatalog.Plant.HERBS
		var roll: int = posmod(_appearance_hash(cell, 837941), 10)
		match biome:
			WorldData.Biome.TEMPERATE_FOREST:
				species = TreeCatalog.Plant.RED_BERRIES if roll < 5 else (
					TreeCatalog.Plant.BLUE_BERRIES if roll < 8 else TreeCatalog.Plant.HERBS)
			WorldData.Biome.TAIGA:
				species = TreeCatalog.Plant.BLUE_BERRIES if roll < 7 else TreeCatalog.Plant.HERBS
			WorldData.Biome.TROPICAL_FOREST, WorldData.Biome.GRASSLAND:
				species = TreeCatalog.Plant.RED_BERRIES if roll < 3 else TreeCatalog.Plant.HERBS
		add_cell(cell, species)
	elif SHRUBS.has(biome) and terrain in [WorldData.Terrain.PLAINS, WorldData.Terrain.HILLS] and (
			resources.get_capacity(cell.x, cell.y, ResourceData.ResourceType.WOOD) == 0.0 and
			resources.get_capacity(cell.x, cell.y, ResourceData.ResourceType.STONE) == 0.0 and
			posmod(_appearance_hash(cell, 126673), DECOR_DENSITY_DIVISOR) == 0):
		add_cell(cell, SHRUBS[biome])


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
	if preview_tree_percent < 100 and species < TreeCatalog.Plant.TEMPERATE_SHRUB:
		if posmod(_appearance_hash(cell, 501937), 100) >= preview_tree_percent:
			return
	var chunk := Vector2i((Vector2(cell) / CHUNK_SIDE).floor())
	if not _chunks.has(chunk):
		_chunks[chunk] = PackedVector2Array()
	var offset: int = hash(Vector3i(cell.x, cell.y, _seed ^ 27943))
	var jitter := Vector2(posmod(offset, 13) - 6, posmod(offset >> 8, 13) - 6)
	if species >= TreeCatalog.Plant.TEMPERATE_SHRUB:
		var plant_offset: int = _appearance_hash(cell, 66133)
		jitter = Vector2((9 + posmod(plant_offset >> 1, 4)) * (1 if plant_offset & 1 else -1),
			posmod(plant_offset >> 6, 21) - 10)
	if species in [TreeCatalog.Ground.BRANCHES, TreeCatalog.Ground.LARGE_BRANCH]:
		jitter = Vector2(-4, 10)
	if species in [TreeCatalog.Ground.STONES, TreeCatalog.Ground.LARGE_STONES]:
		jitter = Vector2(6, 9)
	var positions: PackedVector2Array = _chunks[chunk]
	var foot: Vector2 = (Vector2(cell) + Vector2(0.5, 0.5)) * CELL_SIZE + jitter
	positions.append(foot)
	if catalog != null:
		styles[foot] = TreeCatalog.style_id(species, _appearance_hash(cell, 481613))
	_chunks[chunk] = positions
	if catalog != null and catalog.has_plants:
		var detail: int = _detail_for(species)
		var chunks: Dictionary = _detail_chunks[detail]
		var bucket: PackedVector2Array = chunks.get(chunk, PackedVector2Array())
		bucket.append(foot)
		chunks[chunk] = bucket
		var kind: int = _resource_kind(species)
		if _resources != null and kind >= 0:
			_stock_indices[foot] = _resources.get_resource_index(cell.x, cell.y, kind)
	total += 1


func sprite_rect(foot: Vector2) -> Rect2:
	var image_size: Vector2 = texture.get_size()
	var factor: float = width_cells * CELL_SIZE / (image_size.x - 2.0 * PADDING)
	var base := Vector2(image_size.x * 0.5, image_size.y - PADDING)
	return Rect2(foot - base * factor, image_size * factor)


static func _detail_for(species: int) -> int:
	if species < TreeCatalog.Plant.TEMPERATE_SHRUB:
		return Detail.CANOPY
	return Detail.SMALL if species >= TreeCatalog.Plant.RED_BERRIES and species != TreeCatalog.Ground.BOULDER else Detail.SHRUB


static func _resource_kind(species: int) -> int:
	if species in [TreeCatalog.Ground.BRANCHES, TreeCatalog.Ground.LARGE_BRANCH]:
		return ResourceData.ResourceType.WOOD
	if species in [TreeCatalog.Ground.STONES, TreeCatalog.Ground.LARGE_STONES]:
		return ResourceData.ResourceType.STONE
	if species >= TreeCatalog.Plant.RED_BERRIES and species <= TreeCatalog.Plant.HERBS:
		return ResourceData.ResourceType.WILD_FOOD
	return -1


func _update_lod(zoom: float) -> void:
	_detail_opacity[Detail.SHRUB] = smoothstep(8.8, 16.0, REFERENCE_WIDTHS[Detail.SHRUB] * zoom)
	_detail_opacity[Detail.SMALL] = smoothstep(14.0, 23.0, REFERENCE_WIDTHS[Detail.SMALL] * zoom)
	_shadow_opacity = smoothstep(12.0, 24.0, CELL_SIZE * zoom)
	detail_level = 2 if _detail_opacity[Detail.SHRUB] == 0.0 else (0 if _shadow_opacity == 1.0 else 1)


func visible_trees(view: Rect2, zoom: float = 2.0) -> Array[Vector2]:
	var extent: Rect2 = catalog.extent if catalog != null else sprite_rect(Vector2.ZERO)
	var candidates := Rect2(view.position - extent.end, view.size + extent.size)
	var chunk_size: int = CELL_SIZE * CHUNK_SIDE
	var start := Vector2i((candidates.position / chunk_size).floor())
	var end := Vector2i((candidates.end / chunk_size).floor())
	var trees: Array[Vector2] = []
	processed_count = 0
	if lod_enabled:
		_update_lod(zoom)
	else:
		detail_level = 0
		_detail_opacity.fill(1.0)
		_shadow_opacity = 1.0
	var source_chunks: Array[Dictionary] = [_chunks]
	if lod_enabled:
		source_chunks.clear()
		for detail in range(_detail_chunks.size()):
			if _detail_opacity[detail] > 0.0:
				source_chunks.append(_detail_chunks[detail])
	var sampled: int = 0
	var cull_usec: int = 0
	var stock_usec: int = 0
	var prepare_usec: int = 0
	var probes: int = 0
	for chunks: Dictionary in source_chunks:
		for y in range(start.y, end.y + 1):
			for x in range(start.x, end.x + 1):
				var positions: PackedVector2Array = chunks.get(Vector2i(x, y), PackedVector2Array())
				processed_count += positions.size()
				for position: Vector2 in positions:
					if not profile_enabled:
						if not candidates.has_point(position):
							continue
						if catalog != null and not view.has_point(position):
							var rect: Rect2 = catalog.cull_rects[styles[position]]
							rect.position += position
							if not rect.intersects(view):
								continue
						if _has_stock(position):
							trees.append(Vector2(position.y, position.x))
						continue
					var start_usec: int = 0
					if (probes & 15) == 0:
						start_usec = Time.get_ticks_usec()
						sampled += 1
					probes += 1
					var in_view: bool = _intersects_view(position, view, candidates)
					if start_usec != 0:
						cull_usec += Time.get_ticks_usec() - start_usec
					if not in_view:
						continue
					var stock_start: int = Time.get_ticks_usec() if start_usec != 0 else 0
					var available: bool = _has_stock(position)
					if stock_start != 0:
						stock_usec += Time.get_ticks_usec() - stock_start
					if available:
						var prepare_start: int = Time.get_ticks_usec() if start_usec != 0 else 0
						trees.append(Vector2(position.y, position.x))
						if prepare_start != 0:
							prepare_usec += Time.get_ticks_usec() - prepare_start
	var sort_start: int = Time.get_ticks_usec() if profile_enabled else 0
	trees.sort()
	var unpack_start: int = Time.get_ticks_usec() if profile_enabled else 0
	for index in range(trees.size()):
		var sorted: Vector2 = trees[index]
		trees[index] = Vector2(sorted.y, sorted.x)
	if profile_enabled:
		profile["cull_ms"] = float(cull_usec * probes) / maxi(1, sampled) / 1000.0
		profile["stock_ms"] = float(stock_usec * 16) / 1000.0
		profile["prepare_ms"] = float(prepare_usec * 16 + Time.get_ticks_usec() - unpack_start) / 1000.0
		profile["sort_ms"] = float(unpack_start - sort_start) / 1000.0
	return trees


func _intersects_view(position: Vector2, view: Rect2, candidates: Rect2) -> bool:
	if not candidates.has_point(position):
		return false
	if catalog == null or view.has_point(position):
		return true
	var rect: Rect2 = catalog.cull_rects[styles[position]]
	rect.position += position
	return rect.intersects(view)


func _has_stock(position: Vector2) -> bool:
	if _resources == null:
		return true
	if lod_enabled:
		var index: int = _stock_indices.get(position, -1)
		return index < 0 or _resources.amounts[index] > 0.0
	var kind: int = ResourceData.ResourceType.WOOD
	if catalog != null:
		kind = _resource_kind(TreeCatalog.species_for(styles[position]))
		if kind < 0:
			return true
	var cell := Vector2i((position / CELL_SIZE).floor())
	return _resources.get_amount(cell.x, cell.y, kind) > 0.0


func clear_actor_positions() -> void:
	_actor_chunks.clear()


func mark_actor(foot: Vector2, height: float) -> void:
	# Индексируем только видимых персонажей в блоках возможного перекрытия.
	var extent := catalog.extent if catalog != null else sprite_rect(Vector2.ZERO)
	var minimum := Vector2i(((foot - extent.end) / (CHUNK_SIDE * CELL_SIZE)).floor())
	var maximum := Vector2i(((foot - extent.position) / (CHUNK_SIDE * CELL_SIZE)).floor())
	for y in range(minimum.y, maximum.y + 1):
		for x in range(minimum.x, maximum.x + 1):
			var chunk := Vector2i(x, y)
			if not _actor_chunks.has(chunk):
				_actor_chunks[chunk] = []
			_actor_chunks[chunk].append(Vector3(foot.x, foot.y, height))


func canopy_opacity(foot: Vector2, rect: Rect2) -> float:
	if not reveal_actors or _actor_chunks.is_empty():
		return 1.0
	var chunk := Vector2i((foot / (CHUNK_SIDE * CELL_SIZE)).floor())
	if not _actor_chunks.has(chunk):
		return 1.0
	for actor: Vector3 in _actor_chunks[chunk]:
		if actor.y >= foot.y:
			continue
		var center := Vector2(actor.x, actor.y - actor.z * 0.45)
		var delta := (center - rect.get_center()) / rect.size
		if delta.length_squared() <= 0.25 or rect.has_point(Vector2(actor.x, actor.y - actor.z * 0.15)):
			return 0.14
	return 1.0


func draw_tree(canvas: CanvasItem, foot: Vector2) -> void:
	if catalog == null:
		var bounds := sprite_rect(foot)
		canvas.draw_texture_rect(texture, bounds, false, Color(1, 1, 1, canopy_opacity(foot, bounds)))
		return
	var style: int = styles[foot]
	var species: int = TreeCatalog.species_for(style)
	var rect: Rect2 = catalog.rects[style]
	rect.position += foot
	var opacity: float = _detail_opacity[_detail_for(species)] if lod_enabled else 1.0
	if species < TreeCatalog.Plant.TEMPERATE_SHRUB:
		opacity *= canopy_opacity(foot, rect)
		if _detail_opacity[Detail.SMALL] > 0.0 and catalog.has_ground:
			var cell := Vector2i((foot / CELL_SIZE).floor())
			for i in range(2 - harvested.get(cell, 0)):
				var log_pos := foot + Vector2(-6, 3 + i * 2)
				var end := log_pos + Vector2(8, -1.5)
				var alpha := _detail_opacity[Detail.SMALL]
				canvas.draw_line(log_pos, end, Color(0.27, 0.14, 0.07, alpha), 2.4, true)
				canvas.draw_line(log_pos, end, Color(0.85, 0.58, 0.31, alpha), 1.1, true)
				canvas.draw_circle(log_pos, 1.0, Color(1.0, 0.83, 0.57, alpha))
	elif _stock_indices.has(foot):
		# Незрелый прирост остаётся доступен дробно по правилам WORLD-005.
		var index: int = _stock_indices[foot]
		var available := _resources.amounts[index]
		if available < 1.0:
			var factor := lerpf(0.28, 1.0, sqrt(available))
			rect.position = foot + (rect.position - foot) * factor
			rect.size *= factor
			opacity *= factor
	if style % 2 == 1:
		rect.size.x = -rect.size.x
	canvas.draw_texture_rect_region(catalog.atlas, rect, catalog.regions[species], Color(1, 1, 1, opacity), false, false)


func draw_shadows(canvas: CanvasItem, trees: Array[Vector2]) -> void:
	shadow_count = 0
	if _shadow_opacity <= 0.0:
		return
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
		var opacity: float = _shadow_opacity
		var style: int = styles.get(foot, 0)
		if lod_enabled:
			opacity *= _detail_opacity[_detail_for(TreeCatalog.species_for(style))]
		if catalog != null and style >= TreeCatalog.Ground.BRANCHES * TreeCatalog.STEPS * 2:
			for contact: Rect2 in catalog.ground_shadows[style]:
				contact.position += foot
				canvas.draw_texture_rect(_shadow, contact, false, Color(1, 1, 1, opacity))
				shadow_count += 1
			continue
		var rect: Rect2 = catalog.shadow_rects[style] if catalog != null else Rect2(
			Vector2(size.x * 0.14, 0) - size * 0.5, size)
		rect.position += foot
		canvas.draw_texture_rect(_shadow, rect, false, Color(1, 1, 1, opacity))
		shadow_count += 1
