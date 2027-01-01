extends SceneTree

const Foley := preload("res://presentation/world/survival_sounds.gd")
var failures := 0

class ContactSheet extends CharacterRenderer:
	func _draw() -> void:
		human_visual = HumanVisual.new()
		_sprite_opacity = 1.0
		var actor := CharacterData.new(1)
		actor.sex = CharacterData.Sex.FEMALE
		while variant_for(actor) != 2:
			actor = CharacterData.new(actor.id + 1)
			actor.sex = CharacterData.Sex.FEMALE
		var game := GatherSystemTest.Fixture.new()
		action_queue = game.actions
		action_queue.item_system._equipped[actor.id] = 1
		var h := human_visual.height()
		draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * (175.0 / h))
		for row in 3:
			_facing[actor.id] = 0 if row == 0 else 2
			_left[actor.id] = row == 2
			for i in 5:
				actor.position = Vector2(117 + 240 * i, 222 + 234 * row) * h / 198
				_work[actor.id] = &"idle" if i == 0 else &"walk"
				_strides[actor.id] = (i - .8) * h * .82 / 4.0
				_draw_illustration(actor)


func _initialize() -> void:
	_run.call_deferred()


func _check(value: bool, label: String) -> void:
	if not value:
		failures += 1
		push_error(label)
	else:
		print("OK ", label)


func _run() -> void:
	var world := WorldData.new(128, 128, 42)
	world.terrain.fill(WorldData.Terrain.PLAINS)
	for x in 128:
		world.terrain[x] = WorldData.Terrain.DEEP_WATER
	world.terrain[world.get_index(0, 98)] = WorldData.Terrain.SHALLOW_WATER
	WaterMap.classify(world)
	var lake: Array[float] = [0.0]
	var levels := Foley.surroundings(world, {}, Vector2i(1,98), 10, lake)
	_check(lake[0] > 0 and levels.z == 0, "У маленького краевого озера нет прибоя")
	levels = Foley.surroundings(world, {}, Vector2i(50,1), 10, lake)
	_check(lake[0] == 0 and levels.z > 0, "У моря нет озёрного звука")
	var surfaces := {}
	for terrain in [WorldData.Terrain.PLAINS, WorldData.Terrain.COAST, WorldData.Terrain.MOUNTAINS]:
		var cue := Foley.footstep(terrain, false)
		var clip: AudioStreamWAV = load(Foley.ROOT + cue + ".wav")
		surfaces[hash(clip.data)] = true
	_check(surfaces.size() == 3, "Три разных звука шага")
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() != "headless" and not args.is_empty():
		root.add_child(ContactSheet.new())
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(args[0].path_join("walk.png")) == OK, "Снимок ходьбы")
	print("FIELD failures ", failures)
	quit(int(failures > 0))
