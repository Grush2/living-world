extends RefCounted

const Order = preload("res://simulation/commands/survival_command.gd")
const Construction = preload("res://simulation/world/construction_system.gd")
const Items = preload("res://simulation/characters/item_system.gd")
const NONE := Vector2i(-1, -1)
const BRANCH := ResourceData.ResourceType.WOOD
const FOOD := ResourceData.ResourceType.WILD_FOOD
const TIMBER := InventoryData.TIMBER
const ROOTS := InventoryData.BAKED_ROOTS
const DRILL_USES := 6
const WEAR := 10
const TIMBER_PER_TREE := 2
const MAX_FIRE_TICKS := 14400
const START_TICKS := 1200
const BRANCH_TICKS := 600
const TIMBER_TICKS := 2400
const SATIETY := RecoveryActionSystem.BAKED_SATIETY
const DELTAS := [
	{TIMBER: 1.0}, {TIMBER: -1.0, BRANCH: -1.0}, {BRANCH: -2.0},
	{BRANCH: -1.0}, {TIMBER: -1.0}, {FOOD: -1.0, ROOTS: 1.0}, {ROOTS: -1.0}, {FOOD: -1.0}
]
const OFFSETS := [
	Vector2i.ZERO, Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN,
	Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)
]

var fires: Dictionary[Vector2i, int] = {}
var harvested: Dictionary[Vector2i, int] = {}
var _construction: Construction
var _items: Items
var _world: WorldData


func _init(buildings: Construction, equipment: Items) -> void:
	_construction = buildings
	_construction.fires = fires
	_items = equipment
	_world = buildings.movement.world


func known(actor: CharacterData) -> bool:
	return actor.knowledge.get(&"fire_drill", 0.0) > 0.0


func uses(actor: CharacterData) -> int:
	return actor.fire_drill_uses


func timber_left(cell: Vector2i) -> int:
	if not _world.is_inside(cell.x, cell.y) or not ResourceGenerator.has_tree(_world, cell):
		return 0
	return TIMBER_PER_TREE - harvested.get(cell, 0)


func nearby(actor: CharacterData, tree: bool) -> Vector2i:
	var origin := actor.get_cell(MovementSystem.TILE_SIZE)
	for offset: Vector2i in OFFSETS:
		var cell := origin + offset
		if (timber_left(cell) > 0 if tree else fires.has(cell)):
			return cell
	return NONE


func remaining(actor: CharacterData) -> int:
	return fires.get(nearby(actor, false), 0)


func fire_site(actor: CharacterData) -> Vector2i:
	var origin := actor.get_cell()
	for offset: Vector2i in [Vector2i.DOWN, Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP,
			Vector2i(1,1), Vector2i(-1,1), Vector2i(1,-1), Vector2i(-1,-1)]:
		var candidate := origin + offset
		if _construction.placement_error(candidate).is_empty() and not ResourceGenerator.has_tree(_world, candidate):
			return candidate
	return NONE


func reason(actor: CharacterData, kind: int, target: Vector2i = NONE) -> String:
	if actor == null or not actor.is_alive or kind < 0 or kind >= DELTAS.size():
		return "Недоступное действие"
	if target != NONE and (not _world.is_inside(target.x, target.y) or kind in [Order.DRILL, Order.EAT, Order.EAT_RAW]):
		return "Недопустимая цель"
	match kind:
		Order.CUT:
			var tool := _items.get_item(_items.equipped_id(actor.id))
			if tool == null or tool.owner_id != actor.id or tool.kind != Items.STONE_CHOPPER or tool.condition < WEAR:
				return "Возьми исправное рубило в правую руку"
			if (nearby(actor, true) == NONE if target == NONE else timber_left(target) <= 0):
				return "Подойди к дереву с сухими сучьями"
		Order.DRILL:
			if not known(actor):
				return "Сначала сруби сухой сук у дерева"
			if uses(actor) > 0:
				return "Огневое сверло ещё пригодно"
		Order.LIGHT:
			if uses(actor) == 0:
				return "Изготовь огневое сверло"
			if target != NONE and (not _construction.placement_error(target).is_empty() or ResourceGenerator.has_tree(_world, target)):
				return "Для костра нужна свободная клетка суши"
			if target == NONE and fire_site(actor) == NONE:
				return "Для костра нужна свободная клетка суши"
		Order.FEED, Order.LOG, Order.COOK:
			var ticks: int = remaining(actor) if target == NONE else fires.get(target, 0)
			if ticks <= 0:
				return "Подойди к горящему костру"
			if kind != Order.COOK and ticks + (TIMBER_TICKS if kind == Order.LOG else BRANCH_TICKS) > MAX_FIRE_TICKS:
				return "Костру пока хватает топлива"
		Order.EAT, Order.EAT_RAW:
			if actor.needs.get_deficit(CharacterNeeds.Need.SATIETY) <= 0.0:
				return "Герой сыт"
	for resource: int in DELTAS[kind]:
		var delta: float = DELTAS[kind][resource]
		if delta < 0.0 and not actor.inventory.has_amount(resource, -delta):
			return "Не хватает ресурса «%s»" % InventoryData.kind_name(resource)
	return ""


# Повторная проверка в конце работы учитывает конкуренцию и угасание огня.
func finish(actor: CharacterData, kind: int, target: Vector2i = NONE) -> String:
	var error := reason(actor, kind, target)
	if target != NONE and target - actor.get_cell() not in OFFSETS:
		return "Персонаж слишком далеко"
	if not error.is_empty():
		return error
	if not actor.inventory.transform_materials(DELTAS[kind]):
		return "Не удалось изменить запасы"
	match kind:
		Order.CUT:
			var cell := nearby(actor, true) if target == NONE else target
			harvested[cell] = harvested.get(cell, 0) + 1
			var tool := _items.get_item(_items.equipped_id(actor.id))
			tool.condition -= WEAR
			_items.revision += 1
			actor.knowledge[&"fire_drill"] = 100.0
		Order.DRILL:
			actor.fire_drill_uses = DRILL_USES
		Order.LIGHT:
			actor.fire_drill_uses -= 1
			fires[fire_site(actor) if target == NONE else target] = START_TICKS
		Order.FEED, Order.LOG:
			fires[nearby(actor, false) if target == NONE else target] += TIMBER_TICKS if kind == Order.LOG else BRANCH_TICKS
		Order.EAT, Order.EAT_RAW:
			actor.needs.modify(CharacterNeeds.Need.SATIETY, SATIETY if kind == Order.EAT else RecoveryActionSystem.FOOD_SATIETY)
	return ""


func burn_tick() -> void:
	if fires.is_empty():
		return
	for cell: Vector2i in fires.keys():
		fires[cell] -= 1
		if fires[cell] <= 0:
			fires.erase(cell)
