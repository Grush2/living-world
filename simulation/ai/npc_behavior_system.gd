class_name NpcBehaviorSystem
extends RefCounted

const UPDATE_INTERVAL: float = 1.0
const MAX_DECISIONS_PER_UPDATE: int = 4

const SEARCH_RADIUS: int = 4
const EXPLORE_ATTEMPTS: int = 8

const REST_DURATION: float = 5.0
const REST_RECOVERY_RATE: float = 8.0

const EATING_DURATION: float = 2.0
const FOOD_AMOUNT: float = 1.0
const FOOD_SATIETY: float = 35.0

const INVALID_CELL := Vector2i(-1, -1)

enum Phase {
	TRAVEL,
	EATING,
	RESTING
}

var world: WorldData
var resources: ResourceData

var character_registry: CharacterRegistry
var player_manager: PlayerManager
var movement_system: MovementSystem

var trace_actions: bool = false

var _rng := RandomNumberGenerator.new()

var _elapsed: float = 0.0
var _decision_cursor: int = 0

var _jobs: Dictionary = {}


class ActiveJob:
	var action: int
	var phase: int
	var target: Vector2
	var remaining: float = 0.0


func _init(
	new_world: WorldData,
	new_resources: ResourceData,
	new_registry: CharacterRegistry,
	new_player_manager: PlayerManager,
	new_movement_system: MovementSystem,
	new_seed: int,
	enable_trace: bool = false
) -> void:
	world = new_world
	resources = new_resources
	character_registry = new_registry
	player_manager = new_player_manager
	movement_system = new_movement_system

	_rng.seed = new_seed ^ 913724
	trace_actions = enable_trace


func update(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return

	_elapsed += delta

	if _elapsed + 0.000001 < UPDATE_INTERVAL:
		return

	var intervals: float = floorf(
		(_elapsed + 0.000001) / UPDATE_INTERVAL
	)

	var elapsed_seconds: float = (
		intervals * UPDATE_INTERVAL
	)

	_elapsed = maxf(
		0.0,
		_elapsed - elapsed_seconds
	)

	_update_active_jobs(elapsed_seconds)
	_schedule_decisions()


# Исключаем персонажей, управляемых игроками.
func _can_control_npc(character: CharacterData) -> bool:
	if character == null:
		return false

	if not character.is_alive:
		return false

	return player_manager.get_character_owner(character.id) == -1


func _update_active_jobs(delta: float) -> void:
	for key in _jobs.keys():
		var character_id: int = int(key)

		var character: CharacterData = (
			character_registry.get_character(character_id)
		)

		if not _can_control_npc(character):
			_jobs.erase(character_id)
			continue

		var job: ActiveJob = _jobs[character_id]

		match job.phase:
			Phase.TRAVEL:
				_update_travel(character, job)

			Phase.EATING:
				_update_eating(character, job, delta)

			Phase.RESTING:
				_update_rest(character, job, delta)


# Распределяем вычисление решений между NPC.
func _schedule_decisions() -> void:
	var characters := character_registry.get_living_characters()
	var count: int = characters.size()

	if count == 0:
		_decision_cursor = 0
		return

	var decisions: int = 0
	var checked: int = 0

	while checked < count:
		if decisions >= MAX_DECISIONS_PER_UPDATE:
			break

		_decision_cursor %= count

		var character: CharacterData = characters[_decision_cursor]

		_decision_cursor = (_decision_cursor + 1) % count
		checked += 1

		if not _can_control_npc(character):
			continue

		if _jobs.has(character.id):
			continue

		if movement_system.is_moving(character.id):
			continue

		_decide(character)
		decisions += 1


# Выбираем действие в зависимости от потребностей.
func _decide(character: CharacterData) -> void:
	var food_cell: Vector2i = INVALID_CELL

	var hunger: float = character.needs.get_deficit(
		CharacterNeeds.Need.SATIETY
	)

	if hunger >= 20.0:
		food_cell = _find_food_cell(character.position)

	var explore_cell: Vector2i = _find_explore_cell(
		character.position
	)

	var curiosity: float = character.personality.get_value(
		CharacterPersonality.Trait.CURIOSITY
	)

	var action: int = NpcUtilityAI.choose_action(
		character.needs,
		curiosity,
		explore_cell != INVALID_CELL,
		food_cell != INVALID_CELL
	)

	match action:
		NpcUtilityAI.Action.REST:
			_start_rest(character)

		NpcUtilityAI.Action.FORAGE:
			if not _start_travel(
				character,
				food_cell,
				NpcUtilityAI.Action.FORAGE
			):
				_try_explore(character, explore_cell)

		NpcUtilityAI.Action.EXPLORE:
			_try_explore(character, explore_cell)

		_:
			character.activity = CharacterData.Activity.IDLE


func _try_explore(
	character: CharacterData,
	cell: Vector2i
) -> void:
	if cell != INVALID_CELL:
		if _start_travel(
			character,
			cell,
			NpcUtilityAI.Action.EXPLORE
		):
			return

	character.activity = CharacterData.Activity.IDLE


# Начинаем движение к цели.
func _start_travel(
	character: CharacterData,
	cell: Vector2i,
	action: int
) -> bool:
	if cell == INVALID_CELL:
		return false

	var target: Vector2 = _cell_center(cell)

	var job := ActiveJob.new()

	job.action = action
	job.phase = Phase.TRAVEL
	job.target = target

	if action == NpcUtilityAI.Action.FORAGE:
		if _position_to_cell(character.position) == cell:
			_jobs[character.id] = job
			_start_eating(character, job)
			return true

	if not movement_system.set_target(character.id, target):
		return false

	_jobs[character.id] = job

	_log(
		character,
		NpcUtilityAI.get_action_name(action)
	)

	return true


func _update_travel(
	character: CharacterData,
	job: ActiveJob
) -> void:
	if movement_system.is_moving(character.id):
		return

	if character.position.distance_to(job.target) > 0.1:
		_finish_job(character)
		return

	if job.action == NpcUtilityAI.Action.FORAGE:
		_start_eating(character, job)
	else:
		_finish_job(character)


# Начинаем приём пищи.
func _start_eating(
	character: CharacterData,
	job: ActiveJob
) -> void:
	job.phase = Phase.EATING
	job.remaining = EATING_DURATION

	character.activity = CharacterData.Activity.EATING

	_log(character, "Приём пищи")


# Завершаем приём пищи и восстанавливаем сытость.
func _update_eating(
	character: CharacterData,
	job: ActiveJob,
	delta: float
) -> void:
	job.remaining -= delta

	if job.remaining > 0.0:
		return

	var cell: Vector2i = _position_to_cell(job.target)

	if _position_to_cell(character.position) != cell:
		_finish_job(character)
		return

	var consumed: float = resources.extract(
		cell.x,
		cell.y,
		ResourceData.ResourceType.WILD_FOOD,
		FOOD_AMOUNT
	)

	if consumed > 0.0:
		var before: float = character.needs.get_value(
			CharacterNeeds.Need.SATIETY
		)

		character.needs.satisfy(
			CharacterNeeds.Need.SATIETY,
			consumed * FOOD_SATIETY
		)

		var after: float = character.needs.get_value(
			CharacterNeeds.Need.SATIETY
		)

		_log(
			character,
			"Съел растений: %.2f | Сытость: %.1f -> %.1f" % [
				consumed,
				before,
				after
			]
		)

	_finish_job(character)


# Начинаем отдых.
func _start_rest(character: CharacterData) -> void:
	var job := ActiveJob.new()

	job.action = NpcUtilityAI.Action.REST
	job.phase = Phase.RESTING
	job.target = character.position
	job.remaining = REST_DURATION

	_jobs[character.id] = job

	character.activity = CharacterData.Activity.SLEEPING

	_log(character, "Отдых")


# Постепенное восстановление бодрости.
func _update_rest(
	character: CharacterData,
	job: ActiveJob,
	delta: float
) -> void:
	var recovery_time: float = minf(delta, job.remaining)

	var before: float = character.needs.get_value(
		CharacterNeeds.Need.ENERGY
	)

	character.needs.satisfy(
		CharacterNeeds.Need.ENERGY,
		recovery_time * REST_RECOVERY_RATE
	)

	var after: float = character.needs.get_value(
		CharacterNeeds.Need.ENERGY
	)

	_log(
		character,
		"Отдых: бодрость %.1f -> %.1f" % [
			before,
			after
		]
	)

	job.remaining -= recovery_time

	if job.remaining <= 0.0:
		_finish_job(character)

	elif after >= 100.0:
		_finish_job(character)


func _finish_job(character: CharacterData) -> void:
	_jobs.erase(character.id)

	if character.is_alive:
		character.activity = CharacterData.Activity.IDLE


# Ищем ближайший доступный источник пищи.
func _find_food_cell(position: Vector2) -> Vector2i:
	var origin: Vector2i = _position_to_cell(position)

	var best_cell: Vector2i = INVALID_CELL
	var best_distance: float = INF

	for y in range(
		origin.y - SEARCH_RADIUS,
		origin.y + SEARCH_RADIUS + 1
	):
		for x in range(
			origin.x - SEARCH_RADIUS,
			origin.x + SEARCH_RADIUS + 1
		):
			var cell := Vector2i(x, y)

			if not _is_inside(cell):
				continue

			var amount: float = resources.get_amount(
				x,
				y,
				ResourceData.ResourceType.WILD_FOOD
			)

			if amount <= 0.0:
				continue

			if not movement_system.is_position_walkable(
				_cell_center(cell)
			):
				continue

			var distance: float = Vector2(
				cell - origin
			).length_squared()

			if distance < best_distance:
				best_distance = distance
				best_cell = cell

	return best_cell


# Выбираем территорию для исследования.
func _find_explore_cell(position: Vector2) -> Vector2i:
	var origin: Vector2i = _position_to_cell(position)

	for attempt in range(EXPLORE_ATTEMPTS):
		var cell := origin + Vector2i(
			_rng.randi_range(-SEARCH_RADIUS, SEARCH_RADIUS),
			_rng.randi_range(-SEARCH_RADIUS, SEARCH_RADIUS)
		)

		if cell == origin:
			continue

		if not _is_inside(cell):
			continue

		if movement_system.is_position_walkable(
			_cell_center(cell)
		):
			return cell

	return INVALID_CELL


func get_current_action(character_id: int) -> int:
	if not _jobs.has(character_id):
		return NpcUtilityAI.Action.IDLE

	var job: ActiveJob = _jobs[character_id]

	return job.action


# Текущее действие для отображения в инспекторе.
func get_activity_text(character_id: int) -> String:
	var character: CharacterData = character_registry.get_character(
		character_id
	)

	if character == null:
		return "Нет данных"

	if not character.is_alive:
		return "Мёртв"

	if _jobs.has(character_id) and _can_control_npc(character):
		var job: ActiveJob = _jobs[character_id]

		match job.phase:
			Phase.EATING:
				return "Ест"

			Phase.RESTING:
				return "Отдыхает"

			Phase.TRAVEL:
				if job.action == NpcUtilityAI.Action.FORAGE:
					return "Ищет пищу"

				if job.action == NpcUtilityAI.Action.EXPLORE:
					return "Исследует местность"

	if movement_system.is_moving(character_id):
		return "Перемещается"

	return "Бездействует"


func _position_to_cell(position: Vector2) -> Vector2i:
	return Vector2i(
		floori(position.x / MovementSystem.TILE_SIZE),
		floori(position.y / MovementSystem.TILE_SIZE)
	)


func _cell_center(cell: Vector2i) -> Vector2:
	return (
		Vector2(cell) + Vector2(0.5, 0.5)
	) * MovementSystem.TILE_SIZE


func _is_inside(cell: Vector2i) -> bool:
	return (
		cell.x >= 0
		and cell.y >= 0
		and cell.x < world.width
		and cell.y < world.height
	)


func _log(
	character: CharacterData,
	message: String
) -> void:
	if not trace_actions:
		return

	print(
		"[NPC #",
		character.id,
		"] ",
		character.get_full_name(),
		": ",
		message
	)
