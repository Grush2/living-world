extends SimulationCommand

const CUT := 0
const DRILL := 1
const LIGHT := 2
const FEED := 3
const LOG := 4
const COOK := 5
const EAT := 6
const LABELS := [
	"Заготовка древесины", "Изготовление огневого сверла", "Разведение костра",
	"Подкладывание веток", "Подкладывание дров", "Запекание корней", "Приём пищи"
]

var kind: int

func _init(issuer: int, actor: int, action_kind: int) -> void:
	super(issuer, actor)
	kind = action_kind

func snapshot() -> SimulationCommand:
	return get_script().new(player_id, character_id, kind)
