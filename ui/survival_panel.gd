extends PanelContainer

const HeroInterface = preload("res://ui/hero_interface.gd")
const Order = preload("res://simulation/commands/survival_command.gd")
const OPTIONS := [
	["Заготовить дрова", "Рубило у дерева  →  1 древесина"],
	["Сделать сверло", "1 древесина + 1 ветка  →  6 розжигов"],
	["Развести костёр", "Сверло + 2 ветки  →  2 мин огня рядом"],
	["Подбросить ветку", "1 ветка  →  ещё 1 мин"],
	["Подложить дрова", "1 древесина  →  ещё 4 мин"],
	["Запечь корни", "1 растение  →  1 порция"],
	["Съесть печёные корни", "1 порция  →  +55 к сытости"]
]
var hud: HeroInterface
var processor: CommandProcessor
var runner: SimulationRunner
var buttons: Array[Button] = []
var status: Label
var stock: Label
var tip: Label
var last_order := -1
var elapsed := 0.0
var was_busy := false

func setup(ui: HeroInterface, commands: CommandProcessor, simulation: SimulationRunner) -> void:
	hud = ui
	processor = commands
	runner = simulation
	hud.add_child(self)
	hide()
	add_theme_stylebox_override("panel", hud._style(Color("#13241ffc"), 12))
	var column := VBoxContainer.new()
	add_child(column)
	var bar := HBoxContainer.new()
	column.add_child(bar)
	var title := hud._label(bar, "Выживание", 19)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	hud._button(bar, "  ×  ", hide)
	status = hud._label(column, "", 17)
	stock = hud._label(column, "", 13)
	stock.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 3)
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(list)
	for kind in OPTIONS.size():
		var button := hud._button(list, "", _submit.bind(kind))
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", 13)
		button.add_theme_stylebox_override("normal", hud._style(Color("#213832"), 2))
		button.add_theme_stylebox_override("hover", hud._style(Color("#465441"), 2))
		button.add_theme_stylebox_override("pressed", hud._style(Color("#73582f"), 2))
		button.add_theme_color_override("font_disabled_color", Color("#b4bdb4"))
		button.add_theme_stylebox_override("disabled", hud._style(Color("#20312d"), 2))
		button.mouse_entered.connect(_explain.bind(kind))
		buttons.append(button)
	tip = hud._label(column, "", 14)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.custom_minimum_size.y = 42
	hud.survival_requested.connect(toggle)
	hud.sidebar.visibility_changed.connect(_close_if_other)
	hud.controller.play_mode_changed.connect(func(_value: bool) -> void: hide())
	get_viewport().size_changed.connect(_layout)
	runner.command_resolved.connect(_resolved)

func _close_if_other() -> void:
	if hud.sidebar.visible:
		hide()

func _layout() -> void:
	var screen := get_viewport_rect().size
	size = Vector2(minf(326.0, screen.x - 16), minf(640.0, screen.y - TimeControls.HEADER_BOTTOM - 65))
	position = Vector2(screen.x - size.x - 8, TimeControls.HEADER_BOTTOM)

func toggle() -> void:
	if visible:
		hide()
		return
	hud.open_page(-1)
	_layout()
	show()
	_refresh()
	if _actor() != null:
		_explain(Order.LIGHT if processor.survival.known(_actor()) else Order.CUT)

func _actor() -> CharacterData:
	return hud.hud.player_manager.get_controlled_character(hud.hud.player_id)

func _submit(kind: int) -> void:
	var actor := _actor()
	if actor != null and last_order < 0:
		last_order = runner.enqueue_command(Order.new(hud.hud.player_id, actor.id, kind))
		tip.text = "Команда в очереди"
		_refresh()

func _resolved(sequence: int, _player: int, accepted: bool, reason: String, _tick: int) -> void:
	if last_order == sequence:
		last_order = -1
		tip.text = "Действие займёт 3 с. Движение отменит его." if accepted else reason

func _explain(kind: int) -> void:
	var actor := _actor()
	if actor == null:
		return
	var why: String = processor.survival.reason(actor, kind)
	tip.text = why if not why.is_empty() else "Действие займёт 3 с. Движение отменит его."

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	elapsed += delta
	if elapsed >= 0.15:
		elapsed = 0.0
		_refresh()

func _refresh() -> void:
	var actor := _actor()
	if actor == null:
		hide()
		return
	var activity := processor.action_queue.get_activity_text(actor.id)
	if not activity.is_empty():
		tip.text = activity
	elif was_busy:
		tip.text = "Наведи на действие, чтобы узнать условия."
	was_busy = not activity.is_empty()
	var seconds := ceili(processor.survival.remaining(actor) * SimulationCore.TICK_INTERVAL)
	status.text = "Огонь рядом  ·  %d:%02d" % [floori(seconds / 60.0), seconds % 60] if seconds > 0 else "Рядом нет огня"
	var item := processor.items.get_item(processor.items.equipped_id(actor.id))
	var inv := actor.inventory
	stock.text = "Ветки %s   Древесина %s   Растения %s\nПорции %s   Сверло %d/6   Рубило %s" % [
		PlayerController.quantity(inv.get_amount(ResourceData.ResourceType.WOOD)), PlayerController.quantity(inv.get_amount(InventoryData.TIMBER)),
		PlayerController.quantity(inv.get_amount(ResourceData.ResourceType.WILD_FOOD)), PlayerController.quantity(inv.get_amount(InventoryData.BAKED_ROOTS)),
		processor.survival.uses(actor), "—" if item == null else "%d%%" % item.condition]
	for kind in buttons.size():
		var button := buttons[kind]
		var why: String = processor.survival.reason(actor, kind)
		button.disabled = last_order >= 0 or not why.is_empty() or processor.action_queue.current_work(actor.id) == &"craft"
		button.text = "%s\n%s" % [OPTIONS[kind][0], OPTIONS[kind][1]]
		if kind == Order.DRILL and not processor.survival.known(actor):
			button.text = "Огневое сверло\nОткроется при заготовке дров"
		button.tooltip_text = why

