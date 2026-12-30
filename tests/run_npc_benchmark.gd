extends SceneTree

const SEED: int = 981518787
const WARMUP_TICKS: int = 200
const MEASUREMENT_TICKS: int = 1200
const SOAK_TICKS: int = 18000
const AUDIT_INTERVAL: int = 600
const UPDATES_PER_SECOND: int = 60
const SPAWN_DIRECTIONS: Array[Vector2i] = [
	Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP,
]

var _simulation: ObservedRunner
var _behavior: ObservedBehavior
var _movement: ObservedMovement
var _hero: CharacterData
var _player_id: int
var _gather_cell: Vector2i
var _gather_resource: int = -1
var _save_state: SavedSimulation
var _audit_initial := PackedFloat64Array()
var _still_since: Dictionary[int, Array] = {}
var _audit_memory: Array[int] = []
var _unauthorized_rejections: int = 0
var _seed: int = SEED
var _side: int = 128


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty() or args.size() > 4 or args[0] not in ["10", "100", "500", "1000"] or (
		args.size() >= 2 and args[1] not in ["1", "2", "5", "gather", "legacy", "save", "soak", "scarce", "dry", "depleted", "depleted5", "settler", "settlers"]
	) or (
		args.size() >= 3 and not args[2].is_valid_int()
	) or (
		args.size() == 4 and args[3] not in ["128", "256"]
	):
		push_error("После -- укажите число NPC, при необходимости режим, seed и сторону карты")
		quit(2)
		return
	var npc_count: int = args[0].to_int()
	if args.size() >= 3:
		_seed = args[2].to_int()
	if args.size() == 4:
		_side = args[3].to_int()
	var mode: String = args[1] if args.size() >= 2 else ""
	var start_usec: int = Time.get_ticks_usec()
	var world := WorldGenerator.new().generate(_side, _side, _seed)
	var world_usec: int = Time.get_ticks_usec() - start_usec
	start_usec = Time.get_ticks_usec()
	var resources := ResourceGenerator.new().generate(world)
	var resources_usec: int = Time.get_ticks_usec() - start_usec
	start_usec = Time.get_ticks_usec()
	if not _setup(world, resources, npc_count, mode == "dry"):
		push_error("Не удалось создать нагрузочный сценарий")
		quit(1)
		return
	var setup_usec: int = Time.get_ticks_usec() - start_usec
	if mode == "settler":
		_behavior.select_first_settler()
	elif mode == "settlers":
		_behavior.select_settlers()
	var with_settlers := mode in ["settler", "settlers"]
	var spawn: Vector2i = _hero.get_cell(MovementSystem.TILE_SIZE)
	var speed: int = 1
	var delta: float = SimulationCore.TICK_INTERVAL
	var active_gather: bool = mode == "gather"
	var legacy: bool = mode == "legacy"
	var measure_save: bool = mode == "save"
	var soak: bool = mode == "soak"
	var scarce: bool = mode == "scarce"
	if mode in ["depleted", "depleted5"]:
		_deplete_renewables(resources)
	if scarce:
		_make_food_scarce(resources)
	if soak:
		_audit_initial = _resource_totals()
		if _audit_initial.is_empty():
			quit(1)
			return
		_simulation.command_resolved.connect(_observe_authority)
	_behavior.legacy_cadence = legacy
	if active_gather and not _find_gather_source(resources):
		push_error("Нет подходящего источника для замера сбора")
		quit(1)
		return
	if with_settlers or mode in ["1", "2", "5", "depleted5"]:
		speed = 5 if mode == "depleted5" else (1 if with_settlers else mode.to_int())
		delta = 1.0 / UPDATES_PER_SECOND
	_simulation.set_speed(speed)
	var ticks_per_update: float = delta * speed / SimulationCore.TICK_INTERVAL
	var warmup_updates: int = roundi(WARMUP_TICKS / ticks_per_update)
	var measured_ticks: int = SOAK_TICKS if soak else MEASUREMENT_TICKS
	var measured_updates: int = roundi(measured_ticks / ticks_per_update)
	for update_index in range(warmup_updates):
		_behavior.observe_eligibility()
		_simulation.update(delta)

	var samples := PackedFloat64Array()
	samples.resize(measured_updates)
	_behavior.collect_samples = true
	_simulation.measure_regrowth = true
	_simulation.measure_individual_ticks = speed > 1 or with_settlers
	var initial_decisions: int = _behavior.decisions
	var initial_requests: int = _movement.requests
	var initial_failed_routes: int = _movement.failed_requests
	var max_debt_ticks: int = 0
	for index in range(measured_updates):
		if active_gather and index % 100 == 0:
			_simulation.enqueue_command(GatherCommand.new(_player_id, _hero.id, _gather_cell, _gather_resource))
		if soak and index % AUDIT_INTERVAL == 0:
			_simulation.enqueue_command(MovementCommand.new(_player_id,
				_behavior.observed_characters[1].id, _hero.position))
		_behavior.observe_eligibility()
		start_usec = Time.get_ticks_usec()
		_simulation.update(delta)
		samples[index] = (Time.get_ticks_usec() - start_usec) / 1000.0
		max_debt_ticks = maxi(max_debt_ticks, _debt_ticks())
		if soak and (not _watch_tasks() or ((index + 1) % AUDIT_INTERVAL == 0 and not _audit_state())):
			quit(1)
			return
	var decisions: int = _behavior.decisions - initial_decisions
	var requests: int = _movement.requests - initial_requests
	_behavior.observe_eligibility()
	if _simulation.get_current_tick() != WARMUP_TICKS + measured_ticks or decisions <= 0 or requests <= 0:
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
		"seed": _seed,
		"size": [_side, _side],
		"spawn_terrain": world.get_terrain(spawn.x, spawn.y),
		"spawn_biome": world.get_biome(spawn.x, spawn.y),
		"autonomous_npcs": npc_count,
		"heroes": 1,
		"warmup_seconds": WARMUP_TICKS * SimulationCore.TICK_INTERVAL,
		"measured_seconds": measured_ticks * SimulationCore.TICK_INTERVAL,
		"measured_ticks": measured_ticks,
		"world_ms": world_usec / 1000.0,
		"resources_ms": resources_usec / 1000.0,
		"setup_ms": setup_usec / 1000.0,
		"decisions": decisions,
		"route_requests": requests,
		"failed_route_requests": _movement.failed_requests - initial_failed_routes,
		"max_debt_ticks": max_debt_ticks,
		"decision_wait_seconds": _statistics(_behavior.wait_samples),
		"pending_at_end": _behavior.eligible_since.size(),
		"pending_max_seconds": _behavior.longest_pending_wait(),
		"scheduler": "legacy" if legacy else "per_tick",
		"npc_gather_successes": _behavior.gather_successes,
		"npc_drink_started": _behavior.drink_started,
		"settler_enabled": with_settlers,
		"settler_sites": _behavior.action_queue.construction.sites.size(),
		"dry": mode == "dry",
		"npc_gather_failures": _behavior.gather_failures,
		"npc_gather_failure_reasons": _behavior.failure_reasons,
		"npc_gather_duration_seconds": _statistics(_behavior.gather_durations),
		"regrowth_ms_per_tick": _statistics(_simulation.regrowth_samples),
		"regrowth_ms_active_batch": _statistics(_simulation.regrowth_batches),
		"regrowth_sources_total": _simulation.regrowth_sources,
		"regrowth_sources_max_batch": _simulation.max_regrowth_sources,
	}
	if with_settlers:
		var site = _behavior.action_queue.construction.sites.get(_behavior.settler.site_cell)
		report["settler_completed_hut"] = site != null and site.is_complete()
		var completed := 0
		for hut in _behavior.action_queue.construction.sites.values():
			var owner := _behavior.settler_for(hut.builder_id)
			if owner != null and hut.is_complete() and _behavior.action_queue.construction.sites.get(owner.site_cell) == hut:
				completed += 1
		report["settler_count"] = 1 + _behavior.additional_settlers.size()
		report["settler_completed_huts"] = completed
	if ticks_per_update == 1.0:
		report["tick_ms"] = _statistics(samples)
	else:
		report["speed"] = speed
		report["updates_per_second"] = UPDATES_PER_SECOND
		report["update_ms"] = _statistics(samples)
		report["simulation_ms_per_second"] = report["update_ms"]["mean"] * UPDATES_PER_SECOND
		if _simulation.measure_individual_ticks:
			report["tick_ms"] = _statistics(_simulation.tick_samples)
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
	if soak:
		var codec := SimulationSnapshot.new()
		var snapshot: Dictionary = codec.capture(_save_state)
		var canonical: String = JSON.stringify(snapshot, "", true, true)
		if _unauthorized_rejections != measured_updates / AUDIT_INTERVAL or codec.restore(JSON.parse_string(canonical)) == null:
			push_error("Не прошла проверка полномочий или итогового снимка: " + codec.error)
			quit(1)
			return
		report["soak_sha256"] = canonical.sha256_text()
		report["checkpoints"] = _audit_memory.size()
		report["checkpoint_memory_first"] = _audit_memory[0]
		report["checkpoint_memory_last"] = _audit_memory[-1]
		report["checkpoint_memory_max"] = _audit_memory.max()
		report["unauthorized_rejected"] = _unauthorized_rejections
		report["food_consumed"] = _behavior.food_consumed
	print(JSON.stringify(report))
	quit(0)


func _make_food_scarce(resources: ResourceData) -> void:
	for y in range(resources.height):
		for x in range(resources.width):
			var amount: float = minf(resources.get_amount(x, y, NpcBehaviorSystem.FOOD), 0.125) if (x + 3 * y) % 17 == 0 else 0.0
			resources.set_initial_amount(x, y, NpcBehaviorSystem.FOOD, amount)


func _deplete_renewables(resources: ResourceData) -> void:
	for y in range(resources.height):
		for x in range(resources.width):
			for kind in range(ResourceData.RESOURCE_COUNT):
				if not resources.is_renewable(kind):
					continue
				var amount: float = resources.get_amount(x, y, kind)
				if amount > 0.0:
					resources.extract(x, y, kind, amount)


func _debt_ticks() -> int:
	return floori((_simulation._clock._accumulator + SimulationCore.TICK_ROUNDING_TOLERANCE) / SimulationCore.TICK_INTERVAL)


func _observe_authority(_sequence: int, _player: int, accepted: bool, _reason: String, _tick: int) -> void:
	if not accepted:
		_unauthorized_rejections += 1


func _resource_totals() -> PackedFloat64Array:
	var totals := PackedFloat64Array()
	totals.resize(ResourceData.RESOURCE_COUNT)
	var resources: ResourceData = _save_state.resources
	for index in range(resources.amounts.size()):
		var amount: float = resources.amounts[index]
		if not is_finite(amount) or amount < 0.0 or amount > resources.capacities[index]:
			push_error("Некорректный запас клетки")
			return PackedFloat64Array()
		totals[index % ResourceData.RESOURCE_COUNT] += amount
	for character in _save_state.registry.get_all_characters():
		var stock: Dictionary[int, float] = character.inventory.get_contents()
		for id in stock:
			if not ResourceData.is_valid_resource(id) or not is_finite(stock[id]) or stock[id] <= 0.0:
				push_error("Некорректный запас персонажа")
				return PackedFloat64Array()
			totals[id] += stock[id]
	return totals


func _audit_state() -> bool:
	var totals: PackedFloat64Array = _resource_totals()
	if totals.is_empty():
		return false
	totals[NpcBehaviorSystem.FOOD] += _behavior.food_consumed
	for index in range(totals.size()):
		var regrowth: float = _save_state.resources.regrowth_totals[index]
		if absf(totals[index] - (_audit_initial[index] + regrowth)) > 0.000001:
			push_error("Баланс ресурса не сошёлся: %d" % index)
			return false
	var ids: Dictionary[int, bool] = {}
	for character in _save_state.registry.get_all_characters():
		if character.id <= 0 or ids.has(character.id) or _save_state.registry.get_character(character.id) != character:
			push_error("Повреждён идентификатор персонажа")
			return false
		ids[character.id] = true
		for value in character.needs.values:
			if not is_finite(value) or value < 0.0 or value > 100.0:
				push_error("Некорректная потребность")
				return false
	if _hero != _save_state.players.get_controlled_character(_player_id) or _behavior._jobs.has(_hero.id):
		push_error("Нарушена принадлежность героя")
		return false
	_audit_memory.append(OS.get_static_memory_usage())
	return true


func _watch_tasks() -> bool:
	for character in _behavior.observed_characters:
		var job: NpcBehaviorSystem.ActiveJob = _behavior._jobs.get(character.id)
		if job == null:
			_still_since.erase(character.id)
			continue
		var recovery: CharacterAction = _save_state.commands.action_queue.get_recovery_action(character.id)
		var signature: Array = [job.get_instance_id(), character.position, recovery.remaining if recovery != null else 0.0,
			_save_state.commands.action_queue.get_gather_text(character.id)]
		var previous: Array = _still_since.get(character.id, [])
		if previous.is_empty() or previous[0] != signature:
			_still_since[character.id] = [signature, _simulation.get_current_tick()]
		elif _simulation.get_current_tick() - int(previous[1]) > 150:
			push_error("Действие без прогресса более 15 игровых секунд: NPC #%d" % character.id)
			return false
	return true


func _setup(world: WorldData, resources: ResourceData, npc_count: int, dry: bool) -> bool:
	var finder := SpawnLocationFinder.new()
	var center: Vector2i = finder.find_spawn_location(world, resources, 8)
	if center == SpawnLocationFinder.INVALID_CELL:
		return false
	var cells := _spawn_cells(finder, world, center, npc_count + 1)
	if cells.size() != npc_count + 1:
		return false
	var registry := CharacterRegistry.new()
	var generator := CharacterGenerator.new(_seed ^ 86420)
	for cell in cells:
		generator.generate_character(registry, cell)
	var starting_group: Array[CharacterData] = registry.get_living_characters().slice(0, 8)
	if not WaterMap.ensure_starting_water(world, resources, starting_group):
		return false
	if dry:
		for i in range(world.water_types.size()):
			if world.water_types[i] == WorldData.WaterType.FRESH:
				world.water_types[i] = WorldData.WaterType.SALT
	var players := PlayerManager.new(registry)
	var player := players.create_player("Главный персонаж бенчмарка")
	_hero = registry.get_living_characters()[0]
	_player_id = player.id
	if not players.assign_character(_player_id, _hero.id):
		return false
	_movement = ObservedMovement.new(world, registry)
	var commands := CommandProcessor.new(players, _movement, resources)
	var needs := NeedsSystem.new(registry, _movement, _seed)
	_behavior = ObservedBehavior.new(world, resources, registry, players, _movement, commands.action_queue, _seed)
	_behavior.observed_characters = registry.get_living_characters()
	_simulation = ObservedRunner.new(commands, needs, _behavior)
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


class ObservedRunner extends SimulationRunner:
	var measure_individual_ticks: bool
	var tick_samples := PackedFloat64Array()
	var measure_regrowth: bool
	var regrowth_samples := PackedFloat64Array()
	var regrowth_batches := PackedFloat64Array()
	var regrowth_sources: int
	var max_regrowth_sources: int

	func _update_resources(tick: int) -> int:
		if not measure_regrowth:
			return super._update_resources(tick)
		var started: int = Time.get_ticks_usec()
		var count: int = super._update_resources(tick)
		var elapsed: float = (Time.get_ticks_usec() - started) / 1000.0
		regrowth_samples.append(elapsed)
		if count > 0:
			regrowth_batches.append(elapsed)
			regrowth_sources += count
			max_regrowth_sources = maxi(max_regrowth_sources, count)
		return count

	func _run_tick(tick: int) -> void:
		if not measure_individual_ticks:
			super._run_tick(tick)
			return
		var started: int = Time.get_ticks_usec()
		super._run_tick(tick)
		tick_samples.append((Time.get_ticks_usec() - started) / 1000.0)


class ObservedMovement extends PathMovementSystem:
	var requests: int = 0
	var failed_requests: int = 0

	func set_target(character_id: int, target: Vector2) -> bool:
		requests += 1
		var accepted: bool = super.set_target(character_id, target)
		if not accepted:
			failed_requests += 1
		return accepted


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
	var failure_reasons: Dictionary[String, int] = {}
	var drink_started: int = 0
	var food_consumed: float = 0.0
	var _scan: int = 0
	var _gather_started: Dictionary[int, int] = {}

	func _update_recovery(job: ActiveJob, delta: float) -> void:
		if job.phase != Phase.EATING:
			super._update_recovery(job, delta)
			return
		var before: float = job.character.inventory.get_amount(FOOD)
		super._update_recovery(job, delta)
		food_consumed += before - job.character.inventory.get_amount(FOOD)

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
		if collect_samples and get_current_action(character.id) == NpcUtilityAI.Action.DRINK:
			drink_started += 1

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
					failure_reasons[reason] = failure_reasons.get(reason, 0) + 1
				gather_durations.append((_scan - _gather_started[character_id]) * SimulationCore.TICK_INTERVAL)
			_gather_started.erase(character_id)
		super._on_gather_finished(character_id, reason)

	func longest_pending_wait() -> float:
		var longest: int = 0
		for first_scan in eligible_since.values():
			longest = maxi(longest, _scan - first_scan)
		return longest * SimulationCore.TICK_INTERVAL
