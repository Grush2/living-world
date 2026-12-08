extends SceneTree

const FILES: Array[String] = [
	"shrub_temperate_01", "shrub_tropical_01", "shrub_dry_01",
	"plant_berries_red_01", "plant_berries_blue_01", "plant_edible_herbs_01",
]
const RESOLUTIONS: Array[int] = [64, 128, 256]
# Preview dimensions in world pixels. These are comparison settings.
const WIDTHS: Array[float] = [40.0, 40.0, 40.0, 32.0, 32.0, 28.0]
const PANEL := Vector2i(128, 125)
var sprite_files: Array[String] = FILES
var sprite_widths: Array[float] = WIDTHS
var size_by_long_side: bool = false
var report_label: String = "Plant sprites"
var _failures: int
var _checks: int


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("Укажите папку с подкаталогами 64, 128 и 256.")
		quit(2)
		return
	var folder: String = args[0]
	var viewport := SubViewport.new()
	viewport.size = Vector2i(PANEL.x * sprite_files.size(), PANEL.y * RESOLUTIONS.size())
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var terrain := WorldRenderer.new()
	var world := WorldData.new(24, 12, 981518787)
	world.terrain.fill(WorldData.Terrain.PLAINS)
	world.biome.fill(WorldData.Biome.GRASSLAND)
	world.elevation.fill(0.5)
	for y in range(world.height):
		for x in range(world.width):
			if x >= 8 and x < 12:
				world.biome[y * world.width + x] = WorldData.Biome.STEPPE
	viewport.add_child(terrain)
	terrain.set_world(world)
	var sprites: Array[Sprite2D] = []
	for row in range(RESOLUTIONS.size()):
		var resolution: int = RESOLUTIONS[row]
		for column in range(sprite_files.size()):
			var name: String = sprite_files[column]
			var source: String = folder.path_join("%d/%s.png" % [resolution, name])
			var image: Image = Image.load_from_file(source)
			if image == null or image.is_empty():
				quit(1)
				return
			_check(_valid_sprite(image, resolution, name), "%s %d" % [name, resolution])
			image.fix_alpha_edges()
			image.generate_mipmaps()
			var sprite := Sprite2D.new()
			sprite.texture = ImageTexture.create_from_image(image)
			sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			viewport.add_child(sprite)
			sprites.append(sprite)
	for zoom: float in [0.6, 1.0, 2.0]:
		for index in range(sprites.size()):
			@warning_ignore("integer_division")
			var cell := Vector2i(index % sprite_files.size(), index / sprite_files.size())
			var sprite: Sprite2D = sprites[index]
			sprite.position = Vector2(cell * PANEL) + Vector2(PANEL) * 0.5
			var span: int = sprite.texture.get_width()
			if size_by_long_side:
				span = maxi(span, sprite.texture.get_height())
			sprite.scale = Vector2.ONE * sprite_widths[cell.x] * zoom / (span - 6.0)
		await process_frame
		await RenderingServer.frame_post_draw
		var frame: Image = viewport.get_texture().get_image()
		_check(frame.save_png(folder.path_join("comparison-%.1f.png" % zoom)) == OK, "Снимок ×%.1f" % zoom)
	print(report_label, ": ", _checks - _failures, "/", _checks, ", failures: ", _failures)
	quit(0 if _failures == 0 else 1)


func _valid_sprite(image: Image, resolution: int, name: String) -> bool:
	var opaque: int = 0
	var soft: int = 0
	var blue: int = 0
	var spill: int = 0
	var size: Vector2i = image.get_size()
	for y in range(size.y):
		for x in range(size.x):
			var pixel: Color = image.get_pixel(x, y)
			opaque += int(pixel.a >= 0.95)
			soft += int(pixel.a > 0.03 and pixel.a < 0.9)
			blue += int(pixel.a > 0.9 and pixel.b > pixel.r + 0.10 and pixel.b > pixel.g + 0.035)
			spill += int(pixel.a > 0.10 and minf(pixel.r, pixel.b) - pixel.g > 0.12)
	print(name, " ", resolution, " opaque=", opaque, " soft=", soft, " blue=", blue, " spill=", spill)
	return maxi(size.x, size.y) == resolution and image.get_pixel(0, 0).a == 0.0 		and opaque > 40 and soft > 20 and spill == 0 		and (name != "plant_berries_blue_01" or blue > resolution)


func _check(passed: bool, label: String) -> void:
	_checks += 1
	if not passed:
		_failures += 1
		push_error(label)
