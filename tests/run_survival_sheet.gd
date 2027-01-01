extends SceneTree

const DIRS := [Vector2.DOWN, Vector2(1,1), Vector2.RIGHT, Vector2(1,-1), Vector2.UP, Vector2(-1,-1),Vector2.LEFT, Vector2(-1,1)]
const NAMES := ["Юг", "ЮВ", "Восток", "СВ", "Север", "СЗ", "Запад", "ЮЗ"]
const ITEMS := [ResourceData.ResourceType.WOOD, ResourceData.ResourceType.STONE, ResourceData.ResourceType.WILD_FOOD, ResourceData.ResourceType.WILD_FOOD, InventoryData.BAKED_ROOTS]
const FireView := preload("res://presentation/world/fire_view.gd")
const ConstructionView := preload("res://presentation/world/construction_view.gd")
var canvas := Node2D.new()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var seen := {}
	for step: Vector2 in DIRS:
		var col := CharacterRenderer.facing_column(step)
		seen[Vector2i(col,int(step.x < 0))] = true
	if seen.size()!=8 or CharacterRenderer.MASKS.size()!=CharacterRenderer.SHEETS.size():
		quit(1)
		return
	for i in CharacterRenderer.SHEETS.size():
		if CharacterRenderer.SHEETS[i].get_size() * Vector2(2,1) != CharacterRenderer.MASKS[i].get_size():
			quit(1)
			return
	for i in [10,11,12,13]:
		var atlas_image: Image = CharacterRenderer.SHEETS[i].get_image()
		for y in 4:
			for x in 5:
				var bounds := atlas_image.get_region(Rect2i(x*160,y*192,160,192)).get_used_rect()
				if bounds.size.y < 160 or bounds.end.y > 187 or bounds.size.x < 20:
					push_error("Bad sprite cell %s/%s/%s" % [i,x,y])
					quit(1)
					return
	var fire := FireView.new()
	for i in 10:
		fire.update_fuel(2400)
	var full := fire.strength
	for i in 10:
		fire.update_fuel(1)
	var reduced := fire.strength
	fire.free()
	if reduced >= full or full < 0.99 or CharacterRenderer.SOURCE_WALK.size() != 6 or CharacterRenderer.SEQUENCES[&"walk"] != [0,1,2,3]:
		quit(1)
		return
	print("8 headings, 14 atlas pairs, six source phases, four coherent walk phases and fire strength OK")
	if DisplayServer.get_name() == "headless":
		canvas.free()
		quit(0)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280,920)
	root.add_child(canvas)
	for i in 3:
		var fire_example := FireView.new()
		fire_example.position = Vector2(908 + i*143, 867)
		fire_example.scale = Vector2.ONE * 4
		for t in 24:
			fire_example.update_fuel([2400,640,55][i])
		canvas.add_child(fire_example)
	canvas.draw.connect(_board)
	for i in 5:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := OS.get_cmdline_user_args()[0].path_join("06_layers.png")
	quit(int(image.save_png(path) != OK or Image.load_from_file(path).get_data() != image.get_data()))

func _label(text: String, x: int, y: int, size: int = 18, width: int = 150) -> void:
	canvas.draw_string(ThemeDB.fallback_font,Vector2(x,y),text,HORIZONTAL_ALIGNMENT_CENTER,width,size,Color("#ffe3b1"))

func _board() -> void:
	canvas.draw_rect(Rect2(0,0,1280,920),Color("#142620"))
	_label("Покой · восемь направлений",0,37,24,1280)
	for col in 8:
		var x := 40+150*col
		_label(NAMES[col],x,68)
		var step: Vector2 = DIRS[col]
		for row in 2:
			var dest := Rect2(x+12,73+152*row,126,151)
			canvas.draw_rect(Rect2(x+2,73+152*row,146,151),Color("#394e42") if row%2==0 else Color("#31453c"))
			if step.x < 0:
				dest.size.x *= -1
			var source := Rect2(160*CharacterRenderer.facing_column(step),(row*2 + (col % 2))*192,160,192)
			CharacterRenderer.draw_layers(canvas,10,source,dest,0,1.0)
	_label("Шаг · четыре фазы одной модели",40,407,20,900)
	_label("Работа у шалаша",940,407,20,300)
	for col in CharacterRenderer.SEQUENCES[&"walk"].size():
		var frame: int = CharacterRenderer.SEQUENCES[&"walk"][col]
		var src := Rect2(320,192*frame,160,192)
		CharacterRenderer.draw_layers(canvas,6,src,Rect2(63+210*col,414,124,149),0,1.0)
	for i in 2:
		CharacterRenderer.draw_layers(canvas,11,Rect2((i+1)*160,192,160,192),Rect2(953+150*i,414,124,149),0,1.0)
	_label("Предметы отдельным слоем",40,595,20,750)
	_label("Палитры одного кадра",790,595,20,450)
	for col in 8:
		var rect := Rect2(53+150*col,605,124,149)
		var frame := 2 if col < 3 else 4
		var palette := 0 if col < 6 else (68 if col == 6 else 136)
		CharacterRenderer.draw_layers(canvas,8,Rect2(frame*160,0,160,192),rect,palette,1.0)
		if col < 5:
			CharacterRenderer.draw_prop(canvas, rect, frame, ITEMS[col], 1.0)
	canvas.draw_texture_rect(ConstructionView.SHELTER, Rect2(100,758,158,153), false)
	_label("Шалаш · вход с юга",285,823,20,260)
	_label("Огонь · осталось 2400, 640 и 55 тиков",300,864,19,460)
