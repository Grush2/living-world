extends RefCounted

const Guide = preload("res://ui/first_session_guide.gd")
var passed: int = 0
var failed: int = 0


func run() -> bool:
	var guide := Guide.new()
	_check(guide.message(100, false, false, false, false).contains("F3")
		and guide.message(100, false, false, false, true).contains("ЛКМ"), "Вступление учитывает режим управления")
	guide.menu_opened(false)
	_check(guide.message(100, false, false, false, true).is_empty(), "Изученное меню больше не объясняется")
	var rest := guide.message(70, false, false, false, true)
	_check(rest.contains("Отдохнуть") and not rest.contains("шалаш")
		and guide.message(70, true, false, false, true).is_empty(), "Отдых предлагается по потребности и скрывается при выполнении")
	guide.menu_opened(true)
	_check(guide.message(90, false, false, false, true).contains("Сбор веток")
		and not guide.message(90, false, true, false, true).contains("Сбор веток")
		and guide.message(90, false, true, false, true).contains("Связать ветки")
		and guide.message(90, false, true, true, true).is_empty(), "Совет о стройке учитывает реальные материалы")
	_check(guide.message(90, false, false, false, true).is_empty(),
		"Совет не появляется снова после подготовки первой связки")
	guide.menu_opened(true)
	_check(guide.message(70, false, false, false, true).contains("Отдохнуть"),
		"Совет об отдыхе имеет приоритет над материалами")
	guide.rest_completed()
	_check(guide.message(70, false, false, false, true).is_empty(), "Завершённый отдых запоминается и снимает совет о стройке")
	guide.menu_opened(true)
	guide.set_enabled(false)
	_check(guide.message(70, false, false, false, true).is_empty(), "Подсказки можно выключить")
	guide.set_enabled(true)
	_check(guide.message(90, false, false, false, true).contains("Сбор веток"), "Повторное включение сохраняет контекст и изученное")
	var needs := CharacterNeeds.new()
	needs.set_value(CharacterNeeds.Need.HYDRATION, 80.0)
	_check(CharacterNeeds.NEED_NAMES[CharacterNeeds.Need.HYDRATION] == "Жажда"
		and needs.get_value(CharacterNeeds.Need.HYDRATION) == 80.0
		and needs.get_deficit(CharacterNeeds.Need.HYDRATION) == 20.0, "Жажда измеряется от нуля до полного насыщения водой")
	_check(InventoryData.kind_name(ResourceData.ResourceType.WOOD) == "Ветки", "Название ресурса совпадает с действием сбора")
	return failed == 0


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("[OK] ", label)
	else:
		failed += 1
		push_error(label)
