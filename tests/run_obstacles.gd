extends SceneTree

const Construction = preload("res://simulation/world/construction_system.gd")
var failed := 0
var passed := 0


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(label)


func _initialize() -> void:
	var fixture := SaveGameTest.new()
	var game := fixture._fixture()
	var id := game.players.get_controlled_character(game.local_player.id).id
	var hut := Vector2i(5, 1)
	var fire := Vector2i(7, 1)
	var hearth := Vector2i(9, 1)
	var goal := GatherSystem.cell_center(Vector2i(11, 1))
	game.world.biome.fill(WorldData.Biome.GRASSLAND)
	game.world.biome[game.world.get_index(5, 8)] = WorldData.Biome.TAIGA
	while not ResourceGenerator.has_tree(game.world, Vector2i(5, 8)):
		game.world.world_seed += 1
	game = fixture._roundtrip(game)
	if game == null:
		quit(1)
		return
	var tree := Vector2i(5, 8)
	var sites := game.commands.action_queue.construction
	_check(not game.movement.set_target(id, GatherSystem.cell_center(tree)) and not sites.placement_error(tree).is_empty(), "Ствол блокирует маршрут и стройку")
	_check(game.movement.set_target(id, goal), "Исходный маршрут")
	var building := Construction.Site.new()
	building.builder_id = id
	building.bundles = Construction.BUNDLES_REQUIRED
	building.labor = Construction.LABOR_TICKS
	sites.register_site(hut, building)
	game.commands.survival.fires[fire] = 100
	game.commands.survival.hearths[hearth] = true
	game = fixture._roundtrip(game)
	if game == null:
		quit(1)
		return
	var hero := game.registry.get_character(id)
	for cell: Vector2i in [hut, fire, hearth]:
		_check(not game.movement.set_target(id, GatherSystem.cell_center(cell)), "Нельзя пройти в %s" % cell)
	var clear := true
	for tick in range(500):
		game.movement.update(0.05)
		clear = clear and hero.get_cell() not in [hut, fire, hearth]
		if not game.movement.is_moving(id):
			break
	_check(clear and hero.position == goal, "После загрузки старый прямой маршрут обходит все новые препятствия")
	game.commands.survival.fires[fire] = 1
	game.commands.survival.fires[hearth] = 1
	game.commands.survival.burn_tick()
	_check(game.movement.navigation.is_cell_walkable(fire) and not game.movement.navigation.is_cell_walkable(hearth), "После затухания остаётся только очаг")
	hero.needs.set_value(CharacterNeeds.Need.ENERGY, 25.0)
	_check(game.commands.action_queue.submit_hut_rest(hero, hut).is_empty(), "Вход для отдыха")
	game = fixture._roundtrip(game)
	if game == null:
		quit(1)
		return
	for tick in range(500):
		game.movement.update(0.05)
		if not game.movement.is_moving(id):
			break
	_check(game.registry.get_character(id).get_cell() == hut and game.movement.set_target(id, goal), "Сохранённый вход и выход")
	game.commands.action_queue.construction.remove_site(hut)
	_check(game.movement.navigation.is_cell_walkable(hut), "После сноса проход открыт")
	print("Obstacles passed=", passed, " failed=", failed)
	if "related" in OS.get_cmdline_user_args():
		for suite in [preload("res://tests/hut_rest_test.gd").new(), preload("res://tests/survival_test.gd").new(),
				preload("res://tests/construction_test.gd").new(), preload("res://tests/personal_policy_test.gd").new()]:
			_check(suite.run(), suite.get_script().resource_path)
			print(suite.get_script().resource_path, " passed=", suite.passed, " failed=", suite.failed)
	quit(int(failed > 0))
