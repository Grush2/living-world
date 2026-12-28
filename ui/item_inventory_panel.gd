extends VBoxContainer

const ItemSystem = preload("res://simulation/characters/item_system.gd")
const ItemCommand = preload("res://simulation/commands/item_command.gd")

var system: ItemSystem
var runner: SimulationRunner
var registry: CharacterRegistry
var player_id: int
var _actor: CharacterData
var _may_manage: bool
var _revision := -1
var _request := -1
var _nearby: Array[int] = []
var _hand := Label.new()
var _items := OptionButton.new()
var _recipient := OptionButton.new()
var _equip := Button.new()
var _transfer := Button.new()
var _result := Label.new()


func _ready() -> void:
	_hand.text = "Правая рука пуста"
	_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for control in [_hand, _items, _equip, _recipient, _transfer, _result]:
		add_child(control)
	_equip.pressed.connect(_change_hand)
	_transfer.text = "Передать выбранному"
	_transfer.pressed.connect(_give)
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
	var nearby: Array[int] = []
	if _may_manage and _items.visible:
		for candidate in registry.get_living_characters():
			if system.can_receive(actor, candidate):
				nearby.append(candidate.id)
	if nearby != _nearby:
		var selected := _selected_id(_recipient)
		_nearby = nearby
		_recipient.clear()
		for id in nearby:
			_recipient.add_item(registry.get_character(id).get_full_name() + " · №%d" % id)
			_recipient.set_item_metadata(_recipient.item_count - 1, id)
			if id == selected:
				_recipient.select(_recipient.item_count - 1)
	_update_buttons()


func _update_buttons() -> void:
	_equip.visible = _may_manage and _items.visible
	_equip.text = "Убрать из руки" if _is_in_hand() else "Взять в правую руку"
	_equip.disabled = _request >= 0
	_recipient.visible = _equip.visible and not _nearby.is_empty()
	_transfer.visible = _recipient.visible
	_transfer.disabled = _request >= 0


func _is_in_hand() -> bool:
	var id := _selected_id(_items)
	return _actor != null and id > 0 and system.equipped_id(_actor.id) == id


func _change_hand() -> void:
	_send(ItemSystem.Action.UNEQUIP if _is_in_hand() else ItemSystem.Action.EQUIP, -1)


func _give() -> void:
	_send(ItemSystem.Action.TRANSFER, _selected_id(_recipient))


func _send(action: int, recipient: int) -> void:
	if not _may_manage or _request >= 0 or _selected_id(_items) < 0:
		return
	_request = runner.enqueue_command(ItemCommand.new(player_id, _actor.id, _selected_id(_items), action, recipient))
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
