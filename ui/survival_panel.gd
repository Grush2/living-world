extends PanelContainer

# Связь между командами симуляции и встроенными рецептами. Отдельного окна нет.
const HeroInterface = preload("res://ui/hero_interface.gd")
const Order = preload("res://simulation/commands/survival_command.gd")
var hud: HeroInterface
var processor: CommandProcessor
var runner: SimulationRunner
var buttons: Dictionary[int, Button] = {}
var captions: Dictionary[int, Label] = {}
var hearth := VBoxContainer.new()
var choose_fire: Button
var suggest_fire: Button
var last_order := -1
var elapsed := 0.0


func setup(ui: HeroInterface, commands: CommandProcessor, simulation: SimulationRunner) -> void:
	hud = ui
	processor = commands
	runner = simulation
	hud.add_child(self)
	hide()
	_add_recipe(hud.tool_page, Order.DRILL, "Огневое сверло", "Деревянная палочка и дощечка. Трением получают уголёк для розжига.\nДревесина (1) и ветка (1).", "Сделать сверло")
	var build := hud.pages[hud.Page.BUILD]
	_add_recipe(build, Order.LIGHT, "Походный костёр", "build.fire_info", "")
	choose_fire = hud._button(build, "build.choose", _place_fire.bind(false, false))
	suggest_fire = hud._button(build, "build.suggest", _place_fire.bind(true, false))
	build.add_child(hearth)
	hearth.hide()
	hearth.add_child(HSeparator.new())
	hud._recipe_heading(hearth, "hearth", "build.hearth")
	hud._label(hearth, "build.hearth_info", 14).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hud._button(hearth, "build.choose", _place_fire.bind(false, true))
	hud._button(hearth, "build.suggest", _place_fire.bind(true, true))
	runner.command_resolved.connect(_resolved)
	hud.sidebar.visibility_changed.connect(_refresh)
	_refresh()


func _place_fire(recommend: bool, permanent: bool) -> void:
	hud.open_page(-1)
	hud.controller.start_fire_placement(recommend, permanent)


func _add_recipe(page: Control, kind: int, title: String, description: String, action: String) -> void:
	page.add_child(HSeparator.new())
	hud._recipe_heading(page, "fire" if kind == Order.LIGHT else "timber", title)
	hud._label(page, description, 14).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not action.is_empty():
		buttons[kind] = hud._button(page, action, _submit.bind(kind))
	captions[kind] = hud._label(page, "", 13)
	captions[kind].autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _submit(kind: int) -> void:
	var actor := hud.hud.player_manager.get_controlled_character(hud.hud.player_id)
	if actor != null and last_order < 0:
		last_order = runner.enqueue_command(Order.new(hud.hud.player_id, actor.id, kind))
		_refresh()


func _resolved(sequence: int, _player: int, _accepted: bool, _reason: String, _tick: int) -> void:
	if last_order == sequence:
		last_order = -1
		_refresh()


func _process(delta: float) -> void:
	if hud.page not in [hud.Page.CRAFT, hud.Page.BUILD]:
		return
	elapsed += delta
	if elapsed >= 0.15:
		elapsed = 0.0
		_refresh()


func _refresh() -> void:
	var actor := hud.hud.player_manager.get_controlled_character(hud.hud.player_id)
	if actor == null:
		return
	hearth.visible = actor.get_knowledge(&"stone_hearth") > 0
	var busy := processor.action_queue.current_work(actor.id) == &"craft"
	for kind: int in captions:
		var why: String = processor.survival.reason(actor, kind)
		if buttons.has(kind):
			buttons[kind].disabled = last_order >= 0 or busy or not why.is_empty()
		var uses := processor.survival.uses(actor)
		var status := "Осталось розжигов: %d" % uses if uses > 0 else "Розжигов: 6" if kind == Order.DRILL else ""
		if busy:
			status = processor.action_queue.get_activity_text(actor.id)
		elif not why.is_empty() and not (kind == Order.DRILL and uses > 0):
			status = why
		captions[kind].text = status
