extends Node2D

const Foley = preload("res://presentation/world/survival_sounds.gd")
const TITLES := {&"craft": "Ремесло", &"construction": "Строительство", &"woodcutting": "Рубка", &"gathering": "Сбор"}
var view: CharacterRenderer
var listener: PlayerData
var sounds: Foley
var active: Dictionary[int, Label] = {}

func setup(renderer: CharacterRenderer, roster: CharacterRegistry, player: PlayerData,
		audio: Foley) -> void:
	view = renderer
	listener = player
	sounds = audio
	for actor in roster.get_living_characters():
		actor.skill_raised.connect(_raised)
	set_process(false)

func _raised(actor: CharacterData, skill: StringName, level: int) -> void:
	if actor.id == listener.controlled_character_id:
		sounds.play_level()
	if not get_viewport_rect().has_point(get_global_transform_with_canvas() * actor.position):
		return
	if active.has(actor.id):
		active[actor.id].queue_free()
	var label := Label.new()
	label.text = "%s ↑ %d" % [TITLES.get(skill, "Навык"), level]
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", Color("#ffe4a3"))
	label.add_theme_constant_override("outline_size", 5)
	label.z_index = 5
	label.set_meta("actor", actor)
	add_child(label)
	active[actor.id] = label
	_process(0)
	set_process(true)

func _process(delta: float) -> void:
	var scale_factor := maxf(get_global_transform_with_canvas().get_scale().x, .1)
	for id: int in active.keys():
		var label := active[id]
		var actor: CharacterData = label.get_meta("actor")
		var age := float(label.get_meta("age", 0.0)) + delta
		if age >= 1.85:
			label.queue_free()
			active.erase(id)
			continue
		label.set_meta("age", age)
		label.scale = Vector2.ONE / scale_factor
		label.position = view.visual_position(actor) - Vector2(0, 49) - Vector2(label.size.x / 2, 22 + age*14) / scale_factor
		label.modulate.a = 1.0 - smoothstep(1.25, 1.85, age)
	set_process(not active.is_empty())
