extends SimulationCommand

const CUT := 0
const DRILL := 1
const LIGHT := 2
const FEED := 3
const LOG := 4
const COOK := 5
const EAT := 6
const EAT_RAW := 7
const HEARTH := 8
const LABELS := [
	"Заготовка древесины", "Изготовление огневого сверла", "Разведение костра",
	"Подкладывание веток", "Подкладывание дров", "Запекание ягод", "Приём пищи", "Приём пищи", "Каменный очаг"
]

var kind: int
var cell: Vector2i

func _init(issuer: int, actor: int, action_kind: int, target: Vector2i = Vector2i(-1, -1)) -> void:
	super(issuer, actor)
	kind = action_kind
	cell = target

func snapshot() -> SimulationCommand:
	return get_script().new(player_id, character_id, kind, cell)
