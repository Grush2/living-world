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

const ConstructionView := preload("res://presentation/world/construction_view.gd")
var _construction_view: ConstructionView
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
	preload("res://assets/characters/survival/action2.png"),
	preload("res://assets/characters/survival/idle.png"),
	preload("res://assets/characters/survival/build.png"),
	preload("res://assets/characters/survival/stride_a.png"),
	preload("res://assets/characters/survival/stride_b.png")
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
	preload("res://assets/characters/survival/action2_mask.png"),
	preload("res://assets/characters/survival/idle_mask.png"),
	preload("res://assets/characters/survival/build_mask.png"),
	preload("res://assets/characters/survival/stride_a_mask.png"),
	preload("res://assets/characters/survival/stride_b_mask.png")
]
const PROPS := {
	ResourceData.ResourceType.WOOD: preload("res://assets/ui/hero/branches.svg"),
	ResourceData.ResourceType.STONE: preload("res://assets/ui/hero/stone.svg"),
	ResourceData.ResourceType.WILD_FOOD: preload("res://assets/ui/hero/food.svg"),
	InventoryData.BAKED_ROOTS: preload("res://assets/ui/hero/hot_berries.svg")
}
const HAND := [Vector2(103,112), Vector2(115,145), Vector2(112,177), Vector2(108,96), Vector2(110,63), Vector2(81,30)]
const SKIN := [Color.TRANSPARENT, Color("#cf865b"), Color("#ffcea1")]
const HAIR := [Color.TRANSPARENT, Color("#372733"), Color("#e69b53")]
var _facing: Dictionary[int, int] = {}
const SOURCE_WALK := [0, 4, 1, 2, 5, 3]
const SEQUENCES := {
	&"idle": [0], &"walk": [0, 1, 2, 3], &"gather": [6, 7, 8, 7],
	&"craft": [9, 10, 11, 10], &"eat": [3, 4, 5, 4], &"drink": [14, 15], &"rest": [16, 17],
	&"construction": [0,1,2,3,4,1], &"cut": [9,10,11,10],
}
const WORKPIECES := {
	&"chopper": ResourceData.ResourceType.STONE, &"bundle": ResourceData.ResourceType.WOOD,
	&"bundle_tool": ResourceData.ResourceType.WOOD, &"drill": ResourceData.ResourceType.WOOD,
	&"cook": ResourceData.ResourceType.WILD_FOOD, &"fire": ResourceData.ResourceType.WOOD,
}
const TOOL := preload("res://assets/ui/hero/chopper.svg")
const DOOR_TIME := 0.95
const KNEEL := [0, 1, 2, 2]
const SWING := [4, 4, 3, 0, 1, 0, 3]
const WALK_HAND := [Vector2(46,102), Vector2(60,106), Vector2(111,101), Vector2(65,107)]
var _door: Dictionary[int, float] = {}
var _wind_time := 0.0
var _world_layer: WorldRenderer

static func variant_for(actor: CharacterData) -> int:
	return 2 * int(actor.sex == CharacterData.Sex.FEMALE) + (hash(str(actor.id)) & 1)


static func draw_idle(canvas: CanvasItem, actor: CharacterData, rect: Rect2, direction: int, equipped := false, opacity := 1.0) -> void:
	var turn := posmod(direction, 8)
	var column := mini(turn, 8 - turn)
	var src := Rect2(160 * column, 192 * variant_for(actor), 160, 192)
	if turn > 4:
		rect.size.x = -absf(rect.size.x)
	draw_layers(canvas, 10, src, rect, hash(str(actor.id)), opacity)
	if equipped:
		var hand: Vector2 = [Vector2(50,110), Vector2(55,108), Vector2(80,110), Vector2(103,108), Vector2(110,110)][column]
		if turn > 4:
			hand = [Vector2(110,110), Vector2(103,108), Vector2(81,110), Vector2(55,108), Vector2(50,110)][column]
		draw_grip(canvas, rect, hand, opacity, 10, src, hash(str(actor.id)))


# Draw the held edge, then restore the fingers in the same source frame.
static func draw_grip(canvas: CanvasItem, rect: Rect2, hand: Vector2, opacity: float, sheet: int, src: Rect2, appearance: int) -> void:
	draw_tool(canvas, rect, hand, opacity)
	var patch := Rect2(hand - Vector2(5, 6), Vector2(10, 12))
	var offset := patch.position
	if rect.size.x < 0:
		offset.x = 160.0 - patch.end.x
	var ratio := rect.size.y / 192.0
	var dst := Rect2(rect.position + offset * ratio, patch.size * ratio * Vector2(signf(rect.size.x), 1))
	draw_layers(canvas, sheet, Rect2(src.position + patch.position, patch.size), dst, appearance, opacity)


static func draw_tool(canvas: CanvasItem, rect: Rect2, hand: Vector2, opacity: float) -> void:
	var side := rect.size.y * .102
	var flip := signf(rect.size.x)
	var center := rect.position + Vector2(hand.x if flip > 0 else 160 - hand.x, hand.y) * rect.size.y / 192.0
	canvas.draw_texture_rect(TOOL, Rect2(center - Vector2(side * (.31 if flip > 0 else .69),side * .68),
		Vector2(side * flip, side)), false, Color(1,1,1,opacity))


func set_construction_view(view: ConstructionView) -> void:
	_construction_view = view
	_world_layer = get_parent() as WorldRenderer
	if _world_layer != null:
		_world_layer.fire_depth_layer = self
	view.depth_layer = self
	view.queue_redraw()
	queue_redraw()


func _update_illustrations(seconds: float) -> void:
	for id: int in _door.keys():
		_door[id] -= seconds
		if _door[id] <= 0.0:
			_door.erase(id)
		queue_redraw()
	if _sprite_opacity <= 0.0:
		return
	for actor in _visible_actors:
		var id := actor.id
		var step := visual_segment(id)
		var work: StringName = &"walk" if step != Vector2.ZERO else action_queue.current_visual(id)
		if _work.get(id, &"") != work:
			_work[id] = work
			_elapsed[id] = 0.0
			queue_redraw()
		if work != &"idle" and seconds > 0.0:
			_elapsed[id] += seconds
			queue_redraw()


func _draw_illustration(actor: CharacterData) -> void:
	var id := actor.id
	var work: StringName = _work.get(id, &"idle")
	var height := human_visual.height()
	var phase: float = _elapsed.get(id, 0.0) * (0.5 if work == &"rest" else 3.0)
	var direction: int = _facing.get(id, 0)
	var mirrored: bool = _left.get(id, false)
	var foot := visual_position(actor)
	var opacity := _sprite_opacity
	if work == &"rest" and _elapsed.get(id, 0.0) < .57:
		work = &"kneel"
		phase = _elapsed.get(id, 0.0) * 6.8
	if _door.has(id):
		var entering := _inside_huts.has(id)
		var progress := 1.0 - _door[id] / DOOR_TIME
		var outside := (1.0 - progress) if entering else progress
		outside = smoothstep(0.0, 1.0, outside)
		foot.y += 19.0 * outside
		opacity *= smoothstep(0.0, 0.22, outside)
		work = &"kneel"
		phase = (1.0 - outside) * 3.99
		mirrored = entering
	elif work == &"walk":
		var distance: float = _strides.get(id, 0.0) - visual_segment(id).length() * (1.0 - _visual_fraction)
		phase = distance * SEQUENCES[&"walk"].size() / (height * 0.82)
	var equipped := action_queue != null and action_queue.item_system != null and action_queue.item_system.equipped_id(id) > 0
	var crafting := WORKPIECES.has(work)
	var sequence: Array = [3,4] if crafting else SEQUENCES.get(work, [0])
	if work == &"kneel":
		sequence = KNEEL
	elif work == &"rest" and action_queue != null:
		var job := action_queue._pending.get(id) as ActionQueueSystem.PendingQueue
		if job != null and job.seated_by.x >= 0:
			mirrored = job.seated_by.x < actor.get_cell().x
	elif work == &"cut":
		sequence = SWING
		phase *= 3.0
		var job := action_queue._pending.get(id) as ActionQueueSystem.PendingQueue
		if job != null and job.survival_cell.x >= 0:
			mirrored = job.survival_cell.x < actor.get_cell().x
	var frame: int = sequence[posmod(floori(phase), sequence.size())]
	var appearance := hash(str(id))
	var variant := variant_for(actor)
	var sheet := variant
	var source := Rect2((frame % 6) * 160, floori(frame / 6.0) * 192, 160, 192)
	if work == &"walk":
		# Additional stride sheets 12/13 were generated as running poses.
		# Keep both contact and passing poses on one character's walking sheet.
		sheet = 4 + variant
		source.position = Vector2(direction * 160, frame * 192)
		if direction in [0, 4]:
			mirrored = frame >= 2
	elif work == &"construction":
		sheet = 11
		source.position = Vector2(frame * 160, variant * 192)
	elif work in [&"eat", &"gather", &"kneel", &"cut"] or crafting:
		sheet = 8 + (variant & 1)
		frame = frame % 6
		source.position = Vector2(frame * 160, 192 * int(actor.sex == CharacterData.Sex.FEMALE))
	var size := source.size * height / 180.0
	var rect := Rect2(foot - Vector2(size.x * 0.5, height * 186.0 / 180.0), size)
	if work == &"idle":
		draw_idle(self, actor, rect, 8 - direction if mirrored else direction, equipped, opacity)
		return
	if mirrored:
		rect.size.x *= -1.0
	if work == &"walk":
		# Keep the resting portrait and ponytail fixed when alternating feet.
		var seam := 36.0 if direction in [0,4] else 40.0
		var head := Rect2(Vector2(direction * 160, variant * 192), Vector2(160, seam))
		var split := size.y * seam / 192.0
		draw_layers(self, 10, head, Rect2(rect.position, Vector2(-size.x if mirrored and direction not in [0,4] else size.x, split)), appearance, opacity)
		var lower := Rect2(source.position + Vector2.DOWN * seam, source.size - Vector2.DOWN * seam)
		draw_layers(self, sheet, lower, Rect2(rect.position + Vector2.DOWN * split, rect.size - Vector2.DOWN * split), appearance, opacity)
	else:
		draw_layers(self, sheet, source, rect, appearance, opacity)
	if work == &"walk" and equipped:
		var anchor: Vector2 = [Vector2(51,99), Vector2(51,102), Vector2(77,102), Vector2(105,101), Vector2(111,99)][direction]
		anchor = anchor.lerp(WALK_HAND[frame], sin(direction * PI * .25))
		if mirrored:
			anchor.x = 160.0 - anchor.x
			if direction in [1,2,3]:
				anchor = WALK_HAND[(frame + 2) % 4]
		draw_grip(self, rect, anchor, opacity, sheet, source, appearance)
	elif work == &"cut":
		draw_grip(self, rect, HAND[frame], opacity, sheet, source, appearance)
	elif work == &"eat" or (work == &"gather" and frame == 2):
		draw_prop(self, rect, frame, action_queue.current_resource(id), opacity)
	elif crafting:
		draw_prop(self, rect, frame, WORKPIECES[work], opacity, 0.17)
		if work == &"bundle_tool":
			var hand := prop_anchor(rect, frame)
			var extent := Vector2.ONE * height * 0.15
			draw_texture_rect(TOOL, Rect2(hand - extent * 0.85, extent), false, Color(1,1,1,opacity))


static func draw_layers(canvas: CanvasItem, sheet: int, source: Rect2, rect: Rect2, appearance: int, opacity: float) -> void:
	canvas.draw_texture_rect_region(SHEETS[sheet], rect, source, Color(1, 1, 1, opacity))
	var skin: Color = SKIN[(appearance >> 2) % 3]
	var hair: Color = HAIR[(appearance >> 6) % 3]
	if skin.a > 0.0:
		canvas.draw_texture_rect_region(MASKS[sheet], rect, source, Color(skin, opacity * 0.59))
	if hair.a > 0.0:
		source.position.x += SHEETS[sheet].get_width()
		canvas.draw_texture_rect_region(MASKS[sheet], rect, source, Color(hair, opacity * 0.72))


static func prop_anchor(rect: Rect2, frame: int) -> Vector2:
	var anchor: Vector2 = HAND[frame]
	if rect.size.x < 0:
		anchor.x = 160.0 - anchor.x
	return rect.position + anchor * rect.size.y / 192.0


static func draw_prop(canvas: CanvasItem, rect: Rect2, frame: int, kind: int, opacity: float, factor := 0.0) -> void:
	if not PROPS.has(kind):
		return
	var center := prop_anchor(rect, frame)
	var side := rect.size.y * (factor if factor > 0.0 else (0.18 if frame == 2 else 0.095))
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
		if illustrated and _previous_positions.has(character.id) and inside_huts.has(character.id) != _inside_huts.has(character.id):
			_door[character.id] = DOOR_TIME
		var before: Vector2 = _previous_positions.get(character.id, character.position)
		if before != character.position:
			var step := character.position - before
			_visual_segments[character.id] = step
			if illustrated:
				_strides[character.id] = fposmod(_strides.get(character.id, 0.0) + step.length(), human_visual.height() * 0.82)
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
	if nature != null and simulation_speed > 0.0:
		_wind_time += delta
		if get_screen_scale() >= .85:
			if floori(_wind_time * 15) != floori(nature.wind_time * 15):
				nature.wind_time = _wind_time
				queue_redraw()
		else:
			nature.wind_time = 0.0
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
		if (not _inside_huts.has(character.id) or (illustrated and _door.has(character.id))) and bounds.has_point(visual_position(character)):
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
	var sites: Array[Vector2i] = []
	if is_instance_valid(_construction_view):
		var margin := view.grow(52)
		for cell: Vector2i in _construction_view.construction.sites:
			if margin.has_point(GatherSystem.cell_center(cell)):
				sites.append(cell)
		if not sites.is_empty():
			# Jitter can move a bush in the same grid square in front of the doorway.
			# Keep the world stock intact; removing the shelter reveals it again.
			var occupied := _construction_view.construction.sites
			var kept := 0
			for position_on_map: Vector2 in trees:
				if not occupied.has(Vector2i((position_on_map / WorldRenderer.TILE_SIZE).floor())):
					trees[kept] = position_on_map
					kept += 1
			trees.resize(kept)
		if is_instance_valid(_world_layer):
			var hearths := _construction_view.construction.hearths
			for cell: Vector2i in _world_layer._campfires:
				if margin.has_point(GatherSystem.cell_center(cell)):
					sites.append(cell)
			for cell: Vector2i in hearths:
				if not _world_layer._campfires.has(cell) and margin.has_point(GatherSystem.cell_center(cell)):
					sites.append(cell)
		sites.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return _site_depth(a) < _site_depth(b))
	visible_tree_count = trees.size()
	var shadows_start: int = Time.get_ticks_usec() if nature.profile_enabled else 0
	nature.draw_shadows(self, trees)
	_draw_foot_shadows(characters)
	var sprites_start: int = Time.get_ticks_usec() if nature.profile_enabled else 0
	characters.sort_custom(func(a: CharacterData, b: CharacterData) -> bool:
		return a.id < b.id if _actor_depth(a) == _actor_depth(b) else _actor_depth(a) < _actor_depth(b))
	var tree_index := 0
	var site_index := 0
	# Основание шалаша закрывает человека на его клетке. Костёр на
	# общей клетке уходит за ноги, пока персонаж не сдвинется севернее.
	for i in characters.size() + 1:
		var limit := _actor_depth(characters[i]) if i < characters.size() else INF
		while site_index < sites.size() and _site_depth(sites[site_index]) <= limit:
			var site := sites[site_index]
			var depth := _site_depth(site)
			while tree_index < trees.size() and trees[tree_index].y <= depth:
				nature.draw_tree(self, trees[tree_index])
				tree_index += 1
			_draw_site_or_fire(site)
			site_index += 1
		while tree_index < trees.size() and trees[tree_index].y <= limit:
			nature.draw_tree(self, trees[tree_index])
			tree_index += 1
		if i < characters.size():
			_draw_character(characters[i], radius, outline_width)
	if nature.profile_enabled:
		nature.profile["select_total_ms"] = (shadows_start - selection_start) / 1000.0
		nature.profile["shadow_submit_ms"] = (sprites_start - shadows_start) / 1000.0
		nature.profile["sprite_submit_ms"] = (Time.get_ticks_usec() - sprites_start) / 1000.0


func _actor_depth(actor: CharacterData) -> float:
	var depth := visual_position(actor).y
	if illustrated and _door.has(actor.id):
		var outside := _door[actor.id] / DOOR_TIME
		if not _inside_huts.has(actor.id):
			outside = 1.0 - outside
		return depth + outside * 19.0
	return depth


func _site_depth(cell: Vector2i) -> float:
	var ground := GatherSystem.cell_center(cell).y
	var site := _construction_view.construction.sites.get(cell) as ConstructionView.ConstructionSystem.Site
	return ground + 12.0 if site != null and site.is_complete() else ground


func _draw_site_or_fire(cell: Vector2i) -> void:
	var buildings := _construction_view.construction
	if buildings.sites.has(cell):
		var id := buildings.rest_user(cell)
		var occupancy := 0.0
		if _inside_huts.has(id):
			occupancy = 1.0 - smoothstep(0.0, DOOR_TIME * .4, _door.get(id, 0.0))
		_construction_view.draw_site(self, cell, occupancy)
		return
	var fire: WorldRenderer.FireView = _world_layer._campfires.get(cell)
	draw_set_transform(GatherSystem.cell_center(cell))
	if is_instance_valid(fire):
		fire.draw_body(self, buildings.hearths.has(cell))
	else:
		WorldRenderer.FireView.draw_hearth(self, true)
	draw_set_transform(Vector2.ZERO)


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
