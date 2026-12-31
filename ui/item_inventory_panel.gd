extends VBoxContainer

const ItemSystem = preload("res://simulation/characters/item_system.gd")
const ItemCommand = preload("res://simulation/commands/item_command.gd")
const CraftCommand = preload("res://simulation/commands/craft_command.gd")
const PrepareBranchesCommand = preload("res://simulation/commands/prepare_branches_command.gd")
const TIE_BRANCHES_LABEL := "Связать ветки"

var system: ItemSystem
var runner: SimulationRunner
var actions: ActionQueueSystem
var player_id: int
var play_mode := false
var _actor: CharacterData
var _may_manage: bool
var _revision := -1
var _request := -1
var _hand := Label.new()
var _items := OptionButton.new()
var _equip := Button.new()
var _result := Label.new()
var _craft := Button.new()
var _recipe := Label.new()
var _recipe_known_before: bool = false
var _branch_info := Label.new()
var _manual_branches := Button.new()
var _chopper_branches := Button.new()


func _ready() -> void:
	_hand.text = "Правая рука пуста"
	_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_craft.text = "Изготовить каменное рубило"
	_recipe.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_branch_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for control in [_hand, _items, _equip, _recipe, _craft, _branch_info, _manual_branches, _chopper_branches, _result]:
		add_child(control)
	_equip.pressed.connect(_change_hand)
	_craft.pressed.connect(_start_craft)
	_manual_branches.pressed.connect(_start_branches.bind(false))
	_chopper_branches.pressed.connect(_start_branches.bind(true))
	_items.item_selected.connect(func(_index: int) -> void: _update_buttons())
	runner.command_resolved.connect(_on_result)
	actions.craft_finished.connect(_on_craft_finished)
	actions.branch_work_finished.connect(_on_branch_finished)


func show_actor(actor: CharacterData, may_manage: bool) -> void:
	if _actor != actor:
		_actor = actor
		_revision = -1
		_result.text = ""
	_may_manage = may_manage and actor.is_alive
	var current := system.equipped_id(actor.id)
	_hand.text = "Правая рука пуста" if current < 0 else "Правая рука: рубило №%d" % current
	if _revision != system.revision:
		var selection := _selected_id(_items)
		_items.clear()
		for id: int in system.item_ids(actor.id):
			var item := system.get_item(id)
			_items.add_item("Рубило №%d · кач. %d%% · сост. %d%%" % [id, item.quality, item.condition])
			_items.set_item_metadata(_items.item_count - 1, id)
			if id == selection:
				_items.select(_items.item_count - 1)
		_revision = system.revision
	_items.visible = _items.item_count > 0
	_update_buttons()


func _update_buttons() -> void:
	_equip.visible = _may_manage and _items.visible
	_equip.text = "Убрать из руки" if _is_in_hand() else "Взять в правую руку"
	_equip.disabled = _request >= 0
	_recipe.visible = _may_manage
	_craft.visible = _may_manage
	_branch_info.visible = _may_manage
	_manual_branches.visible = _may_manage
	_chopper_branches.visible = _may_manage
	if not _may_manage:
		return
	var available := _actor.inventory.has_amount(ResourceData.ResourceType.STONE, ActionQueueSystem.CHOPPER_STONE)
	var known := _actor.knows_stone_chopper
	_recipe.text = "%s · Камень: %s · %s с · Качество: %d%%" % [
		"Рубило" if known else "Пробная обработка",
		str(ActionQueueSystem.CHOPPER_STONE).trim_suffix(".0"),
		str(ceili(_actor.work_ticks(&"craft", ActionQueueSystem.CRAFT_TICKS) * SimulationCore.TICK_INTERVAL)),
		ActionQueueSystem.CHOPPER_QUALITY]
	if not available:
		_recipe.text += "\n" + "Не хватает камня."
	elif known:
		_recipe.text += "\nКачество задано рецептом."
	else:
		_recipe.text += "\nПолучишь рубило и откроешь способ его изготовления."
	var pending: ActionQueueSystem.PendingQueue = actions._pending.get(_actor.id)
	var crafting := pending != null and pending.craft_ticks_left > 0
	_craft.text = "Изготовить каменное рубило" if known else "Попробовать обработать камень"
	if play_mode:
		_recipe.text = tr("craft.requires").format({"amount": int(ActionQueueSystem.CHOPPER_STONE)})
		_recipe.modulate = Color.WHITE if available else Color("#ffb493")
		_craft.text = tr("craft.make")
	if crafting:
		_craft.text = actions.get_activity_text(_actor.id)
	_recipe_known_before = known
	_craft.disabled = not available or crafting or _request >= 0
	var preparing := pending != null and pending.branch_ticks_left > 0
	var wood := _actor.inventory.has_amount(ResourceData.ResourceType.WOOD, 1.0)
	var tool := actions.get_usable_chopper_id(_actor) > 0
	var owns_tool := _items.item_count > 0
	if play_mode:
		_chopper_branches.visible = owns_tool
	_branch_info.text = "Расход веток на связку: 1"
	if preparing:
		_branch_info.text += "\n" + actions.get_activity_text(_actor.id)
	elif not wood:
		_branch_info.text += "\n" + "Не хватает веток."
	if not tool and not preparing and not play_mode:
		_branch_info.text += "\nДля быстрого способа понадобится рубило."
	_manual_branches.text = "%s · %d с" % [TIE_BRANCHES_LABEL, ceili(_actor.work_ticks(&"craft", ActionQueueSystem.MANUAL_BRANCH_TICKS) * SimulationCore.TICK_INTERVAL)]
	_chopper_branches.text = "Подготовить рубилом · %d с" % ceili(_actor.work_ticks(&"craft", ActionQueueSystem.CHOPPER_BRANCH_TICKS) * SimulationCore.TICK_INTERVAL)
	_manual_branches.disabled = not wood or preparing or _request >= 0
	_chopper_branches.disabled = _manual_branches.disabled or not tool


func _start_branches(with_chopper: bool) -> void:
	if not _may_manage or (_chopper_branches.disabled if with_chopper else _manual_branches.disabled):
		return
	_request = runner.enqueue_command(PrepareBranchesCommand.new(player_id, _actor.id, with_chopper))
	_result.text = "Команда ожидает тика" if _request >= 0 else "Команда не поставлена в очередь"
	_update_buttons()


func _start_craft() -> void:
	if not _may_manage or _craft.disabled:
		return
	_request = runner.enqueue_command(CraftCommand.new(player_id, _actor.id, not _actor.knows_stone_chopper))
	_result.text = "Команда ожидает тика" if _request >= 0 else "Команда не поставлена в очередь"
	_update_buttons()


func _is_in_hand() -> bool:
	var id := _selected_id(_items)
	return _actor != null and id > 0 and system.equipped_id(_actor.id) == id


func _change_hand() -> void:
	if not _may_manage or _request >= 0 or _selected_id(_items) < 0:
		return
	var action := ItemSystem.Action.UNEQUIP if _is_in_hand() else ItemSystem.Action.EQUIP
	_request = runner.enqueue_command(ItemCommand.new(player_id, _actor.id, _selected_id(_items), action))
	_result.text = "Команда ожидает тика" if _request >= 0 else "Команда не поставлена в очередь"
	_update_buttons()


func _on_result(sequence: int, _issuer: int, accepted: bool, reason: String, _tick: int) -> void:
	if sequence != _request:
		return
	_request = -1
	show_actor(_actor, _may_manage)
	_result.text = "" if accepted else reason


func _on_craft_finished(actor_id: int, item_id: int) -> void:
	if _actor != null and _actor.id == actor_id:
		var discovered := not _recipe_known_before and _actor.knows_stone_chopper
		show_actor(_actor, _may_manage)
		_result.text = ("Открыт рецепт. " if discovered else "") + ("Изготовлено рубило №%d" % item_id)



func _on_branch_finished(actor_id: int) -> void:
	if _actor != null and _actor.id == actor_id:
		show_actor(_actor, _may_manage)
		_result.text = "" if play_mode else "Подготовлена связка"


static func _selected_id(options: OptionButton) -> int:
	return -1 if options.selected < 0 else int(options.get_item_metadata(options.selected))
