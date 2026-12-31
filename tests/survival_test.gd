extends RefCounted

const Order = preload("res://simulation/commands/survival_command.gd")
const Items = preload("res://simulation/characters/item_system.gd")
const Branch := ResourceData.ResourceType.WOOD
const Food := ResourceData.ResourceType.WILD_FOOD
const Satiety := CharacterNeeds.Need.SATIETY
const Duration := ActionQueueSystem.CRAFT_TICKS

var passed := 0
var failed := 0
var fixture := SaveGameTest.new()
var game: SavedSimulation
var hero: CharacterData

func _order(kind: int) -> bool:
	return game.commands.execute(Order.new(game.local_player.id, hero.id, kind))

func _step(kind: int) -> void:
	_check(_order(kind), "Запуск действия «%s»" % Order.LABELS[kind])
	fixture._step(game, game.commands.action_queue._craft_duration(hero, kind))

func _load() -> bool:
	game = fixture._roundtrip(game)
	_check(game != null, "Загрузка состояния выживания")
	if game == null:
		return false
	hero = game.players.get_controlled_character(game.local_player.id)
	return true

func run() -> bool:
	const Foley = preload("res://presentation/world/survival_sounds.gd")
	var unique := {}
	for kind in Order.LABELS.size():
		var cue := Foley.synthesize(kind)
		var data := cue.data
		unique[hash(data)] = true
		_check(cue.get_length() > 0.2 and data.decode_s16(0) == 0 and abs(data.decode_s16(data.size() - 2)) < 4 and data.count(0) < data.size(), "Непустой звуковой отклик " + Order.LABELS[kind])
	_check(unique.size() == Order.LABELS.size(), "Разные звуки действий")
	game = fixture._fixture()
	hero = game.players.get_controlled_character(game.local_player.id)
	var codec := SimulationSnapshot.new()
	var old := codec.capture(game)
	old.schema_version = 21
	old.erase("fires")
	old.erase("harvested")
	for row: Dictionary in old.characters:
		row.erase("fire_drill_uses")
	game = codec.restore(JSON.parse_string(fixture._json(old)))
	_check(game != null and game.commands.survival.fires.is_empty(), "Схема 21 открывается без вымышленных костров")
	if game == null:
		return false
	hero = game.players.get_controlled_character(game.local_player.id)
	_check(not _order(Order.CUT) and not _order(Order.DRILL) and not _order(Order.LIGHT)
		and not _order(Order.FEED) and not _order(Order.LOG) and not _order(Order.COOK)
		and not _order(Order.EAT) and not _order(100), "До работы не выдаются сырьё, знания, огонь или еда")
	var tool := game.commands.items.create_stone_chopper(hero, 50, 20)
	game.commands.items.apply(hero, tool, Items.Action.EQUIP)
	game.world.biome.fill(WorldData.Biome.GRASSLAND)
	_check(not _order(Order.CUT), "За пределами древесного источника рубило не создаёт дрова")
	var tree := Vector2i(-1, -1)
	for x in range(2, 14):
		var candidate := Vector2i(x, 6)
		game.world.biome[game.world.get_index(x, 6)] = WorldData.Biome.TEMPERATE_FOREST
		if ResourceGenerator.has_tree(game.world, candidate):
			tree = candidate
			break
	_check(tree.x > 0, "Контрольное дерево")
	if tree.x < 0:
		return false
	var origin := tree + Vector2i.UP
	var near := Foley.surroundings(game.world, {origin: 1200}, origin, 12.0)
	var far := Foley.surroundings(game.world, {origin: 1200}, Vector2i(0, 15), 23.0)
	var dim := Foley.surroundings(game.world, {origin: 100}, origin, 12.0)
	_check(near.x > 0 and near.y == 0 and far.x == 0 and far.y > 0, "Дневной и ночной лес")
	_check(near.w > dim.w and dim.w > far.w and far.w == 0, "Затухание костра и удаление слушателя")
	_check(Foley.attenuation(1, 7) > Foley.attenuation(4, 7) and Foley.attenuation(8, 7) == 0, "Граница слышимости")
	hero.position = GatherSystem.cell_center(origin)
	hero.inventory.add(Branch, 4)
	hero.inventory.add(Food, 1)
	_check(not game.commands.execute(Order.new(game.local_player.id + 1, hero.id, Order.CUT)), "Чужая команда заготовки отклонена")
	_check(_order(Order.CUT) and not _order(Order.CUT), "Повтор не создаёт параллельной работы")
	fixture._step(game, 5)
	game.commands.action_queue.cancel(hero.id)
	_check(game.commands.survival.timber_left(tree) == 2 and game.commands.items.get_item(tool).condition == 20,
		"Отмена до завершения не расходует дерево и рубило")
	game.runner.enqueue_command(Order.new(game.local_player.id, hero.id, Order.CUT))
	if not _load():
		return false
	fixture._step(game, Duration - 1)
	if not _load():
		return false
	_check(not game.commands.survival.known(hero), "До последнего тика открытие ещё не получено")
	fixture._step(game, 1)
	_check(game.commands.survival.known(hero) and not game.commands.survival.known(game.registry.get_character(hero.id + 1))
		and hero.inventory.get_amount(InventoryData.TIMBER) == 1 and game.commands.items.get_item(tool).condition == 10,
		"Заготовка даёт древесину, личное знание и износ")
	_step(Order.CUT)
	_check(game.commands.survival.timber_left(tree) == 0 and not _order(Order.CUT)
		and game.commands.items.get_item(tool).condition == 0, "Дерево исчерпано, рубило изношено")
	_step(Order.DRILL)
	_check(not _order(Order.DRILL) and game.commands.survival.uses(hero) == 6, "Сверло не дублируется")
	_step(Order.LIGHT)
	var fire := game.commands.survival.nearby(hero, false)
	_check(fire != origin and fire != tree and game.commands.survival.remaining(hero) == 1200 and hero.inventory.get_amount(Branch) == 1
		and not game.commands.action_queue.construction.placement_error(fire).is_empty(), "Костёр занимает клетку и расходует две ветки")
	_step(Order.FEED)
	_step(Order.LOG)
	if not _load():
		return false
	var system := game.commands.survival
	_check(system.remaining(hero) == 4180 and system.uses(hero) == 5 and system.timber_left(tree) == 0
		and hero.inventory.get_amount(Branch) == 0 and hero.inventory.get_amount(InventoryData.TIMBER) == 0,
		"После загрузки сохранены огонь, износ, исчерпание и два типа топлива")
	var raw := codec.capture(game)
	raw.fires.append(raw.fires.front())
	_check(codec.restore(JSON.parse_string(fixture._json(raw))) == null, "Дублирование костров блокирует загрузку")
	game.runner.set_paused(true)
	fixture._step(game, 6)
	game.runner.set_paused(false)
	_check(system.remaining(hero) == 4180, "Огонь на паузе не тратится")
	hero.position = GatherSystem.cell_center(fire + Vector2i.RIGHT * 2)
	_check(not _order(Order.COOK), "Готовить издалека нельзя")
	hero.position = GatherSystem.cell_center(fire + Vector2i.RIGHT)
	_step(Order.COOK)
	_check(hero.inventory.get_amount(InventoryData.BAKED_ROOTS) == 1 and hero.inventory.get_amount(Food) == 0.125,
		"Приготовлена одна порция, остаток сохранён")
	hero.needs.set_value(Satiety, 25.0)
	_step(Order.EAT)
	_check(hero.inventory.get_amount(InventoryData.BAKED_ROOTS) == 0
		and hero.needs.get_value(Satiety) > 79.0 and hero.needs.get_value(Satiety) <= 80.0,
		"Печёная порция даёт 55 сытости с учётом времени работы")
	hero.inventory.add(Food, 1)
	system.fires[fire] = hero.work_ticks(&"craft", Duration)
	_step(Order.COOK)
	_check(system.fires.is_empty() and hero.inventory.get_amount(Food) == 1.125
		and hero.inventory.get_amount(InventoryData.BAKED_ROOTS) == 0, "Потухший огонь не списывает продукты")
	hero.inventory.add(InventoryData.BAKED_ROOTS, 0.5)
	hero.needs.set_value(Satiety, 60.0)
	game.runner.enqueue_command(RecoveryCommand.new(game.local_player.id, hero.id, CharacterAction.ActionType.EAT))
	fixture._step(game, 1)
	_check(game.commands.action_queue.current_resource(hero.id) == InventoryData.BAKED_ROOTS, "Кадр еды получает тип готовой порции")
	var eating_ticks := ceili(RecoveryActionSystem.EATING_DURATION / SimulationCore.TICK_INTERVAL)
	fixture._step(game, eating_ticks - 1)
	_check(game.commands.action_queue.current_resource(hero.id) == Food, "После готовой порции рисуются свежие ягоды")
	_check(hero.inventory.get_amount(InventoryData.BAKED_ROOTS) == 0 and hero.inventory.get_amount(Food) == 1.125
		and hero.needs.get_value(Satiety) > 87.0 and hero.needs.get_value(Satiety) <= 87.5,
		"Обычная еда использует приготовленную половину порции, не списывая сырые запасы заранее")
	fixture._step(game, eating_ticks)
	_check(hero.needs.get_value(Satiety) == 100.0 and hero.inventory.get_amount(Food) == 0.125,
		"После готовой порции герой доедает до насыщения")
	return failed == 0

func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("[OK] ", label)
	else:
		failed += 1
		push_error("[FAIL] " + label)
