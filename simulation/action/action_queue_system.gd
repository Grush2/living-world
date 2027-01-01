class_name ActionQueueSystem
extends RefCounted

signal queue_changed(character_id: int)
signal survival_finished(character_id: int, kind: int)
signal action_failed(character_id: int, reason: String)
signal gather_finished(character_id: int, reason: String)
signal drink_finished(character_id: int)
signal rest_completed(character_id: int)

const MAX_ACTIONS: int = 32
const GATHER_SEARCH_RADIUS: int = 4
const NO_GATHER_ROUTE: String = "Нет маршрута к источнику"
const ItemSystem = preload("res://simulation/characters/item_system.gd")
const ItemCommand = preload("res://simulation/commands/item_command.gd")
const ConstructionSystem = preload("res://simulation/world/construction_system.gd")
const SurvivalOrder = preload("res://simulation/commands/survival_command.gd")
const SurvivalSystem = preload("res://simulation/world/survival_system.gd")
const CRAFT_TICKS: int = 30
var survival: SurvivalSystem
const CHOPPER_STONE: float = 1.0
const CHOPPER_QUALITY: int = 50
const MANUAL_BRANCH_TICKS: int = 50
const CHOPPER_BRANCH_TICKS: int = 20
signal branch_work_finished(character_id: int)
signal craft_finished(character_id: int, item_id: int)
signal transfer_finished(character_id: int, recipient_id: int)

var movement_system: MovementSystem
var item_system: ItemSystem
var policy_players: PlayerManager
var night_rest: bool = false
var construction: ConstructionSystem
var gathering: GatherSystem
var drinking: DrinkSystem
var _pending: Dictionary[int, PendingQueue] = {}


class PendingQueue:
	var character: CharacterData
	var expected_target: Vector2
	var gather_action: CharacterAction
	var recovery_action: CharacterAction
	var transfer: ItemCommand
	var craft_ticks_left: int = 0
	var craft_is_probe: bool = false
	var survival_kind: int = -1
	var survival_cell := SurvivalSystem.NONE
	var seated_by := SurvivalSystem.NONE
	var routine: int = 0
	var branch_ticks_left: int = 0
	var branch_tool_id: int = -1
	var build_cell: Vector2i = ConstructionSystem.NO_SITE
	var hut_rest_cell: Vector2i = ConstructionSystem.NO_SITE
	var autonomous_recovery: bool = false
	var policy_recovery: bool = false
	var policy_stock_target: int = 0
	var policy_build := false
	var resume_build: Vector2i = ConstructionSystem.NO_SITE
	var actions: Array[CharacterAction] = []

	func _init(actor: CharacterData, target: Vector2) -> void:
		character = actor
		expected_target = target


func _init(new_movement_system: MovementSystem, gather_system: GatherSystem = null) -> void:
	movement_system = new_movement_system
	construction = ConstructionSystem.new(movement_system)
	gathering = gather_system
	if movement_system is PathMovementSystem:
		drinking = DrinkSystem.new(movement_system as PathMovementSystem)
	movement_system.movement_blocked.connect(_on_movement_blocked)


func replace_target(character: CharacterData, target: Vector2) -> bool:
	if character == null or not character.is_alive:
		return false
	if not movement_system.set_target(character.id, target):
		return false
	_discard(character.id)
	queue_changed.emit(character.id)
	return true


func submit_build(actor: CharacterData, cell: Vector2i) -> String:
	var site: ConstructionSystem.Site = construction.sites.get(cell)
	if site == null or not construction.is_buildable(cell):
		return "Стройплощадка недоступна"
	if site.is_complete():
		return "Шалаш уже готов"
	var current: PendingQueue = _pending.get(actor.id)
	if current != null and current.build_cell == cell:
		return ""
	if site.bundles < ConstructionSystem.BUNDLES_REQUIRED and not actor.inventory.has_amount(InventoryData.PREPARED_BRANCHES, 1.0):
		return ConstructionSystem.NEED_FIRST_BUNDLE
	var target := GatherSystem.cell_center(construction.work_cell(cell))
	if actor.position.distance_to(target) <= GatherSystem.ARRIVAL_DISTANCE:
		movement_system.stop_character(actor.id)
	elif not movement_system.set_target(actor.id, target):
		return "Нет маршрута к стройплощадке"
	_discard(actor.id)
	var pending := PendingQueue.new(actor, target)
	pending.build_cell = cell
	_pending[actor.id] = pending
	queue_changed.emit(actor.id)
	return ""


func remove_building(actor_id: int, cell: Vector2i) -> String:
	var error := construction.removal_error(actor_id, cell)
	if not error.is_empty():
		return error
	for id in _pending.keys():
		var pending: PendingQueue = _pending.get(id)
		if pending != null and (pending.build_cell == cell or pending.hut_rest_cell == cell):
			cancel(id)
		elif pending != null and pending.resume_build == cell:
			pending.resume_build = ConstructionSystem.NO_SITE
			pending.policy_build = false
	construction.remove_site(cell)
	return ""


func submit_hut_rest(actor: CharacterData, cell: Vector2i, scheduled := false) -> String:
	var error := construction.hut_rest_error(actor.id, cell)
	if not error.is_empty():
		return error
	if not scheduled and actor.needs.get_value(CharacterNeeds.Need.ENERGY) >= 100.0:
		return "Бодрость уже полная"
	var current: PendingQueue = _pending.get(actor.id)
	if current != null and current.hut_rest_cell == cell:
		return ""
	var target := GatherSystem.cell_center(cell)
	if actor.position.distance_to(target) <= GatherSystem.ARRIVAL_DISTANCE:
		movement_system.stop_character(actor.id)
	elif not movement_system is PathMovementSystem or not (movement_system as PathMovementSystem).enter_hut(actor.id, target):
		return "Нет маршрута к шалашу"
	_discard(actor.id)
	var pending := PendingQueue.new(actor, target)
	pending.hut_rest_cell = cell
	_pending[actor.id] = pending
	construction.reserve_rest(actor.id, cell)
	queue_changed.emit(actor.id)
	return ""


func is_inside_hut(character_id: int) -> bool:
	var pending: PendingQueue = _pending.get(character_id)
	return pending != null and pending.hut_rest_cell != ConstructionSystem.NO_SITE and pending.recovery_action != null


func can_start_policy_recovery(character_id: int) -> bool:
	var pending: PendingQueue = _pending.get(character_id)
	return pending == null or (pending.recovery_action == null and pending.transfer == null
		and pending.hut_rest_cell == ConstructionSystem.NO_SITE and pending.craft_ticks_left == 0
		and pending.branch_ticks_left == 0 and pending.actions.size() < MAX_ACTIONS - 1)


func start_policy_recovery(actor: CharacterData, kind: int) -> bool:
	var previous: PendingQueue = _pending.get(actor.id)
	var pending := PendingQueue.new(actor, actor.position)
	var resume: CharacterAction
	if previous != null:
		pending.actions.assign(previous.actions)
		pending.resume_build = previous.build_cell
		pending.policy_build = previous.policy_build
		if previous.gather_action != null and previous.policy_stock_target == 0:
			resume = previous.gather_action
	if (resume == null and (previous == null or previous.policy_stock_target == 0)
		and pending.resume_build == ConstructionSystem.NO_SITE and movement_system.is_moving(actor.id)):
		resume = CharacterAction.new(CharacterAction.ActionType.MOVE, movement_system.get_target(actor.id))
	var action := CharacterAction.new(kind, actor.position)
	if kind == CharacterAction.ActionType.DRINK:
		var shore := drinking.nearest_shore(actor.position)
		action.source_cell = drinking.source_for_shore(shore)
		action.target_position = GatherSystem.cell_center(shore)
		if not _start_drink(pending, action).is_empty():
			return false
	else:
		_start_recovery(pending, action)
	if resume != null:
		resume.phase = CharacterAction.Phase.WAITING
		resume.gather_ticks = 0
		pending.actions.push_front(resume)
	pending.policy_recovery = true
	_pending[actor.id] = pending
	queue_changed.emit(actor.id)
	return true


func start_policy_build(actor: CharacterData, interrupt_gather: bool = false) -> bool:
	if not interrupt_gather and movement_system.is_moving(actor.id):
		return false
	for cell in construction.build_candidates(actor):
		if submit_build(actor, cell).is_empty():
			_pending[actor.id].policy_build = true
			return true
	return false


func disable_policy_build(character_id: int) -> void:
	var pending: PendingQueue = _pending.get(character_id)
	if pending == null or not pending.policy_build:
		return
	pending.policy_build = false
	pending.resume_build = ConstructionSystem.NO_SITE
	if pending.build_cell == ConstructionSystem.NO_SITE:
		return
	movement_system.stop_character(character_id)
	pending.build_cell = ConstructionSystem.NO_SITE
	_advance_queue(character_id, pending)


func start_policy_gather(actor: CharacterData, target: int, resource: int) -> bool:
	var remaining := target - floorf(actor.inventory.get_amount(resource))
	if gathering == null or remaining <= 0.0001:
		return false
	var origin := actor.get_cell(MovementSystem.TILE_SIZE)
	var attempts := 0
	for radius in range(GATHER_SEARCH_RADIUS + 1):
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var cell := origin + Vector2i(dx, dy)
				if not gathering.validate(cell, resource).is_empty():
					continue
				# Ждём полезную порцию, иначе первые ростки у ног постоянно
				# перехватывают работу у зрелого источника и следующих приоритетов.
				var useful := minf(remaining, minf(GatherSystem.MAX_AMOUNT, gathering.resources.get_capacity(cell.x, cell.y, resource)))
				if gathering.resources.get_amount(cell.x, cell.y, resource) < useful:
					continue
				if submit_gather(actor, cell, resource, false, remaining).is_empty():
					_pending[actor.id].policy_stock_target = target
					return true
				attempts += 1
				if attempts >= 4:
					return false
	return false


func trim_policy_gather(actor: CharacterData, target: int, resource: int) -> bool:
	var pending: PendingQueue = _pending.get(actor.id)
	if pending == null or pending.policy_stock_target == 0 or pending.gather_action.resource_type != resource:
		return false
	var remaining := target - floorf(actor.inventory.get_amount(resource))
	if remaining <= 0.0001:
		movement_system.stop_character(actor.id)
		pending.policy_stock_target = 0
		pending.gather_action = null
		_advance_queue(actor.id, pending)
		return true
	pending.policy_stock_target = target
	pending.gather_action.gather_limit = minf(remaining, GatherSystem.MAX_AMOUNT)
	return false


func disable_policy_recovery(character_id: int, kind: int) -> void:
	var pending: PendingQueue = _pending.get(character_id)
	if pending == null or not pending.policy_recovery or pending.recovery_action.action_type != kind:
		return
	movement_system.stop_character(character_id)
	pending.recovery_action = null
	pending.character.activity = CharacterData.Activity.IDLE
	_resume_policy_work(character_id, pending)


func _resume_policy_work(character_id: int, pending: PendingQueue) -> void:
	pending.policy_recovery = false
	var build_cell := pending.resume_build
	var automatic := pending.policy_build
	pending.resume_build = ConstructionSystem.NO_SITE
	pending.policy_build = false
	if build_cell != ConstructionSystem.NO_SITE:
		var waiting := pending.actions.duplicate()
		pending.actions.clear()
		var error := submit_build(pending.character, build_cell)
		if error.is_empty():
			_pending[character_id].actions.assign(waiting)
			_pending[character_id].policy_build = automatic
			return
		pending.actions.assign(waiting)
		action_failed.emit(character_id, "Стройка не возобновлена: " + error)
	_advance_queue(character_id, pending)


func _advance_hut_rest(id: int, pending: PendingQueue) -> void:
	var error := construction.hut_rest_error(id, pending.hut_rest_cell)
	if error.is_empty() and construction.rest_user(pending.hut_rest_cell) != id:
		error = "Место отдыха потеряно"
	if error.is_empty() and movement_system.is_moving(id) and pending.recovery_action == null:
		return
	if error.is_empty() and pending.character.position.distance_to(GatherSystem.cell_center(pending.hut_rest_cell)) > GatherSystem.ARRIVAL_DISTANCE:
		error = "Персонаж не у шалаша"
	if not error.is_empty():
		cancel(id)
		action_failed.emit(id, error)
		return
	if pending.recovery_action == null:
		_start_recovery(pending, CharacterAction.new(CharacterAction.ActionType.REST, pending.character.position))
		return
	_advance_recovery(id, pending, SimulationCore.TICK_INTERVAL)


func _advance_build(id: int, pending: PendingQueue) -> void:
	var site: ConstructionSystem.Site = construction.sites.get(pending.build_cell)
	if site != null and site.is_complete():
		movement_system.stop_character(id)
		pending.build_cell = ConstructionSystem.NO_SITE
		pending.policy_build = false
		_advance_queue(id, pending)
		return
	if movement_system.is_moving(id):
		return
	var error := construction.contribute(pending.character, pending.build_cell)
	if error.is_empty() and site != null and not site.is_complete():
		return
	pending.build_cell = ConstructionSystem.NO_SITE
	pending.policy_build = false
	_advance_queue(id, pending)
	if not error.is_empty():
		action_failed.emit(id, error)


func get_usable_chopper_id(actor: CharacterData) -> int:
	if item_system == null:
		return -1
	var id := item_system.equipped_id(actor.id)
	var item := item_system.get_item(id)
	return id if item != null and item.owner_id == actor.id and item.condition > 0 else -1


func submit_branch_work(actor: CharacterData, use_chopper: bool) -> String:
	var current: PendingQueue = _pending.get(actor.id)
	if current != null and current.branch_ticks_left > 0:
		return "Подготовка веток уже идёт"
	if not actor.inventory.has_amount(ResourceData.ResourceType.WOOD, 1.0):
		return "Не хватает веток для связки"
	var tool := get_usable_chopper_id(actor) if use_chopper else -1
	if use_chopper and tool < 0:
		return "Возьми исправное рубило в правую руку"
	_discard(actor.id)
	movement_system.stop_character(actor.id)
	var pending := PendingQueue.new(actor, actor.position)
	pending.branch_ticks_left = actor.work_ticks(&"craft", CHOPPER_BRANCH_TICKS if use_chopper else MANUAL_BRANCH_TICKS)
	pending.branch_tool_id = tool
	_pending[actor.id] = pending
	queue_changed.emit(actor.id)
	return ""


func _advance_branch_work(id: int, pending: PendingQueue) -> void:
	if pending.branch_tool_id > 0 and get_usable_chopper_id(pending.character) != pending.branch_tool_id:
		pending.branch_ticks_left = 0
		_advance_queue(id, pending)
		action_failed.emit(id, "Подготовка остановлена: рубило больше не в руке")
		return
	pending.branch_ticks_left -= 1
	if pending.branch_ticks_left > 0:
		return
	var completed := pending.character.inventory.prepare_branch_bundle()
	if completed:
		if pending.branch_tool_id > 0:
			var tool := item_system.get_item(pending.branch_tool_id)
			pending.character.record_use(InventoryData.KIND_COUNT)
			tool.condition = maxi(0, tool.condition - 4)
			item_system.revision += 1
		pending.character.practice(&"craft")
		pending.character.record_use(ResourceData.ResourceType.WOOD)
		_unlock(pending, &"bundles")
	_advance_queue(id, pending)
	if completed:
		branch_work_finished.emit(id)
	else:
		action_failed.emit(id, "Не удалось сделать связку из веток")


func _unlock(pending: PendingQueue, key: StringName) -> void:
	if policy_players == null or pending.routine != 0:
		return
	var owner := policy_players.get_player(policy_players.get_character_owner(pending.character.id))
	if owner != null:
		owner.unlocked_automation[key] = true


func submit_survival(actor: CharacterData, kind: int, cell: Vector2i = SurvivalSystem.NONE) -> String:
	var current: PendingQueue = _pending.get(actor.id)
	if current != null and current.craft_ticks_left > 0:
		return "Дождись завершения текущей работы"
	var error := survival.reason(actor, kind, cell)
	if not error.is_empty():
		return error
	var destination := actor.position
	if cell != SurvivalSystem.NONE and (cell - actor.get_cell() not in SurvivalSystem.OFFSETS or cell == actor.get_cell()):
		for offset: Vector2i in [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP,
				Vector2i(1,1), Vector2i(-1,1), Vector2i(1,-1), Vector2i(-1,-1)]:
			var candidate := GatherSystem.cell_center(cell + offset)
			if movement_system.is_position_walkable(candidate) and movement_system.set_target(actor.id, candidate):
				destination = candidate
				break
		if destination == actor.position:
			return "Не удалось подойти к цели"
	else:
		movement_system.stop_character(actor.id)
	_discard(actor.id)
	var pending := PendingQueue.new(actor, destination)
	pending.craft_ticks_left = _craft_duration(actor, kind)
	pending.survival_cell = cell
	pending.survival_kind = kind
	_pending[actor.id] = pending
	queue_changed.emit(actor.id)
	return ""


func submit_craft(actor: CharacterData, probe: bool = false) -> String:
	var current: PendingQueue = _pending.get(actor.id)
	if current != null and current.craft_ticks_left > 0:
		return "Рубило уже изготавливается"
	if probe and actor.knows_stone_chopper:
		return "Способ изготовления рубила уже известен"
	if not probe and not actor.knows_stone_chopper:
		return "Сначала попробуй обработать камень"
	if not actor.inventory.has_amount(ResourceData.ResourceType.STONE, CHOPPER_STONE):
		return "Для рубила нужна 1 ед. камня"
	if item_system == null or not item_system.can_create_item():
		return "Невозможно создать экземпляр рубила"
	_discard(actor.id)
	movement_system.stop_character(actor.id)
	var pending := PendingQueue.new(actor, actor.position)
	pending.craft_ticks_left = _craft_duration(actor, -1)
	pending.craft_is_probe = probe
	_pending[actor.id] = pending
	queue_changed.emit(actor.id)
	return ""


func _craft_duration(actor: CharacterData, kind: int) -> int:
	match kind:
		SurvivalOrder.EAT, SurvivalOrder.EAT_RAW: return ceili(RecoveryActionSystem.EATING_DURATION / SimulationCore.TICK_INTERVAL)
		SurvivalOrder.FEED, SurvivalOrder.LOG: return 10
		SurvivalOrder.CUT: return actor.work_ticks(&"woodcutting", CRAFT_TICKS)
		_: return actor.work_ticks(&"craft", CRAFT_TICKS)


func _advance_craft(id: int, pending: PendingQueue) -> void:
	if movement_system.is_moving(id):
		return
	pending.craft_ticks_left -= 1
	if pending.craft_ticks_left > 0:
		return
	if pending.survival_kind >= 0:
		var kind := pending.survival_kind
		var result := survival.finish(pending.character, kind, pending.survival_cell)
		pending.survival_cell = SurvivalSystem.NONE
		if result.is_empty():
			match kind:
				SurvivalOrder.CUT:
					pending.character.practice(&"woodcutting")
					_unlock(pending, &"timber")
				SurvivalOrder.FEED, SurvivalOrder.LOG:
					_unlock(pending, &"night_fire")
				SurvivalOrder.DRILL:
					_unlock(pending, &"drill")
					pending.character.practice(&"craft")
				SurvivalOrder.COOK, SurvivalOrder.LIGHT, SurvivalOrder.HEARTH:
					pending.character.practice(&"craft")
			survival_finished.emit(id, kind)
		pending.survival_kind = -1
		_advance_queue(id, pending)
		if not result.is_empty():
			action_failed.emit(id, result)
		return
	var error := ""
	var item_id := -1
	if not item_system.can_create_item():
		error = "Невозможно создать экземпляр рубила"
	elif not pending.character.inventory.remove(ResourceData.ResourceType.STONE, CHOPPER_STONE):
		error = "Не удалось списать камень для рубила"
	else:
		# После проверки вместимости создание синхронно и не вызывает внешних обработчиков.
		item_id = item_system.create_stone_chopper(pending.character, CHOPPER_QUALITY)
		if item_id < 0:
			pending.character.inventory.add(ResourceData.ResourceType.STONE, CHOPPER_STONE)
			error = "Не удалось изготовить рубило"
	if error.is_empty():
		if pending.craft_is_probe:
			pending.character.knows_stone_chopper = true
		pending.character.practice(&"craft")
		pending.character.record_use(ResourceData.ResourceType.STONE)
		_unlock(pending, &"chopper")
	_advance_queue(id, pending)
	if error.is_empty():
		craft_finished.emit(id, item_id)
	else:
		action_failed.emit(id, error)


func submit_transfer(actor: CharacterData, command: ItemCommand) -> String:
	var recipient := movement_system.registry.get_character(command.recipient_id)
	var error := _validate_transfer(actor, recipient, command)
	if not error.is_empty():
		return error
	if _within_transfer_reach(actor.position, recipient.position):
		error = _deliver(actor, recipient, command)
		if error.is_empty():
			cancel(actor.id)
		return error
	var pending := PendingQueue.new(actor, actor.position)
	pending.transfer = command
	if not _route_to_recipient(pending, recipient):
		return "Нет маршрута к получателю"
	_discard(actor.id)
	_pending[actor.id] = pending
	queue_changed.emit(actor.id)
	return ""


func _validate_transfer(actor: CharacterData, recipient: CharacterData, command: ItemCommand) -> String:
	if recipient == null or not recipient.is_alive or actor.id == recipient.id:
		return "Получатель недоступен"
	if command.resource_type != -1:
		if not actor.inventory.has_amount(command.resource_type, command.amount):
			return "Не хватает ресурса для передачи"
	else:
		var item := item_system.get_item(command.item_id)
		if item == null or item.owner_id != actor.id:
			return "Предмет отсутствует у персонажа"
	return ""


func _deliver(actor: CharacterData, recipient: CharacterData, command: ItemCommand) -> String:
	var error := ""
	if command.resource_type == -1:
		error = item_system.apply(actor, command.item_id, ItemSystem.Action.TRANSFER, recipient)
	elif not actor.inventory.transfer_to(recipient.inventory, command.resource_type, command.amount):
		error = "Не удалось передать ресурс"
	if error.is_empty():
		transfer_finished.emit(actor.id, recipient.id)
	return error


func _within_transfer_reach(origin: Vector2, target: Vector2) -> bool:
	var distance := origin.distance_to(target)
	if distance > ItemSystem.TRANSFER_DISTANCE:
		return false
	var steps := maxi(1, ceili(distance / MovementSystem.MAX_MOVEMENT_STEP))
	var previous := origin
	for index in range(1, steps + 1):
		var point := origin.lerp(target, float(index) / steps)
		if not movement_system._is_step_walkable(previous, point):
			return false
		previous = point
	return true


func _route_to_recipient(pending: PendingQueue, recipient: CharacterData) -> bool:
	var cell := recipient.get_cell(MovementSystem.TILE_SIZE)
	for offset: Vector2i in [Vector2i.ZERO, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN,
		Vector2i(-1, -1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(1, 1)]:
		var target := GatherSystem.cell_center(cell + offset)
		if not movement_system.is_position_walkable(target) or not _within_transfer_reach(target, recipient.position):
			continue
		if movement_system.set_target(pending.character.id, target):
			pending.expected_target = target
			return true
	return false


func _advance_transfer(id: int, pending: PendingQueue) -> void:
	var recipient := movement_system.registry.get_character(pending.transfer.recipient_id)
	var error := _validate_transfer(pending.character, recipient, pending.transfer)
	if error.is_empty():
		if _within_transfer_reach(pending.character.position, recipient.position):
			error = _deliver(pending.character, recipient, pending.transfer)
		else:
			if movement_system.is_moving(id) and _within_transfer_reach(pending.expected_target, recipient.position):
				return
			if _route_to_recipient(pending, recipient):
				return
			error = "Нет маршрута к получателю"
	movement_system.stop_character(id)
	pending.transfer = null
	_advance_queue(id, pending)
	if not error.is_empty():
		action_failed.emit(id, error)


func append_target(character: CharacterData, target: Vector2) -> bool:
	if character == null or not character.is_alive or not movement_system.is_position_walkable(target):
		return false
	var action := CharacterAction.new(CharacterAction.ActionType.MOVE, target)
	if get_action_count(character.id) == 0:
		return replace_target(character, target)
	if get_action_count(character.id) >= MAX_ACTIONS or not _can_plan(character, target):
		return false
	_append(character, action)
	return true


func submit_gather(
	character: CharacterData, cell: Vector2i, resource_type: int, append: bool,
	limit: float = GatherSystem.MAX_AMOUNT, repeat_collection: bool = false
) -> String:
	if character == null or not character.is_alive:
		return "Персонаж мёртв"
	if gathering == null:
		return "Сбор ресурсов недоступен"
	if not is_finite(limit) or limit < GatherSystem.MAX_AMOUNT:
		return "Недопустимый объём сбора"
	var error: String = gathering.validate(cell, resource_type)
	if not error.is_empty():
		return error
	var action := CharacterAction.new(CharacterAction.ActionType.GATHER, GatherSystem.cell_center(cell))
	action.source_cell = cell
	action.resource_type = resource_type
	action.gather_limit = minf(limit, GatherSystem.MAX_AMOUNT)
	action.repeat_gather = repeat_collection

	if append and get_action_count(character.id) > 0:
		if get_action_count(character.id) >= MAX_ACTIONS:
			return "Очередь действий переполнена"
		if not _can_plan(character, action.target_position):
			return NO_GATHER_ROUTE
		_append(character, action)
		return ""

	var pending := PendingQueue.new(character, action.target_position)
	error = _start_gather(pending, action)
	if not error.is_empty():
		return error
	_discard(character.id)
	_pending[character.id] = pending
	queue_changed.emit(character.id)
	return ""


func _can_plan(character: CharacterData, target: Vector2) -> bool:
	var path_movement := movement_system as PathMovementSystem
	if path_movement == null:
		return true
	return not path_movement.navigation.find_path(_last_planned_position(character), target).is_empty()


func _last_planned_position(character: CharacterData) -> Vector2:
	var targets: PackedVector2Array = get_queued_targets(character.id)
	return targets[-1] if not targets.is_empty() else character.position


func submit_drink(character: CharacterData, source: Vector2i, append: bool,
	npc_shore: Vector2i = WaterMap.INVALID_CELL) -> String:
	if character == null or not character.is_alive:
		return "Персонаж мёртв"
	if drinking == null:
		return "Питьё недоступно"
	var error: String = drinking.source_error(source)
	if not error.is_empty():
		return error
	var waiting: bool = append and get_action_count(character.id) > 0
	if waiting and get_action_count(character.id) >= MAX_ACTIONS:
		return "Очередь действий переполнена"
	var origin: Vector2 = _last_planned_position(character) if waiting else character.position
	var autonomous: bool = npc_shore != WaterMap.INVALID_CELL
	var shore: Vector2i = npc_shore if autonomous else drinking.find_shore(origin, source)
	if not drinking.valid_shore(source, shore):
		return "Нет маршрута к берегу пресной воды"
	var action := CharacterAction.new(CharacterAction.ActionType.DRINK, GatherSystem.cell_center(shore))
	action.source_cell = source
	if waiting:
		_append(character, action)
		return ""
	var pending := PendingQueue.new(character, action.target_position)
	pending.autonomous_recovery = autonomous
	error = _start_drink(pending, action)
	if not error.is_empty():
		return error
	_discard(character.id)
	_pending[character.id] = pending
	queue_changed.emit(character.id)
	return ""


func _start_drink(pending: PendingQueue, action: CharacterAction) -> String:
	var shore := Vector2i((action.target_position / MovementSystem.TILE_SIZE).floor())
	if not drinking.valid_shore(action.source_cell, shore):
		return "Источник пресной воды или берег недоступен"
	var character: CharacterData = pending.character
	if character.position.distance_to(action.target_position) > GatherSystem.ARRIVAL_DISTANCE:
		if not movement_system.set_target(character.id, action.target_position):
			return "Нет маршрута к берегу пресной воды"
	else:
		movement_system.stop_character(character.id)
	pending.expected_target = action.target_position
	pending.recovery_action = action
	action.phase = CharacterAction.Phase.TRAVEL
	return ""


func submit_recovery(character: CharacterData, kind: int, append: bool, autonomous: bool = false) -> String:
	var error: String = RecoveryActionSystem.validate(character, kind)
	if not error.is_empty():
		return error
	var action := CharacterAction.new(kind, character.position)
	if append and get_action_count(character.id) > 0:
		if get_action_count(character.id) >= MAX_ACTIONS:
			return "Очередь действий переполнена"
		_append(character, action)
		return ""
	_discard(character.id)
	var pending := PendingQueue.new(character, character.position)
	pending.autonomous_recovery = autonomous
	_start_recovery(pending, action)
	_pending[character.id] = pending
	queue_changed.emit(character.id)
	return ""


func _start_recovery(pending: PendingQueue, action: CharacterAction) -> void:
	movement_system.stop_character(pending.character.id)
	action.target_position = pending.character.position
	pending.expected_target = action.target_position
	pending.recovery_action = action
	RecoveryActionSystem.start(pending.character, action)


func get_recovery_action(character_id: int) -> CharacterAction:
	var pending: PendingQueue = _pending.get(character_id)
	return null if pending == null else pending.recovery_action


# Для NPC сохраняем порядок тика: восстановление перед новым решением ИИ.
func advance_npc_recovery(character_id: int, delta: float) -> bool:
	var pending: PendingQueue = _pending.get(character_id)
	if pending == null or not pending.autonomous_recovery or pending.recovery_action == null:
		return true
	return _advance_recovery(character_id, pending, delta)


func _leave_for_fire(pending: PendingQueue) -> bool:
	var actor := pending.character
	if pending.hut_rest_cell == ConstructionSystem.NO_SITE or survival == null or not pending.actions.is_empty():
		return false
	if actor.needs.get_value(CharacterNeeds.Need.ENERGY) < 100.0:
		return false
	var fire := survival.nearby(actor, false)
	if fire == SurvivalSystem.NONE:
		return false
	for offset: Vector2i in [Vector2i.DOWN, Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP,
			Vector2i(1,1), Vector2i(-1,1), Vector2i(1,-1), Vector2i(-1,-1)]:
		var seat := fire + offset
		if construction.sites.has(seat) or survival.fires.has(seat) or survival.hearths.has(seat):
			continue
		var point := GatherSystem.cell_center(seat)
		if not movement_system.is_position_walkable(point) or not movement_system.set_target(actor.id, point):
			continue
		construction.release_rest(actor.id, pending.hut_rest_cell)
		pending.hut_rest_cell = ConstructionSystem.NO_SITE
		pending.recovery_action = null
		pending.seated_by = fire
		pending.expected_target = point
		queue_changed.emit(actor.id)
		rest_completed.emit(actor.id)
		return true
	return false


func _advance_recovery(character_id: int, pending: PendingQueue, delta: float) -> bool:
	var action: CharacterAction = pending.recovery_action
	var error: String
	if action.action_type == CharacterAction.ActionType.DRINK:
		error = _advance_drink(pending.character, action, delta)
	else:
		var rate := ConstructionSystem.HUT_REST_RATE if pending.hut_rest_cell != ConstructionSystem.NO_SITE else RecoveryActionSystem.REST_RECOVERY_RATE
		# Ночью сохраняем бронь шалаша или место сна до утра, даже при полной
		# бодрости. Распорядок не продлевает команды игрока и его автодействия.
		var sleep_until_morning := (action.action_type == CharacterAction.ActionType.REST
			and (pending.routine != 0 or (night_rest and policy_players != null and policy_players.get_character_owner(character_id) == -1))
			and not pending.character.needs.is_critical(CharacterNeeds.Need.SATIETY)
			and not pending.character.needs.is_critical(CharacterNeeds.Need.HYDRATION))
		if sleep_until_morning:
			# About 77 points in eight hours indoors, including basal fatigue.
			rate = 0.23 if pending.hut_rest_cell != ConstructionSystem.NO_SITE else 0.20
		error = RecoveryActionSystem.advance(pending.character, action, delta, rate, sleep_until_morning)
	if error.is_empty() and action.action_type == CharacterAction.ActionType.REST and _leave_for_fire(pending):
		return false
	if error.is_empty() and action.phase != CharacterAction.Phase.COMPLETED:
		return false
	if error.is_empty() and not pending.autonomous_recovery and _needs_another_recovery_cycle(pending.character, action):
		RecoveryActionSystem.start(pending.character, action)
		return false
	pending.recovery_action = null
	pending.character.activity = CharacterData.Activity.IDLE
	if pending.hut_rest_cell != ConstructionSystem.NO_SITE:
		construction.release_rest(character_id, pending.hut_rest_cell)
		pending.hut_rest_cell = ConstructionSystem.NO_SITE
	if pending.policy_recovery:
		_resume_policy_work(character_id, pending)
	else:
		_advance_queue(character_id, pending)
	if not error.is_empty():
		action_failed.emit(character_id, error)
	elif action.action_type == CharacterAction.ActionType.REST:
		rest_completed.emit(character_id)
	if action.action_type == CharacterAction.ActionType.DRINK:
		drink_finished.emit(character_id)
	return true


func _needs_another_recovery_cycle(character: CharacterData, action: CharacterAction) -> bool:
	match action.action_type:
		CharacterAction.ActionType.REST:
			return character.needs.get_value(CharacterNeeds.Need.ENERGY) < 100.0
		CharacterAction.ActionType.DRINK:
			return character.needs.get_value(CharacterNeeds.Need.HYDRATION) < 100.0
		CharacterAction.ActionType.EAT:
			return character.needs.get_value(CharacterNeeds.Need.SATIETY) < 100.0 \
				and RecoveryActionSystem.food_amount(character) > 0.0
	return false


func _advance_drink(character: CharacterData, action: CharacterAction, delta: float) -> String:
	if action.phase == CharacterAction.Phase.TRAVEL and movement_system.is_moving(character.id):
		return ""
	var shore: Vector2i = character.get_cell(MovementSystem.TILE_SIZE)
	if (character.position.distance_to(action.target_position) > GatherSystem.ARRIVAL_DISTANCE
		or not drinking.valid_shore(action.source_cell, shore)):
		action.phase = CharacterAction.Phase.FAILED
		return "Персонаж не находится у пресной воды"
	if action.phase == CharacterAction.Phase.TRAVEL:
		RecoveryActionSystem.start(character, action)
		return ""
	return RecoveryActionSystem.advance(character, action, delta)


func _append(character: CharacterData, action: CharacterAction) -> void:
	var pending: PendingQueue = _pending.get(character.id)
	if pending == null:
		pending = PendingQueue.new(character, movement_system.get_target(character.id))
		_pending[character.id] = pending
	pending.actions.append(action)
	queue_changed.emit(character.id)


func _start_gather(pending: PendingQueue, action: CharacterAction) -> String:
	var error: String = gathering.validate(action.source_cell, action.resource_type)
	if not error.is_empty():
		return error
	var character: CharacterData = pending.character
	if character.position.distance_to(action.target_position) > GatherSystem.ARRIVAL_DISTANCE:
		if not movement_system.set_target(character.id, action.target_position):
			return NO_GATHER_ROUTE
	else:
		movement_system.stop_character(character.id)
	pending.gather_action = action
	pending.expected_target = action.target_position
	action.phase = CharacterAction.Phase.TRAVEL
	return ""


func _continue_gather(pending: PendingQueue, action: CharacterAction) -> bool:
	var origin := action.source_cell
	if (action.phase == CharacterAction.Phase.COMPLETED
		and gathering.resources.get_amount(origin.x, origin.y, action.resource_type) >= 1.0):
		action.gather_ticks = 0
		action.phase = CharacterAction.Phase.GATHER
		return true
	var next := CharacterAction.new(CharacterAction.ActionType.GATHER, action.target_position)
	next.resource_type = action.resource_type
	next.gather_limit = action.gather_limit
	next.repeat_gather = true
	# Check only nearby deposits so exhausting one cell cannot trigger a map-wide search.
	for radius in range(1, GATHER_SEARCH_RADIUS + 1):
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				next.source_cell = origin + Vector2i(dx, dy)
				if gathering.resources.get_amount(next.source_cell.x, next.source_cell.y, next.resource_type) < 1.0:
					continue
				next.target_position = GatherSystem.cell_center(next.source_cell)
				if _start_gather(pending, next).is_empty():
					return true
	return false


func cancel(character_id: int) -> void:
	_discard(character_id)
	movement_system.stop_character(character_id)
	queue_changed.emit(character_id)


func _discard(character_id: int) -> void:
	var pending: PendingQueue = _pending.get(character_id)
	if pending == null:
		return
	if pending.hut_rest_cell != ConstructionSystem.NO_SITE:
		construction.release_rest(character_id, pending.hut_rest_cell)
	if pending.gather_action != null:
		pending.gather_action.phase = CharacterAction.Phase.CANCELLED
	if pending.recovery_action != null:
		pending.recovery_action.phase = CharacterAction.Phase.CANCELLED
		if pending.character.activity in [CharacterData.Activity.EATING, CharacterData.Activity.SLEEPING, CharacterData.Activity.DRINKING]:
			pending.character.activity = CharacterData.Activity.IDLE
	for action in pending.actions:
		action.phase = CharacterAction.Phase.CANCELLED
	_pending.erase(character_id)


func get_action_count(character_id: int) -> int:
	var pending: PendingQueue = _pending.get(character_id)
	if pending == null:
		return int(movement_system.is_moving(character_id))
	return int(pending.seated_by != SurvivalSystem.NONE or pending.gather_action != null or pending.recovery_action != null or pending.transfer != null or pending.craft_ticks_left > 0 or pending.branch_ticks_left > 0 or pending.build_cell != ConstructionSystem.NO_SITE or pending.hut_rest_cell != ConstructionSystem.NO_SITE
		or movement_system.is_moving(character_id)) + pending.actions.size()


func get_queued_targets(character_id: int) -> PackedVector2Array:
	var targets := PackedVector2Array()
	var pending: PendingQueue = _pending.get(character_id)
	if movement_system.is_moving(character_id):
		targets.append(movement_system.get_target(character_id))
	elif pending != null and pending.gather_action != null:
		targets.append(pending.expected_target)
	if pending != null:
		for action in pending.actions:
			if not RecoveryActionSystem.supports(action.action_type) or action.action_type == CharacterAction.ActionType.DRINK:
				targets.append(action.target_position)
	return targets


func get_gather_text(character_id: int) -> String:
	var pending: PendingQueue = _pending.get(character_id)
	if pending == null:
		return ""
	var action: CharacterAction = pending.gather_action
	if action != null:
		var prefix := "Авто: " if pending.policy_stock_target > 0 else ""
		match action.phase:
			CharacterAction.Phase.TRAVEL:
				return prefix + "Движение к источнику"
			CharacterAction.Phase.GATHER:
				return prefix + ("%s — %d%%" % [
					GatherSystem.ACTION_NAMES[action.resource_type],
					roundi(100.0 * action.gather_ticks / GatherSystem.cycle_ticks(pending.character)),
				])
	for waiting in pending.actions:
		if waiting.action_type == CharacterAction.ActionType.GATHER:
			return "Сбор в очереди · ожидание"
	return ""


# Presentation reads the actual action without parsing localized labels.
func current_resource(character_id: int) -> int:
	var pending: PendingQueue = _pending.get(character_id)
	if pending == null:
		return -1
	if pending.survival_kind == SurvivalOrder.EAT_RAW:
		return RecoveryActionSystem.FOOD
	if pending.survival_kind == SurvivalOrder.EAT:
		return InventoryData.BAKED_ROOTS
	if pending.recovery_action != null and pending.recovery_action.action_type == CharacterAction.ActionType.EAT:
		if pending.character.inventory.get_amount(InventoryData.BAKED_ROOTS) > 0.0:
			return InventoryData.BAKED_ROOTS
		return RecoveryActionSystem.FOOD
	if pending.gather_action == null or pending.gather_action.phase != CharacterAction.Phase.GATHER:
		return -1
	return pending.gather_action.resource_type


func current_visual(character_id: int) -> StringName:
	var pending: PendingQueue = _pending.get(character_id)
	if pending == null or movement_system.is_moving(character_id):
		return &"idle"
	if pending.build_cell != ConstructionSystem.NO_SITE:
		return &"construction"
	if pending.branch_ticks_left > 0:
		return &"bundle_tool" if pending.branch_tool_id > 0 else &"bundle"
	if pending.craft_ticks_left > 0:
		match pending.survival_kind:
			-1: return &"chopper"
			SurvivalOrder.CUT: return &"cut"
			SurvivalOrder.DRILL: return &"drill"
			SurvivalOrder.COOK: return &"cook"
			SurvivalOrder.HEARTH, SurvivalOrder.LIGHT, SurvivalOrder.FEED, SurvivalOrder.LOG: return &"fire"
	return current_work(character_id)


func current_work(character_id: int) -> StringName:
	var pending: PendingQueue = _pending.get(character_id)
	if pending != null and pending.seated_by != SurvivalSystem.NONE and not movement_system.is_moving(character_id):
		return &"rest"
	if pending == null:
		return &"idle"
	if pending.survival_kind in [SurvivalOrder.EAT, SurvivalOrder.EAT_RAW]:
		return &"eat"
	if pending.craft_ticks_left > 0 or pending.branch_ticks_left > 0 or pending.build_cell != ConstructionSystem.NO_SITE:
		return &"craft"
	var action := pending.recovery_action
	if action != null and action.phase != CharacterAction.Phase.TRAVEL:
		match action.action_type:
			CharacterAction.ActionType.DRINK: return &"drink"
			CharacterAction.ActionType.EAT: return &"eat"
			CharacterAction.ActionType.REST: return &"rest"
	if pending.gather_action != null and pending.gather_action.phase == CharacterAction.Phase.GATHER:
		return &"gather"
	return &"idle"


func get_activity_text(character_id: int) -> String:
	var pending: PendingQueue = _pending.get(character_id)
	if pending != null and pending.hut_rest_cell != ConstructionSystem.NO_SITE:
		return "Идёт отдыхать в шалаш" if pending.recovery_action == null else "Отдых в шалаше"
	if pending != null and pending.build_cell != ConstructionSystem.NO_SITE:
		if movement_system.is_moving(character_id):
			return "Идёт к стройплощадке"
		return construction.describe(pending.build_cell)
	if pending != null and pending.transfer != null:
		return "Идёт передавать предметы"
	if pending != null and pending.craft_ticks_left > 0:
		var title := "Пробует обработать камень" if pending.craft_is_probe else "Изготавливает рубило"
		if pending.survival_kind >= 0:
			title = SurvivalOrder.LABELS[pending.survival_kind]
		if movement_system.is_moving(character_id):
			return "Идёт к цели · " + title
		var duration := _craft_duration(pending.character, pending.survival_kind)
		return "%s — %d%%" % [title, maxf(0.0, 100.0 * (duration - pending.craft_ticks_left) / duration)]
	if pending != null and pending.branch_ticks_left > 0:
		var duration := pending.character.work_ticks(&"craft", CHOPPER_BRANCH_TICKS if pending.branch_tool_id > 0 else MANUAL_BRANCH_TICKS)
		return "Подготовка веток — %d%%" % (100.0 * (duration - pending.branch_ticks_left) / duration)
	var recovery: CharacterAction = get_recovery_action(character_id)
	if recovery != null:
		var prefix := "Авто: " if pending.policy_recovery else ""
		if recovery.action_type == CharacterAction.ActionType.DRINK:
			if recovery.phase == CharacterAction.Phase.TRAVEL:
				return prefix + "Идёт к воде"
			return prefix + ("Пьёт воду — %d%%" % clampi(roundi(100.0 * (1.0 - recovery.remaining / RecoveryActionSystem.DRINK_DURATION)), 0, 100))
		return prefix + ("Приём пищи" if recovery.action_type == CharacterAction.ActionType.EAT else "Отдых")
	return get_gather_text(character_id)


# Вызывается после движения. Перебираются только активные очереди.
func update() -> void:
	if _pending.is_empty():
		return
	for character_id in _pending.keys():
		var pending: PendingQueue = _pending.get(character_id)
		if pending == null:
			continue
		if not pending.character.is_alive:
			cancel(character_id)
			continue
		if pending.seated_by != SurvivalSystem.NONE:
			var needs := pending.character.needs
			if not survival.fires.has(pending.seated_by) or needs.get_value(CharacterNeeds.Need.ENERGY) <= 90.0 or needs.is_critical(CharacterNeeds.Need.SATIETY) or needs.is_critical(CharacterNeeds.Need.HYDRATION):
				pending.seated_by = SurvivalSystem.NONE
				pending.routine = 0
				_advance_queue(character_id, pending)
			continue
		if pending.transfer != null:
			_advance_transfer(character_id, pending)
			continue
		if pending.craft_ticks_left > 0:
			_advance_craft(character_id, pending)
			continue
		if pending.branch_ticks_left > 0:
			_advance_branch_work(character_id, pending)
			continue
		if pending.build_cell != ConstructionSystem.NO_SITE:
			_advance_build(character_id, pending)
			continue
		if pending.hut_rest_cell != ConstructionSystem.NO_SITE:
			_advance_hut_rest(character_id, pending)
			continue
		if pending.recovery_action != null:
			if not pending.autonomous_recovery or pending.recovery_action.action_type == CharacterAction.ActionType.DRINK:
				_advance_recovery(character_id, pending, SimulationCore.TICK_INTERVAL)
			continue
		if pending.gather_action != null:
			if pending.policy_stock_target > 0 and trim_policy_gather(pending.character, pending.policy_stock_target, pending.gather_action.resource_type):
				continue
			var action := pending.gather_action
			if action.repeat_gather and policy_players != null:
				var owner := policy_players.get_player(policy_players.get_character_owner(character_id))
				if owner != null:
					var target: int = owner.stock_targets.get(action.resource_type, 0)
					var left := target - floorf(pending.character.inventory.get_amount(action.resource_type))
					if target > 0 and left <= 0.0001:
						movement_system.stop_character(character_id)
						pending.gather_action = null
						_advance_queue(character_id, pending)
						gather_finished.emit(character_id, "")
						continue
					action.gather_limit = minf(left, GatherSystem.MAX_AMOUNT) if target > 0 else GatherSystem.MAX_AMOUNT
			var error := ""
			if (action.phase == CharacterAction.Phase.TRAVEL
				and gathering.resources.get_amount(action.source_cell.x, action.source_cell.y, action.resource_type) < 1.0):
				action.phase = CharacterAction.Phase.FAILED
				movement_system.stop_character(character_id)
				error = "Источник исчерпан"
			else:
				error = gathering.advance(pending.character, action)
			if error.is_empty() and pending.gather_action.phase != CharacterAction.Phase.COMPLETED:
				continue
			if action.repeat_gather and pending.actions.is_empty() and (error.is_empty() or error == "Источник исчерпан"):
				if _continue_gather(pending, action):
					continue
				error = "Поблизости больше нет доступных источников"
			pending.gather_action = null
			pending.policy_stock_target = 0
			_advance_queue(character_id, pending)
			if not error.is_empty():
				action_failed.emit(character_id, error)
			gather_finished.emit(character_id, error)
			continue
		elif movement_system.is_moving(character_id):
			continue
		elif pending.character.position.distance_to(pending.expected_target) > GatherSystem.ARRIVAL_DISTANCE:
			_discard(character_id)
			queue_changed.emit(character_id)
			continue
		_advance_queue(character_id, pending)


func _advance_queue(character_id: int, pending: PendingQueue) -> void:
	pending.routine = 0
	while not pending.actions.is_empty():
		var action: CharacterAction = pending.actions.pop_front()
		if action.action_type == CharacterAction.ActionType.GATHER:
			var error: String = _start_gather(pending, action)
			if not error.is_empty():
				action.phase = CharacterAction.Phase.FAILED
				action_failed.emit(character_id, error)
				continue
		elif action.action_type == CharacterAction.ActionType.DRINK:
			var error: String = _start_drink(pending, action)
			if not error.is_empty():
				action.phase = CharacterAction.Phase.FAILED
				action_failed.emit(character_id, error)
				continue
		elif RecoveryActionSystem.supports(action.action_type):
			var error: String = RecoveryActionSystem.validate(pending.character, action.action_type)
			if not error.is_empty():
				action.phase = CharacterAction.Phase.FAILED
				action_failed.emit(character_id, error)
				continue
			_start_recovery(pending, action)
		elif movement_system.set_target(character_id, action.target_position):
			pending.expected_target = action.target_position
			if pending.actions.is_empty():
				_pending.erase(character_id)
		else:
			_discard(character_id)
			action_failed.emit(character_id, "Нет маршрута к следующей цели")
		queue_changed.emit(character_id)
		return
	_pending.erase(character_id)
	queue_changed.emit(character_id)


func _on_movement_blocked(character_id: int) -> void:
	var pending: PendingQueue = _pending.get(character_id)
	if pending != null and pending.policy_recovery:
		action_failed.emit(character_id, "Авто: маршрут к воде заблокирован")
		disable_policy_recovery(character_id, CharacterAction.ActionType.DRINK)
		return
	var was_gathering: bool = pending != null and pending.gather_action != null
	var was_drinking: bool = (pending != null and pending.recovery_action != null
		and pending.recovery_action.action_type == CharacterAction.ActionType.DRINK)
	var was_transferring := pending != null and pending.transfer != null
	var was_building := pending != null and pending.build_cell != ConstructionSystem.NO_SITE
	var was_hut_resting := pending != null and pending.hut_rest_cell != ConstructionSystem.NO_SITE
	_discard(character_id)
	if was_gathering:
		var error: String = "Маршрут к источнику заблокирован"
		action_failed.emit(character_id, error)
		gather_finished.emit(character_id, error)
	elif was_drinking:
		action_failed.emit(character_id, "Маршрут к воде заблокирован")
		drink_finished.emit(character_id)
	elif was_transferring:
		action_failed.emit(character_id, "Маршрут к получателю заблокирован")
	elif was_building:
		action_failed.emit(character_id, "Маршрут к стройплощадке заблокирован")
	elif was_hut_resting:
		action_failed.emit(character_id, "Маршрут к шалашу заблокирован")
	queue_changed.emit(character_id)
