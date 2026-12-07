class_name SaveControls
extends CanvasLayer

signal save_requested
signal load_requested

var _status: Label
var _confirmation: ConfirmationDialog


func _ready() -> void:
	layer = 22
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)
	panel.position = Vector2(12, 8)
	var content := VBoxContainer.new()
	panel.add_child(content)
	var buttons := HBoxContainer.new()
	content.add_child(buttons)
	var save_button := Button.new()
	save_button.text = "Сохранить"
	buttons.add_child(save_button)
	save_button.pressed.connect(func() -> void: save_requested.emit())
	var load_button := Button.new()
	load_button.text = "Загрузить"
	buttons.add_child(load_button)
	_status = Label.new()
	_status.custom_minimum_size.x = 205
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_font_size_override("font_size", 12)
	_status.max_lines_visible = 3
	content.add_child(_status)
	_status.hide()

	_confirmation = ConfirmationDialog.new()
	_confirmation.add_to_group(&"gameplay_input_modal")
	_confirmation.title = "Загрузить сохранение"
	_confirmation.dialog_text = "Текущий мир будет заменён сохранённым. Продолжить?"
	_confirmation.ok_button_text = "Загрузить"
	_confirmation.cancel_button_text = "Отмена"
	add_child(_confirmation)
	_confirmation.confirmed.connect(func() -> void: load_requested.emit())
	load_button.pressed.connect(_confirmation.popup_centered)


func show_result(message: String, success: bool) -> void:
	_status.text = message
	_status.tooltip_text = message
	_status.modulate = Color.WHITE if success else Color("#ff9d8a")
	_status.show()
