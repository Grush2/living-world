extends SceneTree

const Build = preload("res://simulation/commands/build_command.gd")
const Prepare = preload("res://simulation/commands/prepare_branches_command.gd")
const Craft = preload("res://simulation/commands/craft_command.gd")
const Policy = preload("res://simulation/commands/personal_policy_command.gd")
const Items = preload("res://simulation/characters/item_system.gd")
const WOOD := ResourceData.ResourceType.WOOD
const STONE := ResourceData.ResourceType.STONE

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var failures := 0
	for map_seed in [42, 43, 44]:
		for variant in range(4):
			var tool := variant % 2 == 1
			var auto_build := variant >= 2
			var game: Node = load("res://scenes/main.tscn").instantiate()
			game.world_seed = map_seed
			root.add_child(game)
			game.set_process(false)
			game.npc_behavior_system.trace_actions = false
			var result := _play(game, tool, auto_build)
			result["auto_build"] = auto_build
			result["seed"] = map_seed
			result["tool"] = tool
			print("QA_LOOP ", JSON.stringify(result))
			failures += int(not result.has("rest_tick"))
			game.queue_free()
			await process_frame
	print("QA_LOOP failures ", failures)
	quit(int(failures > 0))

func _order(runner: SimulationRunner, command: SimulationCommand, done: Callable) -> bool:
	runner.enqueue_command(command)
	for tick in range(500):
		runner.update(SimulationCore.TICK_INTERVAL)
		if done.call():
			return true
	return false

func _play(game: Node, tool: bool, auto_build: bool) -> Dictionary:
	var runner: SimulationRunner = game.simulation
	runner.set_paused(false)
	runner.set_speed(1.0)
	var player: int = game.local_player.id
	var hero: CharacterData = game.player_manager.get_controlled_character(player)
	var origin := hero.get_cell(MovementSystem.TILE_SIZE)
	var processor: CommandProcessor = game.command_processor
	var sites: Dictionary = processor.action_queue.construction.sites
	var result := {}
	for resource: int in ([STONE, WOOD] if tool else [WOOD]):
		var target := 3 if resource == WOOD else 1
		for amount in range(1, target + 1):
			var cell := _nearest(game, hero, resource)
			if cell.x < 0:
				return {"failed_gather": resource}
			# Match a normal map click. If a neighbour takes the last unit,
			# the repeated order must find the next whole one within the same budget.
			var order := GatherCommand.new(player, hero.id, cell, resource, false, true)
			if not _order(runner, order, func() -> bool: return hero.inventory.get_amount(resource) >= amount):
				return {"failed_gather": resource, "source_left": game.resources.get_amount(cell.x, cell.y, resource)}
			processor.action_queue.cancel(hero.id)
			if not result.has("first_tick"):
				result["first_tick"] = runner.get_current_tick()
			if resource == STONE:
				if not _order(runner, Craft.new(player, hero.id, true),
						func() -> bool: return not processor.items.item_ids(hero.id).is_empty()):
					return {"failed": "craft"}
				if not processor.items.apply(hero, processor.items.item_ids(hero.id)[0], Items.Action.EQUIP).is_empty():
					return {"failed": "equip"}
	for amount in range(1, 4):
		if not _order(runner, Prepare.new(player, hero.id, tool),
				func() -> bool: return hero.inventory.get_amount(InventoryData.PREPARED_BRANCHES) == amount):
			return {"failed": "prepare"}
	if not _order(runner, Build.new(player, hero.id, Build.Action.PLACE, origin),
			func() -> bool: return sites.has(origin) and sites[origin].builder_id == hero.id):
		return {"failed": "place"}
	var work: SimulationCommand
	if auto_build:
		work = Policy.new(player, hero.id, Policy.BUILD, true)
	else:
		work = Build.new(player, hero.id, Build.Action.WORK, origin)
	if not _order(runner, work, func() -> bool: return sites[origin].is_complete()):
		return {"failed": "work"}
	if hero.inventory.get_amount(InventoryData.PREPARED_BRANCHES) != 0.0:
		return {"failed": "bundle consumption"}
	result["build_tick"] = runner.get_current_tick()
	if _order(runner, Build.new(player, hero.id, Build.Action.REST, origin),
			func() -> bool: return hero.activity == CharacterData.Activity.SLEEPING and processor.action_queue.construction.rest_user(origin) == hero.id):
		result["rest_tick"] = runner.get_current_tick()
	return result

func _nearest(game: Node, hero: CharacterData, resource: int) -> Vector2i:
	var start := hero.get_cell(MovementSystem.TILE_SIZE)
	for radius in range(32):
		for x in range(-radius, radius + 1):
			for y in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) != radius:
					continue
				var cell := start + Vector2i(x, y)
				if game.world.is_inside(cell.x, cell.y) and game.resources.get_amount(cell.x, cell.y, resource) >= 1.0:
					if cell == start or not game.movement_system.navigation.find_path(hero.position, GatherSystem.cell_center(cell)).is_empty():
						return cell
	return Vector2i(-1, -1)
