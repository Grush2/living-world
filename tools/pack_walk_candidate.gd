extends SceneTree

const SOURCE := "res://assets/characters/video_experiment/"
const OUTPUT := "res://assets/characters/animation_candidates/"
const PNG := "human_male_walk_128.png"
const MANIFEST := "human_male_walk_128.json"
const HEIGHT := 128
const START := 2
const END := 23


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	quit(0 if pack(args[0] if not args.is_empty() else OUTPUT) else 1)


static func pack(folder: String) -> bool:
	var output: String = ProjectSettings.globalize_path(folder).replace("\\", "/").simplify_path()
	var originals: String = ProjectSettings.globalize_path("res://art_sources").replace("\\", "/")
	if output.to_lower().begins_with(originals.to_lower()) or DirAccess.make_dir_recursive_absolute(output) != OK:
		return false
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SOURCE + "animation.json"))
	var entry: Dictionary = source["atlases"][str(HEIGHT)]
	var image := Image.new()
	if image.load_png_from_buffer(FileAccess.get_file_as_bytes(SOURCE + str(entry["texture"]))) != OK:
		return false
	var regions: Array = entry["rectangles"]
	var padding: int = int(entry["padding"])
	var cell: Vector2i = region(regions[START]).size + Vector2i.ONE * padding * 2
	var count: int = END - START
	var grid: Vector2i = _pack_grid(count, cell)
	var extent: Vector2i = grid * cell
	var packed: Image = Image.create_empty(extent.x, extent.y, false, Image.FORMAT_RGBA8)
	var frames: Array[Dictionary] = []
	var order: Array[int] = []
	for index in range(count):
		var source_index: int = START + index
		var local: Rect2i = region(regions[source_index])
		@warning_ignore("integer_division")
		var origin := Vector2i(index % grid.x, index / grid.x) * cell + Vector2i.ONE * padding
		packed.blit_rect(image, local, origin)
		frames.append({"source_frame": source_index, "region": [origin.x, origin.y, local.size.x, local.size.y]})
		order.append(index)
	if packed.save_png(output.path_join(PNG)) != OK:
		return false
	var file: FileAccess = FileAccess.open(output.path_join(MANIFEST), FileAccess.WRITE)
	if file == null:
		return false
	var manifest: Dictionary = {"version": 1, "id": "human_male_walk", "status": "candidate", "texture": PNG,
		"height": HEIGHT, "world_height_cells": 1.25, "size": [extent.x, extent.y], "padding": padding,
		"anchor": entry["anchor"], "source_start": START, "source_end_exclusive": END,
		"source_sha256": source["source_sha256"], "fps": 16.0, "duration": 1.3125, "frames": frames, "order": order}
	file.store_string(JSON.stringify(manifest, "\t", true, true) + "\n")
	print("Compact walk: ", extent, ", ", frames.size(), " frames")
	return true


static func region(raw: Array) -> Rect2i:
	return Rect2i(int(raw[0]), int(raw[1]), int(raw[2]), int(raw[3]))


static func _pack_grid(count: int, cell: Vector2i) -> Vector2i:
	var best := Vector2i(count, 1)
	var best_area: int = count
	var best_long: int = maxi(count * cell.x, cell.y)
	for columns in range(1, count + 1):
		var rows: int = ceili(float(count) / columns)
		var area: int = columns * rows
		var long_side: int = maxi(columns * cell.x, rows * cell.y)
		if area < best_area or (area == best_area and long_side < best_long):
			best = Vector2i(columns, rows)
			best_area = area
			best_long = long_side
	return best
