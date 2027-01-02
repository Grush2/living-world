extends CanvasLayer

const SurvivalOrder = preload("res://simulation/commands/survival_command.gd")
const Items = preload("res://ui/item_inventory_panel.gd")
const Preview = preload("res://presentation/characters/early_character_preview.gd")
const Construction = preload("res://simulation/world/construction_system.gd")
const TABS := ["ui.hero", "ui.bag", "ui.gear", "ui.craft", "ui.build", "ui.policy"]
const ICONS := ["hero", "bag", "gear", "craft", "build", "policy"]
const Survival = preload("res://simulation/world/survival_system.gd")
const DRILL := InventoryData.KIND_COUNT + 1
const GOLD := Color("#ecca87")
const SKILL_NAMES := {&"gathering": "Навык сбора", &"craft": "Ремесло",
	&"woodcutting": "Рубка", &"construction": "Строительство"}
const BUNDLE := InventoryData.PREPARED_BRANCHES
const R := ResourceData.ResourceType
const IMAGES := {R.STONE: "stone", R.WOOD: "branches", R.WILD_FOOD: "food", BUNDLE: "bundle",
	InventoryData.TIMBER: "timber", InventoryData.BAKED_ROOTS: "hot_berries", DRILL: "fire_drill"}
enum Page { HERO, BAG, GEAR, CRAFT, BUILD, POLICY }

var hud: PlayerHUD
var controller: PlayerController
var inspectors: Array[CanvasLayer]
var needs: NeedsInspector
var items := Items.new()
var card := PanelContainer.new()
var details := VBoxContainer.new()
var fold: Button
var title: Label
var portrait := TextureRect.new()
var guide := CheckBox.new()
var hint: Label
var bars: Array[ProgressBar] = []
var sidebar := PanelContainer.new()
var scroll := ScrollContainer.new()
var heading: Label
var pages: Array[VBoxContainer] = []
var buttons: Array[Button] = []
var hero_text: Label
var skill_rows: Dictionary[StringName, Label] = {}
var attribute_text: Label
var grid := GridContainer.new()
var inventory_text: Label
var use_item: Button
var selected := -1
var category := 0
var filters: Array[Button] = []
var inventory_key := ""
var branch_page := VBoxContainer.new()
var tool_page := VBoxContainer.new()
var material_status: Label
var _highlight := Panel.new()
var place_button: Button
var suggest_button: Button
var hand := TextureRect.new()
var gear_sprite := Control.new()
var face_sprite := Control.new()
var gear_heading := 0
var preview: Preview
var display := SubViewportContainer.new()
var collapsed := false
var page := -1
var elapsed := 0.0


func setup(source: PlayerHUD, controls: PlayerController, inspector: CharacterInspector,
		resources: ResourceInspector, diagnostics: NeedsInspector) -> void:
	layer = 5
	hud = source
	controller = controls
	needs = diagnostics
	inspectors = [inspector, resources]
	items.system = inspector.item_panel.system
	items.runner = inspector.item_panel.runner
	items.actions = hud.action_queue
	items.player_id = hud.player_id
	items.play_mode = true
	items.hide()
	add_child(items)
	_build_card()
	_build_sidebar()
	_highlight.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var outline := _style(Color.TRANSPARENT, 0)
	outline.border_color = Color("#ffe395")
	outline.set_border_width_all(2)
	_highlight.add_theme_stylebox_override("panel", outline)
	_highlight.hide()
	add_child(_highlight)
	controls.play_mode_changed.connect(_set_mode)
	_set_mode(controls.follow_controls)


func _style(color: Color, padding: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(8)
	box.set_border_width_all(1)
	box.border_color = Color("#ac955c99")
	box.set_content_margin_all(padding)
	return box


func _panel(panel: PanelContainer) -> VBoxContainer:
	add_child(panel)
	panel.add_theme_stylebox_override("panel", _style(Color("#142620fa"), 12))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	return column


func _label(parent: Control, text: String, size: int = 15) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", GOLD if size > 16 else Color("#ede9d8"))
	if size > 16:
		label.add_theme_color_override("font_outline_color", Color("#140e09"))
		label.add_theme_constant_override("outline_size", 4)
		label.add_theme_color_override("font_shadow_color", Color("#060807aa"))
		label.add_theme_constant_override("shadow_offset_y", 2)
	parent.add_child(label)
	return label


func _button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(action)
	_decorate(button)
	parent.add_child(button)
	return button


func _decorate(button: Button) -> void:
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_stylebox_override("normal", _style(Color("#213832"), 7))
	button.add_theme_stylebox_override("hover", _style(Color("#465441"), 7))
	button.add_theme_stylebox_override("pressed", _style(Color("#73582f"), 7))
	button.add_theme_color_override("font_color", Color("#fff1d2"))


func _compact(button: Button, filled: bool = false) -> void:
	button.add_theme_font_size_override("font_size", 13)
	button.add_theme_constant_override("icon_max_width", 18)
	var normal := _style(Color("#294239") if filled else Color.TRANSPARENT, 4)
	normal.set_border_width_all(0)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", _style(Color("#425747"), 4))
	button.add_theme_stylebox_override("pressed", _style(Color("#73582f"), 4))
	button.custom_minimum_size.y = 27


func _image(key: String) -> Texture2D:
	return load("res://assets/ui/hero/%s.svg" % key) as Texture2D


func _build_card() -> void:
	var column := _panel(card)
	card.position = Vector2(12, TimeControls.HEADER_BOTTOM)
	column.add_theme_constant_override("separation", 3)
	details.add_theme_constant_override("separation", 2)
	var top := HBoxContainer.new()
	column.add_child(top)
	portrait.custom_minimum_size = Vector2(33, 33)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	top.add_child(portrait)
	face_sprite.custom_minimum_size = Vector2(33, 33)
	face_sprite.clip_contents = true
	face_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face_sprite.draw.connect(_draw_face)
	face_sprite.hide()
	top.add_child(face_sprite)
	title = _label(top, "", 16)
	title.add_theme_color_override("font_color", GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	fold = _button(top, "", func() -> void: set_collapsed(not collapsed))
	_compact(fold, true)
	fold.custom_minimum_size.x = 28
	column.add_child(details)
	var colors := ["#e58e7c", "#e7c379", "#82badb", "#a5d096"]
	for text: String in ["Здоровье", "Сытость", "Жажда", "Бодрость"]:
		var row := HBoxContainer.new()
		details.add_child(row)
		_label(row, text, 13).custom_minimum_size.x = 68
		var bar := ProgressBar.new()
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.add_theme_font_size_override("font_size", 12)
		bar.add_theme_stylebox_override("fill", _style(Color(colors[bars.size()]).darkened(0.35), 0))
		row.add_child(bar)
		bars.append(bar)
	var actions := HBoxContainer.new()
	details.add_child(actions)
	var rest := _button(actions, hud._rest_button.text, func() -> void: hud._rest_button.pressed.emit())
	_compact(rest, true)
	rest.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rest.tooltip_text = hud._rest_button.tooltip_text
	guide.add_theme_font_size_override("font_size", 12)
	guide.text = "Подсказки"
	guide.button_pressed = hud._guide_button.button_pressed
	guide.toggled.connect(func(on: bool) -> void: hud._guide_button.button_pressed = on)
	details.add_child(guide)
	hint = _label(details, "", 12)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	set_collapsed(false)


func set_collapsed(value: bool) -> void:
	collapsed = value
	title.visible = not value
	card.custom_minimum_size.x = 0 if value else 218
	card.add_theme_stylebox_override("panel", _style(Color("#142620fa"), 2 if value else 7))
	_update_portrait()
	details.visible = not value
	fold.text = "▼" if value else "▲"
	fold.tooltip_text = "Развернуть" if value else "Свернуть"
	card.reset_size()


func _build_sidebar() -> void:
	var nav := PanelContainer.new()
	var strip := HBoxContainer.new()
	_panel(nav).add_child(strip)
	nav.add_theme_stylebox_override("panel", _style(Color("#142620f5"), 4))
	strip.add_theme_constant_override("separation", 4)
	nav.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	nav.offset_left = 0
	nav.offset_right = 0
	nav.grow_horizontal = Control.GROW_DIRECTION_BOTH
	nav.grow_vertical = Control.GROW_DIRECTION_BEGIN
	nav.offset_bottom = -8
	nav.offset_top = -8
	var content := _panel(sidebar)
	sidebar.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	sidebar.offset_left = -378
	sidebar.offset_right = -12
	sidebar.offset_top = TimeControls.HEADER_BOTTOM
	sidebar.offset_bottom = -56
	var top := HBoxContainer.new()
	content.add_child(top)
	heading = _label(top, "", 22)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(top, "✕", open_page.bind(-1)).tooltip_text = "Закрыть (Esc)"
	content.add_child(HSeparator.new())
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(scroll)
	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(stack)
	for i in TABS.size():
		var tab := _button(strip, TABS[i], _toggle.bind(i))
		_compact(tab)
		tab.icon = _image(ICONS[i])
		tab.toggle_mode = true
		buttons.append(tab)
		var view := VBoxContainer.new()
		view.add_theme_constant_override("separation", 9)
		stack.add_child(view)
		pages.append(view)
	items._result.reparent(stack, false)
	_label(pages[Page.HERO], "✦  Личное дело", 19)
	hero_text = _label(pages[Page.HERO], "", 16)
	hero_text.add_theme_constant_override("line_spacing", 4)
	hero_text.add_theme_constant_override("outline_size", 2)
	hero_text.add_theme_color_override("font_outline_color", Color("#091310"))
	hero_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for key: StringName in SKILL_NAMES:
		var row := _label(pages[Page.HERO], "", 16)
		row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		skill_rows[key] = row
	_label(pages[Page.HERO], "Врождённые характеристики", 17)
	attribute_text = _label(pages[Page.HERO], "", 16)
	attribute_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_build_inventory()
	_build_gear()
	_build_work()
	open_page(-1)


func _build_inventory() -> void:
	var bag := pages[Page.BAG]
	var row := HBoxContainer.new()
	bag.add_child(row)
	for text: String in ["Все", "Сырьё", "Еда", "Орудия"]:
		var choice := _button(row, text, _filter.bind(filters.size()))
		choice.toggle_mode = true
		filters.append(choice)
	grid.columns = 4
	bag.add_child(grid)
	inventory_text = _label(bag, "")
	inventory_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	use_item = _button(bag, "", _use_selected)


func _build_gear() -> void:
	var gear := pages[Page.GEAR]
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	gear.add_child(row)
	var right := VBoxContainer.new()
	row.add_child(right)
	_label(right, "Правая", 13)
	hand.custom_minimum_size = Vector2(55, 55)
	hand.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	right.add_child(hand)
	display.custom_minimum_size = Vector2(140, 196)
	display.stretch = true
	display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(display)
	gear_sprite.custom_minimum_size = display.custom_minimum_size
	gear_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gear_sprite.draw.connect(_draw_gear)
	gear_sprite.hide()
	row.add_child(gear_sprite)
	_label(row, "Левая\n    —", 13)
	var turn := HBoxContainer.new()
	turn.alignment = BoxContainer.ALIGNMENT_CENTER
	gear.add_child(turn)
	_button(turn, "↶ Влево", _rotate.bind(-PI / 4))
	_button(turn, "Вправо ↷", _rotate.bind(PI / 4))
	for node: Control in [items._hand, items._items, items._equip]:
		node.reparent(gear, false)
	items._items.fit_to_longest_item = false
	_decorate(items._equip)
	_button(gear, "К изготовлению", _recipe.bind(false))


func _model_instance() -> Preview:
	var renderer := controller.character_renderer
	var source := renderer.early_preview
	if not is_instance_valid(source):
		return null
	var hero := hud.player_manager.get_controlled_character(hud.player_id)
	if hero != null and not renderer.early_appearances.is_empty():
		source = renderer.early_appearances[posmod(hero.id, renderer.early_appearances.size())]
	var instance := source.create_instance() as Preview
	if hero != null:
		renderer._early_colors.apply(instance._model, hero.id)
	return instance


func _make_portrait() -> void:
	# Только один кадр. После чтения освобождаем отдельную сцену портрета.
	var face := _model_instance()
	if face == null:
		return
	add_child(face)
	face.size = Vector2i(128, 128)
	face._camera.position = Vector3(0, 1.68, 3)
	face._camera.look_at(Vector3(0, 1.62, 0))
	face._camera.size = 0.48
	face.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	portrait.texture = ImageTexture.create_from_image(face.get_texture().get_image())
	_update_portrait()
	face.queue_free()


func _update_portrait() -> void:
	var illustrated := controller.character_renderer.illustrated
	portrait.visible = not collapsed and not illustrated and portrait.texture != null
	face_sprite.visible = not collapsed and illustrated


func _draw_face() -> void:
	var hero := hud.player_manager.get_controlled_character(hud.player_id)
	if hero != null:
		CharacterRenderer.draw_idle(face_sprite, hero, Rect2(-41, -2, 115, 138), 0)


func _draw_gear() -> void:
	var hero := hud.player_manager.get_controlled_character(hud.player_id)
	if hero != null:
		CharacterRenderer.draw_idle(gear_sprite, hero, Rect2(0, 14, 140, 168),
			gear_heading, items.system.equipped_id(hero.id) > 0)


func _show_model() -> void:
	gear_sprite.visible = controller.character_renderer.illustrated
	display.visible = not gear_sprite.visible
	if gear_sprite.visible:
		gear_sprite.queue_redraw()
		return
	if is_instance_valid(preview):
		return
	preview = _model_instance()
	if preview == null:
		if not display.has_meta("unavailable"):
			display.set_meta("unavailable", true)
			_label(pages[Page.GEAR], "3D-модель недоступна")
		return
	display.add_child(preview)
	preview._camera.position = Vector3(0, 1.15, 5)
	preview._camera.look_at(Vector3(0, 0.9, 0))
	preview._camera.size = 2.06
	preview.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE


func _rotate(angle: float) -> void:
	if gear_sprite.visible:
		gear_heading = posmod(gear_heading + roundi(angle / (PI / 4)), 8)
		gear_sprite.queue_redraw()
		return
	if is_instance_valid(preview):
		preview._model.rotate_y(angle)


func _build_work() -> void:
	var craft := pages[Page.CRAFT]
	var row := HBoxContainer.new()
	craft.add_child(row)
	_button(row, "Инструменты", _recipe.bind(false))
	_button(row, "Материалы", _recipe.bind(true))
	craft.add_child(tool_page)
	craft.add_child(branch_page)
	branch_page.hide()
	_card_text(tool_page, "chopper", "Каменное рубило", "craft.benefit")
	_card_text(branch_page, "bundle", "Связка веток", "Для шалаша нужны три связки.")
	const Catalog = preload("res://presentation/world/tree_catalog.gd")
	var cost := HBoxContainer.new()
	tool_page.add_child(cost)
	var stone := TextureRect.new()
	var sprite := AtlasTexture.new()
	sprite.atlas = load(Catalog.GROUND_ATLAS_PATH)
	sprite.region = Catalog.GROUND_REGIONS[Catalog.Ground.STONES - Catalog.Ground.BRANCHES]
	stone.texture = sprite
	stone.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stone.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	stone.custom_minimum_size = Vector2(40, 40)
	cost.add_child(stone)
	items._recipe.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	items._recipe.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	items._recipe.reparent(cost, false)
	items._craft.reparent(tool_page, false)
	for node: Control in [items._branch_info, items._manual_branches, items._chopper_branches]:
		node.reparent(branch_page, false)
	for button: Button in [items._manual_branches, items._chopper_branches, items._craft]:
		_decorate(button)
	for button: Button in [items._equip, items._craft, items._chopper_branches, use_item]:
		button.add_theme_stylebox_override("normal", _style(GOLD, 7))
		button.add_theme_color_override("font_color", Color("#1b291f"))
	_button(branch_page, "К строительству", open_page.bind(Page.BUILD))
	var build := pages[Page.BUILD]
	_card_text(build, "hut", "Шалаш", "Внутри бодрость восстанавливается вдвое быстрее.")
	material_status = _label(build, "")
	material_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	place_button = _button(build, "build.choose", _place.bind(false))
	suggest_button = _button(build, "build.suggest", _place.bind(true))
	suggest_button.tooltip_text = "Учитываются пресная вода, еда, ветки, соседние шалаши и расстояние до героя."
	_button(build, "Подготовить связки", _recipe.bind(true))


func _place(suggest: bool) -> void:
	open_page(-1)
	controller.begin_placement(suggest)


func _card_text(parent: Control, key: String, name_text: String, description: String) -> void:
	_recipe_heading(parent, key, name_text)
	_label(parent, description).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _recipe_heading(parent: Control, key: String, caption: String) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	parent.add_child(line)
	var picture := TextureRect.new()
	picture.custom_minimum_size = Vector2(50, 50)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	line.add_child(picture)
	match key:
		"hut": picture.texture = preload("res://assets/characters/survival/shelter.png")
		"fire", "hearth":
			picture.texture = preload("res://assets/characters/survival/flame_a.png")
			if key == "hearth":
				var base := TextureRect.new()
				base.texture = preload("res://assets/characters/survival/coals.png")
				base.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				base.position = Vector2(1, 28)
				base.size = Vector2(48, 24)
				base.show_behind_parent = true
				picture.add_child(base)
		_: picture.texture = _image(key)
	var label := _label(line, caption, 17)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _set_mode(active: bool) -> void:
	if needs._panel.visible:
		needs._close_panel()
	for inspector in inspectors:
		inspector.visible = not active
		inspector.set_process_input(not active)
		inspector.set_process_unhandled_input(not active)
	needs.set_process_unhandled_input(not active)
	hud._panel.visible = not active
	visible = active
	set_process(active)
	open_page(-1)
	if active:
		if portrait.texture == null and not portrait.has_meta("requested"):
			portrait.set_meta("requested", true)
			_make_portrait()
		guide.set_pressed_no_signal(hud._guide_button.button_pressed)
		hud._refresh()
		_refresh()


func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	if controller._cell_menu.visible or PlayerController.keyboard_is_blocked(get_viewport()):
		return
	match PlayerController.keyboard_position(event):
		KEY_F1:
			_toggle(Page.HERO)
		KEY_ESCAPE:
			if page < 0:
				return
			open_page(-1)
		_:
			return
	get_viewport().set_input_as_handled()


func _toggle(index: int) -> void:
	open_page(-1 if index == page else index)


func open_page(index: int) -> void:
	controller.cancel_placement()
	items._result.text = ""
	if page == Page.POLICY and index != page:
		hud.release_policy_controls()
	if index == Page.POLICY and page != index:
		hud.attach_policy_controls(pages[index])
	page = index
	_highlight.hide()
	hud.guide_context = ""
	scroll.scroll_vertical = 0
	sidebar.visible = page >= 0
	for i in pages.size():
		pages[i].visible = i == page
		buttons[i].set_pressed_no_signal(i == page)
	if page < 0:
		return
	heading.text = TABS[page]
	_refresh()


func _recipe(branches: bool) -> void:
	tool_page.visible = not branches
	branch_page.visible = branches
	open_page(Page.CRAFT)


func _filter(index: int) -> void:
	category = index
	inventory_key = ""
	_refresh()


func _choose(kind: int) -> void:
	selected = kind
	_refresh()


func _use_selected() -> void:
	match selected:
		R.WOOD, R.STONE:
			_recipe(selected == R.WOOD)
		BUNDLE:
			open_page(Page.BUILD)
		InventoryData.TIMBER:
			_recipe(false)
		InventoryData.BAKED_ROOTS, R.WILD_FOOD:
			var hero := hud.player_manager.get_controlled_character(hud.player_id)
			if hero != null:
				var meal := SurvivalOrder.EAT_RAW if selected == R.WILD_FOOD else SurvivalOrder.EAT
				items.runner.enqueue_command(SurvivalOrder.new(hud.player_id, hero.id, meal))
		_:
			open_page(Page.GEAR)


func _inventory(hero: CharacterData) -> void:
	var key := "%d:%d:%d:%d" % [hero.id, hero.inventory.get_revision(), items.system.revision, hero.fire_drill_uses]
	if inventory_key != key:
		inventory_key = key
		for i in filters.size():
			filters[i].set_pressed_no_signal(i == category)
		for child in grid.get_children():
			grid.remove_child(child)
			child.queue_free()
		var kinds: Array[int] = []
		for kind: int in hero.inventory.get_contents():
			if hero.inventory.get_amount(kind) < 1.0:
				continue
			if category == 0 or category == (2 if kind in [R.WILD_FOOD, InventoryData.BAKED_ROOTS] else 1):
				kinds.append(kind)
		if category in [0, 3]:
			if hero.fire_drill_uses > 0:
				kinds.append(DRILL)
			for id: int in items.system.item_ids(hero.id):
				kinds.append(-id)
		if not kinds.has(selected):
			selected = kinds[0] if not kinds.is_empty() else 0
		for kind in kinds:
			var tool := kind < 0
			var key_name: String = "chopper" if tool else IMAGES.get(kind, "bag")
			var name_text: String
			var amount: String
			if kind == DRILL:
				name_text = "Огневое сверло"
				amount = "×%d" % hero.fire_drill_uses
			elif tool:
				name_text = "Рубило №%d" % -kind
				amount = "№%d" % -kind
			else:
				name_text = InventoryData.kind_name(kind)
				amount = PlayerController.quantity(hero.inventory.get_amount(kind))
			var cell := _button(grid, amount, _choose.bind(kind))
			cell.custom_minimum_size = Vector2(72, 73)
			cell.icon = _image(key_name)
			cell.expand_icon = true
			cell.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			cell.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
			cell.clip_text = true
			cell.tooltip_text = name_text
			cell.toggle_mode = true
			cell.set_meta("kind", kind)
	if grid.get_child_count() == 0:
		inventory_text.text = "В этом разделе пока пусто."
		use_item.hide()
		return
	for cell: Button in grid.get_children():
		cell.set_pressed_no_signal(cell.get_meta("kind") == selected)
	use_item.show()
	if selected == DRILL:
		inventory_text.text = "Огневое сверло · осталось розжигов %d" % hero.fire_drill_uses
		use_item.hide()
	elif selected < 0:
		var item := items.system.get_item(-selected)
		inventory_text.text = "Рубило №%d · качество %d%% · состояние %d%%" % [-selected, item.quality, item.condition]
		use_item.text = "В экипировку"
		for i in items._items.item_count:
			if items._items.get_item_metadata(i) == -selected:
				items._items.select(i)
				items._update_buttons()
	else:
		inventory_text.text = "%s · %s" % [InventoryData.kind_name(selected), PlayerController.quantity(hero.inventory.get_amount(selected))]
		use_item.visible = IMAGES.has(selected)
		use_item.text = "К рецепту"
		if selected == BUNDLE:
			use_item.text = "К строительству"
		elif selected == InventoryData.TIMBER:
			use_item.text = "К огневому сверлу"
		elif selected in [R.WILD_FOOD, InventoryData.BAKED_ROOTS]:
			use_item.text = "Поесть"
	var kind_id := InventoryData.KIND_COUNT if selected < 0 else selected
	inventory_text.text += "\n" + _usage(hero, kind_id)


func _usage(hero: CharacterData, kind: int) -> String:
	if not hero.has_used(kind):
		return tr("bag.unknown")
	match kind:
		R.STONE:
			return tr("bag.stone") + (" " + tr("bag.stone_hearth") if hero.get_knowledge(&"stone_hearth") > 0 else "")
		R.WOOD, InventoryData.TIMBER:
			var ticks := Survival.BRANCH_TICKS if kind == R.WOOD else Survival.TIMBER_TICKS
			var minutes := roundi(ticks * SimulationCore.TICK_INTERVAL / 60.0)
			return tr("bag.wood" if kind == R.WOOD else "bag.timber").format({"minutes": minutes})
		R.WILD_FOOD, InventoryData.BAKED_ROOTS:
			var gain := RecoveryActionSystem.FOOD_SATIETY if kind == R.WILD_FOOD else RecoveryActionSystem.BAKED_SATIETY
			return tr("bag.food").format({"gain": int(gain)})
		BUNDLE: return tr("bag.bundle").format({"count": Construction.BUNDLES_REQUIRED})
		InventoryData.KIND_COUNT: return tr("bag.chopper")
		DRILL: return tr("bag.drill")
	return tr("bag.unknown")


func _process(delta: float) -> void:
	elapsed += delta
	if elapsed >= 0.2:
		elapsed = 0.0
		_refresh()


func _refresh() -> void:
	var hero := hud.player_manager.get_controlled_character(hud.player_id)
	_update_portrait()
	title.text = hero.get_full_name() if hero != null else "Нет героя"
	if hero == null:
		sidebar.hide()
		details.hide()
		return
	details.visible = not collapsed
	var sources := [hud._health_bar, hud._food_bar, hud._water_bar, hud._energy_bar]
	for i in bars.size():
		bars[i].value = sources[i].value
	hint.text = hud._hint_label.text
	if page < 0:
		return
	if page not in [Page.CRAFT, Page.BUILD]:
		hud.guide_context = ""
	if hero.inventory.has_amount(R.STONE, 1.0) and hud.guide_context == "guide.gather_stone":
		hud.complete_hint("guide.gather_stone")
	if hero.inventory.has_amount(R.WOOD, 1.0) and hud.guide_context == "guide.branch_material":
		hud.complete_hint("guide.branch_material")
	if items.system.equipped_id(hero.id) > 0:
		hud.complete_hint("guide.equip_tool")
	items.show_actor(hero, true)
	items._result.visible = page in [Page.GEAR, Page.CRAFT]
	match page:
		Page.HERO:
			var lines := PackedStringArray([hero.get_full_name() + " · %d лет" % hero.age,
				"Уровень · %d" % hero.total_level(), "Профессия · " + hero.profession_title(),
				"Настроение · %d" % roundi(hero.mood)])
			hero_text.text = "\n".join(lines)
			for key: StringName in skill_rows:
				var level := floori(hero.get_skill(key))
				var traits := PackedStringArray()
				for trait_id: int in CharacterData.SKILL_TRAITS[key]:
					traits.append(CharacterAttributes.ATTRIBUTE_NAMES[trait_id].to_lower())
				var row := skill_rows[key]
				row.text = "%s · %d\n%s" % [SKILL_NAMES[key], level, ", ".join(traits)]
				var hint_text := "Опыт %d/%d" % [hero.skill_progress(key), level + 1]
				if row.tooltip_text != hint_text:
					row.tooltip_text = hint_text
			lines.clear()
			for i in CharacterAttributes.ATTRIBUTE_COUNT:
				lines.append("%s · %d" % [CharacterAttributes.ATTRIBUTE_NAMES[i], roundi(hero.attributes.get_value(i))])
			attribute_text.text = "\n".join(lines)
		Page.BAG:
			_inventory(hero)
		Page.GEAR:
			_show_model()
			if is_instance_valid(preview):
				preview.set_flint(items.system.equipped_id(hero.id) > 0)
			hand.texture = _image("chopper") if items.system.equipped_id(hero.id) > 0 else null
		Page.CRAFT:
			hud.guide_context = _craft_hint(hero)
		Page.BUILD:
			var count := int(hero.inventory.get_amount(BUNDLE))
			material_status.text = tr("guide.build_count").format({
				"count": count, "total": Construction.BUNDLES_REQUIRED,
			})
			hud.guide_context = "guide.build_popup"
	_refresh_highlight()


func _refresh_highlight() -> void:
	_highlight.hide()
	if not hud._guide_panel.visible or hud.guide_context.is_empty() or hud._guide_label.text != tr(hud.guide_context):
		return
	var target: Control
	match hud.guide_context:
		"guide.optional_tool": target = items._manual_branches
		"guide.use_tool": target = items._chopper_branches
		"guide.equip_tool": target = buttons[Page.GEAR]
		"guide.build_popup": target = place_button
		"guide.gather_stone": target = items._recipe
		"guide.branch_material": target = items._branch_info
	if target != null and target.is_visible_in_tree() and target.size.x > 0:
		if _highlight.get_parent() != target:
			_highlight.reparent(target, false)
			_highlight.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_highlight.show()


func _craft_hint(hero: CharacterData) -> String:
	if tool_page.visible:
		if items._items.item_count > 0 and items.system.equipped_id(hero.id) <= 0:
			return "guide.equip_tool"
		if not hero.inventory.has_amount(R.STONE, ActionQueueSystem.CHOPPER_STONE):
			return "guide.gather_stone"
		return ""
	if not hero.inventory.has_amount(R.WOOD, 1.0):
		return "guide.branch_material"
	if hud.action_queue.get_usable_chopper_id(hero) > 0:
		return "guide.use_tool"
	if items._items.item_count > 0:
		return "guide.equip_tool"
	return "guide.optional_tool"

