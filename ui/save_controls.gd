class_name SaveControls
extends CanvasLayer

signal save_requested
signal load_requested
signal tree_visibility_changed(enabled: bool)

var _status: Label
var _confirmation: ConfirmationDialog
const LANGUAGE_FILE := "user://language.cfg"
const VIEW_FILE := "user://world_view.cfg"
signal action_sounds_changed(enabled: bool)
var action_sounds := true
var reveal_actors := true


@export var title_screen := false

var menu_button: Button
var resume_button: Button
var save_button: Button
var load_button: Button
var settings_button: Button
var new_game_button: Button
var title_button: Button
var quit_button: Button
var _settings_back: Button
var _overlay: ColorRect
var _menu: VBoxContainer
var _toolbar: HBoxContainer
var _content: VBoxContainer
var _quitting := false
const LoadingScreen = preload("res://ui/world_loading.gd")
var loading: LoadingScreen
var _settings: VBoxContainer
var _leave_confirmation: ConfirmationDialog


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	_toolbar = HBoxContainer.new()
	_toolbar.add_theme_constant_override("separation", 9)
	add_child(_toolbar)
	_toolbar.position = Vector2(12, 8)
	menu_button = _add_button(_toolbar, "menu.open", _open)
	_toolbar.visible = not title_screen
	_status = Label.new()
	_status.custom_minimum_size.x = 196
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status.add_theme_color_override("font_shadow_color", Color("#10221e"))
	_status.add_theme_constant_override("shadow_offset_x", 1)
	_status.add_theme_constant_override("shadow_offset_y", 1)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_font_size_override("font_size", 12)
	_status.hide()

	_overlay = ColorRect.new()
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.color = Color("#101d19") if title_screen else Color(0.03, 0.06, 0.045, 0.83)
	var center := CenterContainer.new()
	_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["top", "bottom", "left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	panel.add_child(margin)
	var content := VBoxContainer.new()
	content.custom_minimum_size.x = 300
	content.add_theme_constant_override("separation", 12)
	margin.add_child(content)
	var heading := Label.new()
	heading.text = "Living World" if title_screen else "menu.paused"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 26)
	content.add_child(heading)

	_menu = VBoxContainer.new()
	_menu.add_theme_constant_override("separation", 6)
	content.add_child(_menu)
	if title_screen:
		new_game_button = _add_button(_menu, "menu.new", _change_scene.bind("res://scenes/main.tscn"))
		load_button = _add_button(_menu, "ui.load", _load_from_title)
		load_button.disabled = not FileAccess.file_exists(SaveSlot.DEFAULT_PATH)
	else:
		resume_button = _add_button(_menu, "menu.resume", _close)
		save_button = _add_button(_menu, "ui.save", func() -> void: save_requested.emit())
		load_button = _add_button(_menu, "ui.load", func() -> void: _confirmation.popup_centered())
	settings_button = _add_button(_menu, "menu.settings", _show_settings.bind(true))
	if not title_screen:
		title_button = _add_button(_menu, "menu.title", _confirm_leave.bind(false))
	quit_button = _add_button(_menu, "menu.quit", _confirm_leave.bind(true))
	_content = content
	if title_screen:
		_content.add_child(_status)
	else:
		_toolbar.add_child(_status)

	_settings = VBoxContainer.new()
	_settings.add_theme_constant_override("separation", 8)
	content.add_child(_settings)
	var fullscreen := CheckButton.new()
	fullscreen.text = "menu.fullscreen"
	fullscreen.button_pressed = get_window().mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]
	fullscreen.toggled.connect(func(enabled: bool) -> void:
		get_window().mode = Window.MODE_FULLSCREEN if enabled else Window.MODE_WINDOWED
	)
	_settings.add_child(fullscreen)
	var view_options := ConfigFile.new()
	if view_options.load(VIEW_FILE) == OK:
		reveal_actors = view_options.get_value("graphics", "reveal_actors", true) == true
	var reveal := CheckButton.new()
	reveal.text = "menu.reveal_actors"
	reveal.button_pressed = reveal_actors
	reveal.toggled.connect(func(enabled: bool) -> void:
		reveal_actors = enabled
		tree_visibility_changed.emit(enabled)
		view_options.set_value("graphics", "reveal_actors", enabled)
		if view_options.save(VIEW_FILE) != OK:
			push_warning("Не удалось сохранить настройку прозрачности деревьев")
	)
	_settings.add_child(reveal)
	action_sounds = view_options.get_value("audio", "actions", true) == true
	var audio := CheckButton.new()
	audio.text = "menu.action_sounds"
	audio.button_pressed = action_sounds
	audio.toggled.connect(func(enabled: bool) -> void:
		action_sounds = enabled
		action_sounds_changed.emit(enabled)
		view_options.set_value("audio", "actions", enabled)
		if view_options.save(VIEW_FILE) != OK:
			push_warning("Не удалось сохранить настройку звуков действий")
	)
	_settings.add_child(audio)
	var language_row := HBoxContainer.new()
	_settings.add_child(language_row)
	_add_language_menu(language_row)
	_settings_back = _add_button(_settings, "menu.back", _show_settings.bind(false))
	_overlay.hide()
	_show_settings(false)
	_overlay.visible = title_screen


	_confirmation = _make_confirmation("ui.load_title", "ui.load_confirm", "ui.load")
	_confirmation.confirmed.connect(_load_in_game)
	_leave_confirmation = _make_confirmation("menu.leave_title", "menu.leave_warning", "menu.leave")


func _add_button(parent: Container, key: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = key
	button.custom_minimum_size.y = 36
	parent.add_child(button)
	button.pressed.connect(action)
	return button


func _make_confirmation(title_key: String, text_key: String, ok_key: String) -> ConfirmationDialog:
	var dialog := ConfirmationDialog.new()
	dialog.add_to_group(&"gameplay_input_modal")
	dialog.title = tr(title_key)
	dialog.dialog_text = tr(text_key)
	dialog.ok_button_text = tr(ok_key)
	dialog.cancel_button_text = tr("ui.cancel")
	add_child(dialog)
	return dialog


func _confirm_leave(quitting: bool) -> void:
	_quitting = quitting
	_leave_confirmation.dialog_text = tr("menu.quit_confirm" if title_screen else "menu.leave_warning")
	if not _leave_confirmation.confirmed.is_connected(_leave):
		_leave_confirmation.confirmed.connect(_leave)
	_leave_confirmation.popup_centered()


func _leave() -> void:
	if _quitting:
		get_tree().quit()
	else:
		_change_scene("res://scenes/title_screen.tscn")


func _load_from_title() -> void:
	get_tree().set_meta(&"load_living_world_save", true)
	_change_scene("res://scenes/main.tscn")


func _show_loading(key: String) -> void:
	loading = LoadingScreen.new()
	loading.name = "WorldLoading"
	get_tree().root.add_child(loading)
	loading.setup(key, title_screen, key == "menu.loading")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	await get_tree().process_frame


func _load_in_game() -> void:
	if is_instance_valid(loading):
		return
	await _show_loading("menu.loading")
	load_requested.emit()


func _change_scene(path: String) -> void:
	if is_instance_valid(loading):
		return
	var tree := get_tree()
	if title_screen:
		await _show_loading("menu.loading" if tree.has_meta(&"load_living_world_save") else "menu.generating")
		# The new world finishes this overlay after its last initialization step.
	var result := tree.change_scene_to_file(path)
	if result == OK:
		tree.paused = title_screen
	else:
		if tree.has_meta(&"load_living_world_save"):
			tree.remove_meta(&"load_living_world_save")
		show_result(tr("menu.scene_error"), false)


func _open() -> void:
	_status.reparent(_content, false)
	get_tree().paused = true
	_show_settings(false)
	_overlay.show()
	resume_button.grab_focus()


func _close() -> void:
	_overlay.hide()
	_status.reparent(_toolbar, false)
	_status.hide()
	get_tree().paused = false
	menu_button.release_focus()


func _show_settings(enabled: bool) -> void:
	_menu.visible = not enabled
	_settings.visible = enabled
	if enabled:
		_settings_back.grab_focus()
	elif _overlay.visible:
		settings_button.grab_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	if is_instance_valid(loading):
		return
	if event is not InputEventKey or not event.pressed or event.echo or PlayerController.keyboard_position(event) != KEY_ESCAPE:
		return
	if PlayerController.keyboard_is_blocked(get_viewport()):
		return
	if _settings.visible:
		_show_settings(false)
	elif title_screen:
		return
	elif _overlay.visible:
		_close()
	else:
		_open()
	get_viewport().set_input_as_handled()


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
	if is_instance_valid(loading):
		loading.queue_free()
		loading = null
	_status.text = message
	_status.tooltip_text = message
	_status.modulate = Color.WHITE if success else Color("#ff9d8a")
	_status.show()
