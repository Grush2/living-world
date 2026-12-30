extends Node2D

const ConstructionSystem = preload("res://simulation/world/construction_system.gd")
var construction: ConstructionSystem


func setup(system: ConstructionSystem) -> void:
	construction = system
	construction.site_changed.connect(_on_site_changed)
	queue_redraw()


func _on_site_changed(_cell: Vector2i) -> void:
	queue_redraw()


func _draw() -> void:
	if construction == null:
		return
	for cell: Vector2i in construction.sites:
		var site: ConstructionSystem.Site = construction.sites[cell]
		var foot := GatherSystem.cell_center(cell)
		draw_set_transform(foot)
		draw_colored_polygon(PackedVector2Array([Vector2(-16, 8), Vector2(-7, -8),
			Vector2(14, -8), Vector2(18, 1), Vector2(7, 10)]), Color("#19140988"))
		if site.labor == 0:
			_draw_supplies(site.bundles)
		else:
			_draw_hut(float(site.labor) / ConstructionSystem.LABOR_TICKS)
	draw_set_transform(Vector2.ZERO)


func _draw_supplies(bundles: int) -> void:
	var area := Rect2(-14, -8, 28, 16)
	draw_rect(area, Color("#ffcf76"), false, 0.8)
	for corner: Vector2 in [area.position, area.end, Vector2(14, -8), Vector2(-14, 8)]:
		draw_line(corner, corner + Vector2.UP * 5, Color("#926042"), 2.0, true)
		draw_circle(corner + Vector2.UP * 5, 1.1, Color("#ffe4aa"))
	for index in range(bundles):
		var y := 3.0 - index * 4.5
		draw_line(Vector2(-9, y), Vector2(9, y), Color("#b37e4a"), 3.0, true)
		draw_line(Vector2(-9, y - 1), Vector2(8, y - 1), Color("#ffd499"), 0.7, true)
		for x in [-5, 5]:
			draw_line(Vector2(x, y - 2), Vector2(x, y + 2), Color("#543727"), 1.3, true)


func _draw_hut(progress: float) -> void:
	var left := Vector2(-15, 7)
	var right := Vector2(6, 7)
	var roof := Vector2(-5, -17)
	var depth := Vector2(10, -9)
	var pole := Color("#b78654")
	draw_polyline(PackedVector2Array([left + depth, roof + depth, right + depth]), pole, 1.7, true)
	draw_line(roof, roof + depth, pole, 2.0, true)
	draw_line(right, right + depth, pole, 2.0, true)
	if progress >= 1.0:
		draw_colored_polygon(PackedVector2Array([left, roof, right]), Color("#84502e"))
		draw_colored_polygon(PackedVector2Array([Vector2(-11, 7), Vector2(-5, -10), Vector2(2, 7)]), Color("#2a1c16"))
	# Обшивка появляется поверх каркаса снизу вверх по мере работы.
	for row in range(floori(progress * 5.0)):
		var lower := right.lerp(roof, row * 0.2)
		var upper := right.lerp(roof, (row + 1) * 0.2)
		draw_colored_polygon(PackedVector2Array([lower, upper, upper + depth, lower + depth]),
			Color("#bc8548").lerp(Color("#eac477"), row * 0.2))
		draw_line(lower, lower + depth, Color("#704328"), 1.0, true)
		for stem in range(1, 7):
			var offset := depth * (stem / 7.0)
			draw_line(upper + offset, lower + offset + Vector2.DOWN, Color("#ffe19b99"), 0.6, true)
	draw_polyline(PackedVector2Array([left, roof, right]), Color("#573519"), 3.0, true)
	draw_polyline(PackedVector2Array([left, roof, right]), Color("#efbd73"), 1.6, true)
	if progress < 1.0:
		draw_rect(Rect2(-12, 9, 24, 2), Color("#423124"))
		draw_rect(Rect2(-12, 9, 24 * progress, 2), Color("#ffcf76"))
