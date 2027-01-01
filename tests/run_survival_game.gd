extends "res://tests/run_first_loop.gd"

const Survival = preload("res://simulation/commands/survival_command.gd")
const Equipment = preload("res://simulation/commands/item_command.gd")
const FOOD := ResourceData.ResourceType.WILD_FOOD
var scene: Node
var hero: CharacterData
var runner: SimulationRunner
var player: int
var failures := 0
var folder := ""

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)

func _run() -> void:
	if DisplayServer.get_name() != "headless":
		folder = OS.get_cmdline_user_args()[0]
	for seed_id in ([42,43,44] if folder.is_empty() else [42]):
		scene = load("res://scenes/main.tscn").instantiate()
		scene.world_seed = seed_id
		root.add_child(scene)
		scene.set_process(false)
		scene.npc_behavior_system.trace_actions = false
		scene.player_hud.guide.set_enabled(false)
		player = scene.local_player.id
		hero = scene.player_manager.get_controlled_character(player)
		runner = scene.simulation
		runner.set_paused(false)
		runner.set_speed(1)
		_key(KEY_F3)
		_key(KEY_F6)
		_check(scene.hero_interface.visible and scene.character_renderer.illustrated, "F3 F6")
		if _collect():
			await _survive()
		else:
			_check(false, "supply " + str(seed_id))
		print("SURVIVAL_RUN ", seed_id, " failures ", failures)
		if not folder.is_empty() and scene.survival_audio.playing:
			await create_timer(0.35).timeout
		scene.queue_free()
		await process_frame
	quit(int(failures > 0))

func _collect() -> bool:
	var commands: CommandProcessor = scene.command_processor
	for resource: int in [STONE, WOOD, WOOD, WOOD, WOOD, FOOD]:
		var before := hero.inventory.get_amount(resource)
		var acquired := false
		if resource == FOOD and before >= 1.0:
			continue
		for attempt in 4:
			var cell := _nearest(scene, hero, resource)
			if cell.x == -1:
				return false
			if _order(runner, GatherCommand.new(player, hero.id, cell, resource),
					func() -> bool: return hero.inventory.get_amount(resource) >= (1.0 if resource == FOOD else before + 1.0)):
				acquired = true
				break
		if not acquired:
			return false
	if not _order(runner, Craft.new(player, hero.id, true),
			func() -> bool: return not commands.items.item_ids(hero.id).is_empty()):
		return false
	var id: int = commands.items.item_ids(hero.id)[0]
	if not _order(runner, Equipment.new(player, hero.id, id, Items.Action.EQUIP),
			func() -> bool: return commands.items.equipped_id(hero.id) == id):
		return false
	var start := hero.get_cell()
	for radius in 24:
		for x in range(-radius, radius+1):
			for y in range(-radius, radius+1):
				var cell := start + Vector2i(x,y)
				if maxi(absi(x),absi(y)) != radius or not ResourceGenerator.has_tree(scene.world, cell):
					continue
				for offset: Vector2i in [Vector2i.DOWN,Vector2i.RIGHT,Vector2i.LEFT,Vector2i.UP]:
					var dest: Vector2i = cell + offset
					if not commands.action_queue.construction.placement_error(dest).is_empty():
						continue
					var aim := GatherSystem.cell_center(dest)
					if hero.position == aim or _order(runner, MovementCommand.new(player,hero.id,aim),
							func() -> bool: return hero.position.is_equal_approx(aim)):
						return true
	return false

func _act(kind: int) -> void:
	var panel: Control = scene.survival_panel
	var controller = scene.player_controller
	var ui = scene.hero_interface
	var system = scene.command_processor.survival
	if kind == Survival.LIGHT:
		_check(panel.choose_fire.is_visible_in_tree() and not panel.buttons.has(kind), "manual placement only")
		panel.choose_fire.pressed.emit()
		var target: Vector2i = system.fire_site(hero)
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		click.position = controller.get_global_transform_with_canvas() * GatherSystem.cell_center(target)
		controller._unhandled_input(click)
		_check(not controller.placing_hut, "manual placement confirmed")
	elif kind == Survival.DRILL:
		panel._refresh()
		_check(panel.buttons[kind].is_visible_in_tree() and not panel.buttons[kind].disabled, "unavailable " + str(kind))
		panel.buttons[kind].pressed.emit()
	elif kind == Survival.EAT:
		ui.open_page(ui.Page.BAG)
		ui._filter(2)
		ui._choose(InventoryData.BAKED_ROOTS)
		ui._refresh()
		_check(ui.use_item.is_visible_in_tree() and not ui.use_item.disabled, "eat inventory")
		ui.use_item.pressed.emit()
	else:
		var cell: Vector2i = system.nearby(hero, kind == Survival.CUT)
		var option: int = controller.MENU_SURVIVAL + kind
		controller._open_cell_menu(Vector2(350,240), false, cell)
		var menu: PopupMenu = controller._cell_menu
		var idx := menu.get_item_index(option)
		_check(idx >= 0 and not menu.is_item_disabled(idx), "context " + str(kind))
		controller._on_menu_selected(option)
		menu.hide()
	for i in 31:
		runner.update(SimulationCore.TICK_INTERVAL)

func _survive() -> void:
	var system = scene.command_processor.survival
	var ui = scene.hero_interface
	_check(not scene.survival_panel.visible, "no separate panel")
	_act(Survival.CUT)
	ui._recipe(false)
	await process_frame
	_check(system.known(hero), "discovery")
	await _capture("01_tools")
	_act(Survival.DRILL)
	_act(Survival.CUT)
	_check(system.uses(hero) == 6, "drill")
	_check(scene.survival_audio.cues.size() == 2 or not scene.survival_audio.enabled, "craft audio")
	print("SUPPLY_TICK ",runner.get_current_tick())
	# Advance a real world to night. Keep manual control throughout.
	while runner.get_current_tick() < 9350:
		runner.update(SimulationCore.TICK_INTERVAL)
	ui.open_page(ui.Page.BUILD)
	await _capture("02_dark")
	_act(Survival.LIGHT)
	_check(system.remaining(hero) > 0 and system.uses(hero) == 5 and not system.fires.has(hero.get_cell()), "adjacent light")
	_act(Survival.FEED)
	_act(Survival.LOG)
	_check(system.remaining(hero) > 4000, "fuel")
	ui.open_page(-1)
	await _capture("03_camp")
	if not folder.is_empty():
		var mix = scene.survival_audio
		var previous: bool = mix.enabled
		mix.enabled = true
		mix.listen(.2, scene.world, scene.command_processor.action_queue, runner, hero, scene.character_renderer._visible_actors)
		_check(mix.levels.w > 0 and mix.levels.y > 0 and mix.levels.x == 0, "night mix")
		for bed: AudioStreamPlayer in mix.beds:
			_check(bed.playing and bed.stream.loop_end > 0, "ambient loop")
		mix.enabled = false
		_check(not mix.playing and not mix.beds[0].playing, "mute")
		mix.enabled = previous
	_act(Survival.COOK)
	_check(hero.inventory.has_amount(InventoryData.BAKED_ROOTS,1), "cook")
	ui.open_page(ui.Page.BAG)
	ui._filter(2)
	ui._choose(InventoryData.BAKED_ROOTS)
	await _capture("04_food")
	ui.open_page(ui.Page.POLICY)
	await _capture("05_routines")
	var path := "res://.godot/survival-test-%d-%d.json" % [OS.get_process_id(),Time.get_ticks_usec()]
	scene.save_slot = SaveSlot.new(path)
	var remaining: int = system.remaining(hero)
	scene._save_game()
	scene._load_game()
	_check(runner != scene.simulation, "reload " + scene.save_slot.error)
	runner = scene.simulation
	hero = scene.player_manager.get_controlled_character(player)
	runner.set_paused(false)
	scene.npc_behavior_system.trace_actions = false
	system = scene.command_processor.survival
	_check(system.remaining(hero) == remaining and system.uses(hero) == 5 and system.known(hero), "persistent")
	var deficit := hero.needs.get_deficit(CharacterNeeds.Need.SATIETY)
	_act(Survival.EAT)
	_check(not hero.inventory.has_amount(InventoryData.BAKED_ROOTS,1) and hero.needs.get_deficit(CharacterNeeds.Need.SATIETY) < deficit,"eat")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _capture(label: String) -> void:
	if folder.is_empty():
		return
	var focus := root.get_visible_rect().size * Vector2(0.60,0.55) - hero.position * 3.0
	scene.camera_controller._apply_view(3.0, focus)
	scene.character_renderer.set_visual_fraction(1.0)
	scene.character_renderer.update_early_actors(scene.movement_system, 0, 0)
	scene.survival_panel._refresh()
	scene.hero_interface._refresh()
	scene.player_hud._refresh()
	scene.time_controls._refresh()
	for frame in 6:
		if frame == 3 and label in ["02_dark", "05_routines"]:
			scene.hero_interface.scroll.scroll_vertical = 10000
		await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	var path := folder.path_join(label + ".png")
	_check(shot.save_png(path) == OK and Image.load_from_file(path).get_data() == shot.get_data(), path)
