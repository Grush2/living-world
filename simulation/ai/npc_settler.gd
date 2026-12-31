extends RefCounted

const Construction = preload("res://simulation/world/construction_system.gd")
const Items = preload("res://simulation/characters/item_system.gd")
const WOOD := ResourceData.ResourceType.WOOD
const RETRY_DELAY := 5.0
const MAX_ROUTE_ATTEMPTS := 4

var actor_id: int = -1
var site_cell: Vector2i = Construction.NO_SITE
var retry_at: float = 0.0
var reason: String = ""
var actions: ActionQueueSystem


func _init(queue: ActionQueueSystem) -> void:
	actions = queue


func try_work(actor: CharacterData, now: float, offsets: Array[Vector2i]) -> bool:
	if actor.id != actor_id or now + 0.000001 < retry_at:
		return false
	var site: Construction.Site = actions.construction.sites.get(site_cell)
	if site != null and site.builder_id == actor_id and site.is_complete():
		reason = ""
		return false
	if site == null or site.builder_id != actor_id:
		site = null
		site_cell = Construction.NO_SITE
	var bundles := Construction.BUNDLES_REQUIRED - (site.bundles if site != null else 0)
	var carried := floori(minf(bundles, actor.inventory.get_amount(InventoryData.PREPARED_BRANCHES)))
	var remaining := bundles - carried
	var origin := actor.get_cell(MovementSystem.TILE_SIZE)
	if remaining == 0:
		if site == null:
			var choices := actions.construction.recommend_huts(actor, actions.gathering.resources, actions.drinking)
			if not choices.is_empty() and actions.construction.place(actor, choices[0]).is_empty():
				site_cell = choices[0]
		if site_cell != Construction.NO_SITE and actions.submit_build(actor, site_cell).is_empty():
			reason = "Строит свой шалаш"
			return true
		return _defer(now, "Не нашёл доступного места для шалаша")

	if actor.inventory.has_amount(WOOD, 1.0):
		var with_tool := _equip_owned_tool(actor)
		var saved_ticks := remaining * (ActionQueueSystem.MANUAL_BRANCH_TICKS - ActionQueueSystem.CHOPPER_BRANCH_TICKS)
		if (not with_tool and saved_ticks > ActionQueueSystem.CRAFT_TICKS and actor.knows_stone_chopper
			and actor.inventory.has_amount(ResourceData.ResourceType.STONE, ActionQueueSystem.CHOPPER_STONE)
			and actions.submit_craft(actor).is_empty()):
			reason = "Делает рубило из своего камня, чтобы быстрее подготовить связки"
			return true
		if actions.submit_branch_work(actor, with_tool).is_empty():
			reason = "Готовит ветки рубилом" if with_tool else "Готовит ветки вручную"
			return true
	var attempts := 0
	var needed := 1.0 - actor.inventory.get_amount(WOOD)
	var best_partial := Construction.NO_SITE
	var partial_stock := 0.0
	for offset in offsets:
		var cell := origin + offset
		var stock := actions.gathering.resources.get_amount(cell.x, cell.y, WOOD)
		if stock <= 0.0 or not actions.gathering.validate(cell, WOOD).is_empty():
			continue
		# Дробный прирост у ног не должен заслонять полную связку по соседству.
		if stock < needed:
			if stock > partial_stock:
				partial_stock = stock
				best_partial = cell
			continue
		if actions.submit_gather(actor, cell, WOOD, false).is_empty():
			reason = "Собирает ветки для шалаша"
			return true
		attempts += 1
		if attempts >= MAX_ROUTE_ATTEMPTS:
			break
	if attempts < MAX_ROUTE_ATTEMPTS and partial_stock > 0.0 and actions.submit_gather(actor, best_partial, WOOD, false).is_empty():
		reason = "Собирает остаток веток для шалаша"
		return true
	return _defer(now, "Стройка отложена: поблизости нет доступных веток")


func try_hut_rest(actor: CharacterData, now: float) -> bool:
	if actor.id != actor_id or site_cell == Construction.NO_SITE or now + 0.000001 < retry_at:
		return false
	var site: Construction.Site = actions.construction.sites.get(site_cell)
	if site == null or site.builder_id != actor_id or not site.is_complete():
		return false
	if not actions.submit_hut_rest(actor, site_cell).is_empty():
		return false
	reason = ""
	return true


func _equip_owned_tool(actor: CharacterData) -> bool:
	if actions.get_usable_chopper_id(actor) > 0:
		return true
	for id: int in actions.item_system.item_ids(actor.id):
		var item := actions.item_system.get_item(id)
		if item != null and item.condition > 0 and actions.item_system.apply(actor, id, Items.Action.EQUIP).is_empty():
			return true
	return false


func _defer(now: float, message: String) -> bool:
	retry_at = now + RETRY_DELAY
	reason = message
	return false
