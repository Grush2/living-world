extends RefCounted

signal site_changed(cell: Vector2i)

const BUNDLES_REQUIRED: int = 3
const LABOR_TICKS: int = 60
const HUT_REST_RATE: float = RecoveryActionSystem.REST_RECOVERY_RATE * 2.0
const NO_SITE := Vector2i(-1, -1)
const NEED_FIRST_BUNDLE := "Принеси хотя бы одну подготовленную связку"
const NEED_MORE_BUNDLES := "Не хватает связок: нужно ещё"

class Site:
	var builder_id: int = -1
	var bundles: int = 0
	var labor: int = 0

	func is_complete() -> bool:
		return labor >= LABOR_TICKS


var movement: MovementSystem
var sites: Dictionary[Vector2i, Site] = {}
var _rest_users: Dictionary[Vector2i, int] = {}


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
	var site := Site.new()
	site.builder_id = actor.id
	sites[cell] = site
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
			return "%s %d" % [NEED_MORE_BUNDLES, BUNDLES_REQUIRED - site.bundles]
	site.labor += 1
	site_changed.emit(cell)
	return ""


func describe(cell: Vector2i) -> String:
	var site: Site = sites.get(cell)
	if site == null:
		return ""
	if site.is_complete():
		return "Шалаш готов · место отдыха " + ("занято" if rest_user(cell) > 0 else "свободно")
	return "Шалаш · связки %d/%d · труд %d%%" % [site.bundles, BUNDLES_REQUIRED, floori(100.0 * site.labor / LABOR_TICKS)]


func owner_name(cell: Vector2i) -> String:
	var site: Site = sites.get(cell)
	if site == null or site.builder_id == -1:
		return ""
	var owner := movement.registry.get_character(site.builder_id)
	return owner.get_full_name() if owner != null else ""


func removal_error(actor_id: int, cell: Vector2i) -> String:
	var site: Site = sites.get(cell)
	if site == null:
		return "Здесь нет постройки"
	if site.builder_id != -1 and site.builder_id != actor_id:
		return "Удалить постройку может только владелец"
	return ""


func remove_site(cell: Vector2i) -> void:
	if sites.erase(cell):
		_rest_users.erase(cell)
		site_changed.emit(cell)


func rest_user(cell: Vector2i) -> int:
	return _rest_users.get(cell, -1)


func hut_rest_error(actor_id: int, cell: Vector2i) -> String:
	var site := sites.get(cell) as Site
	if site == null or not site.is_complete() or not is_buildable(cell):
		return "Нужен готовый доступный шалаш"
	var user := rest_user(cell)
	if user > 0 and user != actor_id:
		return "Место отдыха уже занято"
	return ""


func reserve_rest(actor_id: int, cell: Vector2i) -> bool:
	if not hut_rest_error(actor_id, cell).is_empty():
		return false
	_rest_users[cell] = actor_id
	site_changed.emit(cell)
	return true


func release_rest(actor_id: int, cell: Vector2i) -> void:
	if rest_user(cell) == actor_id:
		_rest_users.erase(cell)
		site_changed.emit(cell)
