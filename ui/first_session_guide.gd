extends RefCounted

const InventoryPanel = preload("res://ui/item_inventory_panel.gd")

const KNOWS_MENU := 1
const KNOWS_REST := 2
const DISABLED := 4
const SAVED_FLAGS := KNOWS_MENU | KNOWS_REST | DISABLED
const REST_THRESHOLD := 75.0

var flags: int = 0
var needs_bundles: bool = false


func menu_opened(missing_bundles: bool) -> void:
	flags |= KNOWS_MENU
	needs_bundles = needs_bundles or missing_bundles


func rest_completed() -> void:
	flags |= KNOWS_REST
	needs_bundles = false


func set_enabled(enabled: bool) -> void:
	if enabled:
		flags &= ~DISABLED
	else:
		flags |= DISABLED


func is_enabled() -> bool:
	return (flags & DISABLED) == 0


func message(energy: float, resting: bool, has_wood: bool, has_bundle: bool, follow_controls: bool) -> String:
	if not is_enabled():
		return ""
	if needs_bundles and not has_bundle:
		if follow_controls:
			var gather := "" if has_wood else "ПКМ по клетке с ветками → «Сбор веток». "
			return gather + "Ремесло → Материалы → «%s». Для шалаша нужны три связки." % InventoryPanel.TIE_BRANCHES_LABEL
		var next_step := "В инвентаре нажми «%s»." % InventoryPanel.TIE_BRANCHES_LABEL
		if not has_wood:
			next_step = "Нажми ПКМ по клетке с ветками, выбери «Сбор веток», затем «%s» в инвентаре." % InventoryPanel.TIE_BRANCHES_LABEL
		return next_step + " Для стройки нужно три связки. Работу можно отложить."
	if (flags & KNOWS_REST) == 0 and energy <= REST_THRESHOLD and not resting:
		return "Чтобы восстановить бодрость, нажми «Отдохнуть» под шкалой."
	if (flags & KNOWS_MENU) == 0:
		if not follow_controls:
			return "Нажми F3, чтобы камера следила за героем. Открой ПКМ клетку, чтобы увидеть доступные действия."
		return "ЛКМ по земле — движение или действие. ПКМ по клетке — список действий. S — остановка."
	return ""
