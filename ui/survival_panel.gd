extends PanelContainer

# Связь между командами симуляции и встроенными рецептами. Отдельного окна нет.
const HeroInterface = preload("res://ui/hero_interface.gd")
const Order = preload("res://simulation/commands/survival_command.gd")
var hud: HeroInterface
var processor: CommandProcessor
var runner: SimulationRunner
var buttons: Dictionary[int, Button] = {}
var captions: Dictionary[int, Label] = {}
var last_order := -1
var elapsed := 0.0


func setup(ui: HeroInterface, commands: CommandProcessor, simulation: SimulationRunner) -> void:
	hud = ui
	processor = commands
	runner = simulation
	hud.add_child(self)
	hide()
	_add_recipe(hud.tool_page, Order.DRILL, "Огневое сверло", "Деревянная палочка и дощечка. Трением получают уголёк для розжига.\nДревесина (1) и ветка (1).", "Сделать сверло")
	_add_recipe(hud.pages[hud.Page.BUILD], Order.LIGHT, "Костёр", "Для розжига нужны огневое сверло и 2 ветки. Выбери горящий костёр правой кнопкой, чтобы подложить топливо или запечь ягоды.", "Развести костёр рядом")
	runner.command_resolved.connect(_resolved)
	hud.sidebar.visibility_changed.connect(_refresh)
	_refresh()


func _add_recipe(page: Control, kind: int, title: String, description: String, action: String) -> void:
	page.add_child(HSeparator.new())
	hud._label(page, title, 17).add_theme_color_override("font_color", hud.GOLD)
	hud._label(page, description, 14).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
	var busy := processor.action_queue.current_work(actor.id) == &"craft"
	for kind: int in buttons:
		var why: String = processor.survival.reason(actor, kind)
		buttons[kind].disabled = last_order >= 0 or busy or not why.is_empty()
		var uses := processor.survival.uses(actor)
		var status := "Осталось розжигов: %d" % uses if uses > 0 else "Розжигов: 6" if kind == Order.DRILL else ""
		if busy:
			status = processor.action_queue.get_activity_text(actor.id)
		elif not why.is_empty() and not (kind == Order.DRILL and uses > 0):
			status = why
		captions[kind].text = status
