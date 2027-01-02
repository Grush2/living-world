extends SceneTree

var game: Node
var failures := 0
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _click(button: Button) -> void:
	_mouse(button.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)

func _mouse(point: Vector2, key: MouseButton) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = key
		event.pressed = down
		event.position = point
		root.push_input(event, true)

func _f3() -> void:
	_key(KEY_F3)

func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		root.push_input(event, true)

func _step(count: int) -> void:
	for tick in count:
		game.simulation.update(SimulationCore.TICK_INTERVAL)
	game.player_hud._refresh()
	game.hero_interface._refresh()

func _capture(file: String) -> void:
	for frame in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	var ui: CanvasLayer = game.hero_interface
	var bounds := root.get_visible_rect()
	_check(bounds.encloses(ui.card.get_global_rect()) and bounds.encloses(ui.buttons.front().get_global_rect())
		and bounds.encloses(ui.buttons.back().get_global_rect())
		and (not ui.sidebar.visible or bounds.encloses(ui.sidebar.get_global_rect())), "Границы " + file)
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_check(root.get_texture().get_image().save_png(args[0].path_join(file + ".png")) == OK, file)

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		quit(2)
		return
	game = load("res://scenes/main.tscn").instantiate()
	game.world_seed = 42
	root.add_child(game)
	game.set_process(false)
	var ui: CanvasLayer = game.hero_interface
	var hero: CharacterData = game.player_manager.get_controlled_character(game.local_player.id)
	hero.inventory.add(ResourceData.ResourceType.WOOD, 83.45260006132364)
	hero.improve_skill(CharacterData.GATHERING_SKILL, 30.6969974786043)
	hero.inventory.add(ResourceData.ResourceType.STONE, 2)
	hero.inventory.add(ResourceData.ResourceType.WILD_FOOD, 4)
	_f3()
	await _capture("01_hud")
	_check(ui.visible and not game.character_inspector.visible, "F3")
	_check(ui.portrait.texture != null and ui.details.visible, "Портрет")
	var height: float = ui.card.size.y
	_check(height < 232.0 and ui.card.size.x < 248.0 and game.time_controls._panel.size.y < 48.0,
		"Компактная карточка и часы")
	for sample in [Vector2i(520,360), Vector2i(1280,720)]:
		root.size = sample
		for i in 4:
			await process_frame
		var bounds := root.get_visible_rect()
		_check(bounds.encloses(ui.buttons.back().get_global_rect()) and ui.buttons.size() == 6
			and absf(game.time_controls._panel.get_global_rect().end.x - bounds.end.x - (-8.0)) < 1.0
			and bounds.encloses(ui.buttons.front().get_global_rect()) and bounds.encloses(ui.card.get_global_rect())
			and not ui.card.get_global_rect().intersects(game.time_controls._panel.get_global_rect()),
			"Часы справа и шесть кнопок при %s" % sample)
	_click(ui.fold)
	await _capture("02_folded")
	_check(ui.collapsed and ui.card.size.y < height and not ui.details.visible, "Сворачивание")
	_check(not ui.title.visible and ui.card.size.x < 60, "В свёрнутом виде только стрелка")
	_click(ui.fold)
	_click(ui.buttons[0])
	await _capture("03_hero")
	_check(not ui.collapsed and ui.page == 0, "Раскрытие и герой")
	_check(("Уровень · %d" % hero.total_level()) in ui.hero_text.text and hero.profession_title() in ui.hero_text.text,
		"В профиле уровень и профессия из симуляции")
	_check("Навык сбора · 30\n" in ui.skill_rows[CharacterData.GATHERING_SKILL].text and not "Рубило" in ui.hero_text.text
		and not ".0" in ui.hero_text.text and not ".0" in ui.attribute_text.text and not "Опыт" in ui.hero_text.text,
		"Краткие характеристики")
	_check(ui.skill_rows.size() == 4, "Отдельные строки всех навыков")
	for key: StringName in ui.skill_rows:
		var row: Label = ui.skill_rows[key]
		ui.scroll.ensure_control_visible(row)
		await process_frame
		var hover := InputEventMouseMotion.new()
		hover.position = row.get_global_rect().get_center()
		root.push_input(hover, true)
		var traits_visible := true
		for trait_id: int in CharacterData.SKILL_TRAITS[key]:
			traits_visible = traits_visible and CharacterAttributes.ATTRIBUTE_NAMES[trait_id].to_lower() in row.text
		var expected := "Опыт %d/%d" % [hero.skill_progress(key), floori(hero.get_skill(key)) + 1]
		_check(root.gui_get_hovered_control() == row and row.get_tooltip() == expected
			and "Опыт" not in row.text and traits_visible, "Опыт только при наведении на " + str(key))
	_click(ui.buttons[3])
	await _capture("04_craft")
	var stone := ui.items._recipe.get_parent().get_child(0) as TextureRect
	var icon := stone.texture as AtlasTexture
	_check(icon != null and icon.atlas.get_image().get_region(Rect2i(icon.region)).get_used_rect().has_area()
		and ui.items._craft.text == "Создать", "Рецепт содержит видимый камень с карты и короткую кнопку")
	_check(not ui.items._chopper_branches.visible, "Нет рубила — нет кнопки")
	hero.inventory.remove(ResourceData.ResourceType.STONE, 2)
	ui._refresh()
	game.player_hud._refresh()
	_check(ui.items._craft.disabled and "ПКМ по клетке с камнями" in game.player_hud._guide_label.text and not "ПКМ" in ui.items._recipe.text, "Ремесло подсказывает, как найти камень")
	await _capture("09_find_stone")
	var guide_panel: PanelContainer = game.player_hud._guide_panel
	var close_hint := guide_panel.find_children("*", "Button", true, false).front() as Button
	_click(close_hint)
	game.player_hud._refresh()
	_check(not guide_panel.visible, "Кнопка закрывает подсказку и она не всплывает заново при обновлении")
	hero.inventory.add(ResourceData.ResourceType.STONE, 2)
	ui._recipe(true)
	game.player_hud._refresh()
	_check(not ui.items._manual_branches.disabled and "Можно связать ветки сразу" in game.player_hud._guide_label.text,
		"Связки доступны без рубила")
	await _capture("10_tie_branches")
	_check(ui._highlight.is_visible_in_tree() and ui._highlight.get_global_rect() == ui.items._manual_branches.get_global_rect(),
		"Рамка совпадает с кнопкой связывания после раскладки")
	ui._recipe(false)
	await process_frame
	_click(ui.items._craft)
	_step(ActionQueueSystem.CRAFT_TICKS + 1)
	_check(hero.knows_stone_chopper and ui.items._items.item_count == 1, "Рубило")
	_check(ui.items._chopper_branches.visible and "Экипировке" in game.player_hud._guide_label.text, "Подсказка после изготовления")
	await _capture("04_tip")
	_click(ui.buttons[2])
	for frame in 5:
		await process_frame
	_click(ui.items._equip)
	_step(1)
	ui._rotate(PI / 4)
	await _capture("05_gear")
	_check(ui.items.system.equipped_id(hero.id) > 0 and is_instance_valid(ui.preview), "Экипировка")
	_key(KEY_F6)
	ui._refresh()
	_check(ui.gear_sprite.is_visible_in_tree() and not ui.display.visible and ui.face_sprite.visible
		and not ui.portrait.visible, "F6 заменяет 3D на рисованную модель и портрет")
	var seen := {}
	for i in 8:
		ui._rotate(PI / 4)
		seen[ui.gear_heading] = true
		await RenderingServer.frame_post_draw
	_check(seen.size() == 8 and ui.gear_heading == 0, "Восемь ракурсов в экипировке")
	await _capture("15_gear2d")
	_key(KEY_F6)
	ui._refresh()
	_check(not ui.gear_sprite.visible and ui.display.is_visible_in_tree() and ui.portrait.visible, "Возврат к 3D в экипировке")
	_click(ui.buttons[1])
	for frame in 5:
		await process_frame
	_click(ui.grid.get_child(0))
	await _capture("06_inventory")
	_check(ui.grid.get_child_count() == 4, "Предметы")
	_check("???" in ui.inventory_text.text, "До первого применения свойства веток неизвестны")
	_check("???" in ui._usage(hero, ResourceData.ResourceType.WILD_FOOD), "Бонус ягод неизвестен до употребления")
	_check("83" in ui.inventory_text.text and ui.grid.get_child(0).text == "83" and not "," in ui.inventory_text.text, "Точность количества в обеих надписях")
	_check(PlayerController.quantity(5.0) == "5" and PlayerController.quantity(0.001) == "0", "Целые числа и малый остаток")
	ui._recipe(true)
	for frame in 5:
		await process_frame
	_click(ui.items._chopper_branches)
	_step(ActionQueueSystem.CHOPPER_BRANCH_TICKS + 1)
	_check(hero.inventory.get_amount(InventoryData.PREPARED_BRANCHES) == 1, "Связка")
	_check("1 мин" in ui._usage(hero, ResourceData.ResourceType.WOOD)
		and "рубило" in ui._usage(hero, ResourceData.ResourceType.STONE)
		and "ускоряет" in ui._usage(hero, InventoryData.KIND_COUNT), "Открыты свойства рубила, веток и камня")
	_check(ui.items._result.text.is_empty(), "Нет устаревшего сообщения о связке")
	_check(game.player_hud._guide_label.text.contains("Выполнено"), "После изготовления связки совет отмечен выполненным")
	await _capture("13_completed")
	await create_timer(1.45).timeout
	game.player_hud._refresh()
	_check(not game.player_hud._guide_panel.visible, "Выполненный совет исчезает")
	_click(ui.buttons[4])
	await _capture("07_build")
	_check("1 / 3" in ui.material_status.text and "ПКМ по площадке" in game.player_hud._guide_label.text and not "ПКМ" in ui.material_status.text,
		"Окно стройки показывает запас и следующий шаг")
	var controls: PlayerController = game.player_controller
	var point := Vector2(560, 355)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	_click(ui.place_button)
	root.push_input(motion, true)
	await _capture("07_ghost")
	_check(controls.placing_hut and controls._show_ghost and controls.recommended.is_empty(), "Свободная разметка")
	var invalid := Vector2.ZERO
	for y in range(game.world.height):
		for x in range(game.world.width):
			if game.world.is_water(x, y):
				var screen := controls.get_global_transform_with_canvas() * GatherSystem.cell_center(Vector2i(x, y))
				if Rect2(360, 260, 640, 310).has_point(screen):
					invalid = screen
					break
		if invalid != Vector2.ZERO:
			break
	_check(invalid != Vector2.ZERO, "Вода в игровой области")
	motion.position = invalid
	root.push_input(motion, true)
	await _capture("07_water")
	_mouse(invalid, MOUSE_BUTTON_LEFT)
	_check(controls.placing_hut and not controls._ghost_error.is_empty() and game.simulation._pending.is_empty(), "Не строим на воде")
	_mouse(point, MOUSE_BUTTON_RIGHT)
	_check(not controls.placing_hut and game.simulation._pending.is_empty(), "Отмена без передачи команды")
	_click(ui.buttons[4])
	for frame in 5:
		await process_frame
	_click(ui.suggest_button)
	motion.position = point
	root.push_input(motion, true)
	await _capture("07_choices")
	_check(controls.placing_hut and not controls.recommended.is_empty(), "Зелёные рекомендации")
	if not controls.recommended.is_empty():
		var target := controls.recommended[0]
		_mouse(controls.get_global_transform_with_canvas() * GatherSystem.cell_center(target), MOUSE_BUTTON_LEFT)
		_step(1)
		_check(not controls.placing_hut and controls.action_queue.construction.sites.has(target), "Разметка щелчком по карте")
	_click(ui.buttons[5])
	var build_site: Vector2i = controls.action_queue.construction.NO_SITE
	for cell: Vector2i in controls.action_queue.construction.sites:
		if controls.action_queue.construction.sites[cell].builder_id == hero.id:
			build_site = cell
			break
	var hud: PlayerHUD = game.player_hud
	hud._policy_sliders[hud.PersonalPolicyCommand.PLANT_STOCK].value = 7
	hud._policy_sliders[hud.PersonalPolicyCommand.WOOD_STOCK].value = 12
	hud._policy_sliders[hud.PersonalPolicyCommand.STONE_STOCK].value = 5
	_step(1)
	_check(ui.page == 5 and game.local_player.plant_stock_target == 7
		and game.local_player.stock_targets[ResourceData.ResourceType.WOOD] == 12,
		"Настройки применились при открытом окне")
	_check(hud._routine_rows[hud.PersonalPolicyCommand.BUNDLES].visible and hud._routine_rows[hud.PersonalPolicyCommand.CHOPPER].visible
		and not hud._routine_rows[hud.PersonalPolicyCommand.TIMBER].visible, "Автоматизация появилась для выполненных рецептов")
	var sleep_hour := hud._hours[hud.PersonalPolicyCommand.SLEEP_HOUR] as OptionButton
	sleep_hour.select(21)
	sleep_hour.item_selected.emit(21)
	_step(1)
	_check(game.local_player.routines.get(hud.PersonalPolicyCommand.SLEEP_HOUR) == 21, "Изменение графика до закрытия")
	await _capture("08_policy")
	var build_toggle := hud._policy_checks[hud.PersonalPolicyCommand.BUILD] as CheckBox
	_check(root.get_visible_rect().encloses(build_toggle.get_global_rect()) and build_toggle.is_visible_in_tree()
		and not build_toggle.button_pressed, "Строить видно в окне поведения, по умолчанию выключено")
	_click(build_toggle)
	var build_row: HBoxContainer = hud._task_controls[hud.PersonalPolicyCommand.BUILD]
	_click(build_row.get_child(2))
	await _capture("11_build_policy")
	_check(build_row.get_index() == 1 and build_row.get_child(0).text == "2", "Стрелка меняет порядок работ и номер")
	_check(build_toggle.button_pressed, "Строить включается кнопкой")
	_check(ui.heading.tr(ui.heading.text) == "Поведение" and hud.policy_content.find_children("*", "Label", true, false).any(
		func(node: Label) -> bool: return node.text == "Ветки · до 12"), "Русский каталог и подстановка количества")
	var original := TranslationServer.get_locale()
	var languages := HBoxContainer.new()
	var language_file := "user://test-lang-%d-%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
	var locales := PackedStringArray(["ru", "fr"])
	game.save_controls._bind_languages(languages, locales, language_file)
	var selector := languages.get_child(0) as OptionButton
	var sample := Translation.new()
	sample.locale = "fr"
	sample.add_message("ui.policy", "TEST_POLICY")
	sample.add_message("stock.target", "{amount} / {resource}")
	TranslationServer.add_translation(sample)
	selector.item_selected.emit(1)
	await process_frame
	_check(ui.heading.tr(ui.heading.text) == "TEST_POLICY" and ui.heading.tr("ui.bag") == "Инвентарь"
		and hud.policy_content.find_children("*", "Label", true, false).any(
			func(node: Label) -> bool: return node.text == "12 / Ветки"), "Смена языка, резервный русский и перестановка подстановок")
	TranslationServer.set_locale("ru")
	game.save_controls._bind_languages(languages, locales, language_file)
	_check(TranslationServer.get_locale() == "fr" and languages.get_child(1).selected == 1, "Язык восстановлен отдельно от мира")
	languages.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(language_file))
	TranslationServer.remove_translation(sample)
	TranslationServer.set_locale(original)
	await process_frame
	_click(ui.fold)
	_check(ui.collapsed and ui.page == 5 and ui.sidebar.visible, "Карточка независима от бокового окна")
	ui.open_page(-1)
	_step(1)
	_check(game.local_player.plant_stock_target == 7 and game.local_player.stock_targets[ResourceData.ResourceType.WOOD] == 12
		and game.local_player.stock_targets[ResourceData.ResourceType.STONE] == 5, "Три независимых запаса")
	var site: Variant = controls.action_queue.construction.sites.get(build_site)
	if site != null:
		hero.inventory.add(InventoryData.PREPARED_BRANCHES, 2.0)
		for index in range(500):
			_step(1)
			if site.is_complete():
				break
	_check(site != null and site.is_complete() and hero.inventory.get_amount(InventoryData.PREPARED_BRANCHES) == 0.0,
		"Включённая через интерфейс автостройка достраивает выбранный шалаш")
	if site != null and site.is_complete():
		var hover := InputEventMouseMotion.new()
		hover.position = Vector2(260, 121)
		root.push_input(hover, true)
		await _capture("12_auto_hut")
		var map_hint := controls._context_hint.get_parent() as Control
		_check(not map_hint.visible or not guide_panel.get_global_rect().intersects(map_hint.get_global_rect()),
			"Подсказка карты не перекрывает окно обучения")
	_f3()
	_f3()
	_check(ui.collapsed and ui.visible, "Повтор F3")
	var path := "user://ui13-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	game.save_slot = SaveSlot.new(path)
	game._save_game()
	var old: SimulationRunner = game.simulation
	game._load_game()
	_check(game.simulation != old and game.hero_interface.collapsed and game.hero_interface.visible, "Загрузка")
	game.hero_interface.open_page(5)
	var restored_hud: PlayerHUD = game.player_hud
	_check(restored_hud._policy_checks[restored_hud.PersonalPolicyCommand.BUILD].button_pressed, "Строить восстановлено после загрузки")
	_check(restored_hud._task_controls[restored_hud.PersonalPolicyCommand.BUILD].get_index() == 1, "Новый приоритет стройки восстановлен после загрузки")
	ui = game.hero_interface
	hero = game.player_manager.get_controlled_character(game.local_player.id)
	var meals_before := RecoveryActionSystem.food_amount(hero)
	hero.inventory.add(InventoryData.TIMBER, 1.0)
	hero.inventory.add(InventoryData.BAKED_ROOTS, 2.0)
	restored_hud._refresh()
	ui.open_page(ui.Page.BAG)
	ui._filter(2)
	ui._choose(InventoryData.BAKED_ROOTS)
	_check(ui.selected == InventoryData.BAKED_ROOTS and ui.use_item.text == "Поесть"
		and RecoveryActionSystem.food_amount(hero) == meals_before + 2.0, "Печёные ягоды доступны в еде")
	ui._filter(1)
	ui._choose(InventoryData.TIMBER)
	_check(ui.selected == InventoryData.TIMBER and ui.use_item.text == "К огневому сверлу", "Древесина в сырье")
	_check("???" in ui.inventory_text.text, "Длительность горения древесины скрыта")
	hero.record_use(InventoryData.TIMBER)
	hero.record_use(InventoryData.BAKED_ROOTS)
	ui._refresh()
	_check("4 мин" in ui.inventory_text.text and "+55" in ui._usage(hero, InventoryData.BAKED_ROOTS),
		"Показаны открытые бонусы древесины и печёных ягод")
	await _capture("14_timber")
	_check(not game.save_controls._status.get_global_rect().intersects(ui.card.get_global_rect()),
		"Сообщение о загрузке не перекрывает свёрнутую карточку")
	_click(ui.use_item)
	await process_frame
	_check(ui.tool_page.is_visible_in_tree() and ui.sidebar.visible, "Из запаса древесины к инструментам")
	ui.open_page(ui.Page.BUILD)
	game.survival_panel._refresh()
	_check(not game.survival_panel.hearth.is_visible_in_tree(), "Очаг закрыт до открытия")
	hero.learn(&"stone_hearth", 1.0)
	game.survival_panel._refresh()
	_check(game.survival_panel.hearth.is_visible_in_tree() and game.survival_panel.choose_fire.is_visible_in_tree()
		and game.survival_panel.suggest_fire.is_visible_in_tree(), "Открыты очаг, выбор места и рекомендации")
	game.survival_panel.choose_fire.pressed.emit()
	_check(game.player_controller.placing_hut and not ui.sidebar.visible, "Переход к разметке костра")
	game.player_controller.cancel_placement()
	_click(ui.buttons[0])
	_check(not game.survival_panel.visible and ui.sidebar.visible, "Панели не перекрывают друг друга")
	_f3()
	_check(not game.hero_interface.visible and game.character_inspector.visible, "Отладочный режим")
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("Policy checks ", checks, " failures ", failures)
	quit(int(failures != 0))

