extends RefCounted

const SIDE_TEXTURE: Texture2D = preload("res://assets/characters/human_male_side_01.png")
const TEXTURE: Texture2D = SIDE_TEXTURE
const SIDE_FOOT := Vector2(16.0, 124.5)
const HEIGHTS: Array[float] = [1.0, 1.25, 1.5]
const HEIGHT_LABELS: Array[String] = ["A · 1,0 клетки", "B · 1,25 клетки", "C · 1,5 клетки"]
const PADDING := 3.0
const FOOT_Y := 0.991
const SELECTION_SIZE := Vector2(0.55, 0.25) * WorldRenderer.TILE_SIZE
const SELECTION_STROKE := 0.015 * WorldRenderer.TILE_SIZE
const SELECTION_PATCH := Vector2i(80, 40)

var texture: Texture2D = TEXTURE:
	set(value):
		texture = value
		_atlas = null
var size_index: int = 1
var _shadow: Texture2D
var _atlas: Texture2D
var _body_region: Rect2
var _marker_region: Rect2
var _selection_region: Rect2


func height() -> float:
	return HEIGHTS[size_index] * WorldRenderer.TILE_SIZE


func sprite_rect(foot: Vector2) -> Rect2:
	var pixels: Vector2 = texture.get_size()
	var content_height: float = pixels.y - 2.0 * PADDING
	var factor: float = height() / content_height
	var anchor: Vector2 = foot_anchor_pixels()
	return Rect2(foot - anchor * factor, pixels * factor)


func foot_anchor_pixels() -> Vector2:
	if texture == SIDE_TEXTURE:
		return SIDE_FOOT
	var pixels: Vector2 = texture.get_size()
	return Vector2(pixels.x * 0.5, PADDING + (pixels.y - 2.0 * PADDING) * FOOT_Y)


func opacity(screen_scale: float) -> float:
	return smoothstep(13.0, 26.0, height() * screen_scale)


func draw_body(canvas: CanvasItem, foot: Vector2, alpha: float) -> void:
	_ensure_atlas()
	canvas.draw_texture_rect_region(_atlas, sprite_rect(foot), _body_region, Color(1.0, 1.0, 1.0, alpha), false, false)


func draw_marker(canvas: CanvasItem, foot: Vector2, radius: float, color: Color) -> void:
	_ensure_atlas()
	var half_size := Vector2.ONE * radius
	canvas.draw_texture_rect_region(_atlas, Rect2(foot - half_size, half_size * 2.0), _marker_region, color, false, false)


func draw_selection(canvas: CanvasItem, foot: Vector2, color: Color) -> void:
	_ensure_atlas()
	var size: Vector2 = Vector2(SELECTION_PATCH) / 4.0
	canvas.draw_texture_rect_region(_atlas, Rect2(foot - size * 0.5, size), _selection_region, color, false, false)


func _ensure_atlas() -> void:
	if _atlas != null:
		return
	var source: Image = texture.get_image()
	var size: Vector2i = source.get_size()
	var icon_origin := Vector2i(size.x + 42, 16)
	var selection_origin := Vector2i(16, maxi(size.y + 32, 80))
	var atlas := Image.create_empty(icon_origin.x + 64, selection_origin.y + SELECTION_PATCH.y + 16,
		false, Image.FORMAT_RGBA8)
	atlas.fill(Color(1.0, 1.0, 1.0, 0.0))
	atlas.blit_rect(source, Rect2i(Vector2i.ZERO, size), Vector2i(16, 16))
	for y in range(48):
		for x in range(48):
			var distance: float = Vector2(x - 23.5, y - 23.5).length()
			atlas.set_pixelv(icon_origin + Vector2i(x, y), Color(1.0, 1.0, 1.0, 1.0 - smoothstep(22.5, 23.7, distance)))
	var radii: Vector2 = SELECTION_SIZE * 0.5
	for y in range(SELECTION_PATCH.y):
		for x in range(SELECTION_PATCH.x):
			var point: Vector2 = (Vector2(x + 0.5, y + 0.5) - Vector2(SELECTION_PATCH) * 0.5) / 4.0
			var normalized: Vector2 = point / radii
			var length: float = normalized.length()
			var distance: float = absf(length - 1.0) * length / (normalized / radii).length()
			var half_stroke: float = SELECTION_STROKE * 0.5
			var alpha: float = 1.0 - smoothstep(half_stroke - 0.125, half_stroke + 0.125, distance)
			var fringe: float = (1.0 - smoothstep(half_stroke + 0.025, half_stroke + 0.275, distance)) * 0.35
			var coverage: float = alpha + fringe * (1.0 - alpha)
			var value: float = lerpf(0.16, 1.0, alpha / coverage) if coverage > 0.0 else 1.0
			atlas.set_pixelv(selection_origin + Vector2i(x, y), Color(value, value, value, coverage))
	atlas.fix_alpha_edges()
	atlas.generate_mipmaps()
	_atlas = ImageTexture.create_from_image(atlas)
	_body_region = Rect2(Vector2(16, 16), Vector2(size))
	_marker_region = Rect2(Vector2(icon_origin), Vector2(48, 48))
	_selection_region = Rect2(Vector2(selection_origin), Vector2(SELECTION_PATCH))


func shadow_rect(foot: Vector2) -> Rect2:
	var size := Vector2(0.33, 0.13) * height()
	return Rect2(foot - size * 0.5, size)


func draw_shadow(canvas: CanvasItem, foot: Vector2, alpha: float) -> void:
	if _shadow == null:
		var pixels := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
		for y in range(24):
			for x in range(24):
				var distance: float = Vector2(x - 11.5, y - 11.5).length() / 11.5
				pixels.set_pixel(x, y, Color(0.05, 0.06, 0.04, 0.42 * (1.0 - smoothstep(0.12, 1.0, distance))))
		pixels.generate_mipmaps()
		_shadow = ImageTexture.create_from_image(pixels)
	canvas.draw_texture_rect(_shadow, shadow_rect(foot), false, Color(1.0, 1.0, 1.0, alpha))
