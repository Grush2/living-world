extends AudioStreamPlayer

# Short, non-musical Foley cues. Generate once per action and reuse.
const Action = preload("res://simulation/commands/survival_command.gd")
const RATE := 22050
var enabled := true
var player: PlayerData
var cues: Dictionary[int, AudioStreamWAV] = {}

func play_action(actor_id: int, kind: int) -> void:
	if not enabled or player == null or actor_id != player.controlled_character_id:
		return
	if not cues.has(kind):
		cues[kind] = synthesize(kind)
	if DisplayServer.get_name() == "headless":
		return
	stream = cues[kind]
	volume_db = -13
	play()

func _exit_tree() -> void:
	stop()
	stream = null
	cues.clear()

static func synthesize(kind: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42017 + kind
	var duration: float = [0.35, 0.43, 0.72, 0.33, 0.44, 0.62, 0.22][kind]
	var bytes := PackedByteArray()
	bytes.resize(2 * roundi(duration * RATE))
	var low := 0.0
	var mid := 0.0
	var impact := 0.0
	for i in roundi(duration * RATE):
		var t := float(i) / RATE
		var noise := rng.randf_range(-1.0, 1.0)
		low += 0.055 * (noise - low)
		mid += 0.34 * (noise - mid)
		var sound := 0.0
		match kind:
			Action.CUT, Action.LOG, Action.FEED:
				var hz := 145.0 if kind == Action.LOG else 265.0
				var offset := t - 0.092
				sound = (0.28 * sin(t * TAU * hz) + mid) * exp(-24.0 * t)
				if offset > 0.0:
					sound += (0.21 * sin(offset * TAU * hz * 0.69) + low) * exp(-28.0 * offset)
			Action.LIGHT, Action.COOK:
				if rng.randf() < 0.0007:
					impact = 0.27
				impact *= 0.985
				sound = low * 1.25 + (mid - low) * (impact + (0.21 if kind == Action.COOK else 0.07))
			_:
				sound = (mid * 0.4 + low * 0.5) * (0.55 + 0.45 * cos(44.0 * t))
		var attack := 0.003 if kind in [Action.CUT, Action.LOG, Action.FEED] else 0.05
		var gain := smoothstep(0.0, attack, t) * smoothstep(0.0, duration * 0.45, duration - t)
		bytes.encode_s16(i*2, roundi(clampf(sound * gain, -0.92, 0.92) * 32767))
	var cue := AudioStreamWAV.new()
	cue.format = AudioStreamWAV.FORMAT_16_BITS
	cue.mix_rate = RATE
	cue.data = bytes
	return cue
