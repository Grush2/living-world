extends RefCounted

enum Phase { MORNING, DAY, EVENING, NIGHT }

const TICKS_PER_MINUTE: int = 10
const TICKS_PER_HOUR: int = 60 * TICKS_PER_MINUTE
const TICKS_PER_DAY: int = 24 * TICKS_PER_HOUR
const START_TICK: int = 7 * TICKS_PER_HOUR


# Единственный источник времени — уже сохраняемый тик симуляции.
static func hour(tick: int) -> float:
	return float((tick + START_TICK) % TICKS_PER_DAY) / TICKS_PER_HOUR


static func day(tick: int) -> int:
	@warning_ignore("integer_division")
	return 1 + (tick + START_TICK) / TICKS_PER_DAY


static func formatted_time(tick: int) -> String:
	@warning_ignore("integer_division")
	var minutes := (tick + START_TICK) % TICKS_PER_DAY / TICKS_PER_MINUTE
	@warning_ignore("integer_division")
	return "%02d:%02d" % [minutes / 60, minutes % 60]


static func phase(tick: int) -> Phase:
	var h := hour(tick)
	if h < 6.0 or h >= 22.0:
		return Phase.NIGHT
	if h < 10.0:
		return Phase.MORNING
	if h < 18.0:
		return Phase.DAY
	return Phase.EVENING


static func meal_time(tick: int) -> bool:
	var h := hour(tick)
	return (h >= 8.0 and h < 10.0) or (h >= 18.0 and h < 20.0)
