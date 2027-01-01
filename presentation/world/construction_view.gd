extends Node2D

const ConstructionSystem = preload("res://simulation/world/construction_system.gd")
const SHELTER := preload("res://assets/characters/survival/shelter.png")
var depth_layer: CanvasItem
var construction: ConstructionSystem


func setup(system: ConstructionSystem) -> void:
	construction = system
	construction.site_changed.connect(_on_site_changed)
	queue_redraw()


func _on_site_changed(_cell: Vector2i) -> void:
	if is_instance_valid(depth_layer):
		depth_layer.queue_redraw()
	else:
		queue_redraw()


func visible_sites(bounds: Rect2) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for cell: Vector2i in construction.sites:
		if bounds.has_point(GatherSystem.cell_center(cell)):
			cells.append(cell)
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y)
	return cells


func _draw() -> void:
	if construction == null or is_instance_valid(depth_layer):
		return
	for cell: Vector2i in construction.sites:
		draw_site(self, cell)


func draw_site(canvas: CanvasItem, cell: Vector2i, occupancy: float = 0.0) -> void:
	var site: ConstructionSystem.Site = construction.sites[cell]
	canvas.draw_set_transform(GatherSystem.cell_center(cell))
	if site.is_complete():
		canvas.draw_texture_rect(SHELTER, Rect2(-20, -27, 40, 40), false)
		if occupancy > 0.0:
			_draw_door(canvas, occupancy)
	else:
		canvas.draw_rect(Rect2(-16, -12, 32, 25), Color("#19140988"))
		if site.labor == 0:
			_draw_supplies(canvas, site.bundles)
		else:
			_draw_hut(canvas, float(site.labor) / ConstructionSystem.LABOR_TICKS)
	canvas.draw_set_transform(Vector2.ZERO)


func _draw_door(canvas: CanvasItem, fraction: float) -> void:
	# Плетёная циновка опускается после входа, не при резервировании места.
	var bottom := lerpf(-5, 9.1, fraction)
	for i in 12:
		var x := i - 5.5
		var start := Vector2(x * .74, -5)
		var end := Vector2(x * (.74 + .28 * fraction), bottom - .5 * sin(i * 5.0))
		canvas.draw_line(start, end, Color("#583921"), 1.4)
		canvas.draw_line(start, end, Color("#b17a42") if i % 3 else Color("#dcaa65"), .68)
	for y in [-3.6, 1.4, 6.4]:
		if y < bottom:
			var width: float = 4.5 + (y + 4) * .14
			_lashing(canvas, Vector2(-width, y), Vector2(width, y))


func _draw_supplies(canvas: CanvasItem, bundles: int) -> void:
	var area := Rect2(-14, -14, 28, 28)
	canvas.draw_rect(area, Color("#ffcf76"), false, 0.8)
	for corner: Vector2 in [area.position, area.end, Vector2(14, -14), Vector2(-14, 14)]:
		canvas.draw_line(corner, corner + Vector2.UP * 5, Color("#926042"), 2.0, true)
		canvas.draw_circle(corner + Vector2.UP * 5, 1.1, Color("#ffe4aa"))
	for index in range(bundles):
		var y := 3.0 - index * 4.5
		canvas.draw_line(Vector2(-9, y), Vector2(9, y), Color("#b37e4a"), 3.0, true)
		canvas.draw_line(Vector2(-9, y - 1), Vector2(8, y - 1), Color("#ffd499"), 0.7, true)
		for x in [-5, 5]:
			canvas.draw_line(Vector2(x, y - 2), Vector2(x, y + 2), Color("#543727"), 1.3, true)


func _draw_hut(canvas: CanvasItem, progress: float) -> void:
	# Фасад параллелен сетке. Основание занимает одну клетку.
	var peak := Vector2(0, -27)
	var ridge := Vector2(0, -38)
	var left := Vector2(-16, 12)
	var right := Vector2(16, 12)
	var back := Vector2(0, -19)
	for point: Vector2 in [left, right]:
		_branch(canvas, point + back, ridge, 2.4)
		_branch(canvas, point, point + back, 1.8)
	_branch(canvas, ridge, peak, 3.0)
	for side in [-1, 1]:
		var edge := Vector2(16 * side, 12)
		for row in range(floori(6 * progress)):
			var start := edge.lerp(peak, row / 6.0)
			var end := edge.lerp(peak, (row + 1) / 6.0)
			var inner := Vector2(side * 8, 12).lerp(Vector2(0, -16), row / 6.0)
			var upper := Vector2(side * 8, 12).lerp(Vector2(0, -16), (row + 1) / 6.0)
			canvas.draw_colored_polygon(PackedVector2Array([start, end, upper, inner]), Color("#725122"))
			for twig in range(5):
				var t := twig / 4.0
				var a := start.lerp(inner, t)
				var b := end.lerp(upper, t)
				var jitter := Vector2(sin(float(twig * 9 + row * 17)) * 0.6, twig % 2)
				_branch(canvas, a + jitter, b, 1.8)
		# Пучки хвороста поверх каркаса. Перевязки и торцы жердей.
		for column in range(floori(8.0 * progress)):
			var t := column / 8.0
			var start := edge + back * t
			var end := peak.lerp(ridge, t)
			_branch(canvas, start, end, 3.5)
			for strand in 3:
				var p := start + Vector2(cos(column + strand * 2.0), strand - 1)
				var q := end + Vector2(sin(column * 4.0), strand)
				canvas.draw_line(p, q, Color("#efbd6e") if (strand + column) % 3 == 0 else Color("#996439"), 0.56, true)
				if strand == 1:
					canvas.draw_line(p.lerp(q, 0.38), p.lerp(q, 0.62) + Vector2(side * 2.0, 0.0), Color("#6e4226"), 0.8, true)
		if progress > 0.2:
			for section in [0.23, 0.54, 0.82]:
				var last := floorf(8 * progress) / 8.0
				var from := edge.lerp(peak, section)
				var to := (edge + back * last).lerp(peak.lerp(ridge, last), section)
				_lashing(canvas, from, to)
		_branch(canvas, edge, peak + Vector2(-2 * side, -5), 2.2)
		for section in [0.21, 0.55, 0.86]:
			var tie := edge.lerp(peak, section)
			_lashing(canvas, tie + Vector2(-2, -0.5 * side), tie + Vector2(2, 0.5 * side))
	if progress < 1.0:
		canvas.draw_rect(Rect2(-12, 13, 24, 2), Color("#423124"))
		canvas.draw_rect(Rect2(-12, 13, 24 * progress, 2), Color("#ffcf76"))


func _branch(canvas: CanvasItem, a: Vector2, b: Vector2, size: float) -> void:
	canvas.draw_line(a, b, Color("#482813"), size + 0.7, true)
	canvas.draw_line(a, b, Color("#a56d38"), size, true)
	canvas.draw_line(a + Vector2.LEFT * 0.38, b, Color("#e8b972"), size * 0.32, true)


func _lashing(canvas: CanvasItem, a: Vector2, b: Vector2) -> void:
	canvas.draw_line(a, b, Color("#49301e"), 1.9, true)
	canvas.draw_line(a, b, Color("#ffd27c"), 0.8, true)
