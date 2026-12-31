extends SceneTree

const WOOD := ResourceData.ResourceType.WOOD
const FOOD := ResourceData.ResourceType.WILD_FOOD
const STONE := ResourceData.ResourceType.STONE

func _initialize() -> void:
	var starts := 0
	var complete_days := 0
	var supplies := 0
	var days := 0
	var totals := Vector3.ZERO
	var distance := 0.0
	for seed_id in range(50):
		var world := WorldGenerator.new().generate(128, 128, seed_id)
		var data := ResourceGenerator.new().generate(world)
		var registry := CharacterRegistry.new()
		var group := CharacterGenerator.new(seed_id ^ 86420).generate_starting_group(registry, world, data, 8)
		if group.size() != 8 or not WaterMap.ensure_starting_water(world, data, group):
			continue
		starts += 1
		var cell := group[0].get_cell(32)
		distance += cell.distance_to(Vector2i(64, 64))
		var available := SpawnLocationFinder.new().get_spawn_cells(world, cell, 81)
		var timber := false
		var stock := Vector3.ZERO
		for c in available:
			timber = timber or ResourceGenerator.has_tree(world, c)
			stock += Vector3(data.get_amount(c.x, c.y, WOOD), data.get_amount(c.x, c.y, FOOD), data.get_amount(c.x, c.y, STONE))
		totals += stock
		if timber and stock.x >= 15 and stock.y >= 1 and stock.z >= 1:
			supplies += 1
		else:
			print("shortage ", seed_id, " ", stock)
		if stock.y >= 16:
			days += 1
		if seed_id in [42, 43, 44]:
			complete_days += int(_first_day(world, data, registry))
	print("starts ", starts, " ready ", supplies, " avg wood,food,stone ", totals / starts, " food for 8x2 ", days, " distance ", distance / starts)
	quit(int(starts != 50 or supplies < 45 or complete_days != 3))


func _first_day(world: WorldData, data: ResourceData, registry: CharacterRegistry) -> bool:
	var players := PlayerManager.new(registry)
	var player := players.create_player("Проверка первого дня")
	var rng := RandomNumberGenerator.new()
	rng.seed = world.world_seed ^ 741852
	var group := registry.get_living_characters()
	var hero := group[rng.randi_range(0, group.size() - 1)]
	if not players.assign_character(player.id, hero.id):
		return false
	var movement := PathMovementSystem.new(world, registry)
	var commands := CommandProcessor.new(players, movement, data)
	var needs := NeedsSystem.new(registry, movement, world.world_seed)
	var ai := NpcBehaviorSystem.new(world, data, registry, players, movement, commands.action_queue, world.world_seed)
	ai.select_settlers()
	var runner := SimulationRunner.new(commands, needs, ai)
	var completed := 0
	var asleep := 0
	for tick in range(1, 14401):
		runner.update(SimulationCore.TICK_INTERVAL)
		if tick == 9000:
			for site in commands.action_queue.construction.sites.values():
				completed += int(site.is_complete())
		if tick == 10200:
			for id in [ai.settler.actor_id] + ai.additional_settlers.keys():
				asleep += int(commands.action_queue.is_inside_hut(id))
	var minimum := 100.0
	for actor in group:
		if actor != hero:
			minimum = minf(minimum, actor.needs.get_value(CharacterNeeds.Need.SATIETY))
	print("day ", world.world_seed, " complete by night ", completed, " sleeping in huts ", asleep, " minimum NPC satiety ", minimum)
	return completed == 3 and asleep == 3 and minimum > 0.0
