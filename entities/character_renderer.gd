class_name CharacterRenderer
extends Node2D

const NatureSprites = preload("res://presentation/world/nature_sprites.gd")
const HumanVisual = preload("res://presentation/characters/human_visual.gd")
const PreviewViewport = preload("res://presentation/characters/early_character_preview.gd")
const PreviewColors = preload("res://presentation/characters/early_character_colors.gd")
const MARKER_RADIUS: float = 10.0
const MIN_SCREEN_RADIUS: float = 3.5
const MIN_SELECTION_RADIUS: float = 7.0
const MALE_COLOR: Color = Color("#82c7ff")
const FEMALE_COLOR: Color = Color("#efa8d8")
const OUTLINE_COLOR: Color = Color("#20252b")
const PLAYER_COLOR: Color = Color("#ffd54f")
const HERO_SELECTION: Color = Color("#e5c365")
const NPC_SELECTION: Color = Color("#eeeeea")

var nature: NatureSprites
var early_preview: PreviewViewport
var early_appearances: Array[PreviewViewport] = []
var _early_colors := PreviewColors.new()
var show_early_preview: bool = false
var illustrated: bool = false
var _strides: Dictionary[int, float] = {}
var _left: Dictionary[int, bool] = {}
var _work: Dictionary[int, StringName] = {}
var _elapsed: Dictionary[int, float] = {}
const SHEETS := [
	preload("res://assets/characters/first_night/man.png"),
	preload("res://assets/characters/first_night/man2.png"),
	preload("res://assets/characters/first_night/woman.png"),
	preload("res://assets/characters/first_night/woman2.png"),
	preload("res://assets/characters/survival/walk_m.png"),
	preload("res://assets/characters/survival/walk_m2.png"),
	preload("res://assets/characters/survival/walk_f.png"),
	preload("res://assets/characters/survival/walk_f2.png"),
	preload("res://assets/characters/survival/action.png"),
	preload("res://assets/characters/survival/action2.png")
]
const MASKS := [
	preload("res://assets/characters/survival/man_mask.png"),
	preload("res://assets/characters/survival/man2_mask.png"),
	preload("res://assets/characters/survival/woman_mask.png"),
	preload("res://assets/characters/survival/woman2_mask.png"),
	preload("res://assets/characters/survival/walk_m_mask.png"),
	preload("res://assets/characters/survival/walk_m2_mask.png"),
	preload("res://assets/characters/survival/walk_f_mask.png"),
	preload("res://assets/characters/survival/walk_f2_mask.png"),
	preload("res://assets/characters/survival/action_mask.png"),
	preload("res://assets/characters/survival/action2_mask.png")
]
const PROPS := {
	ResourceData.ResourceType.WOOD: preload("res://assets/ui/hero/branches.svg"),
	ResourceData.ResourceType.STONE: preload("res://assets/ui/hero/stone.svg"),
	ResourceData.ResourceType.WILD_FOOD: preload("res://assets/ui/hero/food.svg"),
	InventoryData.BAKED_ROOTS: preload("res://assets/ui/hero/baked_roots.svg")
}
const HAND := [Vector2(103,112), Vector2(115,145), Vector2(112,177), Vector2(108,96), Vector2(110,63), Vector2(81,30)]
const SKIN := [Color.TRANSPARENT, Color("#cf865b"), Color("#ffcea1")]
const HAIR := [Color.TRANSPARENT, Color("#372733"), Color("#e69b53")]
var _facing: Dictionary[int, int] = {}
const SEQUENCES := {
	&"idle": [0], &"walk": [0, 1, 2, 3], &"gather": [6, 7, 8, 7],
	&"craft": [9, 10, 11, 10], &"eat": [3, 4, 5, 4], &"drink": [14, 15], &"rest": [16, 17]
}

func _update_illustrations(seconds: float) -> void:
	for actor in _visible_actors:
		var id := actor.id
		var step := visual_segment(id)
		var work: StringName = &"walk" if step != Vector2.ZERO else action_queue.current_work(id)
		if _work.get(id, &"") != work:
			_work[id] = work
			_elapsed[id] = 0.0
			queue_redraw()
		if seconds > 0.0 and work != &"idle":
			_elapsed[id] += seconds
			queue_redraw()


func _draw_illustration(actor: CharacterData) -> void:
	var id := actor.id
	var work: StringName = _work.get(id, &"idle")
	var sequence: Array = SEQUENCES[work]
	var height := human_visual.height() * 1.4
	var phase: float = _elapsed.get(id, 0.0) * (0.5 if work == &"rest" else 3.0)
	if work == &"walk":
		var distance: float = _strides.get(id, 0.0) - visual_segment(id).length() * (1.0 - _visual_fraction)
		phase = distance * sequence.size() / (height * 0.82)
	var frame: int = sequence[posmod(floori(phase), sequence.size())]
	var appearance := hash(str(id))
	var variant := 2 * int(actor.sex == CharacterData.Sex.FEMALE) + (appearance & 1)
	var sheet := variant
	var source := Rect2((frame % 6) * 160, floori(frame / 6.0) * 192, 160, 192)
	if work == &"walk":
		sheet = 4 + variant
		source.position = Vector2(_facing.get(id, 2) * 160, frame * 192)
	elif work == &"eat" or work == &"gather":
		sheet = 8 + (variant & 1)
		frame = frame % 6
		source.position = Vector2(frame * 160, 192 * int(actor.sex == CharacterData.Sex.FEMALE))
	var size := source.size * height / 180.0
	var rect := Rect2(visual_position(actor) - Vector2(size.x * 0.5, height * 186.0 / 180.0), size)
	if _left.get(id, false):
		rect.size.x *= -1.0
	draw_layers(self, sheet, source, rect, appearance, _sprite_opacity)
	if work == &"eat" or (work == &"gather" and frame == 2):
		draw_prop(self, rect, frame, action_queue.current_resource(id), _sprite_opacity)


static func draw_layers(canvas: CanvasItem, sheet: int, source: Rect2, rect: Rect2, appearance: int, opacity: float) -> void:
	canvas.draw_texture_rect_region(SHEETS[sheet], rect, source, Color(1, 1, 1, opacity))
	var skin: Color = SKIN[(appearance >> 2) % 3]
	var hair: Color = HAIR[(appearance >> 6) % 3]
	if skin.a > 0.0:
		canvas.draw_texture_rect_region(MASKS[sheet], rect, source, Color(skin, opacity * 0.59))
	if hair.a > 0.0:
		source.position.x += SHEETS[sheet].get_width()
		canvas.draw_texture_rect_region(MASKS[sheet], rect, source, Color(hair, opacity * 0.72))


static func draw_prop(canvas: CanvasItem, rect: Rect2, frame: int, kind: int, opacity: float) -> void:
	if not PROPS.has(kind):
		return
	var anchor: Vector2 = HAND[frame]
	if rect.size.x < 0:
		anchor.x = 160.0 - anchor.x
	var center := rect.position + anchor * rect.size.y / 192.0
	var side := rect.size.y * (0.18 if frame == 2 else 0.095)
	canvas.draw_texture_rect(PROPS[kind], Rect2(center - Vector2.ONE * side * 0.5, Vector2.ONE * side), false, Color(1, 1, 1, opacity))


static func facing_column(step: Vector2) -> int:
	return roundi(atan2(absf(step.x), step.y) / (PI * 0.25))

var use_playtest_mouse_controls: bool = false
var _visible_actors: Array[CharacterData] = []
var _actor_previews: Dictionary[int, PreviewViewport] = {}
var _available_previews: Array[PreviewViewport] = []
var human_visual: HumanVisual
var compact_rings: bool = false
var ground_selection: bool = false
var registry: CharacterRegistry
var action_queue: ActionQueueSystem
var visible_tree_count: int = 0
var visible_character_count: int = 0
var visible_sprite_count: int = 0
var _selected_id: int = -1
var _player_character_id: int = -1
var _sprite_opacity: float = 0.0
var _previous_positions: Dictionary[int, Vector2] = {}
var _visual_segments: Dictionary[int, Vector2] = {}
var _visual_fraction: float = 1.0
var _inside_huts: Dictionary[int, bool] = {}


func sample_simulation_positions() -> void:
	var had_motion := not _visual_segments.is_empty()
	_visual_segments.clear()
	var inside_huts: Dictionary[int, bool] = {}
	for character in registry.get_living_characters():
		if action_queue != null and action_queue.is_inside_hut(character.id):
			inside_huts[character.id] = true
		var before: Vector2 = _previous_positions.get(character.id, character.position)
		if before != character.position:
			var step := character.position - before
			_visual_segments[character.id] = step
			if illustrated:
				_strides[character.id] = fposmod(_strides.get(character.id, 0.0) + step.length(), human_visual.height() * 1.4 * 0.82)
				_facing[character.id] = facing_column(step)
				if absf(step.x) > 0.001:
					_left[character.id] = step.x < 0.0
		_previous_positions[character.id] = character.position
	if had_motion or not _visual_segments.is_empty() or inside_huts != _inside_huts:
		queue_redraw()
	_inside_huts = inside_huts


func set_visual_fraction(fraction: float) -> void:
	if fraction != _visual_fraction and not _visual_segments.is_empty():
		queue_redraw()
	_visual_fraction = fraction


func visual_segment(character_id: int) -> Vector2:
	return _visual_segments.get(character_id, Vector2.ZERO)


func visual_position(character: CharacterData) -> Vector2:
	return character.position - visual_segment(character.id) * (1.0 - _visual_fraction)


func update_early_actors(movement: MovementSystem, simulation_speed: float, delta: float) -> void:
	if illustrated and action_queue != null:
		_update_illustrations(simulation_speed * delta)
	if not is_instance_valid(early_preview):
		return
	var active: Dictionary[int, bool] = {}
	if show_early_preview and _sprite_opacity > 0.0:
		for character in _visible_actors:
			if character.is_alive and not _inside_huts.has(character.id):
				active[character.id] = true
	for id in _actor_previews.keys():
		if not active.has(id):
			var released: PreviewViewport = _actor_previews[id]
			released.update_locomotion(false, false, Vector2.ZERO, 0.0)
			released.render_target_update_mode = SubViewport.UPDATE_DISABLED
			_available_previews.append(released)
			_actor_previews.erase(id)
			queue_redraw()
	for character in _visible_actors:
		if not active.has(character.id):
			continue
		var preview: PreviewViewport = _actor_previews.get(character.id)
		if preview == null:
			var source := early_preview
			if not early_appearances.is_empty():
				source = early_appearances[posmod(character.id, early_appearances.size())]
			for index in range(_available_previews.size()):
				if _available_previews[index].appearance_id == source.appearance_id:
					preview = _available_previews[index]
					_available_previews.remove_at(index)
					break
			if preview == null:
				preview = source.create_instance() as PreviewViewport
				add_child(preview)
				preview.refresh_ground_anchor()
			if not early_appearances.is_empty():
				_early_colors.apply(preview._model, character.id)
			preview.reset_locomotion(character.id)
			_actor_previews[character.id] = preview
			queue_redraw()
		var direction := visual_segment(character.id)
		var moving := not direction.is_zero_approx()
		var walk_rate := 1.0
		if moving:
			walk_rate = preview.walk_playback_ratio(movement.get_movement_speed(character), human_visual.height() * 1.4)
		preview.update_locomotion(true, moving, direction, simulation_speed, delta, walk_rate)


func set_human_visual(visual: HumanVisual) -> void:
	human_visual = visual
	_enable_world_rendering()


func set_nature(sprites: NatureSprites) -> void:
	nature = sprites
	_enable_world_rendering()


func _enable_world_rendering() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_notify_transform(true)
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and (nature != null or human_visual != null):
		queue_redraw()


func setup(new_registry: CharacterRegistry) -> void:
	registry = new_registry
	queue_redraw()


func set_player_character(character_id: int) -> void:
	_player_character_id = character_id
	queue_redraw()


func set_selected_character(character_id: int) -> void:
	_selected_id = character_id
	queue_redraw()


func get_screen_scale() -> float:
	return maxf(get_global_transform_with_canvas().x.length(), 0.001)


func get_marker_radius() -> float:
	return maxf(MARKER_RADIUS, MIN_SCREEN_RADIUS / get_screen_scale())


func get_selection_radius() -> float:
	return maxf(get_marker_radius(), MIN_SELECTION_RADIUS / get_screen_scale())


func _draw() -> void:
	if registry == null:
		return
	var radius: float = get_marker_radius()
	var outline_width: float = radius * 0.18
	var view: Rect2 = get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()
	_sprite_opacity = human_visual.opacity(get_screen_scale()) if human_visual != null else 0.0
	var footprint := Rect2(-Vector2.ONE * radius * 1.5, Vector2.ONE * radius * 3.0)
	if _sprite_opacity > 0.0:
		footprint = footprint.merge(human_visual.sprite_rect(Vector2.ZERO))
	var bounds := Rect2(view.position - footprint.end, view.size + footprint.size)
	var visible: Array[CharacterData] = []
	for character: CharacterData in registry.get_living_characters():
		if not _inside_huts.has(character.id) and bounds.has_point(visual_position(character)):
			visible.append(character)
	visible_character_count = visible.size()
	_visible_actors = visible
	visible_sprite_count = visible.size() if _sprite_opacity > 0.0 else 0

	if nature != null:
		_draw_depth_sorted(visible, radius, outline_width, view)
	else:
		_draw_foot_shadows(visible)
		var player: CharacterData = null
		for character: CharacterData in visible:
			if character.id == _player_character_id:
				player = character
			else:
				_draw_character(character, radius, outline_width)
		if player != null:
			_draw_character(player, radius, outline_width)

	if ground_selection:
		return
	var selected: CharacterData = registry.get_character(_selected_id)
	if selected != null and selected.is_alive and not _inside_huts.has(selected.id):
		var ring: float = radius * 1.9
		if _sprite_opacity > 0.0:
			ring = lerpf(ring, human_visual.height() * 0.26, _sprite_opacity)
		_draw_ring(visual_position(selected), ring, Color.WHITE, outline_width)


func _draw_depth_sorted(characters: Array[CharacterData], radius: float, outline_width: float, view: Rect2) -> void:
	var selection_start: int = Time.get_ticks_usec() if nature.profile_enabled else 0
	nature.clear_actor_positions()
	if nature.reveal_actors and _sprite_opacity > 0.0:
		for actor in characters:
			nature.mark_actor(visual_position(actor), human_visual.height() if human_visual != null else 32.0)
	var trees: Array[Vector2] = nature.visible_trees(view, get_screen_scale())
	visible_tree_count = trees.size()
	var shadows_start: int = Time.get_ticks_usec() if nature.profile_enabled else 0
	nature.draw_shadows(self, trees)
	_draw_foot_shadows(characters)
	var sprites_start: int = Time.get_ticks_usec() if nature.profile_enabled else 0
	characters.sort_custom(func(a: CharacterData, b: CharacterData) -> bool:
		return a.id < b.id if visual_position(a).y == visual_position(b).y else visual_position(a).y < visual_position(b).y)
	var tree_index: int = 0
	for character: CharacterData in characters:
		while tree_index < trees.size() and trees[tree_index].y <= visual_position(character).y:
			nature.draw_tree(self, trees[tree_index])
			tree_index += 1
		_draw_character(character, radius, outline_width)
	while tree_index < trees.size():
		nature.draw_tree(self, trees[tree_index])
		tree_index += 1
	if nature.profile_enabled:
		nature.profile["select_total_ms"] = (shadows_start - selection_start) / 1000.0
		nature.profile["shadow_submit_ms"] = (sprites_start - shadows_start) / 1000.0
		nature.profile["sprite_submit_ms"] = (Time.get_ticks_usec() - sprites_start) / 1000.0


func _draw_character(character: CharacterData, radius: float, outline_width: float) -> void:
	var selection_color := Color.TRANSPARENT
	if ground_selection:
		if character.id == _player_character_id:
			selection_color = HERO_SELECTION
		elif character.id == _selected_id:
			selection_color = NPC_SELECTION
	if not ground_selection and _sprite_opacity > 0.0:
		if character.id == _player_character_id:
			_draw_ring(visual_position(character), human_visual.height() * 0.20, Color(PLAYER_COLOR, _sprite_opacity), outline_width, 24)
		human_visual.draw_body(self, visual_position(character), _sprite_opacity)
	if _sprite_opacity < 1.0:
		_draw_character_marker(character, radius, outline_width, selection_color)
	if ground_selection and _sprite_opacity > 0.0:
		if selection_color.a > 0.0:
			human_visual.draw_selection(self, visual_position(character), Color(selection_color, _sprite_opacity * 0.9))
		var preview: PreviewViewport = _actor_previews.get(character.id)
		if illustrated:
			_draw_illustration(character)
		elif show_early_preview and is_instance_valid(preview):
			var height: float = human_visual.height() * 1.4
			var bounds := preview.map_bounds(visual_position(character), height)
			draw_texture_rect(preview.get_texture(), bounds, false, Color(1, 1, 1, _sprite_opacity))
		else:
			human_visual.draw_body(self, visual_position(character), _sprite_opacity)


func _draw_character_marker(character: CharacterData, radius: float, outline_width: float, selection_color: Color) -> void:
	var marker_opacity: float = 1.0 - _sprite_opacity
	var marker_color: Color = FEMALE_COLOR if character.sex == CharacterData.Sex.FEMALE else MALE_COLOR
	if selection_color.a > 0.0:
		marker_color = selection_color
	if human_visual != null:
		human_visual.draw_marker(self, visual_position(character), radius + outline_width, Color(OUTLINE_COLOR, marker_opacity))
		human_visual.draw_marker(self, visual_position(character), radius, Color(marker_color, marker_opacity))
	else:
		draw_circle(visual_position(character), radius + outline_width, OUTLINE_COLOR)
		draw_circle(visual_position(character), radius, marker_color)
	if not ground_selection and character.id == _player_character_id:
		_draw_ring(visual_position(character), radius * 1.45, Color(PLAYER_COLOR, marker_opacity), outline_width * 1.8)


func _draw_ring(foot: Vector2, radius: float, color: Color, width: float, segments: int = 32) -> void:
	if compact_rings:
		radius *= 0.8
		width *= 0.5
		draw_arc(foot, radius, 0.0, TAU, segments, Color(0.08, 0.07, 0.06, color.a * 0.45), width * 1.8, true)
		color.a *= 0.25
	draw_arc(foot, radius, 0.0, TAU, segments, color, width, true)


func _draw_foot_shadows(characters: Array[CharacterData]) -> void:
	if _sprite_opacity <= 0.0:
		return
	for character: CharacterData in characters:
		human_visual.draw_shadow(self, visual_position(character), _sprite_opacity)


func find_character_at(local_position: Vector2) -> CharacterData:
	if registry == null:
		return null
	var best_character: CharacterData = null
	var body_character: CharacterData = null
	var select_body: bool = human_visual != null and human_visual.opacity(get_screen_scale()) >= 0.5
	var best_distance: float = get_selection_radius()
	for character: CharacterData in registry.get_living_characters():
		if _inside_huts.has(character.id):
			continue
		var distance: float = visual_position(character).distance_to(local_position)
		if distance <= best_distance:
			best_distance = distance
			best_character = character
		elif select_body and human_visual.sprite_rect(visual_position(character)).has_point(local_position):
			if body_character == null or visual_position(character).y > visual_position(body_character).y or (
				visual_position(character).y == visual_position(body_character).y and character.id > body_character.id
			):
				body_character = character
	return best_character if best_character != null else body_character
