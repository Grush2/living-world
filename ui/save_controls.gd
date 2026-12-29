class_name SaveControls
extends CanvasLayer

signal save_requested
signal load_requested

var _status: Label
var _confirmation: ConfirmationDialog
const LANGUAGE_FILE := "user://language.cfg"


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
	save_button.text = "ui.save"
	buttons.add_child(save_button)
	save_button.pressed.connect(func() -> void: save_requested.emit())
	var load_button := Button.new()
	load_button.text = "ui.load"
	buttons.add_child(load_button)
	_add_language_menu(buttons)
	_status = Label.new()
	_status.custom_minimum_size.x = 205
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_font_size_override("font_size", 12)
	_status.max_lines_visible = 3
	content.add_child(_status)
	_status.hide()

	_confirmation = ConfirmationDialog.new()
	_confirmation.add_to_group(&"gameplay_input_modal")
	_confirmation.title = "ui.load_title"
	_confirmation.dialog_text = "ui.load_confirm"
	_confirmation.ok_button_text = "ui.load"
	_confirmation.cancel_button_text = "ui.cancel"
	add_child(_confirmation)
	_confirmation.confirmed.connect(func() -> void: load_requested.emit())
	load_button.pressed.connect(_confirmation.popup_centered)


func _add_language_menu(buttons: HBoxContainer) -> void:
	var locales := PackedStringArray()
	for path: String in ProjectSettings.get_setting("internationalization/locale/translations", []):
		var catalog := load(path) as Translation
		if catalog != null and not locales.has(catalog.locale):
			locales.append(catalog.locale)
	_bind_languages(buttons, locales, LANGUAGE_FILE)


func _bind_languages(buttons: HBoxContainer, locales: PackedStringArray, config_path: String) -> void:
	if locales.size() < 2:
		return
	var settings := ConfigFile.new()
	var current := TranslationServer.get_locale()
	if settings.load(config_path) == OK:
		var saved: String = settings.get_value("interface", "locale", "")
		if locales.has(saved):
			current = saved
			TranslationServer.set_locale(current)
	var selector := OptionButton.new()
	selector.tooltip_text = "ui.language"
	var best := 0
	for language in locales:
		selector.add_item(language.to_upper())
		var score := TranslationServer.compare_locales(current, language)
		if score > best:
			selector.select(selector.item_count - 1)
			best = score
	selector.item_selected.connect(func(index: int) -> void:
		TranslationServer.set_locale(locales[index])
		settings.set_value("interface", "locale", locales[index])
		if settings.save(config_path) != OK:
			push_warning("Не удалось сохранить выбор языка")
	)
	buttons.add_child(selector)


func show_result(message: String, success: bool) -> void:
	_status.text = message
	_status.tooltip_text = message
	_status.modulate = Color.WHITE if success else Color("#ff9d8a")
	_status.show()
