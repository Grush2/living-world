class_name SimulationSnapshot
extends SnapshotReader

const SCHEMA_VERSION: int = 24
const SurvivalSystem = preload("res://simulation/world/survival_system.gd")
const PersonalPolicyCommand = preload("res://simulation/commands/personal_policy_command.gd")
const ConstructionSystem = preload("res://simulation/world/construction_system.gd")
const ItemSystem = preload("res://simulation/characters/item_system.gd")
const GAME_VERSION: String = "0.0.2"
const LEGACY_GAME_VERSION: String = "0.0.1"
const GENERATOR_VERSION: int = 1
const MAX_SIDE: int = 512
const MAX_CHARACTERS: int = 10000
const MAX_PLAYERS: int = 10000


func capture(game: SavedSimulation) -> Dictionary:
	error = ""
	if game == null or game.runner._updating:
		error = "Снимок доступен между обновлениями симуляции"
		return {}
	var people: Array[Dictionary] = []
	for person in game.registry.get_all_characters():
		people.append(_save_character(person))
	var players: Array[Dictionary] = []
	for player: PlayerData in game.players._players.values():
		var routines: Dictionary = {}
		for key: int in player.routines:
			routines[str(key)] = player.routines[key]
		players.append({
			"routines": routines,
			"id": str(player.id), "name": player.player_name, "controlled": str(player.controlled_character_id),
			"automation": player.unlocked_automation.duplicate(true),
			"work_order": player.work_order.duplicate(), "personal_policy": player.personal_policy, "policy_retry_tick": str(player.policy_retry_tick),
			"policy_deficits": player.policy_deficits.duplicate(), "plant_stock_target": player.plant_stock_target,
			"wood_stock_target": player.stock_targets[ResourceData.ResourceType.WOOD],
			"stone_stock_target": player.stock_targets[ResourceData.ResourceType.STONE],
		})
	var runtime := SnapshotRuntime.new()
	var runtime_data: Dictionary = runtime.capture(game)
	if not runtime.error.is_empty():
		error = runtime.error
		return {}
	var regrowth: Array[Array] = []
	for bucket in game.resources.regrowth_buckets:
		for index in bucket:
			var source: ResourceData.Regrowth = bucket[index]
			regrowth.append([index, source.stock, str(source.tick)])
	var sites: Array[Dictionary] = []
	for cell: Vector2i in game.commands.action_queue.construction.sites:
		var site: ConstructionSystem.Site = game.commands.action_queue.construction.sites[cell]
		sites.append({"cell": cell_pair(cell), "bundles": site.bundles, "labor": site.labor, "builder": str(site.builder_id)})
	return {
		"schema_version": SCHEMA_VERSION, "game_version": GAME_VERSION, "generator_version": GENERATOR_VERSION,
		"world": {
			"seed": str(game.world.world_seed), "width": game.world.width, "height": game.world.height,
			"elevation": Array(game.world.elevation), "temperature": Array(game.world.temperature),
			"moisture": Array(game.world.moisture), "terrain": Array(game.world.terrain), "biome": Array(game.world.biome),
			"water_types": Array(game.world.water_types),
		},
		"resources": {
			"amounts": Array(game.resources.amounts), "capacities": Array(game.resources.capacities),
			"fertility": Array(game.resources.fertility),
			"regrowth": regrowth,
		},
		"characters": people, "next_character_id": str(game.registry._next_id),
		"players": players, "next_player_id": str(game.players._next_player_id), "local_player": str(game.local_player.id),
		"character_rng": str(game.character_generator._rng.state),
		"items": _capture_items(game.commands.items),
		"construction_sites": sites,
		"hearths": game.commands.survival.hearths.keys().map(func(point: Vector2i) -> Array: return Array(cell_pair(point))),
		"fires": _cell_records(game.commands.survival.fires),
		"harvested": _cell_records(game.commands.survival.harvested),
		"runtime": runtime_data,
	}


func restore(raw: Variant) -> SavedSimulation:
	error = ""
	var data: Dictionary = object(raw, "снимок")
	if not error.is_empty():
		return null
	var version: int = small_int(data.get("schema_version"), "schema_version", 1, SCHEMA_VERSION)
	if not error.is_empty():
		error = "Неподдерживаемая версия формата сохранения"
		return null
	var expected_game: String = LEGACY_GAME_VERSION if version == 1 else GAME_VERSION
	if data.get("game_version") != expected_game or data.get("generator_version") != GENERATOR_VERSION:
		error = "Сохранение создано несовместимой версией игры или генератора"
		return null
	var game := SavedSimulation.new()
	_restore_world(game, data, version)
	if not error.is_empty():
		return null
	_restore_people(game, data, version)
	if not error.is_empty():
		return null
	_restore_players(game, data, version)
	var rng_state: int = integer_text(data.get("character_rng"), "character_rng")
	if not error.is_empty():
		return null

	game.character_generator = CharacterGenerator.new(game.world.world_seed ^ 86420)
	game.character_generator._rng.state = rng_state
	game.movement = PathMovementSystem.new(game.world, game.registry)
	game.commands = CommandProcessor.new(game.players, game.movement, game.resources)
	if version >= 5:
		_restore_items(game, data.get("items"))
		if not error.is_empty():
			return null
	if version >= 11:
		_restore_sites(game, data.get("construction_sites"), version)
		if not error.is_empty():
			return null
	if version >= 22:
		_restore_survival(game, data)
		if not error.is_empty():
			return null
	game.needs = NeedsSystem.new(game.registry, game.movement, game.world.world_seed, false)
	game.behavior = NpcBehaviorSystem.new(
		game.world, game.resources, game.registry, game.players, game.movement,
		game.commands.action_queue, game.world.world_seed
	)
	game.runner = SimulationRunner.new(game.commands, game.needs, game.behavior)

	var runtime := SnapshotRuntime.new()
	runtime.restore(game, data.get("runtime"), version)
	error = runtime.error
	if error.is_empty():
		_restore_regrowth(game.resources, data["resources"], game.runner.get_current_tick(), version)
	return game if error.is_empty() else null


static func _cell_records(values: Dictionary[Vector2i, int]) -> Array:
	var result := []
	for coordinate: Vector2i in values:
		result.append({"cell": cell_pair(coordinate), "value": values[coordinate]})
	return result


func _restore_survival(game: SavedSimulation, data: Dictionary) -> void:
	var system := game.commands.survival
	var max_count := game.world.width * game.world.height
	for key: String in ["fires", "harvested"]:
		var fire := key == "fires"
		var target := system.fires if fire else system.harvested
		for row in items(data.get(key), key, max_count):
			var record := object(row, key)
			var coordinate := cell(record.get("cell"), key, game.world)
			var maximum := SurvivalSystem.MAX_FIRE_TICKS if fire else SurvivalSystem.TIMBER_PER_TREE
			var value := small_int(record.get("value"), key, 1, maximum)
			if not error.is_empty():
				return
			if (target.has(coordinate)
				or (fire and not game.commands.action_queue.construction.placement_error(coordinate).is_empty())
				or (not fire and not ResourceGenerator.has_tree(game.world, coordinate))):
				reject(key + ": повтор или недопустимая клетка")
				return
			target[coordinate] = value
	if data.schema_version >= 24:
		for pair in items(data.get("hearths"), "hearths", max_count):
			var point := cell(pair, "hearths", game.world)
			if not error.is_empty() or system.hearths.has(point) or ResourceGenerator.has_tree(game.world, point) or (
				not system.fires.has(point) and not game.commands.action_queue.construction.placement_error(point).is_empty()):
				reject("hearths: недопустимое место очага")
				return
			system.hearths[point] = true


func _restore_sites(game: SavedSimulation, raw: Variant, version: int) -> void:
	var construction := game.commands.action_queue.construction
	for value in items(raw, "construction_sites", game.world.width * game.world.height):
		var record := object(value, "construction.site")
		var coordinate := cell(record.get("cell"), "construction.cell", game.world)
		var bundles := small_int(record.get("bundles"), "construction.bundles", 0, ConstructionSystem.BUNDLES_REQUIRED)
		var labor := small_int(record.get("labor"), "construction.labor", 0, ConstructionSystem.LABOR_TICKS)
		if not error.is_empty():
			return
		if (not construction.is_buildable(coordinate) or construction.sites.has(coordinate)
			or labor > 0 and bundles < ConstructionSystem.BUNDLES_REQUIRED):
			reject("construction.site: повтор, недоступная клетка или неверный труд")
			return
		var site := ConstructionSystem.Site.new()
		if version >= 17:
			site.builder_id = identifier(record.get("builder"), "construction.builder", true)
			if site.builder_id != -1 and not game.registry.has_character(site.builder_id):
				reject("construction.builder: персонаж не найден")
				return
		site.bundles = bundles
		site.labor = labor
		construction.register_site(coordinate, site)


func _capture_items(system: ItemSystem) -> Dictionary:
	var records: Array[Dictionary] = []
	var ids := system._items.keys()
	ids.sort()
	for id in ids:
		var item := system.get_item(id)
		records.append({
			"id": str(id), "kind": String(item.kind), "owner": str(item.owner_id),
			"quality": item.quality, "condition": item.condition,
			"equipped": system.equipped_id(item.owner_id) == id,
		})
	return {"next_id": str(system.next_id), "records": records}


func _restore_items(game: SavedSimulation, raw: Variant) -> void:
	var data := object(raw, "items")
	var system := game.commands.items
	system.next_id = identifier(data.get("next_id"), "items.next_id")
	for value in items(data.get("records"), "items.records", ItemSystem.MAX_ITEMS):
		var row := object(value, "items.record")
		var id := identifier(row.get("id"), "items.id")
		var owner := identifier(row.get("owner"), "items.owner")
		var quality := small_int(row.get("quality"), "items.quality", 0, 100)
		var condition := small_int(row.get("condition"), "items.condition", 0, 100)
		var equipped := flag(row.get("equipped"), "items.equipped")
		if not error.is_empty():
			return
		if (id >= system.next_id or game.registry.get_character(owner) == null
			or row.get("kind") != String(ItemSystem.STONE_CHOPPER)
			or not system.restore_item(ItemSystem.Item.new(id, owner, quality, condition), equipped)):
			reject("items.record: дубликат, неверный владелец, предмет или экипировка")
			return


func _restore_regrowth(resources: ResourceData, data: Dictionary, tick: int, version: int) -> void:
	if version < 4:
		resources.rebuild_regrowth(tick)
		return
	resources.regrowth_tick = tick
	var count: int = resources.amounts.size()
	for value in items(data.get("regrowth"), "resources.regrowth", count):
		var record: Array = items(value, "resources.regrowth[]", 3, 3)
		if not error.is_empty():
			return
		var index: int = small_int(record[0], "regrowth.index", 0, count - 1)
		var bucket: Dictionary[int, ResourceData.Regrowth] = resources.regrowth_bucket(index)
		var stock: float = number(record[1], "regrowth.stock", 0.0, resources.capacities[index])
		var start: int = integer_text(record[2], "regrowth.tick")
		if (not error.is_empty() or start < 0 or start > tick or bucket.has(index)
			or not resources.is_renewable(index % ResourceData.RESOURCE_COUNT)
			or resources.amounts[index] >= resources.capacities[index]):
			reject("resources.regrowth")
			return
		# Опорный запас получен из Float32 карты. Восстанавливаем его точное представление после JSON.
		var anchor := PackedFloat32Array([stock])
		var source := ResourceData.Regrowth.new(anchor[0], start)
		var last_update: int = ResourceData.last_regrowth_tick(index, tick)
		var expected := PackedFloat32Array([resources.stock_at(index, source, maxi(start, last_update))])
		if expected[0] != resources.amounts[index]:
			reject("resources.regrowth: запас не соответствует прогрессу восстановления")
			return
		bucket[index] = source
	for index in range(count):
		if (resources.amounts[index] < resources.capacities[index]
			and resources.is_renewable(index % ResourceData.RESOURCE_COUNT)
			and not resources.regrowth_bucket(index).has(index)):
			reject("resources.regrowth: отсутствует истощённый источник")
			return


func _restore_world(game: SavedSimulation, data: Dictionary, version: int) -> void:
	var map: Dictionary = object(data.get("world"), "world")
	var resources: Dictionary = object(data.get("resources"), "resources")
	var width: int = small_int(map.get("width"), "world.width", 1, MAX_SIDE)
	var height: int = small_int(map.get("height"), "world.height", 1, MAX_SIDE)
	var seed: int = integer_text(map.get("seed"), "world.seed")
	if not error.is_empty():
		return
	var count: int = width * height
	var resource_count: int = count * ResourceData.RESOURCE_COUNT
	game.world = WorldData.new(width, height, seed)
	game.resources = ResourceData.new(width, height)
	game.world.elevation = floats(map.get("elevation"), "world.elevation", count, 0.0, 1.0)
	game.world.temperature = floats(map.get("temperature"), "world.temperature", count, 0.0, 1.0)
	game.world.moisture = floats(map.get("moisture"), "world.moisture", count, 0.0, 1.0)
	game.world.terrain = bytes(map.get("terrain"), "world.terrain", count, WorldData.Terrain.HIGH_MOUNTAINS)
	game.world.biome = bytes(map.get("biome"), "world.biome", count, WorldData.Biome.TROPICAL_FOREST)
	game.resources.amounts = floats(resources.get("amounts"), "resources.amounts", resource_count, 0.0, FLOAT32_MAX)
	game.resources.capacities = floats(resources.get("capacities"), "resources.capacities", resource_count, 0.0, FLOAT32_MAX)
	game.resources.fertility = floats(resources.get("fertility"), "resources.fertility", count, 0.0, 1.0)
	if not error.is_empty():
		return
	if version < 3:
		WaterMap.classify(game.world)
	else:
		game.world.water_types = bytes(map.get("water_types"), "world.water_types", count, WorldData.WaterType.SALT)
		if not error.is_empty():
			return
		for i in range(count):
			var terrain: int = game.world.terrain[i]
			var is_water: bool = terrain in [WorldData.Terrain.SHALLOW_WATER, WorldData.Terrain.DEEP_WATER]
			if is_water != (game.world.water_types[i] != WorldData.WaterType.NONE):
				reject("world.water_types: тип воды не соответствует рельефу")
				return
	for i in range(resource_count):
		if game.resources.amounts[i] > game.resources.capacities[i]:
			reject("resources: остаток превышает вместимость")
			return


func _save_character(person: CharacterData) -> Dictionary:
	var children: Array[String] = []
	for child in person.children_ids:
		children.append(str(child))
	return {
		"id": str(person.id), "first_name": person.first_name, "last_name": person.last_name,
		"race": String(person.race_id), "sex": person.sex, "age": person.age,
		"mother": str(person.mother_id), "father": str(person.father_id), "partner": str(person.partner_id),
		"children": children, "settlement": str(person.settlement_id), "faction": str(person.faction_id),
		"culture": String(person.culture_id), "religion": String(person.religion_id),
		"position": pair(person.position), "alive": person.is_alive, "activity": person.activity,
		"health": person.health, "mental_health": person.mental_health, "mood": person.mood,
		"attributes": Array(person.attributes.values), "needs": Array(person.needs.values),
		"traits": Array(person.personality.values), "skills": person.skills.duplicate(true),
		"fire_drill_uses": person.fire_drill_uses,
		"knowledge": person.knowledge.duplicate(true), "inventory": person.inventory.get_contents(),
		"knows_stone_chopper": person.knows_stone_chopper,
	}


func _restore_people(game: SavedSimulation, data: Dictionary, version: int) -> void:
	game.registry = CharacterRegistry.new()
	var highest: int = 0
	for entry in items(data.get("characters"), "characters", MAX_CHARACTERS):
		var raw: Dictionary = object(entry, "characters[]")
		var id: int = identifier(raw.get("id"), "character.id")
		if game.registry.has_character(id):
			reject("character.id: повтор")
			return
		var person := CharacterData.new(id)
		if version >= 8:
			person.knows_stone_chopper = flag(raw.get("knows_stone_chopper"), "character.knows_stone_chopper")
		person.first_name = string(raw.get("first_name"), "first_name")
		person.last_name = string(raw.get("last_name"), "last_name")
		person.race_id = StringName(string(raw.get("race"), "race"))
		person.sex = small_int(raw.get("sex"), "sex", CharacterData.Sex.MALE, CharacterData.Sex.FEMALE)
		person.age = number(raw.get("age"), "age")
		person.mother_id = identifier(raw.get("mother"), "mother", true)
		person.father_id = identifier(raw.get("father"), "father", true)
		person.partner_id = identifier(raw.get("partner"), "partner", true)
		for child in items(raw.get("children"), "children", MAX_CHARACTERS):
			var child_id: int = identifier(child, "child")
			if person.children_ids.has(child_id):
				reject("children: повтор")
				return
			person.children_ids.append(child_id)
		person.settlement_id = identifier(raw.get("settlement"), "settlement", true)
		person.faction_id = identifier(raw.get("faction"), "faction", true)
		person.culture_id = StringName(string(raw.get("culture"), "culture"))
		person.religion_id = StringName(string(raw.get("religion"), "religion"))
		person.position = position(raw.get("position"), "character.position", game.world)
		person.is_alive = flag(raw.get("alive"), "alive")
		person.activity = small_int(raw.get("activity"), "activity", CharacterData.Activity.IDLE, CharacterData.Activity.DEAD)
		if person.is_alive == (person.activity == CharacterData.Activity.DEAD):
			reject("alive/activity")
		person.health = number(raw.get("health"), "health", 0.0, 100.0)
		person.mental_health = number(raw.get("mental_health"), "mental_health", 0.0, 100.0)
		person.mood = number(raw.get("mood"), "mood", 0.0, 100.0)
		person.attributes.values = floats(raw.get("attributes"), "attributes", CharacterAttributes.ATTRIBUTE_COUNT, 1.0, 100.0)
		person.needs.values = floats(raw.get("needs"), "needs", CharacterNeeds.NEED_COUNT, 0.0, 100.0)
		person.personality.values = floats(raw.get("traits"), "traits", CharacterPersonality.TRAIT_COUNT, -100.0, 100.0)
		person.skills = _profile_values(raw.get("skills"), "skills", false)
		person.knowledge = _profile_values(raw.get("knowledge"), "knowledge", false)
		if version >= 22:
			person.fire_drill_uses = small_int(raw.get("fire_drill_uses"), "fire_drill_uses", 0, SurvivalSystem.DRILL_USES)
			if person.fire_drill_uses > 0 and person.knowledge.get(&"fire_drill", 0.0) <= 0.0:
				reject("fire_drill_uses: нет знания сверла")
				return
		var inventory: Dictionary = object(raw.get("inventory"), "inventory")
		var kind_count := InventoryData.KIND_COUNT if version >= 22 else (InventoryData.PREPARED_BRANCHES + 1 if version >= 9 else ResourceData.RESOURCE_COUNT)
		if inventory.size() > kind_count:
			reject("inventory")
			return
		for key in inventory:
			var resource_id: int = integer_text(str(key), "inventory.resource")
			var amount: float = number(inventory[key], "inventory.amount")
			if resource_id < 0 or resource_id >= kind_count or not person.inventory.add(resource_id, amount):
				reject("inventory")
				return
		if not error.is_empty():
			return
		game.registry._characters[id] = person
		highest = maxi(highest, id)
	game.registry._next_id = identifier(data.get("next_character_id"), "next_character_id")
	if game.registry._next_id <= highest:
		reject("next_character_id")
	for person in game.registry.get_all_characters():
		var links := PackedInt64Array([person.mother_id, person.father_id, person.partner_id])
		links.append_array(person.children_ids)
		for id in links:
			if id != -1 and (id == person.id or not game.registry.has_character(id)):
				reject("character: ссылка на родственника")
				return


func _restore_players(game: SavedSimulation, data: Dictionary, version: int) -> void:
	game.players = PlayerManager.new(game.registry)
	var highest: int = 0
	for entry in items(data.get("players"), "players", MAX_PLAYERS):
		var raw: Dictionary = object(entry, "players[]")
		var id: int = identifier(raw.get("id"), "player.id")
		var controlled: int = identifier(raw.get("controlled"), "player.controlled", true)
		if game.players.get_player(id) != null or (controlled != -1 and (
			not game.registry.has_character(controlled) or game.players._character_owners.has(controlled)
		)):
			reject("player: повтор или некорректное владение")
			return
		var player := PlayerData.new(id, string(raw.get("name"), "player.name"))
		player.unlocked_automation = _profile_values(raw.get("automation"), "automation", true)
		if version >= 23:
			var routines := object(raw.get("routines"), "player.routines")
			for key in routines:
				var kind := int(str(key))
				var setting := small_int(routines[key], "player.routines.value", 0, PersonalPolicyCommand.MAX_PLANT_STOCK)
				if str(kind) != str(key) or not PersonalPolicyCommand.valid_routine(kind, setting, player):
					reject("player.routines")
					return
				player.routines[kind] = setting
		if version >= 15:
			var policy_bits := (1 << CharacterAction.ActionType.EAT) | (1 << CharacterAction.ActionType.REST) | (1 << CharacterAction.ActionType.DRINK)
			if version >= 19:
				policy_bits |= PersonalPolicyCommand.BUILD_BIT
			player.personal_policy = small_int(raw.get("personal_policy"), "player.personal_policy", 0, policy_bits)
			player.policy_retry_tick = integer_text(raw.get("policy_retry_tick"), "player.policy_retry_tick")
			if (player.personal_policy & ~policy_bits) != 0 or player.policy_retry_tick < 0:
				reject("player.personal_policy: флаги или задержка")
		if version >= 16:
			var deficits := items(raw.get("policy_deficits"), "player.policy_deficits", 3, 3)
			for index in range(deficits.size()):
				player.policy_deficits[index] = small_int(deficits[index], "player.policy_deficit", PersonalPolicyCommand.MIN_DEFICIT, PersonalPolicyCommand.MAX_DEFICIT)
			player.plant_stock_target = small_int(raw.get("plant_stock_target"), "player.plant_stock_target", 0, PersonalPolicyCommand.MAX_PLANT_STOCK)
		if version >= 18:
			player.stock_targets[ResourceData.ResourceType.WOOD] = small_int(raw.get("wood_stock_target"), "player.wood_stock_target", 0, PersonalPolicyCommand.MAX_PLANT_STOCK)
			player.stock_targets[ResourceData.ResourceType.STONE] = small_int(raw.get("stone_stock_target"), "player.stone_stock_target", 0, PersonalPolicyCommand.MAX_PLANT_STOCK)
		if version >= 20:
			player.work_order.clear()
			for task in items(raw.get("work_order"), "player.work_order", 4, 4):
				player.work_order.append(small_int(task, "player.task", -3, PersonalPolicyCommand.BUILD))
			if not PersonalPolicyCommand.valid_order(player.work_order):
				reject("player.work_order")
		player.controlled_character_id = controlled
		game.players._players[id] = player
		if controlled != -1:
			game.players._character_owners[controlled] = id
		highest = maxi(highest, id)
	game.players._next_player_id = identifier(data.get("next_player_id"), "next_player_id")
	game.local_player = game.players.get_player(identifier(data.get("local_player"), "local_player"))
	if game.players._next_player_id <= highest or game.local_player == null:
		reject("next_player_id/local_player")


func _profile_values(value: Variant, field: String, boolean_values: bool) -> Dictionary:
	var raw: Dictionary = object(value, field)
	var result: Dictionary = {}
	if raw.size() > 1024:
		reject(field)
		return result
	for key in raw:
		var name: String = string(String(key), field)
		if name.is_empty():
			reject(field)
			break
		if boolean_values:
			result[StringName(name)] = flag(raw[key], field)
		elif field == "skills":
			result[StringName(name)] = number(raw[key], field)
		else:
			result[StringName(name)] = number(raw[key], field, 0.0, 100.0)
	return result
