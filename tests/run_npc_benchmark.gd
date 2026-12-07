extends SceneTree

const SEED: int = 981518787
const SIZE := Vector2i(128, 128)
const WARMUP_TICKS: int = 200
const MEASUREMENT_TICKS: int = 1200
const UPDATES_PER_SECOND: int = 60
const SPAWN_DIRECTIONS: Array[Vector2i] = [
	Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP,
]

var _simulation: SimulationRunner
var _behavior: ObservedBehavior
var _movement: ObservedMovement
var _hero: CharacterData
var _player_id: int
var _gather_cell: Vector2i
var _gather_resource: int = -1
var _save_state: SavedSimulation


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty() or args.size() > 2 or args[0] not in ["10", "100", "500"] or (
		args.size() == 2 and args[1] not in ["1", "2", "5", "gather", "legacy", "save"]
	):
		push_error("После -- укажите число NPC (10, 100, 500) и при необходимости 1, 2, 5, gather, legacy или save")
		quit(2)
		return
	var npc_count: int = args[0].to_int()
	var start_usec: int = Time.get_ticks_usec()
	var world := WorldGenerator.new().generate(SIZE.x, SIZE.y, SEED)
	var world_usec: int = Time.get_ticks_usec() - start_usec
	start_usec = Time.get_ticks_usec()
	var resources := ResourceGenerator.new().generate(world)
	var resources_usec: int = Time.get_ticks_usec() - start_usec
	start_usec = Time.get_ticks_usec()
	if not _setup(world, resources, npc_count):
		push_error("Не удалось создать нагрузочный сценарий")
		quit(1)
		return
	var setup_usec: int = Time.get_ticks_usec() - start_usec
	var speed: int = 1
	var delta: float = SimulationCore.TICK_INTERVAL
	var active_gather: bool = args.size() == 2 and args[1] == "gather"
	var legacy: bool = args.size() == 2 and args[1] == "legacy"
	var measure_save: bool = args.size() == 2 and args[1] == "save"
	_behavior.legacy_cadence = legacy
	if active_gather and not _find_gather_source(resources):
		push_error("Нет подходящего источника для замера сбора")
		quit(1)
		return
	if args.size() == 2 and not active_gather and not legacy and not measure_save:
		speed = args[1].to_int()
		delta = 1.0 / UPDATES_PER_SECOND
	_simulation.set_speed(speed)
	var ticks_per_update: float = delta * speed / SimulationCore.TICK_INTERVAL
	var warmup_updates: int = roundi(WARMUP_TICKS / ticks_per_update)
	var measured_updates: int = roundi(MEASUREMENT_TICKS / ticks_per_update)
	for update_index in range(warmup_updates):
		_behavior.observe_eligibility()
		_simulation.update(delta)

	var samples := PackedFloat64Array()
	samples.resize(measured_updates)
	_behavior.collect_samples = true
	var initial_decisions: int = _behavior.decisions
	var initial_requests: int = _movement.requests
	for index in range(measured_updates):
		if active_gather and index % 100 == 0:
			_simulation.enqueue_command(GatherCommand.new(_player_id, _hero.id, _gather_cell, _gather_resource))
		_behavior.observe_eligibility()
		start_usec = Time.get_ticks_usec()
		_simulation.update(delta)
		samples[index] = (Time.get_ticks_usec() - start_usec) / 1000.0
	var decisions: int = _behavior.decisions - initial_decisions
	var requests: int = _movement.requests - initial_requests
	_behavior.observe_eligibility()
	if _simulation.get_current_tick() != WARMUP_TICKS + MEASUREMENT_TICKS or decisions <= 0 or requests <= 0:
		push_error("Нагрузочный сценарий не выполнил необходимое число тиков или не активировал NPC")
		quit(1)
		return

	var memory_info: Dictionary = OS.get_memory_info()
	var version: Dictionary = Engine.get_version_info()
	var report: Dictionary = {
		"godot": version["string"],
		"os": OS.get_name() + " " + OS.get_version(),
		"cpu": OS.get_processor_name(),
		"logical_processors": OS.get_processor_count(),
		"physical_memory_bytes": memory_info.get("physical", -1),
		"godot_static_bytes_end": OS.get_static_memory_usage(),
		"godot_static_bytes_peak": OS.get_static_memory_peak_usage(),
		"seed": SEED,
		"size": [SIZE.x, SIZE.y],
		"autonomous_npcs": npc_count,
		"heroes": 1,
		"warmup_seconds": WARMUP_TICKS * SimulationCore.TICK_INTERVAL,
		"measured_seconds": MEASUREMENT_TICKS * SimulationCore.TICK_INTERVAL,
		"measured_ticks": MEASUREMENT_TICKS,
		"world_ms": world_usec / 1000.0,
		"resources_ms": resources_usec / 1000.0,
		"setup_ms": setup_usec / 1000.0,
		"decisions": decisions,
		"route_requests": requests,
		"decision_wait_seconds": _statistics(_behavior.wait_samples),
		"pending_at_end": _behavior.eligible_since.size(),
		"pending_max_seconds": _behavior.longest_pending_wait(),
		"scheduler": "legacy" if legacy else "per_tick",
		"npc_gather_successes": _behavior.gather_successes,
		"npc_gather_failures": _behavior.gather_failures,
		"npc_gather_duration_seconds": _statistics(_behavior.gather_durations),
	}
	if args.size() == 1 or active_gather or legacy or measure_save:
		report["tick_ms"] = _statistics(samples)
	else:
		report["speed"] = speed
		report["updates_per_second"] = UPDATES_PER_SECOND
		report["update_ms"] = _statistics(samples)
		report["simulation_ms_per_second"] = report["update_ms"]["mean"] * UPDATES_PER_SECOND
	if active_gather:
		var gathered: float = _hero.inventory.get_amount(_gather_resource)
		if gathered != 12.0:
			push_error("В сценарии ожидалось 12 успешных циклов сбора")
			quit(1)
			return
		report["gathered"] = gathered
		report["gather_cell"] = [_gather_cell.x, _gather_cell.y]
		report["gather_resource"] = _gather_resource
	if measure_save:
		var save_result: Dictionary = _measure_save()
		if save_result.is_empty():
			quit(1)
			return
		report["save"] = save_result
	print(JSON.stringify(report))
	quit(0)


func _setup(world: WorldData, resources: ResourceData, npc_count: int) -> bool:
	var finder := SpawnLocationFinder.new()
	var center: Vector2i = finder.find_spawn_location(world, resources, 8)
	if center == SpawnLocationFinder.INVALID_CELL:
		return false
	var cells := _spawn_cells(finder, world, center, npc_count + 1)
	if cells.size() != npc_count + 1:
		return false
	var registry := CharacterRegistry.new()
	var generator := CharacterGenerator.new(SEED ^ 86420)
	for cell in cells:
		generator.generate_character(registry, cell)
	var players := PlayerManager.new(registry)
	var player := players.create_player("Главный персонаж бенчмарка")
	_hero = registry.get_living_characters()[0]
	_player_id = player.id
	if not players.assign_character(_player_id, _hero.id):
		return false
	_movement = ObservedMovement.new(world, registry)
	var commands := CommandProcessor.new(players, _movement, resources)
	var needs := NeedsSystem.new(registry, _movement, SEED)
	_behavior = ObservedBehavior.new(world, resources, registry, players, _movement, commands.action_queue, SEED)
	_behavior.observed_characters = registry.get_living_characters()
	_simulation = SimulationRunner.new(commands, needs, _behavior)
	_save_state = SavedSimulation.new()
	_save_state.world = world
	_save_state.resources = resources
	_save_state.registry = registry
	_save_state.character_generator = generator
	_save_state.players = players
	_save_state.local_player = player
	_save_state.movement = _movement
	_save_state.commands = commands
	_save_state.needs = needs
	_save_state.behavior = _behavior
	_save_state.runner = _simulation
	return true


func _measure_save() -> Dictionary:
	var directory: String = OS.get_environment("TEMP")
	if directory.is_empty():
		directory = OS.get_environment("TMPDIR")
	if directory.is_empty():
		directory = "user://"
	var path: String = directory.path_join("living-world-save-benchmark-%d.json" % OS.get_process_id())
	var slot := SaveSlot.new(path)
	var started: int = Time.get_ticks_usec()
	if not slot.save(_save_state):
		push_error(slot.error)
		return {}
	var report: Dictionary = slot.timings.duplicate()
	report["save_total_usec"] = Time.get_ticks_usec() - started
	var loaded: SavedSimulation = slot.load_game()
	report["load_usec"] = slot.timings["load_usec"]
	report["peak_bytes"] = OS.get_static_memory_peak_usage()
	for suffix in ["", ".bak", ".tmp", ".bak.tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	if loaded == null or loaded.runner.get_current_tick() != _simulation.get_current_tick():
		push_error("Ошибка замера загрузки: " + slot.error)
		return {}
	return report


func _find_gather_source(resources: ResourceData) -> bool:
	var origin: Vector2i = _movement.navigation.position_to_cell(_hero.position)
	for direction in SPAWN_DIRECTIONS:
		var cell: Vector2i = origin + direction
		var center: Vector2 = GatherSystem.cell_center(cell)
		for resource: int in [ResourceData.ResourceType.WOOD, ResourceData.ResourceType.STONE]:
			if resources.get_amount(cell.x, cell.y, resource) >= 12.0 and not (
				_movement.navigation.find_path(_hero.position, center).is_empty()
			):
				_gather_resource = resource
				_gather_cell = cell
				return true
	return false


# Общая стартовая область. Порядок обхода даёт обоим сценариям одинаковый префикс жителей.
func _spawn_cells(
	finder: SpawnLocationFinder, world: WorldData, center: Vector2i, count: int
) -> Array[Vector2i]:
	var cells: Array[Vector2i] = [center]
	var visited: Dictionary[Vector2i, bool] = {center: true}
	var cursor: int = 0
	while cursor < cells.size() and cells.size() < count:
		for direction in SPAWN_DIRECTIONS:
			var neighbor: Vector2i = cells[cursor] + direction
			if not visited.has(neighbor) and finder.is_walkable(world, neighbor):
				visited[neighbor] = true
				cells.append(neighbor)
				if cells.size() == count:
					return cells
		cursor += 1
	return cells


func _statistics(samples: PackedFloat64Array) -> Dictionary:
	if samples.is_empty():
		return {"samples": 0}
	samples.sort()
	var total: float = 0.0
	for sample in samples:
		total += sample
	return {
		"samples": samples.size(),
		"mean": total / samples.size(),
		"p50": samples[ceili(0.50 * samples.size()) - 1],
		"p95": samples[ceili(0.95 * samples.size()) - 1],
		"p99": samples[ceili(0.99 * samples.size()) - 1],
		"max": samples[-1],
	}


class ObservedMovement extends PathMovementSystem:
	var requests: int = 0

	func set_target(character_id: int, target: Vector2) -> bool:
		requests += 1
		return super.set_target(character_id, target)


class ObservedBehavior extends NpcBehaviorSystem:
	var decisions: int = 0
	var collect_samples: bool = false
	var legacy_cadence: bool = false
	var observed_characters: Array[CharacterData] = []
	var eligible_since: Dictionary[int, int] = {}
	var wait_samples := PackedFloat64Array()
	var gather_durations := PackedFloat64Array()
	var gather_successes: int = 0
	var gather_failures: int = 0
	var _scan: int = 0
	var _gather_started: Dictionary[int, int] = {}

	func _schedule_decisions() -> void:
		_scan += 1
		if not legacy_cadence:
			super._schedule_decisions()
		elif _scan % 10 == 0:
			_run_decisions(4, observed_characters.size())

	func observe_eligibility() -> void:
		for character in observed_characters:
			var id: int = character.id
			if can_schedule(character):
				if not eligible_since.has(id):
					eligible_since[id] = _scan + 1
			else:
				eligible_since.erase(id)

	func _decide(character: CharacterData) -> void:
		decisions += 1
		if collect_samples:
			wait_samples.append((_scan - eligible_since.get(character.id, _scan)) * SimulationCore.TICK_INTERVAL)
		eligible_since.erase(character.id)
		super._decide(character)

	func _try_gather_food(character: CharacterData, amount: float) -> bool:
		if not super._try_gather_food(character, amount):
			return false
		_gather_started[character.id] = _scan
		return true

	func _on_gather_finished(character_id: int, reason: String) -> void:
		if _gather_started.has(character_id):
			if collect_samples:
				if reason.is_empty():
					gather_successes += 1
				else:
					gather_failures += 1
				gather_durations.append((_scan - _gather_started[character_id]) * SimulationCore.TICK_INTERVAL)
			_gather_started.erase(character_id)
		super._on_gather_finished(character_id, reason)

	func longest_pending_wait() -> float:
		var longest: int = 0
		for first_scan in eligible_since.values():
			longest = maxi(longest, _scan - first_scan)
		return longest * SimulationCore.TICK_INTERVAL
