class_name SnapshotRuntime
extends SnapshotReader

const MAX_COMMANDS: int = 100000
const SurvivalSystem = preload("res://simulation/world/survival_system.gd")
const SurvivalOrder = preload("res://simulation/commands/survival_command.gd")
const ItemCommand = preload("res://simulation/commands/item_command.gd")
const CraftCommand = preload("res://simulation/commands/craft_command.gd")
const PrepareBranchesCommand = preload("res://simulation/commands/prepare_branches_command.gd")
const BuildCommand = preload("res://simulation/commands/build_command.gd")
const PersonalPolicyCommand = preload("res://simulation/commands/personal_policy_command.gd")
const ConstructionSystem = preload("res://simulation/world/construction_system.gd")
const ItemSystem = preload("res://simulation/characters/item_system.gd")
var _version: int


func capture(game: SavedSimulation) -> Dictionary:
	var clock: SimulationCore = game.runner._clock
	var commands: Array[Dictionary] = []
	for queued in game.runner._pending:
		var command: SimulationCommand = queued.command
		var record: Dictionary = {
			"sequence": str(queued.sequence), "player": str(command.player_id), "actor": str(command.character_id),
		}
		if command is MovementCommand:
			record.merge({"type": "movement", "kind": command.command_type,
				"target": pair(command.target_position), "append": command.append_to_queue})
		elif command is GatherCommand:
			record.merge({"type": "gather", "cell": cell_pair(command.cell),
				"resource": command.resource_type, "append": command.append_to_queue, "repeat": command.repeat})
		elif command is DrinkCommand:
			record.merge({"type": "drink", "cell": cell_pair(command.source), "append": command.append_to_queue})
		elif command is RecoveryCommand:
			record.merge({"type": "recovery", "kind": command.action_type, "append": command.append_to_queue})
		elif command is ItemCommand:
			record.merge({"type": "item", "kind": command.action, "item": str(command.item_id),
				"recipient": str(command.recipient_id), "append": false,
				"resource": command.resource_type, "amount": command.amount})
		elif command is SurvivalOrder:
			record.merge({"type": "survival", "kind": command.kind, "cell": null if command.cell == ConstructionSystem.NO_SITE else cell_pair(command.cell), "append": false})
		elif command is CraftCommand:
			record.merge({"type": "craft_chopper", "append": false, "probe": command.is_probe})
		elif command is PrepareBranchesCommand:
			record.merge({"type": "prepare_branches", "append": false, "chopper": command.use_chopper})
		elif command is BuildCommand:
			record.merge({"type": "build", "append": false, "kind": command.action, "cell": cell_pair(command.cell)})
		elif command is PersonalPolicyCommand:
			record.merge({"type": "personal_policy", "order": command.order.duplicate(), "append": false, "kind": command.action_type, "enabled": command.enabled, "value": command.value})
		else:
			reject("commands: неизвестный тип")
			return {}
		commands.append(record)

	var routes: Array[Dictionary] = []
	for id in game.movement._routes:
		var route: PathMovementSystem.ActiveRoute = game.movement._routes[id]
		var points: Array[Array] = []
		for point in route.points:
			points.append(pair(point))
		routes.append({"actor": str(id), "target": pair(route.target), "points": points, "index": route.next_index})
	var segments: Array[Dictionary] = []
	for id in game.movement._segment_movement._targets:
		segments.append({"actor": str(id), "target": pair(game.movement._segment_movement._targets[id])})

	var queues: Array[Dictionary] = []
	var actions: ActionQueueSystem = game.commands.action_queue
	for id in actions._pending:
		var pending: ActionQueueSystem.PendingQueue = actions._pending[id]
		var waiting: Array[Dictionary] = []
		for action in pending.actions:
			waiting.append(_save_action(action))
		queues.append({"actor": str(id), "target": pair(pending.expected_target), "waiting": waiting,
			"gather": null if pending.gather_action == null else _save_action(pending.gather_action),
			"recovery": null if pending.recovery_action == null else _save_action(pending.recovery_action),
			"transfer": null if pending.transfer == null else {
				"player": str(pending.transfer.player_id),
				"item": str(pending.transfer.item_id), "recipient": str(pending.transfer.recipient_id),
				"resource": pending.transfer.resource_type, "amount": pending.transfer.amount,
			},
			"autonomous_recovery": pending.autonomous_recovery})
		queues.back()["craft_ticks_left"] = pending.craft_ticks_left
		queues.back()["craft_is_probe"] = pending.craft_is_probe
		queues.back()["survival_kind"] = pending.survival_kind
		queues.back()["survival_cell"] = null if pending.survival_cell == ConstructionSystem.NO_SITE else cell_pair(pending.survival_cell)
		queues.back()["routine"] = pending.routine
		queues.back()["seat_fire"] = null if pending.seated_by == ConstructionSystem.NO_SITE else cell_pair(pending.seated_by)
		queues.back()["branch_ticks_left"] = pending.branch_ticks_left
		queues.back()["branch_tool"] = str(pending.branch_tool_id)
		queues.back()["build_cell"] = null if pending.build_cell == ConstructionSystem.NO_SITE else cell_pair(pending.build_cell)
		queues.back()["hut_rest"] = null if pending.hut_rest_cell == ConstructionSystem.NO_SITE else cell_pair(pending.hut_rest_cell)
		queues.back()["policy_recovery"] = pending.policy_recovery
		queues.back()["policy_stock_target"] = pending.policy_stock_target
		queues.back()["policy_build"] = pending.policy_build
		queues.back()["resume_build"] = null if pending.resume_build == ConstructionSystem.NO_SITE else cell_pair(pending.resume_build)

	var npc: NpcBehaviorSystem = game.behavior
	var jobs: Array[Dictionary] = []
	for id in npc._jobs:
		var job: NpcBehaviorSystem.ActiveJob = npc._jobs[id]
		jobs.append({"actor": str(id), "phase": job.phase})
	var search: Array[Dictionary] = []
	for id in npc._food_search:
		var state: NpcBehaviorSystem.FoodSearch = npc._food_search[id]
		var unreachable: Array[Array] = []
		for coordinate in state.unreachable:
			unreachable.append(cell_pair(coordinate))
		search.append({"actor": str(id), "origin": cell_pair(state.origin), "unreachable": unreachable})
	var retry: Dictionary = {}
	for id in npc._food_retry_at:
		retry[str(id)] = npc._food_retry_at[id]
	var water_retry: Dictionary = {}
	for id in npc._water_retry_at:
		water_retry[str(id)] = npc._water_retry_at[id]
	var errors: Dictionary = {}
	for id in npc._gather_errors:
		errors[str(id)] = npc._gather_errors[id]
	var additional: Array[Dictionary] = []
	for worker: NpcBehaviorSystem.Settler in npc.additional_settlers.values():
		additional.append({
			"actor": str(worker.actor_id), "retry": worker.retry_at, "reason": worker.reason,
			"site": null if worker.site_cell == ConstructionSystem.NO_SITE else cell_pair(worker.site_cell),
		})

	return {
		"clock": {"tick": str(clock.current_tick), "accumulator": clock._accumulator,
			"paused": clock.is_paused, "speed": clock.simulation_speed},
		"needs_elapsed": game.needs._elapsed, "next_sequence": str(game.runner._next_sequence),
		"commands": commands, "routes": routes, "segments": segments, "queues": queues,
		"npc": {"rng": str(npc._rng.state), "time": npc._time, "cursor": npc._decision_cursor,
			"decision_tick": npc._decision_tick, "jobs": jobs, "search": search, "retry": retry,
			"water_retry": water_retry, "errors": errors,
			"settler_selected": npc.settler_selected, "settler_actor": str(npc.settler.actor_id),
			"settler_site": null if npc.settler.site_cell == ConstructionSystem.NO_SITE else cell_pair(npc.settler.site_cell),
			"settler_retry": npc.settler.retry_at, "settler_reason": npc.settler.reason,
			"additional_settlers": additional},
	}


func restore(game: SavedSimulation, raw: Variant, version: int) -> void:
	_version = version
	var data: Dictionary = object(raw, "runtime")
	var clock: Dictionary = object(data.get("clock"), "clock")
	var tick: int = integer_text(clock.get("tick"), "clock.tick")
	if tick < 0 or tick > MAX_ID:
		reject("clock.tick")
	game.runner._clock.current_tick = tick
	game.runner._clock._accumulator = number(clock.get("accumulator"), "clock.accumulator")
	game.runner._clock.is_paused = flag(clock.get("paused"), "clock.paused")
	game.runner._clock.simulation_speed = number(clock.get("speed"), "clock.speed", 0.1, 50.0)
	game.needs._elapsed = number(data.get("needs_elapsed"), "needs_elapsed", 0.0, NeedsSystem.UPDATE_INTERVAL)
	if not error.is_empty():
		return
	for cell: Vector2i in game.commands.survival.fires:
		game.commands.action_queue.construction.refresh_obstacle(cell)
	for cell: Vector2i in game.commands.survival.hearths:
		game.commands.action_queue.construction.refresh_obstacle(cell)
	_restore_routes(game, data)
	if not error.is_empty():
		return
	_restore_queues(game, data.get("queues"))
	if not error.is_empty():
		return
	game.movement.navigation.check_routes = true
	for id: int in game.movement._routes:
		var route: PathMovementSystem.ActiveRoute = game.movement._routes[id]
		var destination := game.movement.navigation.position_to_cell(route.target)
		route.enter_hut = game.commands.action_queue.construction.rest_user(destination) == id
	_restore_npc(game, data.get("npc"))
	if not error.is_empty():
		return
	_restore_commands(game, data)


func _restore_routes(game: SavedSimulation, data: Dictionary) -> void:
	var limit: int = game.registry.get_count()
	for entry in items(data.get("routes"), "routes", limit):
		var raw: Dictionary = object(entry, "route")
		var id: int = _actor(raw.get("actor"), game)
		var route := PathMovementSystem.ActiveRoute.new()
		route.target = position(raw.get("target"), "route.target", game.world)
		for point in items(raw.get("points"), "route.points", game.world.width * game.world.height + 2):
			var coordinate: Vector2 = position(point, "route.point", game.world)
			if not game.movement.is_position_walkable(coordinate):
				reject("route.point: непроходимая позиция")
				return
			route.points.append(coordinate)
		if route.points.is_empty() or route.points[-1] != route.target or game.movement._routes.has(id):
			reject("route: пустой, повторный или некорректный маршрут")
			return
		route.next_index = small_int(raw.get("index"), "route.index", 0, route.points.size() - 1)
		game.movement._routes[id] = route
	for entry in items(data.get("segments"), "segments", limit):
		var raw: Dictionary = object(entry, "segment")
		var id: int = _actor(raw.get("actor"), game)
		var target: Vector2 = position(raw.get("target"), "segment.target", game.world)
		var route: PathMovementSystem.ActiveRoute = game.movement._routes.get(id)
		if route == null or target != route.points[route.next_index] or game.movement._segment_movement._targets.has(id):
			reject("segment: не соответствует маршруту")
			return
		game.movement._segment_movement._targets[id] = target
	if game.movement._routes.size() != game.movement._segment_movement._targets.size():
		reject("segments: отсутствует текущий участок")


func _save_action(action: CharacterAction) -> Dictionary:
	if RecoveryActionSystem.supports(action.action_type):
		var record: Dictionary = {"type": action.action_type, "target": pair(action.target_position), "phase": action.phase,
			"remaining": action.remaining, "rest_elapsed": action.rest_elapsed}
		if action.action_type == CharacterAction.ActionType.DRINK:
			record["cell"] = cell_pair(action.source_cell)
		return record
	return {
		"type": action.action_type, "target": pair(action.target_position), "phase": action.phase,
		"cell": cell_pair(action.source_cell), "resource": action.resource_type,
		"limit": action.gather_limit, "progress": action.gather_ticks, "repeat": action.repeat_gather,
	}


func _restore_action(value: Variant, game: SavedSimulation, active: bool) -> CharacterAction:
	var raw: Dictionary = object(value, "action")
	var maximum_kind: int = CharacterAction.ActionType.GATHER if _version == 1 else CharacterAction.ActionType.REST
	if _version >= 3:
		maximum_kind = CharacterAction.ActionType.DRINK
	var kind: int = small_int(raw.get("type"), "action.type", CharacterAction.ActionType.MOVE, maximum_kind)
	var target: Vector2 = position(raw.get("target"), "action.target", game.world)
	var action := CharacterAction.new(kind, target)
	if RecoveryActionSystem.supports(kind):
		action.phase = small_int(raw.get("phase"), "action.phase", CharacterAction.Phase.WAITING, CharacterAction.Phase.RECOVER)
		var is_drinking: bool = kind == CharacterAction.ActionType.DRINK
		var travelling: bool = active and is_drinking and action.phase == CharacterAction.Phase.TRAVEL
		if not travelling and action.phase != (CharacterAction.Phase.RECOVER if active else CharacterAction.Phase.WAITING):
			reject("action.phase: удовлетворение потребности")
		if is_drinking:
			action.source_cell = cell(raw.get("cell"), "action.cell", game.world)
			var shore := Vector2i((target / MovementSystem.TILE_SIZE).floor())
			if not game.commands.action_queue.drinking.valid_shore(action.source_cell, shore) or target != GatherSystem.cell_center(shore):
				reject("action: некорректный источник воды или берег")
		_read_recovery_timer(raw, action, active and not travelling)
		return action
	action.phase = small_int(raw.get("phase"), "action.phase", CharacterAction.Phase.WAITING, CharacterAction.Phase.GATHER)
	action.source_cell = cell(raw.get("cell"), "action.cell", game.world)
	action.resource_type = small_int(raw.get("resource"), "action.resource", 0, ResourceData.RESOURCE_COUNT - 1)
	action.gather_limit = number(raw.get("limit"), "action.limit", 0.0, GatherSystem.MAX_AMOUNT)
	action.gather_ticks = small_int(raw.get("progress"), "action.progress", 0, GatherSystem.CYCLE_TICKS - 1)
	if _version >= 14 and kind == CharacterAction.ActionType.GATHER:
		action.repeat_gather = flag(raw.get("repeat"), "action.repeat")
	if not game.movement.is_position_walkable(target):
		reject("action.target: непроходимая позиция")
	if (not active and action.phase != CharacterAction.Phase.WAITING) or (
		active and (kind != CharacterAction.ActionType.GATHER or action.phase == CharacterAction.Phase.WAITING)
	):
		reject("action.phase")
	if action.phase != CharacterAction.Phase.GATHER and action.gather_ticks != 0:
		reject("action.progress")
	if kind == CharacterAction.ActionType.GATHER and (
		not GatherSystem.ACTION_NAMES.has(action.resource_type) or action.gather_limit <= 0.0
		or target != GatherSystem.cell_center(action.source_cell)
	):
		reject("action: источник или объём сбора")
	return action


func _read_recovery_timer(raw: Dictionary, action: CharacterAction, active: bool) -> void:
	action.remaining = number(raw.get("remaining"), "action.remaining", 0.0,
		RecoveryActionSystem.duration(action.action_type) if active else 0.0)
	action.rest_elapsed = number(raw.get("rest_elapsed"), "action.rest_elapsed", 0.0,
		1.0 if active and action.action_type == CharacterAction.ActionType.REST else 0.0)
	if active and (action.remaining <= 0.0 or action.rest_elapsed >= 1.0):
		reject("action: некорректный таймер")


func _restore_queues(game: SavedSimulation, value: Variant) -> void:
	var queue: ActionQueueSystem = game.commands.action_queue
	for entry in items(value, "queues", game.registry.get_count()):
		var raw: Dictionary = object(entry, "queue")
		var id: int = _actor(raw.get("actor"), game)
		if queue._pending.has(id) or not error.is_empty():
			reject("queue.actor")
			return
		var expected: Vector2 = position(raw.get("target"), "queue.target", game.world)
		var pending := ActionQueueSystem.PendingQueue.new(game.registry.get_character(id), expected)
		for item in items(raw.get("waiting"), "queue.waiting", ActionQueueSystem.MAX_ACTIONS - 1):
			pending.actions.append(_restore_action(item, game, false))
		if not raw.has("gather"):
			reject("queue.gather")
		if raw.get("gather") != null:
			pending.gather_action = _restore_action(raw.get("gather"), game, true)
			if (pending.gather_action.action_type != CharacterAction.ActionType.GATHER
				or pending.gather_action.target_position != expected
				or (pending.gather_action.phase == CharacterAction.Phase.GATHER
					and (game.movement.is_moving(id)
						or pending.character.position.distance_to(expected) > GatherSystem.ARRIVAL_DISTANCE))):
				reject("queue: состояние сбора не согласуется с движением")
		if _version >= 2:
			if not raw.has("recovery"):
				reject("queue.recovery")
			pending.autonomous_recovery = flag(raw.get("autonomous_recovery"), "queue.autonomous_recovery")
			if raw.get("recovery") != null:
				pending.recovery_action = _restore_action(raw.get("recovery"), game, true)
				var recovery: CharacterAction = pending.recovery_action
				var stationary: bool = pending.character.position == expected and not game.movement.is_moving(id)
				if recovery.action_type == CharacterAction.ActionType.DRINK:
					stationary = (not game.movement.is_moving(id)
						and pending.character.position.distance_to(expected) <= GatherSystem.ARRIVAL_DISTANCE)
					if recovery.phase == CharacterAction.Phase.TRAVEL:
						stationary = stationary or game.movement.is_moving(id)
				if (not RecoveryActionSystem.supports(pending.recovery_action.action_type)
					or pending.gather_action != null or pending.recovery_action.target_position != expected
					or not stationary):
					reject("queue: некорректное состояние удовлетворения потребности")
			if pending.autonomous_recovery and (pending.recovery_action == null or not pending.actions.is_empty()):
				reject("queue: некорректное автономное действие")
		if _version >= 6 and raw.get("transfer") != null:
			var transfer := object(raw.get("transfer"), "queue.transfer")
			var player := identifier(transfer.get("player"), "queue.transfer.player")
			pending.transfer = _restore_item_command(transfer, player, id, ItemSystem.Action.TRANSFER)
			if (pending.gather_action != null or pending.recovery_action != null
				or not game.movement.is_moving(id) or game.players.get_character_owner(id) != player
				or game.registry.get_character(pending.transfer.recipient_id) == null
				or pending.transfer.recipient_id == id):
				reject("queue.transfer: несовместимое действие или получатель")
		if _version >= 7:
			pending.craft_ticks_left = small_int(raw.get("craft_ticks_left"), "queue.craft_ticks_left", 0, ActionQueueSystem.CRAFT_TICKS)
			if _version >= 8:
				pending.craft_is_probe = flag(raw.get("craft_is_probe"), "queue.craft_is_probe")
			elif pending.craft_ticks_left > 0:
				pending.craft_is_probe = true
			if _version >= 22:
				pending.survival_kind = small_int(raw.get("survival_kind"), "queue.survival_kind", -1, SurvivalOrder.HEARTH if _version >= 24 else (SurvivalOrder.EAT_RAW if _version >= 23 else SurvivalOrder.EAT))
			if _version >= 23 and raw.get("survival_cell") != null:
				pending.survival_cell = cell(raw.get("survival_cell"), "queue.survival_cell", game.world)
				var target := Vector2i((expected / MovementSystem.TILE_SIZE).floor())
				if pending.survival_kind not in [SurvivalOrder.CUT, SurvivalOrder.HEARTH, SurvivalOrder.LIGHT, SurvivalOrder.FEED, SurvivalOrder.LOG, SurvivalOrder.COOK] or target.distance_squared_to(pending.survival_cell) > 2:
					reject("queue.survival_cell")
			if pending.survival_kind >= 0:
				if pending.craft_ticks_left <= 0 or pending.craft_is_probe:
					reject("queue.survival_kind: несовместимое действие")
			elif (pending.craft_ticks_left == 0 and pending.craft_is_probe
				or pending.craft_ticks_left > 0 and pending.craft_is_probe == pending.character.knows_stone_chopper):
				reject("queue.craft_is_probe: не соответствует известному рецепту")
			if pending.craft_ticks_left > 0 and (
				pending.gather_action != null or pending.recovery_action != null or pending.transfer != null
				or pending.autonomous_recovery
				or (game.movement.is_moving(id) and pending.survival_cell == ConstructionSystem.NO_SITE)
				or (not game.movement.is_moving(id) and expected != pending.character.position)
			):
				reject("queue.craft_ticks_left: несовместимое действие или позиция")
		if _version >= 9:
			pending.branch_tool_id = identifier(raw.get("branch_tool"), "queue.branch_tool", true)
			var duration := ActionQueueSystem.CHOPPER_BRANCH_TICKS if pending.branch_tool_id > 0 else ActionQueueSystem.MANUAL_BRANCH_TICKS
			pending.branch_ticks_left = small_int(raw.get("branch_ticks_left"), "queue.branch_ticks_left", 0, duration)
			if (pending.branch_ticks_left == 0 and pending.branch_tool_id > 0) or (pending.branch_ticks_left > 0 and (
				pending.gather_action != null or pending.recovery_action != null or pending.transfer != null
				or pending.craft_ticks_left > 0 or pending.autonomous_recovery or game.movement.is_moving(id)
				or expected != pending.character.position or (pending.branch_tool_id > 0 and game.commands.items.get_item(pending.branch_tool_id) == null)
			)):
				reject("queue.branch: несовместимое действие или инструмент")
		if _version >= 11 and raw.get("build_cell") != null:
			pending.build_cell = cell(raw.get("build_cell"), "queue.build_cell", game.world)
			if (pending.gather_action != null or pending.recovery_action != null or pending.transfer != null
				or pending.craft_ticks_left > 0 or pending.branch_ticks_left > 0 or pending.autonomous_recovery
				or not queue.construction.sites.has(pending.build_cell)
				or expected not in [GatherSystem.cell_center(pending.build_cell), GatherSystem.cell_center(pending.build_cell + Vector2i.DOWN)]
				or not game.movement.is_moving(id) and pending.character.position.distance_to(expected) > GatherSystem.ARRIVAL_DISTANCE):
				reject("queue.build_cell: несовместимое действие или место")
		if _version >= 13 and raw.get("hut_rest") != null:
			pending.hut_rest_cell = cell(raw.get("hut_rest"), "queue.hut_rest", game.world)
			var hut_center := GatherSystem.cell_center(pending.hut_rest_cell)
			if (pending.gather_action != null or pending.transfer != null or pending.craft_ticks_left > 0
				or pending.branch_ticks_left > 0 or pending.build_cell != ConstructionSystem.NO_SITE or pending.autonomous_recovery
				or expected.distance_to(hut_center) > GatherSystem.ARRIVAL_DISTANCE
				or (pending.recovery_action != null and pending.recovery_action.action_type != CharacterAction.ActionType.REST)
				or not game.movement.is_moving(id) and pending.character.position.distance_to(hut_center) > GatherSystem.ARRIVAL_DISTANCE
				or not queue.construction.reserve_rest(id, pending.hut_rest_cell)):
				reject("queue.hut_rest: несовместимое действие или место отдыха")
		if _version >= 24 and raw.get("seat_fire") != null:
			pending.seated_by = cell(raw.get("seat_fire"), "queue.seat_fire", game.world)
			if (pending.gather_action != null or pending.recovery_action != null or pending.transfer != null
				or pending.craft_ticks_left > 0 or pending.branch_ticks_left > 0 or pending.build_cell != ConstructionSystem.NO_SITE
				or pending.hut_rest_cell != ConstructionSystem.NO_SITE or not game.commands.survival.fires.has(pending.seated_by)
				or (Vector2i(expected / MovementSystem.TILE_SIZE) - pending.seated_by) not in SurvivalSystem.OFFSETS):
				reject("queue.seat_fire")
		if pending.seated_by == ConstructionSystem.NO_SITE and pending.gather_action == null and pending.recovery_action == null and pending.transfer == null and pending.craft_ticks_left == 0 and pending.branch_ticks_left == 0 and pending.build_cell == ConstructionSystem.NO_SITE and pending.hut_rest_cell == ConstructionSystem.NO_SITE and pending.actions.is_empty():
			reject("queue: пустая очередь без текущего действия")
		if _version >= 23:
			pending.routine = small_int(raw.get("routine"), "queue.routine", PersonalPolicyCommand.DRILL, 0)
			if pending.routine != 0:
				var owner := game.players.get_player(game.players.get_character_owner(id))
				var matches := false
				match pending.routine:
					PersonalPolicyCommand.BUNDLES: matches = pending.branch_ticks_left > 0
					PersonalPolicyCommand.TIMBER: matches = pending.survival_kind == SurvivalOrder.CUT
					PersonalPolicyCommand.CHOPPER: matches = pending.craft_ticks_left > 0 and pending.survival_kind == -1
					PersonalPolicyCommand.DRILL: matches = pending.survival_kind == SurvivalOrder.DRILL
					PersonalPolicyCommand.NIGHT_REST: matches = pending.hut_rest_cell != ConstructionSystem.NO_SITE or pending.seated_by != ConstructionSystem.NO_SITE
					PersonalPolicyCommand.NIGHT_FIRE: matches = pending.survival_kind in [SurvivalOrder.LIGHT, SurvivalOrder.FEED, SurvivalOrder.LOG]
				if not matches or owner == null or owner.routines.get(pending.routine, 0) <= 0:
					reject("queue.routine")
		if _version >= 15:
			pending.policy_recovery = flag(raw.get("policy_recovery"), "queue.policy_recovery")
			if raw.get("resume_build") != null:
				pending.resume_build = cell(raw.get("resume_build"), "queue.resume_build", game.world)
				if not pending.policy_recovery or not queue.construction.is_buildable(pending.resume_build):
					reject("queue.resume_build")
			if pending.policy_recovery:
				var owner := game.players.get_player(game.players.get_character_owner(id))
				if (pending.recovery_action == null or pending.autonomous_recovery or pending.hut_rest_cell != ConstructionSystem.NO_SITE
					or owner == null or (owner.personal_policy & (1 << pending.recovery_action.action_type)) == 0):
					reject("queue.policy_recovery: нет действующей настройки")
		if _version >= 16:
			pending.policy_stock_target = small_int(raw.get("policy_stock_target"), "queue.policy_stock_target", 0, PersonalPolicyCommand.MAX_PLANT_STOCK)
			if pending.policy_stock_target > 0:
				var owner := game.players.get_player(game.players.get_character_owner(id))
				if (pending.gather_action == null or pending.gather_action.repeat_gather or owner == null
					or owner.stock_targets.get(pending.gather_action.resource_type, 0) != pending.policy_stock_target):
					reject("queue.policy_stock_target: нет действующей настройки запаса")
		if _version >= 19:
			pending.policy_build = flag(raw.get("policy_build"), "queue.policy_build")
			if pending.policy_build:
				var owner := game.players.get_player(game.players.get_character_owner(id))
				var target := pending.build_cell if pending.resume_build == ConstructionSystem.NO_SITE else pending.resume_build
				var site: ConstructionSystem.Site = queue.construction.sites.get(target)
				if owner == null or (owner.personal_policy & PersonalPolicyCommand.BUILD_BIT) == 0 or site == null or site.builder_id != id:
					reject("queue.policy_build: настройка или площадка недоступна")
		if game.movement.is_moving(id) and game.movement.get_target(id) != expected:
			reject("queue.target: не совпадает с текущим маршрутом")
		if not error.is_empty():
			return
		queue._pending[id] = pending


func _restore_npc(game: SavedSimulation, value: Variant) -> void:
	var raw: Dictionary = object(value, "npc")
	var npc: NpcBehaviorSystem = game.behavior
	var count: int = game.registry.get_count()
	npc._rng.state = integer_text(raw.get("rng"), "npc.rng")
	npc._time = number(raw.get("time"), "npc.time")
	npc._decision_cursor = small_int(raw.get("cursor"), "npc.cursor", 0, maxi(0, count - 1))
	npc._decision_tick = small_int(raw.get("decision_tick"), "npc.decision_tick", 0, NpcBehaviorSystem.EXTRA_DECISION_INTERVAL - 1)
	if _version >= 17:
		npc.settler_selected = flag(raw.get("settler_selected"), "npc.settler_selected")
		npc.settler.actor_id = identifier(raw.get("settler_actor"), "npc.settler_actor", true)
		npc.settler.retry_at = number(raw.get("settler_retry"), "npc.settler_retry", 0.0)
		npc.settler.reason = string(raw.get("settler_reason"), "npc.settler_reason")
		if raw.get("settler_site") != null:
			npc.settler.site_cell = cell(raw.get("settler_site"), "npc.settler_site", game.world)
		if npc.settler.actor_id != -1 and (not npc.settler_selected or not game.registry.has_character(npc.settler.actor_id)):
			reject("npc.settler_actor: персонаж не найден")
			return
	if _version >= 21:
		for entry in items(raw.get("additional_settlers"), "npc.additional_settlers", NpcBehaviorSystem.MAX_SETTLERS - 1):
			var data := object(entry, "npc.settler")
			var worker := NpcBehaviorSystem.Settler.new(game.commands.action_queue)
			worker.actor_id = _actor(data.get("actor"), game, false)
			if npc.settler.actor_id == -1 or npc.settler_for(worker.actor_id) != null:
				reject("npc.settler: повтор или нет первого строителя")
				return
			worker.retry_at = number(data.get("retry"), "npc.settler.retry", 0.0)
			worker.reason = string(data.get("reason"), "npc.settler.reason")
			if data.get("site") != null:
				worker.site_cell = cell(data.get("site"), "npc.settler.site", game.world)
			npc.additional_settlers[worker.actor_id] = worker
	for entry in items(raw.get("jobs"), "npc.jobs", count):
		var record: Dictionary = object(entry, "npc.job")
		var id: int = _actor(record.get("actor"), game)
		var maximum_phase: int = NpcBehaviorSystem.Phase.DRINKING if _version >= 3 else NpcBehaviorSystem.Phase.RESTING
		if _version >= 17:
			maximum_phase = NpcBehaviorSystem.Phase.WORKING
		var phase: int = small_int(record.get("phase"), "npc.job.phase", NpcBehaviorSystem.Phase.EXPLORE, maximum_phase)
		if npc._jobs.has(id) or game.players.get_character_owner(id) != -1 or not error.is_empty():
			reject("npc.job: владелец или повтор")
			return
		var job := NpcBehaviorSystem.ActiveJob.new(game.registry.get_character(id), phase)
		var queue: ActionQueueSystem = game.commands.action_queue
		var pending: ActionQueueSystem.PendingQueue = queue._pending.get(id)
		if phase == NpcBehaviorSystem.Phase.GATHER:
			if pending == null or pending.gather_action == null or not pending.actions.is_empty():
				reject("npc.job: потеряно действие сбора")
		elif phase == NpcBehaviorSystem.Phase.DRINKING:
			if (pending == null or not pending.autonomous_recovery or pending.recovery_action == null
				or pending.recovery_action.action_type != CharacterAction.ActionType.DRINK):
				reject("npc.job: потеряно действие питья")
		elif phase in [NpcBehaviorSystem.Phase.EATING, NpcBehaviorSystem.Phase.RESTING]:
			var kind: int = CharacterAction.ActionType.EAT if phase == NpcBehaviorSystem.Phase.EATING else CharacterAction.ActionType.REST
			if _version == 1 and pending == null and not game.movement.is_moving(id):
				# Перенос таймера из задания ИИ версии 1 в общее действие без повторного запуска.
				pending = ActionQueueSystem.PendingQueue.new(job.character, job.character.position)
				var recovery := CharacterAction.new(kind, job.character.position)
				recovery.phase = CharacterAction.Phase.RECOVER
				_read_recovery_timer(record, recovery, true)
				pending.recovery_action = recovery
				pending.autonomous_recovery = true
				queue._pending[id] = pending
			if (pending == null or pending.recovery_action == null or not pending.autonomous_recovery
				or pending.recovery_action.action_type != kind):
				reject("npc.job: потеряно действие питания или отдыха")
		elif phase == NpcBehaviorSystem.Phase.WORKING:
			if npc.settler_for(id) == null or (pending != null and (
				pending.autonomous_recovery or pending.policy_recovery or pending.policy_stock_target != 0
				or not pending.actions.is_empty() or pending.transfer != null
				or (pending.gather_action != null and pending.gather_action.resource_type != ResourceData.ResourceType.WOOD)
			)):
				reject("npc.job: несовместимая работа поселенца")
		elif pending != null:
			reject("npc.job: конфликт действий")
		npc._jobs[id] = job
	for id in game.commands.action_queue._pending:
		var is_owned: bool = game.players.get_character_owner(id) != -1
		if (not is_owned and not npc._jobs.has(id)) or (
			is_owned and game.commands.action_queue._pending[id].autonomous_recovery
		):
			reject("queue: нет владельца или задачи NPC")
			return
	for entry in items(raw.get("search"), "npc.search", count):
		var record: Dictionary = object(entry, "npc.search[]")
		var id: int = _actor(record.get("actor"), game, false)
		var search := NpcBehaviorSystem.FoodSearch.new(cell(record.get("origin"), "npc.search.origin", game.world))
		var limit: int = (2 * NpcBehaviorSystem.SEARCH_RADIUS + 1) ** 2
		for point in items(record.get("unreachable"), "npc.search.unreachable", limit):
			var coord: Vector2i = cell(point, "npc.search.cell", game.world)
			if search.unreachable.has(coord):
				reject("npc.search: повтор клетки")
			search.unreachable[coord] = true
		if npc._food_search.has(id):
			reject("npc.search: повтор персонажа")
		npc._food_search[id] = search
	var retry: Dictionary = object(raw.get("retry"), "npc.retry")
	var errors: Dictionary = object(raw.get("errors"), "npc.errors")
	for key in retry:
		npc._food_retry_at[_actor(key, game, false)] = number(retry[key], "npc.retry")
	if _version >= 10:
		var water_retry := object(raw.get("water_retry"), "npc.water_retry")
		for key in water_retry:
			npc._water_retry_at[_actor(key, game, false)] = number(water_retry[key], "npc.water_retry")
	for key in errors:
		npc._gather_errors[_actor(key, game, false)] = string(errors[key], "npc.error")


func _restore_commands(game: SavedSimulation, data: Dictionary) -> void:
	game.runner._next_sequence = identifier(data.get("next_sequence"), "next_sequence")
	var previous: int = 0
	for entry in items(data.get("commands"), "commands", MAX_COMMANDS):
		var raw: Dictionary = object(entry, "command")
		var sequence: int = identifier(raw.get("sequence"), "command.sequence")
		var player: int = identifier(raw.get("player"), "command.player")
		var actor: int = _actor(raw.get("actor"), game, false)
		if sequence <= previous or sequence >= game.runner._next_sequence or game.players.get_player(player) == null:
			reject("command: порядок или ссылки")
			return
		var append: bool = flag(raw.get("append"), "command.append")
		var command: SimulationCommand
		match raw.get("type"):
			"movement":
				var kind: int = small_int(raw.get("kind"), "command.kind", MovementCommand.CommandType.MOVE, MovementCommand.CommandType.STOP)
				# Команда ещё не проверена игровыми правилами и может указывать за карту.
				var target_data: Array = items(raw.get("target"), "command.target", 2, 2)
				if target_data.is_empty():
					return
				var target := Vector2(number(target_data[0], "command.x", -FLOAT32_MAX, FLOAT32_MAX),
					number(target_data[1], "command.y", -FLOAT32_MAX, FLOAT32_MAX))
				command = MovementCommand.new(player, actor, target, kind, append)
			"gather", "drink":
				if raw.get("type") == "drink" and _version < 3:
					reject("command.type")
					return
				var coords: Array = items(raw.get("cell"), "command.cell", 2, 2)
				if coords.is_empty():
					return
				var point := Vector2i(small_int(coords[0], "command.cell.x", -2147483648, 2147483647),
					small_int(coords[1], "command.cell.y", -2147483648, 2147483647))
				if raw.get("type") == "drink":
					command = DrinkCommand.new(player, actor, point, append)
				else:
					var resource_id: int = small_int(raw.get("resource"), "command.resource", 0, ResourceData.RESOURCE_COUNT - 1)
					var repeat := _version >= 14 and flag(raw.get("repeat"), "command.repeat")
					command = GatherCommand.new(player, actor, point, resource_id, append, repeat)
			"personal_policy":
				if _version < 15 or append:
					reject("command.type")
					return
				var first := PersonalPolicyCommand.PLANT_STOCK if _version >= 16 else CharacterAction.ActionType.EAT
				if _version >= 18:
					first = PersonalPolicyCommand.STONE_STOCK
				if _version >= 20:
					first = PersonalPolicyCommand.DRILL if _version >= 23 else PersonalPolicyCommand.PRIORITIES
				var last := PersonalPolicyCommand.BUILD if _version >= 19 else CharacterAction.ActionType.DRINK
				var kind := small_int(raw.get("kind"), "command.kind", first, last)
				var setting := -1
				if _version >= 16:
					setting = small_int(raw.get("value"), "command.value", -1, 100)
				var order: Array[int] = []
				if kind == PersonalPolicyCommand.PRIORITIES:
					for task in items(raw.get("order"), "command.order", 4, 4):
						order.append(small_int(task, "command.task", -3, PersonalPolicyCommand.BUILD))
					if not PersonalPolicyCommand.valid_order(order):
						reject("command.order")
				command = PersonalPolicyCommand.new(player, actor, kind, flag(raw.get("enabled"), "command.enabled"), setting, order)
			"recovery":
				if _version == 1:
					reject("command.type")
					return
				var kind: int = small_int(raw.get("kind"), "command.kind", CharacterAction.ActionType.EAT, CharacterAction.ActionType.REST)
				command = RecoveryCommand.new(player, actor, kind, append)
			"item":
				if _version < 5 or append:
					reject("command.type")
					return
				var kind := small_int(raw.get("kind"), "command.kind", ItemSystem.Action.EQUIP, ItemSystem.Action.TRANSFER)
				command = _restore_item_command(raw, player, actor, kind)
			"survival":
				if _version < 22 or append:
					reject("command.type")
					return
				var target := ConstructionSystem.NO_SITE
				if _version >= 23 and raw.get("cell") != null:
					target = cell(raw.get("cell"), "command.cell", game.world)
				command = SurvivalOrder.new(player, actor, small_int(raw.get("kind"), "command.survival_kind", 0, SurvivalOrder.HEARTH if _version >= 24 else (SurvivalOrder.EAT_RAW if _version >= 23 else SurvivalOrder.EAT)), target)
			"craft_chopper":
				if _version < 7 or append:
					reject("command.type")
					return
				var probe := flag(raw.get("probe"), "command.probe") if _version >= 8 else true
				command = CraftCommand.new(player, actor, probe)
			"prepare_branches":
				if _version < 9 or append:
					reject("command.type")
					return
				command = PrepareBranchesCommand.new(player, actor, flag(raw.get("chopper"), "command.chopper"))
			"build":
				if _version < 11 or append:
					reject("command.type")
					return
				var maximum := BuildCommand.Action.WORK
				if _version >= 13:
					maximum = BuildCommand.Action.REST
				elif _version >= 12:
					maximum = BuildCommand.Action.REMOVE
				var kind := small_int(raw.get("kind"), "command.kind", BuildCommand.Action.PLACE, maximum)
				command = BuildCommand.new(player, actor, kind, cell(raw.get("cell"), "command.cell", game.world))
			_:
				reject("command.type")
				return
		if not error.is_empty():
			return
		game.runner._pending.append(SimulationRunner.PendingCommand.new(sequence, command))
		previous = sequence


func _restore_item_command(raw: Dictionary, player: int, actor: int, kind: int) -> ItemCommand:
	var resource := -1
	var amount := 0.0
	if _version >= 6:
		var kind_count := InventoryData.KIND_COUNT if _version >= 22 else (InventoryData.PREPARED_BRANCHES + 1 if _version >= 9 else ResourceData.RESOURCE_COUNT)
		resource = small_int(raw.get("resource"), "command.resource", -1, kind_count - 1)
		amount = number(raw.get("amount"), "command.amount")
	var id := identifier(raw.get("item"), "command.item", resource != -1)
	var recipient := identifier(raw.get("recipient"), "command.recipient", kind != ItemSystem.Action.TRANSFER)
	var command := ItemCommand.new(player, actor, id, kind, recipient)
	command.resource_type = resource
	command.amount = amount
	if resource != -1 and (kind != ItemSystem.Action.TRANSFER or id != -1 or amount <= 0.0):
		reject("command: некорректная передача ресурса")
	return command


func _actor(raw: Variant, game: SavedSimulation, alive: bool = true) -> int:
	var id: int = identifier(raw, "actor")
	var person := game.registry.get_character(id)
	if person == null or (alive and not person.is_alive):
		reject("actor: персонаж недоступен")
	return id
