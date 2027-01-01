extends Node2D

const GLOW := preload("res://presentation/world/firelight.gdshader")
const RADIUS := 132.0
const SurvivalSystem := preload("res://simulation/world/survival_system.gd")
const COALS := preload("res://assets/characters/survival/coals.png")
const FLAMES := [
	preload("res://assets/characters/survival/flame_a.png"),
	preload("res://assets/characters/survival/flame_b.png")
]
var sorted := false
var smoke_drift := 0.22
var phase := 0.0
var strength := 0.0
var pool := Sprite2D.new()
var light := ShaderMaterial.new()

func _init() -> void:
	z_index = 2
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

func update_fuel(ticks_left: int) -> void:
	if strength == 0.0:
		phase = fposmod(position.x * 0.043 + position.y * 0.067, 6.0)
	phase += SimulationCore.TICK_INTERVAL
	var fuel := clampf(float(ticks_left) / SurvivalSystem.TIMBER_TICKS, 0.0, 1.0)
	# Quickly shrink the last embers, ease in the taller flame after refuelling.
	var target := 0.1 + 0.9 * sqrt(fuel)
	strength = move_toward(strength, target, 1.6 * SimulationCore.TICK_INTERVAL)
	pool.scale = Vector2.ONE * RADIUS * (0.25 + 0.75 * strength)
	queue_redraw()


func _draw() -> void:
	if not sorted:
		draw_body(self, true)


static func draw_hearth(canvas: CanvasItem, permanent: bool) -> void:
	if permanent:
		canvas.draw_texture_rect(COALS, Rect2(-13,-8,26,17), false)
	else:
		for i in 7:
			var end := Vector2(8.5, 0).rotated(i * TAU / 7.0) * Vector2(1, .53)
			var tip := end * .16
			canvas.draw_line(end, tip, Color("351d16"), 2.45, true)
			canvas.draw_line(end + Vector2.UP * .45, tip, Color("865031"), 1.1, true)
			canvas.draw_circle(end, 1.03, Color("bb8052"), true, -1, true)
			canvas.draw_line(end * .58, tip, Color("ef5722"), .78, true)


func draw_body(canvas: CanvasItem, permanent: bool) -> void:
	draw_hearth(canvas, permanent)
	if strength <= 0.0:
		return
	var sway := sin(phase * 2.4) * 1.3
	for i in 10:
		var t := fposmod(phase * 0.35 + i * 0.1, 1.0)
		var drift := t * 32.0 * smoke_drift + t * 3.2 * sin(phase * 2.0 - t * 4.0)
		var center := Vector2(drift, -6.0 - 8.0 * strength - 33.0 * t)
		var radius := 1.4 + t * 5.0
		var opacity := sin(t * PI) * (0.08 + 0.04 * strength)
		for layer in 3:
			canvas.draw_circle(center, radius * (1.0 - 0.24 * layer), Color(0.54, 0.51, 0.47, opacity * 0.45), true, -1.0, true)
	var shift := 0.5 + 0.5 * sin(phase * 6.0)
	for i in 2:
		var size := Vector2(18.0, 24.0 + 2.0 * sin(phase * 8.0 + i * PI)) * strength
		var alpha := shift if i == 1 else 1.0 - shift
		canvas.draw_texture_rect(FLAMES[i], Rect2(Vector2(sway - size.x * 0.5, 1.0 - size.y), size), false, Color(1,1,1,sqrt(alpha)))
	for i in 4:
		var t := fposmod(phase * 0.9 + i * 0.25, 1.0)
		var p := Vector2(sin(i * 5.1 + phase * 3.3) * 4 + smoke_drift * t * 10, -(7 + t * 22) * strength)
		canvas.draw_circle(p, 0.43, Color(1, 0.76, 0.21, (1.0 - t) * strength))
