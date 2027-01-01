extends SceneTree

const Policy = preload("res://simulation/commands/personal_policy_command.gd")
const Nature = CharacterRenderer.NatureSprites
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _check_gather_and_fire() -> void:
	const Order = preload("res://simulation/commands/survival_command.gd")
	const Wood := GatherSystemTest.WOOD
	const Food := GatherSystemTest.FOOD
	var game := GatherSystemTest.Fixture.new()
	var controller := PlayerController.new()
	var renderer := CharacterRenderer.new()
	root.add_child(controller)
	root.add_child(renderer)
	controller.setup(game.players, game.runner, game.actions, game.movement, renderer, game.player.id)
	controller.follow_controls = true
	var nature := Nature.new()
	nature.catalog = Nature.TreeCatalog.new(true, true, true)
	renderer.nature = nature
	nature._resources = game.resources
	game.hero.inventory.add(Wood, 1)
	game.player.stock_targets[Wood] = 1
	nature.add_cell(GatherSystemTest.HOME, Nature.TreeCatalog.Ground.BRANCHES)
	var branches: Vector2 = nature.styles.keys().front()
	var box: Rect2 = nature.catalog.rects[nature.styles[branches]]
	controller._request_primary(branches + box.get_center(), false)
	var command: SimulationCommand = game.runner._pending.back().command
	_check(command is GatherCommand and command.resource_type == Wood and not command.repeat, "ЛКМ на ветках после достижения запаса")
	game.step(90)
	_check(game.hero.inventory.get_amount(Wood) == 2, "Ручной приказ сверх цели собирает ровно одну ветку")
	game.player.stock_targets[Wood] = 0
	var berries := Vector2i(3, 3)
	game.resources.set_initial_amount(berries.x, berries.y, Food, 3)
	nature.add_cell(berries, Nature.TreeCatalog.Plant.RED_BERRIES)
	var fruit: Vector2 = nature.styles.keys().back()
	var rect: Rect2 = nature.catalog.rects[nature.styles[fruit]]
	rect.position += fruit
	var pixel := rect.get_center()
	for x in range(ceili(rect.position.x), floori(rect.end.x)):
		for y in range(ceili(rect.position.y), floori(rect.end.y)):
			var sample := Vector2(x, y)
			if controller._to_cell(sample) != berries and controller._opaque_at(sample, fruit, nature.styles[fruit]):
				pixel = sample
				break
	_check(controller._to_cell(pixel) != berries, "Ягоды выступают за границу клетки")
	controller._open_cell_menu(pixel, false)
	var menu := controller._cell_menu
	var idx := menu.get_item_index(Food)
	_check(controller._menu_cell == berries and idx >= 0 and not menu.is_item_disabled(idx), "ПКМ по краю спрайта выбирает запас ягод")
	controller._on_menu_selected(Food)
	menu.hide()
	game.step(120)
	_check(game.hero.inventory.get_amount(Food) == 1, "ПКМ без Shift собирает ровно одну порцию")
	controller._request_primary(pixel, true)
	command = game.runner._pending.back().command
	_check(command is GatherCommand and command.repeat and command.append_to_queue, "Shift + ЛКМ повторяет сбор")
	game.runner._pending.pop_back()
	controller._open_cell_menu(pixel, true)
	controller._on_menu_selected(Food)
	menu.hide()
	command = game.runner._pending.back().command
	_check(command is GatherCommand and command.repeat and command.append_to_queue, "Shift + ПКМ повторяет сбор")
	game.step(160)
	_check(game.hero.inventory.get_amount(Food) == 3, "Shift собирает обе оставшиеся порции")
	controller._request_primary(pixel, false)
	_check(game.runner._pending.back().command is MovementCommand, "Истощённый куст не перехватывает клик")
	game.hero.fire_drill_uses = 6
	controller.start_fire_placement(true)
	controller._placement_hint(berries)
	_check(controller.recommended.size() in [1, 2, 3], "Рекомендации костра")
	if not controller.recommended.is_empty():
		var target := controller.recommended[0]
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = GatherSystem.cell_center(target)
		click.pressed = true
		controller._unhandled_input(click)
		var fire: SimulationCommand = game.runner._pending.back().command
		_check(fire is Order and fire.kind == Order.LIGHT and fire.cell == target and not controller.placing_hut, "Розжиг в выбранной точке")
		game.step(45)
		_check(game.actions.survival.fires.has(target) and not game.actions.survival.hearths.has(target)
			and game.hero.inventory.get_amount(Wood) == 0 and game.hero.fire_drill_uses == 5,
			"Обычный костёр расходует две ветки и один розжиг")
		game.hero.inventory.add(Wood, 4)
		game.hero.inventory.add(ResourceData.ResourceType.STONE, 4)
		game.hero.learn(&"stone_hearth", 1)
		controller.start_fire_placement(true, true)
		controller._placement_hint(berries)
		click.button_index = MOUSE_BUTTON_RIGHT
		controller._unhandled_input(click)
		_check(not controller.placing_hut and controller.recommended.is_empty() and game.runner._pending.is_empty()
			and game.hero.inventory.get_amount(Wood) == 4 and game.hero.fire_drill_uses == 5, "ПКМ отменяет разметку без списания")
		controller.start_fire_placement(true, true)
		controller._placement_hint(berries)
		_check(not controller.recommended.is_empty(), "Для очага предложено отдельное место")
		if not controller.recommended.is_empty():
			var site := controller.recommended[0]
			click.position = GatherSystem.cell_center(site)
			click.button_index = MOUSE_BUTTON_LEFT
			controller._unhandled_input(click)
			game.step(45)
			var system := game.actions.survival
			_check(system.hearths.has(site) and system.fires.has(site) and game.hero.fire_drill_uses == 4
				and game.hero.inventory.get_amount(Wood) == 2 and game.hero.inventory.get_amount(ResourceData.ResourceType.STONE) == 0,
				"Очаг стоит четыре камня, две ветки и один розжиг")
			system.fires[site] = 1
			game.step()
			controller._open_cell_menu(click.position, false)
			var option := controller.MENU_SURVIVAL + Order.LIGHT
			var index := menu.get_item_index(option)
			_check(index >= 0 and not menu.is_item_disabled(index), "Остывший очаг можно разжечь снова")
			controller._on_menu_selected(option)
			menu.hide()
			game.step(45)
			_check(system.fires.has(site) and game.hero.fire_drill_uses == 3 and game.hero.inventory.get_amount(Wood) == 0,
				"На повторный розжиг новые камни не нужны")
	renderer.free()
	controller.free()


func _run() -> void:
	var game := GatherSystemTest.Fixture.new()
	var controller := PlayerController.new()
	var renderer := CharacterRenderer.new()
	root.add_child(controller)
	root.add_child(renderer)
	controller.setup(game.players, game.runner, game.actions, game.movement, renderer, game.player.id)
	var nature := Nature.new()
	nature.catalog = Nature.TreeCatalog.new(true, true, true)
	renderer.nature = nature
	var cell := Vector2i(4, 5)
	nature.add_cell(cell)
	var foot: Vector2 = nature.styles.keys().front()
	var bounds: Rect2 = nature.catalog.rects[nature.styles[foot]]
	bounds.position += foot
	var crown := bounds.position + bounds.size * Vector2(0.5, 0.3)
	_check(controller._to_cell(crown) != cell and controller._tree_at(crown) == cell, "Крона указывает на основание дерева")
	_check(controller._tree_at(foot + Vector2.UP * 5) == cell, "Попадание по стволу")
	_check(controller._tree_at(bounds.position + Vector2.ONE) != cell, "Прозрачный угол дерева")
	_check_gather_and_fire()
	renderer.hide()
	_check(controller._tree_at(crown) != cell, "Скрытый слой деревьев")
	var hud := PlayerHUD.new()
	root.add_child(hud)
	hud.setup(game.players, game.player.id, game.actions, game.runner)
	hud.load_policy_controls()
	_check(game.runner._pending.is_empty(), "Заполнение настроек не посылает команды")
	_check(not hud._routine_rows[Policy.BUNDLES].visible, "Неизученная работа скрыта")
	game.player.unlocked_automation[&"bundles"] = true
	hud.load_policy_controls()
	_check(hud._routine_rows[Policy.BUNDLES].visible, "Открытое ремесло доступно")
	hud._policy_sliders[Policy.WOOD_STOCK].value = 3
	hud._policy_sliders[Policy.WOOD_STOCK].value = 0
	hud._policy_sliders[Policy.BUNDLES].value = 2
	hud._policy_checks[Policy.NIGHT_REST].button_pressed = true
	hud._hours[Policy.SLEEP_HOUR].item_selected.emit(21)
	game.step()
	_check(game.player.stock_targets[GatherSystemTest.WOOD] == 0, "Возврат к нулю за один тик")
	_check(game.player.routines.get(Policy.BUNDLES) == 2, "Автосвязки без закрытия окна")
	_check(game.player.routines.get(Policy.NIGHT_REST) == 1 and game.player.routines.get(Policy.SLEEP_HOUR) == 21,
		"Ночной режим и время начала")
	hud.load_policy_controls()
	_check(hud._hours[Policy.SLEEP_HOUR].selected == 21 and hud._policy_sliders[Policy.BUNDLES].value == 2,
		"Настройки восстановлены при повторном открытии")
	print("Context/policy failures ", failures)
	quit(int(failures > 0))
