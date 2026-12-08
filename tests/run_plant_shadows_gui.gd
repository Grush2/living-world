extends SceneTree

const Nature = CharacterRenderer.NatureSprites
const Catalog = Nature.TreeCatalog
const FIRST := Catalog.Plant.TEMPERATE_SHRUB
const SIZE := Vector2i(1152, 448)
var _checks: int
var _failures: int


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 1 or not DirAccess.dir_exists_absolute(args[0]):
		quit(2)
		return
	var catalog := Catalog.new(true)
	var atlas: Image = catalog.atlas.get_image()
	var original: Array[Rect2] = []
	original.assign(catalog.shadow_rects)
	var legacy_trees: bool = true
	for species in range(FIRST):
		for step in range(Catalog.STEPS):
			var normal: int = (species * Catalog.STEPS + step) * 2
			var width: float = Catalog.WIDTHS[species] * 32.0 * (0.85 + step * 0.01)
			var expected: Rect2 = _original_shadow(width)
			legacy_trees = legacy_trees and original[normal].is_equal_approx(expected) 				and original[normal + 1].is_equal_approx(expected)
	_check(legacy_trees, "Тени всех деревьев сохранены при каждом размере и отражении")

	for species in range(FIRST, Catalog.Plant.HERBS + 1):
		var index: int = species - FIRST
		var art: Vector4 = Catalog.PLANT_SHADOWS[index]
		var region: Rect2 = catalog.regions[species]
		var contact := Vector2(art.x, art.y)
		_check(atlas.get_pixelv(Vector2i(region.position + contact)).a >= 0.5,
			"Точка контакта расположена внутри силуэта %d" % species)
		var fits: bool = true
		var mirrors: bool = true
		for step: int in [0, 15, 30]:
			var normal: int = (species * Catalog.STEPS + step) * 2
			var sprite: Rect2 = catalog.rects[normal]
			var shade: Rect2 = original[normal]
			var factor: float = sprite.size.y / region.size.y
			var local_contact: Vector2 = sprite.position + contact * factor
			var offset: float = shade.size.x * Catalog.PLANT_SHADOW_CAST[index]
			fits = fits and shade.has_point(local_contact) and shade.position.y < 0.0 				and shade.get_center().y < 0.0 and shade.size.is_equal_approx(sprite.size * Vector2(art.z, art.w))
			mirrors = mirrors and is_equal_approx(shade.get_center().x - local_contact.x, offset) 				and is_equal_approx(original[normal + 1].get_center().x + shade.get_center().x, 2.0 * offset) 				and original[normal + 1].size.is_equal_approx(shade.size)
		_check(fits, "Тень покрывает основание и масштабируется вместе со спрайтом %d" % species)
		_check(mirrors, "Отражение сохраняет направление освещения %d" % species)

	var viewport := SubViewport.new()
	viewport.size = SIZE
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var terrain := WorldRenderer.new()
	var world := WorldData.new(18, 7, 981518787)
	world.terrain.fill(WorldData.Terrain.PLAINS)
	world.elevation.fill(0.5)
	for y in range(world.height):
		var biome: int = [WorldData.Biome.DESERT, WorldData.Biome.GRASSLAND,
			WorldData.Biome.TEMPERATE_FOREST][mini(y / 2, 2)]
		for x in range(world.width):
			world.biome[y * world.width + x] = biome
	viewport.add_child(terrain)
	terrain.set_world(world)
	terrain.scale = Vector2.ONE * 2.0
	var renderer := CharacterRenderer.new()
	terrain.add_child(renderer)
	renderer.setup(CharacterRegistry.new())
	var nature := Nature.new()
	nature.catalog = catalog
	nature.lod_enabled = true
	for row in range(3):
		for index in range(6):
			nature.add_cell(Vector2i(1 + index * 3, 1 + row * 2), FIRST + index)
	renderer.set_nature(nature)
	for foot: Vector2 in nature.styles:
		var species: int = Catalog.species_for(nature.styles[foot])
		@warning_ignore("integer_division")
		var row: int = int(foot.y / 32.0) / 2
		nature.styles[foot] = (species * Catalog.STEPS + 15) * 2 + (row % 2)
	for style in range(FIRST * Catalog.STEPS * 2, original.size()):
		var species: int = Catalog.species_for(style)
		var width: float = catalog.rects[style].size.x * (catalog.regions[species].size.x - 6.0) / catalog.regions[species].size.x
		catalog.shadow_rects[style] = _original_shadow(width)
	var before: Image = await _capture(viewport, renderer)
	catalog.shadow_rects = original
	var after: Image = await _capture(viewport, renderer)
	_check(before.get_data() != after.get_data() and nature.shadow_count == 18, "Новый профиль меняет кадр без дополнительных теней")
	var pair := Image.create_empty(SIZE.x, SIZE.y * 2, false, Image.FORMAT_RGBA8)
	pair.blit_rect(before, Rect2i(Vector2i.ZERO, SIZE), Vector2i.ZERO)
	pair.blit_rect(after, Rect2i(Vector2i.ZERO, SIZE), Vector2i(0, SIZE.y))
	_check(pair.save_png(args[0].path_join("shadows-before-after.png")) == OK, "Сравнение всех шести видов на трёх поверхностях")
	terrain.scale = Vector2.ONE * 0.55
	await _capture(viewport, renderer)
	_check(nature.shadow_count > 0 and nature._shadow_opacity > 0.0 and nature._shadow_opacity < 1.0,
		"На среднем масштабе LOD плавно ослабляет тени")
	terrain.scale = Vector2.ONE * 0.15
	await _capture(viewport, renderer)
	_check(nature.shadow_count == 0, "LOD отключает тени на общем обзоре")
	print("Plant shadows: ", _checks - _failures, "/", _checks, ", failures: ", _failures)
	quit(0 if _failures == 0 else 1)


func _capture(viewport: SubViewport, renderer: CharacterRenderer) -> Image:
	renderer.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image()


func _original_shadow(width: float) -> Rect2:
	var size := Vector2(0.67, 0.29) * width
	return Rect2(Vector2(size.x * 0.14, 0) - size * 0.5, size)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(label)
