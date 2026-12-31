extends Node2D

const GLOW := preload("res://presentation/world/firelight.gdshader")
const RADIUS := 132.0
var light := ShaderMaterial.new()

func _init() -> void:
	z_index = 2
	var pool := Sprite2D.new()
	var fill := Image.create_empty(2, 2, false, Image.FORMAT_RGBA8)
	fill.fill(Color.WHITE)
	pool.texture = ImageTexture.create_from_image(fill)
	pool.scale = Vector2.ONE * RADIUS
	pool.show_behind_parent = true
	light.shader = GLOW
	pool.material = light
	add_child(pool)

func set_ambient(color: Color) -> void:
	light.set_shader_parameter("ambient", Vector3(color.r, color.g, color.b))
	self_modulate = Color(1.0 / color.r, 1.0 / color.g, 1.0 / color.b)

func _draw() -> void:
	draw_circle(Vector2.ZERO, 10.0, Color("#23170f"))
	for i in 9:
		var angle := TAU * i / 9.0
		var point := Vector2(cos(angle) * 10, sin(angle) * 6)
		draw_circle(point, 2.6, Color("#4c392d"))
		draw_circle(point + Vector2.UP, 2.1, Color("#cba477"))
	for sign_x: int in [-1, 1]:
		var stem := Vector2(sign_x * 8, 4)
		draw_line(-stem, stem, Color("#663520"), 3.2, true)
		draw_line(-stem, stem, Color("#d96d28"), 1.6, true)
	draw_colored_polygon(PackedVector2Array([Vector2(-6, -2), Vector2(-7, -13),
		Vector2(-3, -9), Vector2(1, -22), Vector2(4, -10), Vector2(7, -15),
		Vector2(6, -3), Vector2(2, 0)]), Color("#ff6418"))
	draw_colored_polygon(PackedVector2Array([Vector2(-4, -3), Vector2(-2, -13),
		Vector2(1, -7), Vector2(3, -11), Vector2(4, -3), Vector2(0, 0)]), Color("#ffed92"))
	draw_circle(Vector2(-4, -19), 0.7, Color("#ffd244"))
	draw_circle(Vector2(5, -24), 0.6, Color("#ffb833"))
