extends RefCounted

const STONE_CHOPPER: StringName = &"stone_chopper"
const TRANSFER_DISTANCE: float = MovementSystem.TILE_SIZE * 1.5
const MAX_ITEMS: int = 100000
const MAX_ID: int = 9223372036854775806
enum Action { EQUIP, UNEQUIP, TRANSFER }

class Item:
	var id: int
	var kind: StringName
	var owner_id: int
	var quality: int
	var condition: int

	func _init(item_id: int, owner: int, item_quality: int, item_condition: int) -> void:
		id = item_id
		kind = STONE_CHOPPER
		owner_id = owner
		quality = item_quality
		condition = item_condition


var next_id: int = 1
var revision: int = 0
var _items: Dictionary[int, Item] = {}
var _owned: Dictionary[int, Array] = {}
var _equipped: Dictionary[int, int] = {}


func create_stone_chopper(owner: CharacterData, quality: int, condition: int = 100) -> int:
	if owner == null or not owner.is_alive or not can_create_item():
		return -1
	var item := Item.new(next_id, owner.id, quality, condition)
	if not restore_item(item, false):
		return -1
	next_id += 1
	return item.id


func can_create_item() -> bool:
	return next_id > 0 and next_id < MAX_ID and _items.size() < MAX_ITEMS and not _items.has(next_id)


func restore_item(item: Item, equipped: bool) -> bool:
	if (_items.size() >= MAX_ITEMS or item.id <= 0 or _items.has(item.id)
		or item.quality < 0 or item.quality > 100 or item.condition < 0 or item.condition > 100
		or (equipped and _equipped.has(item.owner_id))):
		return false
	_items[item.id] = item
	_add_owner(item.owner_id, item.id)
	if equipped:
		_equipped[item.owner_id] = item.id
	revision += 1
	return true


func item_ids(owner_id: int) -> Array:
	return _owned.get(owner_id, []).duplicate()


func equipped_id(owner_id: int) -> int:
	return _equipped.get(owner_id, -1)


func get_item(id: int) -> Item:
	return _items.get(id)


func can_receive(actor: CharacterData, recipient: CharacterData) -> bool:
	return (actor != null and recipient != null and actor.is_alive and recipient.is_alive
		and actor.id != recipient.id and actor.position.distance_to(recipient.position) <= TRANSFER_DISTANCE)


func apply(actor: CharacterData, id: int, action: int, recipient: CharacterData = null) -> String:
	var item := get_item(id)
	if actor == null or not actor.is_alive or item == null or item.owner_id != actor.id:
		return "Предмет отсутствует у персонажа"
	match action:
		Action.EQUIP:
			if equipped_id(actor.id) == id:
				return ""
			_equipped[actor.id] = id
		Action.UNEQUIP:
			if equipped_id(actor.id) != id:
				return "Предмет не в руке"
			_equipped.erase(actor.id)
		Action.TRANSFER:
			if not can_receive(actor, recipient):
				return "Получатель должен быть жив и рядом"
			if equipped_id(actor.id) == id:
				_equipped.erase(actor.id)
			var source: Array = _owned[actor.id]
			source.erase(id)
			if source.is_empty():
				_owned.erase(actor.id)
			item.owner_id = recipient.id
			_add_owner(recipient.id, id)
		_:
			return "Неизвестное действие с предметом"
	revision += 1
	return ""


func _add_owner(owner_id: int, item_id: int) -> void:
	if not _owned.has(owner_id):
		_owned[owner_id] = []
	_owned[owner_id].append(item_id)
