extends AudioStreamPlayer

const Clock = preload("res://simulation/world_clock.gd")
const ROOT := "res://assets/audio/field/"
const FINISH := ["timber", "bundle", "leaves", "step", "sole", "knap", "pour", "leaves", "knap"]
const WORK := {
	&"construction": "timber", &"bundle": "bundle", &"bundle_tool": "bundle",
	&"chopper": "knap", &"gather": "leaves", &"cut": "timber", &"drill": "bundle",
	&"drink": "pour", &"eat": "leaves", &"fire": "bundle", &"cook": "leaves"
}
var enabled := true:
	set(value):
		enabled = value
		if not enabled:
			_silence()
var player: PlayerData
var cues: Dictionary[int, AudioStreamWAV] = {}
var beds: Array[AudioStreamPlayer] = []
var voices: Array[AudioStreamPlayer] = []
var lake_gain := 0.0
var levels := Vector4.ZERO
var _samples: Dictionary[String, AudioStreamWAV] = {}
var _positions: Dictionary[int, Vector2] = {}
var _steps: Dictionary[int, float] = {}
var _last: Dictionary[int, int] = {}
var _next_scan := 0.0
var _alternate := false
var _mix := RandomNumberGenerator.new()

static func synthesize(kind: int) -> AudioStreamWAV:
	# Baked offline. Preserve a distinct short envelope for each completion.
	var clip: AudioStreamWAV = load(ROOT + FINISH[kind] + ".wav").duplicate()
	var data := clip.data
	var size := data.size() - kind * 220
	data.resize(size)
	for i in 512:
		var j := size - 2 * (i + 1)
		data.encode_s16(j, roundi(data.decode_s16(j) * i / 512.0))
	clip.data = data
	return clip

var _notice: AudioStreamWAV

func play_level() -> void:
	if not enabled or DisplayServer.get_name() == "headless":
		return
	if _notice == null:
		_notice = AudioStreamWAV.new()
		_notice.mix_rate = 22050
		_notice.format = AudioStreamWAV.FORMAT_16_BITS
		var bytes := PackedByteArray()
		bytes.resize(33076)
		for i in 16538:
			var t := i / 22050.0
			var tone := sin(TAU * 659.0 * t) + 0.28 * sin(TAU * 1321.0 * t) * exp(-6*t)
			bytes.encode_s16(i*2, roundi(18000*tone*smoothstep(0,.026,t)*exp(-6*t)*smoothstep(0,.12,.75-t)))
		_notice.data = bytes
	for voice in voices:
		if not voice.playing:
			voice.pitch_scale = 1.0
			voice.volume_linear = .14
			voice.stream = _notice
			voice.play()
			return

func _ready() -> void:
	for name in ["canopy", "dusk", "brook", "embers", "lake"]:
		var bed := AudioStreamPlayer.new()
		var clip: AudioStreamWAV = load(ROOT + name + ".wav").duplicate()
		clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
		clip.loop_end = clip.data.size() >> 1
		bed.stream = clip
		bed.volume_db = -80
		add_child(bed)
		beds.append(bed)
	for i in 5:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		voices.append(voice)
	for name in FINISH + ["sand", "rock"]:
		_samples[name] = load(ROOT + name + ".wav")

func _silence() -> void:
	stop()
	for voice in voices:
		voice.stop()
	for bed in beds:
		bed.stop()
		bed.volume_db = -80
	_positions.clear()
	_steps.clear()
	_last.clear()
	_next_scan = 0.0
	lake_gain = 0.0
	levels = Vector4.ZERO

func play_action(actor_id: int, kind: int) -> void:
	if not enabled or player == null or actor_id != player.controlled_character_id:
		return
	if not cues.has(kind):
		cues[kind] = synthesize(kind)
	if DisplayServer.get_name() != "headless":
		stream = cues[kind]
		volume_db = -28
		play()

static func attenuation(distance: float, radius: float) -> float:
	return 1.0 - smoothstep(0.0, radius, distance)

static func surroundings(world: WorldData, fires: Dictionary, origin: Vector2i, hour: float, fresh: Array[float] = []) -> Vector4:
	var lake := 0.0
	var trees := 0.0
	var water := 0.0
	var fire := 0.0
	for dy in range(-7, 8):
		for dx in range(-7, 8):
			var cell := origin + Vector2i(dx, dy)
			if not world.is_inside(cell.x, cell.y):
				continue
			var distance := origin.distance_to(cell)
			if world.is_water(cell.x, cell.y):
				if world.get_water_type(cell) == WorldData.WaterType.SALT:
					water = maxf(water, attenuation(distance, 7.0))
				else:
					lake = maxf(lake, attenuation(distance, 7.0))
			elif ResourceGenerator.has_tree(world, cell):
				trees += attenuation(distance, 7.0)
			if fires.has(cell):
				fire = maxf(fire, attenuation(distance, 6.0) * clampf(fires[cell] / 900.0, .15, 1))
	if not fresh.is_empty():
		fresh[0] = lake * .16
	var daylight := smoothstep(5, 7, hour) * (1 - smoothstep(18, 22, hour))
	var forest := .038 + minf(.14, .023 * trees)
	return Vector4(forest * daylight, forest * (1-daylight), .23 * water, .42 * fire)

func listen(delta: float, world: WorldData, queue: ActionQueueSystem, runner: SimulationRunner,
		hero: CharacterData, visible: Array[CharacterData]) -> void:
	if not enabled or hero == null or runner.is_paused() or DisplayServer.get_name() == "headless":
		if not beds.is_empty() and (beds[0].playing or playing):
			_silence()
		return
	_next_scan -= delta
	if _next_scan <= 0:
		_next_scan = .19
		var fresh: Array[float] = [0.0]
		levels = surroundings(world, queue.survival.fires, hero.get_cell(), Clock.hour(runner.get_current_tick()), fresh)
		lake_gain = fresh[0]
	for i in beds.size():
		var bed := beds[i]
		if not bed.playing:
			bed.play()
		bed.volume_linear = maxf(.0001, lerpf(bed.volume_linear, lake_gain if i == 4 else levels[i], 1-exp(-delta*4)))
	var tick := runner.get_current_tick()
	_actor(world, hero, queue, tick, 1.0)
	var nearby := 0
	for actor in visible:
		if actor == hero:
			continue
		var distance := hero.position.distance_to(actor.position) / MovementSystem.TILE_SIZE
		if distance < 5:
			_actor(world, actor, queue, tick, .32 * attenuation(distance, 5))
			nearby += 1
			if nearby >= 6:
				break
	if _positions.size() > 64:
		_positions.clear()
		_last.clear()
		_steps.clear()

static func footstep(terrain: int, alternate: bool) -> String:
	if terrain == WorldData.Terrain.COAST:
		return "sand"
	if terrain >= WorldData.Terrain.HILLS:
		return "rock"
	return "step" if alternate else "sole"


func _actor(world: WorldData, actor: CharacterData, queue: ActionQueueSystem, tick: int, gain: float) -> void:
	var id := actor.id
	var moved := actor.position.distance_to(_positions.get(id, actor.position))
	_positions[id] = actor.position
	var cue := ""
	if moved > 0:
		var stride := MovementSystem.TILE_SIZE * .46
		_steps[id] = _steps.get(id, 0.0) + moved
		if _steps[id] >= stride:
			_steps[id] = fmod(_steps[id], stride)
			_alternate = not _alternate
			var cell := actor.get_cell()
			cue = footstep(world.get_terrain(cell.x, cell.y), _alternate)
	elif tick - _last.get(id, -100) >= 8:
		cue = WORK.get(queue.current_visual(id), "")
	if cue.is_empty():
		return
	_last[id] = tick
	for voice in voices:
		if not voice.playing:
			voice.stream = _samples[cue]
			voice.pitch_scale = _mix.randf_range(.92, 1.06)
			voice.volume_linear = gain * (.025 if moved > 0 else .077)
			voice.play()
			break
