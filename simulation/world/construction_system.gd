extends RefCounted

signal site_changed(cell: Vector2i)

const BUNDLES_REQUIRED: int = 3
const LABOR_TICKS: int = 60
const NO_SITE := Vector2i(-1, -1)

class Site:
	var bundles: int = 0
	var labor: int = 0

	func is_complete() -> bool:
		return labor >= LABOR_TICKS


var movement: MovementSystem
var sites: Dictionary[Vector2i, Site] = {}


func _init(path_movement: MovementSystem) -> void:
	movement = path_movement


func is_buildable(cell: Vector2i) -> bool:
	return (movement.world.is_inside(cell.x, cell.y) and not movement.world.is_water(cell.x, cell.y)
		and movement.is_position_walkable(GatherSystem.cell_center(cell)))


func placement_error(cell: Vector2i) -> String:
	if not is_buildable(cell):
		return "Здесь нельзя поставить шалаш"
	if sites.has(cell):
		return "Место уже занято"
	return ""


func place(actor: CharacterData, cell: Vector2i) -> String:
	var error := placement_error(cell)
	if not error.is_empty():
		return error
	var path := movement as PathMovementSystem
	if path == null or path.navigation.find_path(actor.position, GatherSystem.cell_center(cell)).is_empty():
		return "Нет маршрута к стройплощадке"
	sites[cell] = Site.new()
	site_changed.emit(cell)
	return ""


func contribute(actor: CharacterData, cell: Vector2i) -> String:
	var site: Site = sites.get(cell)
	if site == null or not is_buildable(cell):
		return "Стройплощадка недоступна"
	if actor.position.distance_to(GatherSystem.cell_center(cell)) > GatherSystem.ARRIVAL_DISTANCE:
		return "Персонаж не у стройплощадки"
	if site.is_complete():
		return ""
	if site.bundles < BUNDLES_REQUIRED:
		var remaining := BUNDLES_REQUIRED - site.bundles
		var available := mini(remaining, floori(minf(float(remaining), actor.inventory.get_amount(InventoryData.PREPARED_BRANCHES))))
		if available > 0 and actor.inventory.remove(InventoryData.PREPARED_BRANCHES, float(available)):
			site.bundles += available
			site_changed.emit(cell)
		if site.bundles < BUNDLES_REQUIRED:
			return "Не хватает связок: нужно ещё %d" % (BUNDLES_REQUIRED - site.bundles)
	site.labor += 1
	site_changed.emit(cell)
	return ""


func describe(cell: Vector2i) -> String:
	var site: Site = sites.get(cell)
	if site == null:
		return ""
	if site.is_complete():
		return "Шалаш готов"
	return "Шалаш · связки %d/%d · труд %d%%" % [site.bundles, BUNDLES_REQUIRED, floori(100.0 * site.labor / LABOR_TICKS)]


func remove_site(cell: Vector2i) -> void:
	if sites.erase(cell):
		site_changed.emit(cell)
