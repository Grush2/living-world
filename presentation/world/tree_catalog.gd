extends RefCounted

const ATLAS_PATH := "res://assets/nature/trees_atlas.png"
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

var atlas: Texture2D = load(ATLAS_PATH)
var rects: Array[Rect2] = []
var shadow_rects: Array[Rect2] = []
var extent: Rect2


func _init() -> void:
	for species in range(NAMES.size()):
		var region: Rect2 = REGIONS[species]
		for step in range(STEPS):
			var width: float = WIDTHS[species] * WorldRenderer.TILE_SIZE * (0.85 + step * 0.01)
			var factor: float = width / (region.size.x - 6.0)
			var size: Vector2 = region.size * factor
			for mirrored: bool in [false, true]:
				var base: Vector2 = ANCHORS[species] * factor
				if mirrored:
					base.x = size.x - base.x
				var rect := Rect2(-base, size)
				rects.append(rect)
				extent = extent.merge(rect)
				var shadow := Vector2(0.67, 0.29) * width
				shadow_rects.append(Rect2(Vector2(shadow.x * 0.14, 0) - shadow * 0.5, shadow))


static func style_id(species: int, variation_hash: int) -> int:
	return (species * STEPS + posmod(variation_hash >> 1, STEPS)) * 2 + posmod(variation_hash, 2)


static func species_for(style: int) -> int:
	@warning_ignore("integer_division")
	return style / (STEPS * 2)
