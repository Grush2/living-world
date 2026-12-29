extends RefCounted

const Build = preload("res://simulation/commands/build_command.gd")
const Prepare = preload("res://simulation/commands/prepare_branches_command.gd")
const Craft = preload("res://simulation/commands/craft_command.gd")
const ItemOrder = preload("res://simulation/commands/item_command.gd")
const Items = preload("res://simulation/characters/item_system.gd")
const Construction = preload("res://simulation/world/construction_system.gd")
const ENERGY := CharacterNeeds.Need.ENERGY
var passed: int = 0
var failed: int = 0


func run() -> bool:
	var game := SaveGameTest.new()._fixture()
	var player := game.local_player.id
	var hero := game.players.get_controlled_character(player)
	var other := game.players.get_controlled_character(player + 1)
	var hut := Vector2i(3, 1)
	var rest := Build.new(player, hero.id, Build.Action.REST, hut)
	var construction := game.commands.action_queue.construction
	hero.needs.set_value(ENERGY, 40.0)
	other.needs.set_value(ENERGY, 40.0)
	_check(not game.commands.execute(rest), "Пустая клетка не даёт отдых в шалаше")
	game.commands.execute(Build.new(player, hero.id, Build.Action.PLACE, hut))
	_check(not game.commands.execute(rest), "Незавершённый шалаш не даёт отдых")
	construction.sites[hut].bundles = Construction.BUNDLES_REQUIRED
	construction.sites[hut].labor = Construction.LABOR_TICKS
	var codec := SimulationSnapshot.new()
	var baseline := codec.capture(game)
	_check(game.commands.execute(rest) and game.movement.is_moving(hero.id)
		and construction.rest_user(hut) == hero.id and hero.activity != CharacterData.Activity.SLEEPING,
		"Дальняя команда занимает место, но отдых по пути не начинается")
	_check(not game.commands.execute(Build.new(player + 1, other.id, Build.Action.REST, hut)),
		"Второй претендент получает отказ до прибытия первого")
	var travelling := _roundtrip(codec, game)
	_check(travelling != null and travelling.commands.action_queue.construction.rest_user(hut) == hero.id,
		"Загрузка подхода восстанавливает занятость")
	if travelling == null:
		return false
	var visitor := travelling.registry.get_character(hero.id)
	var approach := _until_resting(travelling, visitor)
	_check(approach > 0 and visitor.position == GatherSystem.cell_center(hut)
		and visitor.needs.get_value(ENERGY) <= 40.0,
		"Отдых начинается у шалаша без восстановления по дороге")
	_step(travelling, 15)
	var sleeping := _roundtrip(codec, travelling)
	_check(sleeping != null and sleeping.commands.action_queue.construction.rest_user(hut) == hero.id,
		"Загрузка активного отдыха сохраняет место и таймер")
	if sleeping == null:
		return false
	var restored_hero := sleeping.registry.get_character(hero.id)
	var continuation := _finish_rest(sleeping, restored_hero)
	var same := _finish_rest(travelling, visitor)
	_check(continuation == same and restored_hero.needs.get_value(ENERGY) == 100.0
		and sleeping.commands.action_queue.construction.rest_user(hut) == -1,
		"После загрузки отдых завершается на том же тике и освобождает место")
	var contender := Build.new(player + 1, other.id, Build.Action.REST, hut)
	_check(sleeping.commands.execute(contender), "После освобождения места второй персонаж может начать подход")
	sleeping.commands.action_queue.cancel(other.id)
	_check(sleeping.commands.action_queue.construction.rest_user(hut) == -1, "Отмена освобождает место")
	_check(sleeping.commands.execute(contender) and sleeping.commands.execute(Build.new(player, hero.id, Build.Action.REMOVE, hut))
		and sleeping.commands.action_queue.get_action_count(other.id) == 0,
		"Удаление шалаша отменяет подход к нему")
	_compare_rest(codec, baseline, hero.id, hut)
	_test_depleted_map()
	_test_three_maps()
	return failed == 0


func _test_depleted_map() -> void:
	var game := SaveGameTest.new()._fixture()
	var hero := game.players.get_controlled_character(game.local_player.id)
	var cell := hero.get_cell(MovementSystem.TILE_SIZE)
	var player := game.local_player.id
	hero.needs.set_value(ENERGY, 50.0)
	var placed := game.commands.execute(Build.new(player, hero.id, Build.Action.PLACE, cell))
	var refused := not game.commands.execute(Build.new(player, hero.id, Build.Action.WORK, cell))
	var reason := game.commands.last_error
	var fallback := game.commands.execute(RecoveryCommand.new(player, hero.id, CharacterAction.ActionType.REST))
	_check(placed and refused and reason.contains("связку") and fallback and _finish_rest(game, hero) > 0,
		"При нехватке материалов причина видна и обычный отдых остаётся доступен")


func _compare_rest(codec: SimulationSnapshot, baseline: Dictionary, hero_id: int, hut: Vector2i) -> void:
	var outside := codec.restore(baseline)
	var inside := codec.restore(baseline)
	var home := inside.registry.get_character(hero_id).position
	var traveler := inside.registry.get_character(hero_id)
	var regular := outside.registry.get_character(hero_id)
	outside.commands.execute(RecoveryCommand.new(outside.local_player.id, hero_id, CharacterAction.ActionType.REST))
	inside.commands.execute(Build.new(inside.local_player.id, hero_id, Build.Action.REST, hut))
	var regular_ticks := _finish_rest(outside, regular)
	var inward := _until_resting(inside, traveler)
	var rest_ticks := _finish_rest(inside, traveler)
	var restored := traveler.needs.get_value(ENERGY)
	inside.commands.execute(MovementCommand.new(inside.local_player.id, hero_id, home))
	var outward := _arrive(inside, traveler, home)
	_check(regular_ticks > inward + rest_ticks + outward and inward > 0 and rest_ticks > 0 and outward > 0
		and regular.needs.get_value(ENERGY) == restored and restored == 100.0,
		"Близкий шалаш восстанавливает до 100% быстрее даже с учётом дороги туда и обратно")
	print("BUILD-002 comparison: outside %d ticks, approach %d, rest %d, return %d" %
		[regular_ticks, inward, rest_ticks, outward])


func _test_three_maps() -> void:
	for seed_value: int in [42, 981518787, 7]:
		var game := _create_map(seed_value)
		if game == null:
			_check(false, "Стартовая группа на карте %d" % seed_value)
			continue
		var hero := game.players.get_controlled_character(game.local_player.id)
		var home := hero.get_cell(MovementSystem.TILE_SIZE)
		var wood := _find_source(game, hero, ResourceData.ResourceType.WOOD, 3.0)
		var stone := _find_source(game, hero, ResourceData.ResourceType.STONE, 1.0)
		var codec := SimulationSnapshot.new()
		var saved := codec.capture(game)
		for with_tool: bool in [false, true]:
			var branch := codec.restore(saved)
			var done := branch != null and _build_and_rest(branch, home, wood, stone, with_tool)
			print("BUILD-002 cycle: seed %d, chopper %s, success %s" % [seed_value, with_tool, done])
			_check(done, "Полный цикл без F8, карта %d, рубило %s" % [seed_value, with_tool])


func _create_map(seed_value: int) -> SavedSimulation:
	var game := SavedSimulation.new()
	game.world = WorldGenerator.new().generate(128, 128, seed_value)
	game.resources = ResourceGenerator.new().generate(game.world)
	game.registry = CharacterRegistry.new()
	game.character_generator = CharacterGenerator.new(seed_value ^ 86420)
	var group := game.character_generator.generate_starting_group(game.registry, game.world, game.resources, 8)
	if group.size() != 8 or not WaterMap.ensure_starting_water(game.world, game.resources, group):
		return null
	game.players = PlayerManager.new(game.registry)
	game.local_player = game.players.create_player()
	game.players.assign_character(game.local_player.id, group[0].id)
	game.movement = PathMovementSystem.new(game.world, game.registry)
	game.commands = CommandProcessor.new(game.players, game.movement, game.resources)
	game.needs = NeedsSystem.new(game.registry, game.movement, seed_value)
	game.behavior = NpcBehaviorSystem.new(game.world, game.resources, game.registry, game.players,
		game.movement, game.commands.action_queue, seed_value)
	game.runner = SimulationRunner.new(game.commands, game.needs, game.behavior)
	return game


func _find_source(game: SavedSimulation, hero: CharacterData, kind: int, amount: float) -> Vector2i:
	var center := hero.get_cell(MovementSystem.TILE_SIZE)
	for radius in range(13):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) != radius:
					continue
				var cell := center + Vector2i(x, y)
				if (game.resources.get_amount(cell.x, cell.y, kind) >= amount
					and not game.movement.navigation.find_path(hero.position, GatherSystem.cell_center(cell)).is_empty()):
					return cell
	return Construction.NO_SITE


func _build_and_rest(game: SavedSimulation, home: Vector2i, wood: Vector2i, stone: Vector2i, with_tool: bool) -> bool:
	var player := game.local_player.id
	var hero := game.players.get_controlled_character(player)
	if wood == Construction.NO_SITE or (with_tool and stone == Construction.NO_SITE):
		return false
	if with_tool:
		if not _perform(game, hero, GatherCommand.new(player, hero.id, stone, ResourceData.ResourceType.STONE)):
			return false
		if not _perform(game, hero, Craft.new(player, hero.id, true)):
			return false
		var ids := game.commands.items.item_ids(hero.id)
		if ids.size() != 1 or not game.commands.execute(ItemOrder.new(player, hero.id, ids[0], Items.Action.EQUIP)):
			return false
	for index in range(Construction.BUNDLES_REQUIRED):
		if not _perform(game, hero, GatherCommand.new(player, hero.id, wood, ResourceData.ResourceType.WOOD)):
			return false
		if not _perform(game, hero, Prepare.new(player, hero.id, with_tool)):
			return false
	if not game.commands.execute(Build.new(player, hero.id, Build.Action.PLACE, home)):
		return false
	if not _perform(game, hero, Build.new(player, hero.id, Build.Action.WORK, home)):
		return false
	if not _perform(game, hero, Build.new(player, hero.id, Build.Action.REST, home)):
		return false
	return hero.needs.get_value(ENERGY) == 100.0 and game.commands.action_queue.construction.rest_user(home) == -1


func _perform(game: SavedSimulation, hero: CharacterData, command: SimulationCommand) -> bool:
	if not game.commands.execute(command):
		print(game.commands.last_error)
		return false
	for tick in range(300):
		_step(game, 1)
		if game.commands.action_queue.get_action_count(hero.id) == 0:
			return hero.is_alive
	return false


func _until_resting(game: SavedSimulation, hero: CharacterData) -> int:
	for tick in range(1, 200):
		_step(game, 1)
		if hero.activity == CharacterData.Activity.SLEEPING:
			return tick
	return -1


func _finish_rest(game: SavedSimulation, hero: CharacterData) -> int:
	for tick in range(1, 200):
		_step(game, 1)
		if game.commands.action_queue.get_action_count(hero.id) == 0:
			return tick
	return -1


func _arrive(game: SavedSimulation, hero: CharacterData, target: Vector2) -> int:
	for tick in range(1, 200):
		_step(game, 1)
		if hero.position == target:
			return tick
	return -1


func _step(game: SavedSimulation, ticks: int) -> void:
	for tick in range(ticks):
		game.runner.update(SimulationCore.TICK_INTERVAL)


func _roundtrip(codec: SimulationSnapshot, game: SavedSimulation) -> SavedSimulation:
	return codec.restore(JSON.parse_string(JSON.stringify(codec.capture(game))))


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("[OK] " + label)
	else:
		failed += 1
		push_error("[FAIL] " + label)
