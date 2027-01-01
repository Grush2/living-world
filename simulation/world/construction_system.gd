extends RefCounted

signal site_changed(cell: Vector2i)

const BUNDLES_REQUIRED: int = 3
const LABOR_TICKS: int = 60
const HUT_REST_RATE: float = RecoveryActionSystem.REST_RECOVERY_RATE * 2.0
const NO_SITE := Vector2i(-1, -1)
const HUT_RADIUS := 16
const SCORE_TOLERANCE := 6
const MIN_SPACING := 5
const NEED_FIRST_BUNDLE := "Принеси хотя бы одну подготовленную связку"
const NEED_MORE_BUNDLES := "Не хватает связок: нужно ещё"

class Site:
	var builder_id: int = -1
	var bundles: int = 0
	var labor: int = 0

	func is_complete() -> bool:
		return labor >= LABOR_TICKS


var movement: MovementSystem
var hearths: Dictionary[Vector2i, bool] = {}
var fires: Dictionary[Vector2i, int] = {}
var sites: Dictionary[Vector2i, Site] = {}
var _unfinished_by_builder: Dictionary[int, Array] = {}
var _rest_users: Dictionary[Vector2i, int] = {}


func _init(path_movement: MovementSystem) -> void:
	movement = path_movement


func refresh_obstacle(cell: Vector2i) -> void:
	var path := movement as PathMovementSystem
	if path != null:
		path.navigation.set_obstacle(cell, fires.has(cell) or hearths.has(cell)
			or (sites.has(cell) and sites[cell].is_complete()) or ResourceGenerator.has_tree(movement.world, cell))


func is_buildable(cell: Vector2i) -> bool:
	return (movement.world.is_inside(cell.x, cell.y) and not movement.world.is_water(cell.x, cell.y)
		and movement.is_position_walkable(GatherSystem.cell_center(cell)))


func placement_error(cell: Vector2i) -> String:
	if not is_buildable(cell) or ResourceGenerator.has_tree(movement.world, cell):
		return "Здесь нельзя поставить шалаш"
	if sites.has(cell) or fires.has(cell) or hearths.has(cell):
		return "Место уже занято"
	return ""


func route_error(actor: CharacterData, cell: Vector2i) -> String:
	var error := placement_error(cell)
	if not error.is_empty():
		return error
	var path := movement as PathMovementSystem
	if path == null or path.navigation.find_path(actor.position, GatherSystem.cell_center(cell)).is_empty():
		return "Нет маршрута к стройплощадке"
	return ""


# Общая локальная оценка. Обход запускается только при выборе участка.
func recommend_huts(actor: CharacterData, resources: ResourceData, water: DrinkSystem) -> Array[Vector2i]:
	var origin := actor.get_cell(MovementSystem.TILE_SIZE)
	var frontier: Array[Vector2i] = [origin]
	var steps: Dictionary[Vector2i, int] = {origin: 0}
	var food: Array[Vector2i] = []
	var wood: Array[Vector2i] = []
	var neighbors: Array[Vector2i] = []
	var cursor := 0
	while cursor < frontier.size():
		var cell := frontier[cursor]
		cursor += 1
		if resources.get_amount(cell.x, cell.y, ResourceData.ResourceType.WILD_FOOD) >= 1.0:
			food.append(cell)
		if resources.get_amount(cell.x, cell.y, ResourceData.ResourceType.WOOD) >= 1.0:
			wood.append(cell)
		if steps[cell] >= HUT_RADIUS + 5:
			continue
		for offset: Vector2i in WaterMap.DIRECTIONS:
			var next := cell + offset
			if sites.has(next) and not neighbors.has(next):
				neighbors.append(next)
			if not steps.has(next) and is_buildable(next) and (not movement is PathMovementSystem or (movement as PathMovementSystem).navigation.is_cell_walkable(next)):
				steps[next] = steps[cell] + 1
				frontier.append(next)

	var food_scores := _proximity(food, steps)
	var wood_scores := _proximity(wood, steps)
	var scores: Dictionary[Vector2i, int] = {}
	for cell in frontier:
		if steps[cell] > HUT_RADIUS or not placement_error(cell).is_empty():
			continue
		var shore := water.nearest_shore(GatherSystem.cell_center(cell)) if water != null else NO_SITE
		# Путь до дома оплачивается один раз при выборе. Ресурсы нужны регулярно.
		var score := -floori(steps[cell] / 5.0)
		if shore != NO_SITE:
			score += maxi(0, 10 - _distance(cell, shore)) * 4
		score += int(food_scores.get(cell, 0)) * 3 + int(wood_scores.get(cell, 0)) * 2
		var adjacent := _nearby(cell, neighbors)
		if adjacent >= 5:
			score -= 24
		elif adjacent > 0:
			score += 4
		scores[cell] = score

	var result: Array[Vector2i] = []
	var minimum := 0
	while result.size() < 3 and not scores.is_empty():
		var best := NO_SITE
		for cell in scores:
			if best == NO_SITE or scores[cell] > scores[best]:
				best = cell
		if not result.is_empty() and scores[best] < minimum:
			break
		if not route_error(actor, best).is_empty():
			scores.erase(best)
			continue
		if result.is_empty():
			minimum = scores[best] - SCORE_TOLERANCE
		result.append(best)
		for cell: Vector2i in scores.keys():
			if _distance(best, cell) < MIN_SPACING:
				scores.erase(cell)
	return result


# Один обход от всех источников вместо поиска ближайшего для каждого участка.
static func _proximity(sources: Array[Vector2i], reachable: Dictionary[Vector2i, int]) -> Dictionary[Vector2i, int]:
	var values: Dictionary[Vector2i, int] = {}
	var cells := sources.duplicate()
	for source in sources:
		values[source] = 6
	var index := 0
	while index < cells.size():
		var cell: Vector2i = cells[index]
		index += 1
		if values[cell] <= 1:
			continue
		for direction: Vector2i in WaterMap.DIRECTIONS:
			var neighbor := cell + direction
			if reachable.has(neighbor) and not values.has(neighbor):
				values[neighbor] = values[cell] - 1
				cells.append(neighbor)
	return values


static func _distance(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


static func _nearby(cell: Vector2i, targets: Array[Vector2i]) -> int:
	var distance := 6
	for target in targets:
		distance = mini(distance, _distance(cell, target))
	return 6 - distance


func place(actor: CharacterData, cell: Vector2i) -> String:
	var error := route_error(actor, cell)
	if not error.is_empty():
		return error
	var site := Site.new()
	site.builder_id = actor.id
	register_site(cell, site)
	site_changed.emit(cell)
	return ""


func register_site(cell: Vector2i, site: Site) -> void:
	sites[cell] = site
	if site.is_complete():
		refresh_obstacle(cell)
	if site.builder_id >= 0 and not site.is_complete():
		if not _unfinished_by_builder.has(site.builder_id):
			_unfinished_by_builder[site.builder_id] = []
		_unfinished_by_builder[site.builder_id].append(cell)


func build_candidates(actor: CharacterData) -> Array[Vector2i]:
	var candidates: Array[Vector2i] = []
	var stock := actor.inventory.get_amount(InventoryData.PREPARED_BRANCHES)
	for cell: Vector2i in _unfinished_by_builder.get(actor.id, []):
		var site := sites[cell]
		if stock >= float(BUNDLES_REQUIRED - site.bundles):
			candidates.append(cell)
	var origin := actor.get_cell(MovementSystem.TILE_SIZE)
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da := _distance(origin, a)
		var db := _distance(origin, b)
		return da < db or (da == db and (a.y < b.y or (a.y == b.y and a.x < b.x)))
	)
	return candidates


func _unindex_site(cell: Vector2i, builder: int) -> void:
	if not _unfinished_by_builder.has(builder):
		return
	var cells: Array = _unfinished_by_builder[builder]
	cells.erase(cell)
	if cells.is_empty():
		_unfinished_by_builder.erase(builder)


func work_cell(cell: Vector2i) -> Vector2i:
	var entry := cell + Vector2i.DOWN
	return entry if placement_error(entry).is_empty() else cell


func contribute(actor: CharacterData, cell: Vector2i) -> String:
	var site: Site = sites.get(cell)
	if site == null or not is_buildable(cell):
		return "Стройплощадка недоступна"
	if (actor.position.distance_to(GatherSystem.cell_center(cell)) > GatherSystem.ARRIVAL_DISTANCE
		and actor.position.distance_to(GatherSystem.cell_center(cell + Vector2i.DOWN)) > GatherSystem.ARRIVAL_DISTANCE):
		return "Персонаж не у стройплощадки"
	if site.is_complete():
		return ""
	if site.bundles < BUNDLES_REQUIRED:
		var remaining := BUNDLES_REQUIRED - site.bundles
		var available := mini(remaining, floori(minf(float(remaining), actor.inventory.get_amount(InventoryData.PREPARED_BRANCHES))))
		if available > 0 and actor.inventory.remove(InventoryData.PREPARED_BRANCHES, float(available)):
			actor.record_use(InventoryData.PREPARED_BRANCHES)
			site.bundles += available
			site_changed.emit(cell)
		if site.bundles < BUNDLES_REQUIRED:
			return "%s %d" % [NEED_MORE_BUNDLES, BUNDLES_REQUIRED - site.bundles]
	var ticks := actor.work_ticks(&"construction", LABOR_TICKS)
	var completed := floori(float(site.labor) * ticks / LABOR_TICKS)
	site.labor = mini(LABOR_TICKS, ceili(float(completed + 1) * LABOR_TICKS / ticks))
	if site.is_complete():
		refresh_obstacle(cell)
		actor.practice(&"construction", 3.0)
		_unindex_site(cell, site.builder_id)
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
	var site: Site = sites.get(cell)
	if site != null:
		_unindex_site(cell, site.builder_id)
		sites.erase(cell)
		refresh_obstacle(cell)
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
