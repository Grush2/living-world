extends RefCounted

const ATLAS_PATH := "res://assets/nature/trees_atlas.png"
const GROUND_ATLAS_PATH := "res://assets/nature/nature_ground_atlas.png"
const NATURE_ATLAS_PATH := "res://assets/nature/nature_atlas.png"
enum Plant { TEMPERATE_SHRUB = 9, TROPICAL_SHRUB, DRY_SHRUB, RED_BERRIES, BLUE_BERRIES, HERBS }
enum Ground { BRANCHES = 15, LARGE_BRANCH, STONES, LARGE_STONES, BOULDER }
const WIDTHS: Array[float] = [2.5, 1.8, 2.3, 1.8, 1.7, 1.7, 2.0, 2.5, 3.0]
const NAMES: Array[String] = ["oak", "birch", "maple", "pine", "spruce", "fir", "palm", "tropical", "kapok"]
const REGIONS: Array[Rect2] = [
	Rect2(32, 32, 256, 255), Rect2(352, 32, 218, 256), Rect2(672, 32, 256, 255),
	Rect2(32, 352, 178, 256), Rect2(352, 352, 161, 256), Rect2(672, 352, 151, 256),
	Rect2(32, 672, 251, 256), Rect2(352, 672, 251, 256), Rect2(672, 672, 256, 245),
]
const ANCHORS: Array[Vector2] = [
	Vector2(127.72, 252), Vector2(109.88, 253), Vector2(127.48, 252),
	Vector2(90.17, 253), Vector2(79.92, 252), Vector2(75.45, 253),
	Vector2(124.33, 253), Vector2(123.52, 252), Vector2(124.23, 242),
]
const STEPS := 31
const PLANT_REGIONS: Array[Rect2] = [
	Rect2(16, 1024, 120, 128), Rect2(184, 1024, 128, 128), Rect2(352, 1024, 121, 128),
	Rect2(520, 1024, 64, 64), Rect2(688, 1024, 127, 128), Rect2(856, 1024, 63, 64),
]
const PLANT_WIDTHS: Array[float] = [1.25, 1.25, 1.25, 1.0, 1.0, 0.875]
# Contact point in source pixels, then ellipse width and depth as sprite proportions.
const PLANT_SHADOWS: Array[Vector4] = [
	Vector4(61, 99, 0.70, 0.33), Vector4(64, 101, 0.77, 0.34), Vector4(60, 89, 0.59, 0.29),
	Vector4(32, 45, 0.68, 0.34), Vector4(64, 98, 0.76, 0.34), Vector4(31, 35, 0.74, 0.48),
]
const PLANT_SHADOW_CAST: Array[float] = [0.09, 0.095, 0.075, 0.065, 0.06, 0.025]
const GROUND_REGIONS: Array[Rect2] = [
	Rect2(16, 1192, 55, 64), Rect2(208, 1192, 64, 34), Rect2(400, 1192, 59, 64),
	Rect2(592, 1192, 64, 61), Rect2(784, 1192, 128, 116),
]
const GROUND_SIZES: Array[float] = [0.65, 0.85, 0.65, 0.85, 1.25]
const WORLD_PROPORTIONS: Array[float] = [
	1.60, 1.50, 1.60, 1.70, 1.70, 1.70, 1.40, 1.60, 1.60,
	0.85, 0.85, 0.85, 0.70, 0.70, 0.65, 0.75, 0.75, 0.80, 0.80, 1.0,
]
# Centers and ellipse sizes in fractions of the source sprite rectangle.
const GROUND_SHADOWS: Array = [
	[Vector4(0.31, 0.43, 0.30, 0.10), Vector4(0.61, 0.57, 0.32, 0.10), Vector4(0.46, 0.77, 0.25, 0.10)],
	[Vector4(0.51, 0.58, 0.65, 0.24)],
	[Vector4(0.20, 0.44, 0.17, 0.11), Vector4(0.62, 0.50, 0.17, 0.11), Vector4(0.73, 0.72, 0.17, 0.11)],
	[Vector4(0.28, 0.61, 0.30, 0.19), Vector4(0.59, 0.81, 0.31, 0.18), Vector4(0.78, 0.60, 0.27, 0.16)],
	[Vector4(0.56, 0.82, 0.72, 0.35)],
]

var atlas: Texture2D
var regions: Array[Rect2] = []
var has_plants: bool
var has_ground: bool
var ground_shadows: Dictionary[int, Array] = {}
var rects: Array[Rect2] = []
var shadow_rects: Array[Rect2] = []
var cull_rects: Array[Rect2] = []
var extent: Rect2


func _init(with_plants: bool = false, with_ground: bool = false, revised_proportions: bool = false) -> void:
	has_plants = with_plants
	has_ground = with_ground
	atlas = load(GROUND_ATLAS_PATH if with_ground else (
		NATURE_ATLAS_PATH if with_plants else ATLAS_PATH))
	regions.assign(REGIONS)
	if with_plants:
		regions.append_array(PLANT_REGIONS)
	if with_ground:
		regions.append_array(GROUND_REGIONS)
	for species in range(regions.size()):
		var region: Rect2 = regions[species]
		var is_plant: bool = species >= Plant.TEMPERATE_SHRUB
		var is_ground: bool = species >= Ground.BRANCHES
		var width_cells: float
		if is_ground:
			width_cells = GROUND_SIZES[species - Ground.BRANCHES]
		else:
			width_cells = PLANT_WIDTHS[species - Plant.TEMPERATE_SHRUB] if is_plant else WIDTHS[species]
		if revised_proportions:
			width_cells *= WORLD_PROPORTIONS[species]
		var anchor: Vector2 = Vector2(region.size.x * 0.5, region.size.y - 3.0) if is_plant else ANCHORS[species]
		for step in range(STEPS):
			var width: float = width_cells * WorldRenderer.TILE_SIZE * (0.85 + step * 0.01)
			var source_span: float = maxf(region.size.x, region.size.y) if is_ground else region.size.x
			var factor: float = width / (source_span - 6.0)
			var size: Vector2 = region.size * factor
			for mirrored: bool in [false, true]:
				var base: Vector2 = anchor * factor
				if mirrored:
					base.x = size.x - base.x
				var rect := Rect2(-base, size)
				rects.append(rect)
				var bounds: Rect2 = rect
				if is_ground:
					var contacts: Array[Rect2] = []
					for profile: Vector4 in GROUND_SHADOWS[species - Ground.BRANCHES]:
						var ellipse: Vector2 = size * Vector2(profile.z, profile.w)
						var x: float = 1.0 - profile.x if mirrored else profile.x
						var center: Vector2 = rect.position + size * Vector2(x, profile.y) + Vector2.RIGHT * ellipse.x * 0.08
						var contact := Rect2(center - ellipse * 0.5, ellipse)
						contacts.append(contact)
						if revised_proportions:
							bounds = bounds.merge(contact)
					ground_shadows[rects.size() - 1] = contacts
					shadow_rects.append(Rect2())
				elif is_plant:
					shadow_rects.append(_plant_shadow(species - Plant.TEMPERATE_SHRUB, rect, factor, mirrored))
				else:
					var shadow := Vector2(0.67, 0.29) * width
					shadow_rects.append(Rect2(Vector2(shadow.x * 0.14, 0) - shadow * 0.5, shadow))
				if revised_proportions and not is_ground:
					bounds = bounds.merge(shadow_rects[-1])
				cull_rects.append(bounds)
				extent = extent.merge(bounds)


func _plant_shadow(index: int, sprite: Rect2, factor: float, mirrored: bool) -> Rect2:
	var profile: Vector4 = PLANT_SHADOWS[index]
	var contact := Vector2(profile.x, profile.y) * factor
	if mirrored:
		contact.x = sprite.size.x - contact.x
	var shadow_size: Vector2 = sprite.size * Vector2(profile.z, profile.w)
	# Flip the plant footprint with the sprite. Light always comes from the same world direction.
	var center: Vector2 = sprite.position + contact + Vector2.RIGHT * shadow_size.x * PLANT_SHADOW_CAST[index]
	return Rect2(center - shadow_size * 0.5, shadow_size)


static func style_id(species: int, variation_hash: int) -> int:
	return (species * STEPS + posmod(variation_hash >> 1, STEPS)) * 2 + posmod(variation_hash, 2)


static func species_for(style: int) -> int:
	@warning_ignore("integer_division")
	return style / (STEPS * 2)
