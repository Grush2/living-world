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
