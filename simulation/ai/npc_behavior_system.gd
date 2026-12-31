class_name NpcBehaviorSystem
extends RefCounted

const DECISIONS_PER_TICK: int = 2
const EXTRA_DECISION_INTERVAL: int = 2
const MAX_CANDIDATES_PER_TICK: int = 64
const RESIDENTS_PER_DECISION: int = 35
const MAX_DECISIONS_PER_TICK: int = 30
const SEARCH_RADIUS: int = 4
const MAX_FOOD_ROUTE_ATTEMPTS: int = 4
const FOOD_RETRY_DELAY: float = 2.0
const WATER_RETRY_DELAY: float = 2.0
const EXPLORE_ATTEMPTS: int = 8

# Временная величина запаса для прототипа.
const FOOD_RESERVE_TARGET: float = 2.0
const FOOD_RESERVE_EPSILON: float = 0.0001
const REST_RECOVERY_RATE: float = RecoveryActionSystem.REST_RECOVERY_RATE
const FOOD_AMOUNT: float = RecoveryActionSystem.FOOD_AMOUNT
const FOOD_SATIETY: float = RecoveryActionSystem.FOOD_SATIETY
const FOOD: int = RecoveryActionSystem.FOOD
const INVALID_CELL := Vector2i(-1, -1)

enum Phase { EXPLORE, GATHER, EATING, RESTING, DRINKING, WORKING }
const Settler = preload("res://simulation/ai/npc_settler.gd")
const WorldClock = preload("res://simulation/world_clock.gd")
const MAX_SETTLERS := 3

static var _food_offsets: Array[Vector2i] = _make_food_offsets()

var world: WorldData
var resources: ResourceData
var character_registry: CharacterRegistry
var player_manager: PlayerManager
var movement_system: MovementSystem
var action_queue: ActionQueueSystem
var trace_actions: bool
var settler: Settler
var settler_selected: bool = false
var additional_settlers: Dictionary[int, Settler] = {}

var _rng := RandomNumberGenerator.new()
var _time: float = 0.0
var _night: bool = false
var _meal_threshold: float = CharacterNeeds.HIGH_THRESHOLD
var _decision_cursor: int = 0
var _decision_tick: int = 0
var _roster: Array[CharacterData] = []
var _jobs: Dictionary[int, ActiveJob] = {}
var _food_retry_at: Dictionary[int, float] = {}
var _water_retry_at: Dictionary[int, float] = {}
var _food_search: Dictionary[int, FoodSearch] = {}
var _gather_errors: Dictionary[int, String] = {}


class ActiveJob:
	var character: CharacterData
	var phase: Phase
	func _init(actor: CharacterData, next_phase: Phase) -> void:
		character = actor
		phase = next_phase


class FoodSearch:
	var origin: Vector2i
	var unreachable: Dictionary[Vector2i, bool] = {}

	func _init(cell: Vector2i) -> void:
		origin = cell


func _init(
	new_world: WorldData,
	new_resources: ResourceData,
	new_character_registry: CharacterRegistry,
	new_player_manager: PlayerManager,
	new_movement_system: MovementSystem,
	new_action_queue: ActionQueueSystem,
	seed: int,
	enable_trace: bool = false
) -> void:
	world = new_world
	resources = new_resources
	character_registry = new_character_registry
	player_manager = new_player_manager
	movement_system = new_movement_system
	action_queue = new_action_queue
	settler = Settler.new(action_queue)
	_rng.seed = seed ^ 913724
	trace_actions = enable_trace
	action_queue.gather_finished.connect(_on_gather_finished)
	action_queue.drink_finished.connect(_on_drink_finished)
	action_queue.action_failed.connect(_on_action_failed)
	player_manager.character_owner_changed.connect(_on_owner_changed)


func select_first_settler() -> void:
	if settler_selected:
		return
	settler_selected = true
	for actor: CharacterData in character_registry.get_all_characters():
		if _can_control_npc(actor):
			settler.actor_id = actor.id
			return


func select_settlers() -> void:
	# Сохраняем назначение и дом первого строителя из старого сохранения.
	select_first_settler()
	if settler.actor_id == -1 or additional_settlers.size() >= MAX_SETTLERS - 1:
		return
	for actor: CharacterData in character_registry.get_all_characters():
		if _can_control_npc(actor) and settler_for(actor.id) == null:
			var worker := Settler.new(action_queue)
			worker.actor_id = actor.id
			additional_settlers[actor.id] = worker
			if additional_settlers.size() >= MAX_SETTLERS - 1:
				break


func settler_for(actor_id: int) -> Settler:
	if actor_id == settler.actor_id and actor_id != -1:
		return settler
	return additional_settlers.get(actor_id)


func update(delta: float, tick: int = -1) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	_time += delta
	if tick < 0:
		tick = roundi(_time / SimulationCore.TICK_INTERVAL)
	_night = WorldClock.phase(tick) == WorldClock.Phase.NIGHT
	_meal_threshold = NpcUtilityAI.HUNGER_THRESHOLD if WorldClock.meal_time(tick) else CharacterNeeds.HIGH_THRESHOLD
	action_queue.night_rest = _night
	_update_active_jobs(delta)
	_schedule_decisions()


func _can_control_npc(character: CharacterData) -> bool:
	return character != null and character.is_alive and player_manager.get_character_owner(character.id) == -1


func can_schedule(character: CharacterData) -> bool:
	return _can_control_npc(character) and not _jobs.has(character.id) and action_queue.get_action_count(character.id) == 0


func _schedule_decisions() -> void:
	_decision_tick = (_decision_tick + 1) % EXTRA_DECISION_INTERVAL
	var budget: int = DECISIONS_PER_TICK + int(_decision_tick == 0)
	# Размер очереди зависит от населения, но не от FPS и положения камеры.
	var population_budget := ceili(float(character_registry.get_count()) / RESIDENTS_PER_DECISION)
	budget = clampi(population_budget, budget, MAX_DECISIONS_PER_TICK)
	_run_decisions(budget, MAX_CANDIDATES_PER_TICK)


func _run_decisions(budget: int, scan_limit: int) -> void:
	if _roster.size() != character_registry.get_count():
		_roster = character_registry.get_all_characters()
	if _roster.is_empty():
		return

	# Круговой порядок даёт каждому доступному NPC шанс в пределах одного обхода.
	# Проверяем ограниченное число участников, даже если большинство заняты.
	var decisions: int = 0
	for scanned in range(mini(_roster.size(), scan_limit)):
		var character: CharacterData = _roster[_decision_cursor]
		_decision_cursor = (_decision_cursor + 1) % _roster.size()
		if not can_schedule(character):
			continue
		_decide(character)
		decisions += 1
		if decisions >= budget:
			break


func _decide(character: CharacterData) -> void:
	var food: float = RecoveryActionSystem.food_amount(character)
	var hungry: bool = _is_hungry(character)
	var can_search: bool = _time + 0.000001 >= _food_retry_at.get(character.id, 0.0)
	if can_search:
		_gather_errors.erase(character.id)
	if _night and not _urgent_at_night(character):
		_rest(character)
		return
	var explore_cell: Vector2i = INVALID_CELL if _night else _find_explore_cell(character.position)
	var curiosity: float = character.personality.get_value(CharacterPersonality.Trait.CURIOSITY)
	var shore: Vector2i = INVALID_CELL
	if (action_queue.drinking != null
		and _time + 0.000001 >= _water_retry_at.get(character.id, 0.0)
		and character.needs.get_deficit(CharacterNeeds.Need.HYDRATION) >= NpcUtilityAI.THIRST_THRESHOLD):
		shore = action_queue.drinking.nearest_shore(character.position)
	var can_forage := food > 0.0 or can_search
	var can_stock := not _night and can_search and food + FOOD_AMOUNT <= FOOD_RESERVE_TARGET + FOOD_RESERVE_EPSILON
	var action: int
	# В одном решении каждый недоступный способ проверяем не более одного раза.
	while true:
		action = NpcUtilityAI.choose_action(character.needs, curiosity, explore_cell != INVALID_CELL,
			can_forage, can_stock, shore != INVALID_CELL, _meal_threshold)
		if action == NpcUtilityAI.Action.FORAGE:
			if hungry and food > 0.0:
				_start_recovery(character, Phase.EATING, CharacterAction.ActionType.EAT)
				return
			var amount: float = FOOD_AMOUNT if hungry else minf(FOOD_AMOUNT, FOOD_RESERVE_TARGET - food)
			if _try_gather_food(character, amount):
				return
			_food_retry_at[character.id] = _time + FOOD_RETRY_DELAY
			can_forage = false
			can_stock = false
		elif action == NpcUtilityAI.Action.DRINK:
			var source: Vector2i = action_queue.drinking.source_for_shore(shore)
			var error := action_queue.submit_drink(character, source, false, shore)
			if error.is_empty():
				_water_retry_at.erase(character.id)
				_jobs[character.id] = ActiveJob.new(character, Phase.DRINKING)
				return
			_water_retry_at[character.id] = _time + WATER_RETRY_DELAY
			_log(character, error)
			shore = INVALID_CELL
		else:
			break

	match action:
		NpcUtilityAI.Action.REST:
			_rest(character)
		NpcUtilityAI.Action.EXPLORE:
			if _try_settler_work(character):
				return
			if action_queue.replace_target(character, GatherSystem.cell_center(explore_cell)):
				_jobs[character.id] = ActiveJob.new(character, Phase.EXPLORE)
				_log(character, "Исследование")
		_:
			if _night:
				_rest(character)
			elif not _try_settler_work(character):
				character.activity = CharacterData.Activity.IDLE


func _urgent_at_night(character: CharacterData) -> bool:
	return character.needs.is_critical(CharacterNeeds.Need.SATIETY) or character.needs.is_critical(CharacterNeeds.Need.HYDRATION)


func _rest(character: CharacterData) -> void:
	var worker := settler_for(character.id)
	if worker != null and worker.try_hut_rest(character, _time):
		_jobs[character.id] = ActiveJob.new(character, Phase.WORKING)
	else:
		_start_recovery(character, Phase.RESTING, CharacterAction.ActionType.REST)


func _try_settler_work(character: CharacterData) -> bool:
	var worker := settler_for(character.id)
	if (worker == null or character.needs.is_critical(CharacterNeeds.Need.SATIETY)
		or character.needs.is_critical(CharacterNeeds.Need.HYDRATION)):
		return false
	if not worker.try_work(character, _time, _food_offsets):
		return false
	_jobs[character.id] = ActiveJob.new(character, Phase.WORKING)
	_log(character, worker.reason)
	return true


func _try_gather_food(character: CharacterData, amount: float) -> bool:
	var origin: Vector2i = _position_to_cell(character.position)
	var search: FoodSearch = _food_search.get(character.id)
	if search != null and search.origin != origin:
		_food_search.erase(character.id)
		search = null
	var route_attempts: int = 0
	for offset in _food_offsets:
		var cell: Vector2i = origin + offset
		if search != null and search.unreachable.has(cell):
			continue
		if resources.get_amount(cell.x, cell.y, FOOD) < 1.0:
			continue
		if not movement_system.is_position_walkable(GatherSystem.cell_center(cell)):
			continue
		var error: String = action_queue.submit_gather(character, cell, FOOD, false, amount)
		if error.is_empty():
			_food_retry_at.erase(character.id)
			_jobs[character.id] = ActiveJob.new(character, Phase.GATHER)
			_log(character, "Нашёл источник пищи")
			return true
		if error == ActionQueueSystem.NO_GATHER_ROUTE:
			if search == null:
				search = FoodSearch.new(origin)
				_food_search[character.id] = search
			search.unreachable[cell] = true
		route_attempts += 1
		if route_attempts >= MAX_FOOD_ROUTE_ATTEMPTS:
			return false
	return false


func _update_active_jobs(delta: float) -> void:
	if _jobs.is_empty():
		return
	for character_id in _jobs.keys():
		var job: ActiveJob = _jobs[character_id]
		if not _can_control_npc(job.character):
			_cancel_job(character_id)
			continue
		match job.phase:
			Phase.EXPLORE:
				if not movement_system.is_moving(character_id):
					_finish_job(job.character)
			Phase.EATING, Phase.RESTING:
				_update_recovery(job, delta)
			Phase.DRINKING:
				if action_queue.get_recovery_action(character_id) == null:
					_finish_job(job.character)
			Phase.WORKING:
				if action_queue.get_action_count(character_id) == 0:
					_finish_job(job.character)


func _on_drink_finished(character_id: int) -> void:
	var job: ActiveJob = _jobs.get(character_id)
	if job != null and job.phase == Phase.DRINKING:
		_finish_job(job.character)


func _on_action_failed(character_id: int, reason: String) -> void:
	var job: ActiveJob = _jobs.get(character_id)
	if job != null and job.phase == Phase.DRINKING:
		_water_retry_at[character_id] = _time + WATER_RETRY_DELAY
		_log(job.character, reason)
	elif job != null and job.phase == Phase.WORKING:
		var worker := settler_for(character_id)
		if worker != null:
			worker.reason = reason
			worker.retry_at = _time + Settler.RETRY_DELAY


func _on_gather_finished(character_id: int, reason: String) -> void:
	var job: ActiveJob = _jobs.get(character_id)
	if job == null or job.phase != Phase.GATHER:
		return
	var character: CharacterData = job.character
	if not _can_control_npc(character):
		_finish_job(character)
		return
	if not reason.is_empty():
		_gather_errors[character_id] = reason
		_food_retry_at[character_id] = _time + FOOD_RETRY_DELAY
		_log(character, reason)
	elif _is_hungry(character) and RecoveryActionSystem.food_amount(character) > 0.0:
		_start_recovery(character, Phase.EATING, CharacterAction.ActionType.EAT)
		return
	_finish_job(character)


func _start_recovery(character: CharacterData, phase: Phase, kind: int) -> void:
	if action_queue.submit_recovery(character, kind, false, true).is_empty():
		_jobs[character.id] = ActiveJob.new(character, phase)
		_log(character, action_queue.get_activity_text(character.id))
	else:
		_finish_job(character)


func _update_recovery(job: ActiveJob, delta: float) -> void:
	if action_queue.advance_npc_recovery(job.character.id, delta):
		_finish_job(job.character)


func _on_owner_changed(character_id: int) -> void:
	if _jobs.has(character_id):
		_cancel_job(character_id)
	elif action_queue.get_action_count(character_id) > 0:
		action_queue.cancel(character_id)
	_food_retry_at.erase(character_id)
	_water_retry_at.erase(character_id)
	_food_search.erase(character_id)
	_gather_errors.erase(character_id)


func _cancel_job(character_id: int) -> void:
	var job: ActiveJob = _jobs.get(character_id)
	if job != null:
		_finish_job(job.character)
		action_queue.cancel(character_id)


func _finish_job(character: CharacterData) -> void:
	_jobs.erase(character.id)
	if character.is_alive:
		character.activity = CharacterData.Activity.IDLE


func get_current_action(character_id: int) -> int:
	var job: ActiveJob = _jobs.get(character_id)
	if job == null:
		return NpcUtilityAI.Action.IDLE
	match job.phase:
		Phase.EXPLORE:
			return NpcUtilityAI.Action.EXPLORE
		Phase.RESTING:
			return NpcUtilityAI.Action.REST
		Phase.DRINKING:
			return NpcUtilityAI.Action.DRINK
		Phase.WORKING:
			return NpcUtilityAI.Action.IDLE
		_:
			return NpcUtilityAI.Action.FORAGE


func get_activity_text(character_id: int) -> String:
	var character := character_registry.get_character(character_id)
	if character == null:
		return "Нет данных"
	if not character.is_alive:
		return "Мёртв"
	var worker := settler_for(character_id)
	if worker != null and not worker.reason.is_empty():
		var work: ActiveJob = _jobs.get(character_id)
		if work != null and work.phase == Phase.WORKING and action_queue.get_action_count(character_id) > 0:
			return worker.reason
		if _time < worker.retry_at:
			return worker.reason
	var job: ActiveJob = _jobs.get(character_id)
	if job != null:
		match job.phase:
			Phase.GATHER:
				return action_queue.get_gather_text(character_id)
			Phase.EATING:
				return "Приём пищи"
			Phase.RESTING:
				return "Отдых"
			Phase.DRINKING:
				return action_queue.get_activity_text(character_id)
			Phase.EXPLORE:
				if _gather_errors.has(character_id):
					return "Исследование · " + _gather_errors[character_id]
				if _is_hungry(character) and _food_retry_at.has(character_id):
					return "Поиск пищи · исследование местности"
				return "Исследование местности"
	if movement_system.is_moving(character_id):
		return "Перемещается"
	if _gather_errors.has(character_id):
		return "Поиск пищи · " + _gather_errors[character_id]
	if _can_control_npc(character) and _is_hungry(character) and _food_retry_at.has(character_id):
		return "Поиск пищи"
	return "Ожидание"


func _find_explore_cell(position: Vector2) -> Vector2i:
	var origin: Vector2i = _position_to_cell(position)
	for attempt in range(EXPLORE_ATTEMPTS):
		var cell := origin + Vector2i(_rng.randi_range(-SEARCH_RADIUS, SEARCH_RADIUS),
			_rng.randi_range(-SEARCH_RADIUS, SEARCH_RADIUS))
		if cell != origin and movement_system.is_position_walkable(GatherSystem.cell_center(cell)):
			return cell
	return INVALID_CELL


static func _make_food_offsets() -> Array[Vector2i]:
	var offsets: Array[Vector2i] = []
	for y in range(-SEARCH_RADIUS, SEARCH_RADIUS + 1):
		for x in range(-SEARCH_RADIUS, SEARCH_RADIUS + 1):
			offsets.append(Vector2i(x, y))
	offsets.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.length_squared() != b.length_squared():
			return a.length_squared() < b.length_squared()
		return a.y < b.y or (a.y == b.y and a.x < b.x)
	)
	return offsets


func _position_to_cell(position: Vector2) -> Vector2i:
	return Vector2i((position / MovementSystem.TILE_SIZE).floor())


func _is_hungry(character: CharacterData) -> bool:
	return character.needs.get_deficit(CharacterNeeds.Need.SATIETY) >= _meal_threshold


func _log(character: CharacterData, message: String) -> void:
	if trace_actions:
		print("[NPC #", character.id, "] ", character.get_full_name(), ": ", message)
