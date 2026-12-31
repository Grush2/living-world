class_name CommandProcessor
extends RefCounted

const ItemSystem = preload("res://simulation/characters/item_system.gd")
const ItemCommand = preload("res://simulation/commands/item_command.gd")
const CraftCommand = preload("res://simulation/commands/craft_command.gd")
const PrepareBranchesCommand = preload("res://simulation/commands/prepare_branches_command.gd")
const BuildCommand = preload("res://simulation/commands/build_command.gd")
const PersonalPolicyCommand = preload("res://simulation/commands/personal_policy_command.gd")
const Clock = preload("res://simulation/world_clock.gd")
const Policy = PersonalPolicyCommand
const MANUAL_POLICY_DELAY := 50
const POLICY_CHECK_INTERVAL := 20
const SurvivalOrder = preload("res://simulation/commands/survival_command.gd")
const SurvivalSystem = preload("res://simulation/world/survival_system.gd")
var survival: SurvivalSystem
var items := ItemSystem.new()

var player_manager: PlayerManager
var movement_system: MovementSystem
var action_queue: ActionQueueSystem

var last_error: String = ""


func _init(
	new_player_manager: PlayerManager,
	new_movement_system: MovementSystem,
	resources: ResourceData = null
) -> void:
	player_manager = new_player_manager
	movement_system = new_movement_system
	var gathering: GatherSystem
	if resources != null:
		gathering = GatherSystem.new(resources, movement_system)
	action_queue = ActionQueueSystem.new(movement_system, gathering)
	action_queue.item_system = items
	survival = SurvivalSystem.new(action_queue.construction, items)
	action_queue.survival = survival
	action_queue.policy_players = player_manager
	player_manager.character_owner_changed.connect(_on_policy_owner_changed)


func _on_policy_owner_changed(character_id: int) -> void:
	var pending: ActionQueueSystem.PendingQueue = action_queue._pending.get(character_id)
	if pending != null and (pending.routine != 0 or pending.policy_recovery or pending.policy_stock_target > 0 or pending.policy_build):
		action_queue.cancel(character_id)


func execute_at_tick(command: SimulationCommand, tick: int) -> bool:
	var accepted := execute(command)
	if accepted and command != null and not command is PersonalPolicyCommand:
		var player := player_manager.get_player(command.player_id)
		if player != null:
			player.policy_retry_tick = tick + MANUAL_POLICY_DELAY
	return accepted


func execute(command: SimulationCommand) -> bool:
	last_error = ""

	if command == null:
		last_error = "Команда отсутствует"
		return false

	var player := player_manager.get_player(command.player_id)
	if player == null or not player.has_character():
		last_error = "У игрока нет управляемого персонажа"
		return false

	if player.controlled_character_id != command.character_id:
		last_error = "Игрок не управляет этим персонажем"
		return false

	var character := player_manager.registry.get_character(command.character_id)
	if character == null:
		last_error = "У игрока нет управляемого персонажа"
		return false
	if not character.is_alive:
		last_error = "Персонаж мёртв"
		return false

	if command is PersonalPolicyCommand:
		if Policy.DEFAULTS.has(command.action_type):
			var kind: int = command.action_type
			var value: int = command.value
			if kind in [Policy.NIGHT_REST, Policy.NIGHT_FIRE, Policy.CHOPPER, Policy.DRILL]:
				value = int(command.enabled)
			if not Policy.valid_routine(kind, value, player):
				last_error = "Сначала выполни действие вручную или проверь настройку"
				return false
			player.routines[kind] = value
			var pending: ActionQueueSystem.PendingQueue = action_queue._pending.get(character.id)
			if pending != null and pending.routine == kind:
				if (value == 0
					or (kind == Policy.BUNDLES and character.inventory.get_amount(InventoryData.PREPARED_BRANCHES) >= value)
					or (kind == Policy.TIMBER and character.inventory.get_amount(InventoryData.TIMBER) >= value)):
					action_queue.cancel(character.id)
			player.policy_retry_tick = 0
			return true
		if command.action_type == PersonalPolicyCommand.PRIORITIES:
			if not PersonalPolicyCommand.valid_order(command.order):
				last_error = "Некорректный порядок работ"
				return false
			player.work_order.assign(command.order)
			player.policy_retry_tick = 0
			return true
		if command.action_type == PersonalPolicyCommand.BUILD:
			if command.value != -1:
				last_error = "Для автостроительства нужен переключатель"
				return false
			if command.enabled:
				player.personal_policy |= PersonalPolicyCommand.BUILD_BIT
				player.policy_retry_tick = 0
			else:
				player.personal_policy &= ~PersonalPolicyCommand.BUILD_BIT
				action_queue.disable_policy_build(character.id)
			return true
		if PersonalPolicyCommand.STOCK_RESOURCES.has(command.action_type):
			if command.value < 0 or command.value > PersonalPolicyCommand.MAX_PLANT_STOCK:
				last_error = "Недопустимый запас ресурса"
				return false
			var resource: int = PersonalPolicyCommand.STOCK_RESOURCES[command.action_type]
			player.stock_targets[resource] = command.value
			player.policy_retry_tick = 0
			action_queue.trim_policy_gather(character, command.value, resource)
			return true
		if not RecoveryActionSystem.supports(command.action_type):
			last_error = "Неизвестная настройка автоматизации"
			return false
		if command.value != -1:
			if command.value < PersonalPolicyCommand.MIN_DEFICIT or command.value > PersonalPolicyCommand.MAX_DEFICIT:
				last_error = "Недопустимый порог действия"
				return false
			player.policy_deficits[command.action_type - CharacterAction.ActionType.EAT] = command.value
			player.policy_retry_tick = 0
			return true
		var bit: int = 1 << command.action_type
		if command.enabled:
			player.personal_policy |= bit
			player.policy_retry_tick = 0
		else:
			player.personal_policy &= ~bit
			action_queue.disable_policy_recovery(character.id, command.action_type)
		return true

	if command is SurvivalOrder:
		last_error = action_queue.submit_survival(character, command.kind, command.cell)
		return last_error.is_empty()

	if command is MovementCommand:
		return _execute_movement(command, character)

	if command is GatherCommand:
		last_error = action_queue.submit_gather(
			character, command.cell, command.resource_type, command.append_to_queue,
			GatherSystem.MAX_AMOUNT, command.repeat
		)
		return last_error.is_empty()

	if command is RecoveryCommand:
		last_error = action_queue.submit_recovery(character, command.action_type, command.append_to_queue)
		return last_error.is_empty()

	if command is DrinkCommand:
		last_error = action_queue.submit_drink(character, command.source, command.append_to_queue)
		return last_error.is_empty()

	if command is ItemCommand:
		if command.action == ItemSystem.Action.TRANSFER:
			last_error = action_queue.submit_transfer(character, command)
		else:
			last_error = items.apply(character, command.item_id, command.action)
		return last_error.is_empty()

	if command is CraftCommand:
		last_error = action_queue.submit_craft(character, command.is_probe)
		return last_error.is_empty()

	if command is PrepareBranchesCommand:
		last_error = action_queue.submit_branch_work(character, command.use_chopper)
		return last_error.is_empty()

	if command is BuildCommand:
		match command.action:
			BuildCommand.Action.PLACE:
				last_error = action_queue.construction.place(character, command.cell)
			BuildCommand.Action.WORK:
				last_error = action_queue.submit_build(character, command.cell)
			BuildCommand.Action.REMOVE:
				last_error = action_queue.remove_building(character.id, command.cell)
			BuildCommand.Action.REST:
				last_error = action_queue.submit_hut_rest(character, command.cell)
			_:
				last_error = "Неизвестное строительное действие"
		return last_error.is_empty()

	last_error = "Неизвестный тип команды"
	return false


func _execute_movement(command: MovementCommand, character: CharacterData) -> bool:
	match command.command_type:
		MovementCommand.CommandType.MOVE:
			return _execute_move(command, character)

		MovementCommand.CommandType.STOP:
			action_queue.cancel(character.id)
			return true

		_:
			last_error = "Неизвестный тип команды"
			return false


func _execute_move(
	command: MovementCommand,
	character: CharacterData
) -> bool:
	if not movement_system.is_position_walkable(
		command.target_position
	):
		last_error = "Целевая позиция недоступна"
		return false

	var success: bool

	if command.append_to_queue:
		if action_queue.get_action_count(character.id) >= ActionQueueSystem.MAX_ACTIONS:
			last_error = "Очередь действий переполнена"
			return false

		success = action_queue.append_target(
			character,
			command.target_position
		)
	else:
		success = action_queue.replace_target(
			character,
			command.target_position
		)

	if not success:
		last_error = "Не удалось выполнить команду движения"

	return success


func update() -> void:
	survival.burn_tick()
	action_queue.update()


func update_personal_policies(tick: int) -> void:
	for player: PlayerData in player_manager._players.values():
		if tick < player.policy_retry_tick or (player.personal_policy == 0 and player.stock_targets.values().max() == 0 and player.routines.is_empty()):
			continue
		var actor := player_manager.get_controlled_character(player.id)
		if actor == null or not actor.is_alive:
			continue
		if not player.routines.is_empty():
			var running: ActionQueueSystem.PendingQueue = action_queue._pending.get(actor.id)
			var sleeping := running != null and running.routine == Policy.NIGHT_REST
			if sleeping or action_queue.get_action_count(actor.id) == 0 or (running != null and running.policy_stock_target > 0):
				if _schedule(player, actor, tick, sleeping):
					player.policy_retry_tick = tick + POLICY_CHECK_INTERVAL
					continue
		if not action_queue.can_start_policy_recovery(actor.id):
			continue
		player.policy_retry_tick = tick + POLICY_CHECK_INTERVAL
		var available := player.personal_policy & ~PersonalPolicyCommand.BUILD_BIT
		while available != 0:
			var kind := _choose_policy_recovery(actor, available, player.policy_deficits)
			if kind == -1 or action_queue.start_policy_recovery(actor, kind):
				break
			available &= ~(1 << kind)
		var pending: ActionQueueSystem.PendingQueue = action_queue._pending.get(actor.id)
		var collecting := pending != null and pending.gather_action != null and pending.actions.is_empty() and (
			pending.policy_stock_target > 0 or pending.gather_action.repeat_gather)
		if not collecting and action_queue.get_action_count(actor.id) != 0:
			continue
		if not collecting and not player.routines.is_empty() and _start_production(player, actor):
			continue
		for task in player.work_order:
			if task == PersonalPolicyCommand.BUILD:
				if (player.personal_policy & PersonalPolicyCommand.BUILD_BIT) != 0 and action_queue.start_policy_build(actor, collecting):
					break
				continue
			var resource: int = PersonalPolicyCommand.STOCK_RESOURCES[task]
			if collecting and pending.gather_action.resource_type == resource:
				break
			var target := player.stock_targets[resource]
			if target > 0 and action_queue.start_policy_gather(actor, target, resource):
				break


func _schedule(player: PlayerData, actor: CharacterData, tick: int, sleeping: bool) -> bool:
	var start: int = player.routines.get(Policy.SLEEP_HOUR, 22)
	var end: int = player.routines.get(Policy.WAKE_HOUR, 6)
	var hour := floori(Clock.hour(tick))
	var night := posmod(hour - start, 24) < posmod(end - start, 24)
	var critical := actor.needs.is_critical(CharacterNeeds.Need.SATIETY) or actor.needs.is_critical(CharacterNeeds.Need.HYDRATION)
	if sleeping and (not night or critical):
		action_queue.cancel(actor.id)
	if not night or critical or (player.routines.get(Policy.NIGHT_REST, 0) == 0 and player.routines.get(Policy.NIGHT_FIRE, 0) == 0):
		return false
	var hut := SurvivalSystem.NONE
	var distance := 1.0e20
	for cell: Vector2i in action_queue.construction.sites:
		var site := action_queue.construction.sites[cell]
		if site.builder_id == actor.id and site.is_complete() and action_queue.construction.hut_rest_error(actor.id, cell).is_empty():
			var d := actor.position.distance_squared_to(GatherSystem.cell_center(cell))
			if d < distance:
				hut = cell
				distance = d
	if player.routines.get(Policy.NIGHT_FIRE, 0) == 1:
		var anchor := actor.get_cell() if hut == SurvivalSystem.NONE else hut
		var fire := SurvivalSystem.NONE
		for offset: Vector2i in SurvivalSystem.OFFSETS:
			if survival.fires.has(anchor + offset):
				fire = anchor + offset
				break
		var kind := SurvivalOrder.LIGHT
		if fire == SurvivalSystem.NONE:
			for offset: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
				if survival.reason(actor, kind, anchor + offset).is_empty() and anchor + offset != SurvivalSystem.NONE:
					fire = anchor + offset
					break
		elif survival.fires[fire] < 180:
			kind = SurvivalOrder.LOG if actor.inventory.has_amount(InventoryData.TIMBER, 1.0) else SurvivalOrder.FEED
		else:
			kind = -1
		if kind != -1 and fire != SurvivalSystem.NONE and action_queue.submit_survival(actor, kind, fire).is_empty():
			action_queue._pending[actor.id].routine = Policy.NIGHT_FIRE
			return true
	if sleeping:
		return true
	if player.routines.get(Policy.NIGHT_REST, 0) == 1 and hut != SurvivalSystem.NONE and action_queue.submit_hut_rest(actor, hut, true).is_empty():
		action_queue._pending[actor.id].routine = Policy.NIGHT_REST
		return true
	return false


func _start_production(player: PlayerData, actor: CharacterData) -> bool:
	var started := 0
	if player.routines.get(Policy.CHOPPER, 0) == 1:
		var usable := false
		for id: int in items.item_ids(actor.id):
			if items.get_item(id).condition >= SurvivalSystem.WEAR:
				usable = true
				break
		if not usable and action_queue.submit_craft(actor).is_empty():
			started = Policy.CHOPPER
	if started == 0 and player.routines.get(Policy.DRILL, 0) == 1 and action_queue.submit_survival(actor, SurvivalOrder.DRILL).is_empty():
		started = Policy.DRILL
	if started == 0 and player.routines.get(Policy.BUNDLES, 0) > actor.inventory.get_amount(InventoryData.PREPARED_BRANCHES):
		if action_queue.submit_branch_work(actor, action_queue.get_usable_chopper_id(actor) > 0).is_empty():
			started = Policy.BUNDLES
	if (started == 0 and player.routines.get(Policy.TIMBER, 0) > actor.inventory.get_amount(InventoryData.TIMBER)
		and action_queue.get_usable_chopper_id(actor) > 0):
		var attempts := 0
		var origin := actor.get_cell()
		for radius in range(1, 7):
			for y in range(-radius, radius + 1):
				for x in range(-radius, radius + 1):
					if maxi(absi(x), absi(y)) != radius:
						continue
					var tree := origin + Vector2i(x, y)
					if survival.timber_left(tree) <= 0:
						continue
					attempts += 1
					if attempts > 4:
						return false
					if action_queue.submit_survival(actor, SurvivalOrder.CUT, tree).is_empty():
						action_queue._pending[actor.id].routine = Policy.TIMBER
						return true
	if started == 0:
		return false
	action_queue._pending[actor.id].routine = started
	return true


func _choose_policy_recovery(actor: CharacterData, mask: int, thresholds: Array[int]) -> int:
	var kind := -1
	var greatest_deficit := 0.0
	for candidate in [CharacterAction.ActionType.DRINK, CharacterAction.ActionType.EAT, CharacterAction.ActionType.REST]:
		if (mask & (1 << candidate)) == 0:
			continue
		var deficit: float
		var threshold: int = thresholds[candidate - CharacterAction.ActionType.EAT]
		match candidate:
			CharacterAction.ActionType.DRINK:
				deficit = actor.needs.get_deficit(CharacterNeeds.Need.HYDRATION)
				if action_queue.drinking == null or action_queue.drinking.nearest_shore(actor.position) == DrinkSystem.NO_SHORE:
					continue
			CharacterAction.ActionType.EAT:
				deficit = actor.needs.get_deficit(CharacterNeeds.Need.SATIETY)
				if RecoveryActionSystem.food_amount(actor) <= 0.0:
					continue
			_:
				deficit = actor.needs.get_deficit(CharacterNeeds.Need.ENERGY)
		if deficit >= threshold and deficit > greatest_deficit:
			kind = candidate
			greatest_deficit = deficit
	return kind
