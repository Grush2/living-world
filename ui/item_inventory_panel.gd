extends VBoxContainer

const ItemSystem = preload("res://simulation/characters/item_system.gd")
const ItemCommand = preload("res://simulation/commands/item_command.gd")

var system: ItemSystem
var runner: SimulationRunner
var player_id: int
var _actor: CharacterData
var _may_manage: bool
var _revision := -1
var _request := -1
var _hand := Label.new()
var _items := OptionButton.new()
var _equip := Button.new()
var _result := Label.new()


func _ready() -> void:
	_hand.text = "Правая рука пуста"
	_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for control in [_hand, _items, _equip, _result]:
		add_child(control)
	_equip.pressed.connect(_change_hand)
	_items.item_selected.connect(func(_index: int) -> void: _update_buttons())
	runner.command_resolved.connect(_on_result)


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
	_result.text = "Готово" if accepted else reason


static func _selected_id(options: OptionButton) -> int:
	return -1 if options.selected < 0 else int(options.get_item_metadata(options.selected))
