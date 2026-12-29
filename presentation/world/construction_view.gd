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
		var left := foot + Vector2(-13, 6)
		var right := foot + Vector2(13, 6)
		var roof := foot + Vector2(0, -20)
		draw_rect(Rect2(foot - Vector2(15, 8), Vector2(30, 18)), Color("#473b2dd9"))
		if site.is_complete():
			draw_colored_polygon(PackedVector2Array([left, roof, right]), Color("#a97c4e"))
			draw_colored_polygon(PackedVector2Array([foot + Vector2(-5, 6), foot + Vector2(0, -10), foot + Vector2(5, 6)]), Color("#30251e"))
		else:
			draw_rect(Rect2(foot - Vector2(15, 8), Vector2(30, 18)), Color("#ffcf76"), false, 1.0)
			for index in range(site.bundles):
				var y := 3.0 - index * 3.0
				draw_line(foot + Vector2(-8, y), foot + Vector2(8, y), Color("#c19565"), 2.0, true)
			if site.labor > 0:
				draw_line(left, roof, Color("#c19565"), 2.0, true)
				draw_line(roof, right, Color("#c19565"), 2.0, true)
				draw_rect(Rect2(foot + Vector2(-12, 9), Vector2(24.0 * site.labor / ConstructionSystem.LABOR_TICKS, 2)), Color("#ffcf76"))
