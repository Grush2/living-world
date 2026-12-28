extends CanvasLayer

signal stocks_changed
signal character_size_changed(index: int)
signal test_chopper_requested

const GROWTH_TICKS := 600
const FRACTIONS: Array[float] = [0.0, 0.01, 0.25, 0.50, 0.75, 1.0]
const ACTIONS: Array[String] = ["Истощить", "1%", "25%", "50%", "75%", "До 100%"]
var _view: WorldRenderer
var _resources: ResourceData
var _selected := Vector2i(-1, -1)
var _kind: int = -1
var _panel: PanelContainer
var _header: Label
var _rows: VBoxContainer
var _actions: VBoxContainer
var _growth: Button
var _result: Label
var _timer: Timer
var _outline: Line2D
var _buttons: Dictionary[int, Button] = {}
var _character_sizes: OptionButton


func _ready() -> void:
	if not OS.is_debug_build():
		queue_free()
		return
	layer = 32
	var surface := Control.new()
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(surface)
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel = PanelContainer.new()
	surface.add_child(_panel)
	var background := StyleBoxFlat.new()
	background.bg_color = Color("#20252b")
	background.border_color = Color("#515d69")
	background.set_border_width_all(1)
	background.content_margin_left = 10.0
	background.content_margin_right = 10.0
	background.content_margin_top = 8.0
	background.content_margin_bottom = 8.0
	_panel.add_theme_stylebox_override("panel", background)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_panel.offset_left = -378.0
	_panel.offset_right = -12.0
	_panel.offset_top = 92.0
	_panel.offset_bottom = -18.0
	var content := VBoxContainer.new()
	_panel.add_child(content)
	var title := Label.new()
	title.text = "Инструменты разработчика · F8"
	content.add_child(title)
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(tabs)
	_add_resource_section(tabs)
	_add_character_section(tabs)
	_timer = Timer.new()
	_timer.wait_time = 0.25
	_timer.timeout.connect(_refresh)
	add_child(_timer)
	_panel.hide()


func _add_character_section(tabs: TabContainer) -> void:
	var section := VBoxContainer.new()
	section.name = "Персонажи"
	tabs.add_child(section)
	var label := Label.new()
	label.text = "Высота спрайта"
	section.add_child(label)
	_character_sizes = OptionButton.new()
	for height: String in CharacterRenderer.HumanVisual.HEIGHT_LABELS:
		_character_sizes.add_item(height)
	section.add_child(_character_sizes)
	_character_sizes.item_selected.connect(character_size_changed.emit)
	var chopper := Button.new()
	chopper.text = "Выдать тестовое рубило герою"
	chopper.pressed.connect(test_chopper_requested.emit)
	section.add_child(chopper)


func set_character_size(index: int) -> void:
	_character_sizes.select(index)


func bind_view(view: WorldRenderer, resources: ResourceData) -> void:
	if is_instance_valid(_outline):
		_outline.queue_free()
	_view = view
	_resources = resources
	_outline = Line2D.new()
	_outline.width = 1.5
	_outline.default_color = Color("#ffd66d")
	_outline.closed = true
	_outline.z_index = 5
	var side: float = WorldRenderer.TILE_SIZE
	_outline.points = PackedVector2Array([Vector2.ZERO, Vector2(side, 0), Vector2(side, side), Vector2(0, side)])
	_view.add_child(_outline)
	_outline.hide()
	_selected = Vector2i(-1, -1)
	_kind = -1
	if _panel.visible:
		_select_cell(_selected)


func _add_resource_section(tabs: TabContainer) -> void:
	var section := VBoxContainer.new()
	section.name = "Ресурсы"
	tabs.add_child(section)
	_header = Label.new()
	section.add_child(_header)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	section.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_rows)
	_actions = VBoxContainer.new()
	section.add_child(_actions)
	var buttons := GridContainer.new()
	buttons.columns = 3
	_actions.add_child(buttons)
	for index in range(ACTIONS.size()):
		var button := Button.new()
		button.text = ACTIONS[index]
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buttons.add_child(button)
		button.pressed.connect(_set_fraction.bind(FRACTIONS[index]))
	_growth = Button.new()
	_growth.text = "Ускорить восстановление · 60 игр. с"
	_growth.add_theme_font_size_override("font_size", 12)
	_actions.add_child(_growth)
	_growth.pressed.connect(_advance)
	_result = Label.new()
	_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result.add_theme_font_size_override("font_size", 12)
	section.add_child(_result)


func _unhandled_input(event: InputEvent) -> void:
	if _panel == null:
		return
	if event is InputEventKey and event.pressed and not event.echo and 		(event.physical_keycode == KEY_F8 or event.keycode == KEY_F8):
		if PlayerController.keyboard_is_blocked(get_viewport()):
			return
		_toggle()
		get_viewport().set_input_as_handled()
		return
	if not _panel.visible or not is_instance_valid(_view):
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var local: Vector2 = _view.make_canvas_position_local(event.position)
		_select_cell(Vector2i((local / WorldRenderer.TILE_SIZE).floor()))
		get_viewport().set_input_as_handled()


func _toggle() -> void:
	_panel.visible = not _panel.visible
	if _panel.visible:
		_select_cell(_selected)
		_timer.start()
	else:
		_timer.stop()
		_outline.hide()


func _select_cell(cell: Vector2i) -> void:
	_selected = cell
	_kind = -1
	for row: Node in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()
	_buttons.clear()
	_result.text = ""
	_header.text = "Щёлкните по клетке карты"
	_outline.hide()
	if _resources != null and _resources.is_inside(cell.x, cell.y):
		_outline.position = Vector2(cell) * WorldRenderer.TILE_SIZE
		_outline.show()
		_header.text = "Клетка %d, %d" % [cell.x, cell.y]
		var group := ButtonGroup.new()
		for kind in range(ResourceData.RESOURCE_COUNT):
			if _resources.get_capacity(cell.x, cell.y, kind) <= 0.0:
				continue
			var row := Button.new()
			row.alignment = HORIZONTAL_ALIGNMENT_LEFT
			row.toggle_mode = true
			row.button_group = group
			_rows.add_child(row)
			_buttons[kind] = row
			row.pressed.connect(_select_resource.bind(kind))
			if _kind < 0:
				_kind = kind
				row.set_pressed_no_signal(true)
		if _buttons.is_empty():
			_header.text += " · нет ресурсов"
	_refresh()


func _select_resource(kind: int) -> void:
	_kind = kind
	_refresh()


func _refresh() -> void:
	if not _panel.visible:
		return
	for kind: int in _buttons:
		var capacity: float = _resources.get_capacity(_selected.x, _selected.y, kind)
		var renewable: bool = _resources.is_renewable(kind)
		var growth: String = "Возобновляемый · +%.3f / игр. с" % (capacity * ResourceData.REGROWTH_RATES[kind]) 			if renewable else "Невозобновляемый · 0 / игр. с"
		var summary: String = "%s: %.3f / %.3f\n%s" % [
			ResourceData.RESOURCE_NAMES[kind], _resources.get_amount(_selected.x, _selected.y, kind), capacity, growth,
		]
		if _buttons[kind].text != summary:
			_buttons[kind].text = summary
	_actions.visible = _kind >= 0
	_growth.disabled = _kind < 0 or not _resources.is_renewable(_kind)


func _set_fraction(fraction: float) -> void:
	if _resources.debug_set_stock_fraction(_selected, _kind, fraction):
		_changed()


func _advance() -> void:
	if _resources.debug_advance_stock(_selected, _kind, GROWTH_TICKS):
		_changed()
	else:
		_result.text = "Запас не изменился"


func _changed() -> void:
	stocks_changed.emit()
	_result.text = "Запас изменён. Сохранение и загрузка используют отладочный слот."
	_refresh()
