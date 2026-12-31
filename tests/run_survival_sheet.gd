extends SceneTree

const DIRS := [Vector2.DOWN, Vector2(1,1), Vector2.RIGHT, Vector2(1,-1), Vector2.UP, Vector2(-1,-1),Vector2.LEFT, Vector2(-1,1)]
const NAMES := ["Юг", "ЮВ", "Восток", "СВ", "Север", "СЗ", "Запад", "ЮЗ"]
const ITEMS := [ResourceData.ResourceType.WOOD, ResourceData.ResourceType.STONE, ResourceData.ResourceType.WILD_FOOD, ResourceData.ResourceType.WILD_FOOD, InventoryData.BAKED_ROOTS]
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
	print("8 headings and 10 atlas pairs OK")
	if DisplayServer.get_name() == "headless":
		canvas.free()
		quit(0)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280,920)
	root.add_child(canvas)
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
	_label("Восемь направлений шага",0,38,25,1280)
	for col in 8:
		var x := 40+150*col
		_label(NAMES[col],x,75)
		var step: Vector2 = DIRS[col]
		for row in 4:
			var dest := Rect2(x+12,85+156*row,126,151)
			canvas.draw_rect(Rect2(x+2,85+156*row,146,153),Color("#394e42") if row%2==0 else Color("#31453c"))
			if step.x < 0:
				dest.size.x *= -1
			var source := Rect2(160*CharacterRenderer.facing_column(step),row*192,160,192)
			CharacterRenderer.draw_layers(canvas,4+row,source,dest,0,1.0)
	_label("Предметы отдельным слоем",40,744,20,750)
	_label("Палитры одного кадра",790,744,20,450)
	for col in 8:
		var rect := Rect2(53+150*col,755,124,149)
		var frame := 2 if col < 3 else 4
		var palette := 0 if col < 6 else (68 if col == 6 else 136)
		CharacterRenderer.draw_layers(canvas,8,Rect2(frame*160,0,160,192),rect,palette,1.0)
		if col < 5:
			CharacterRenderer.draw_prop(canvas, rect, frame, ITEMS[col], 1.0)
