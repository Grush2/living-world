extends SceneTree

const Alignment = preload("res://tools/prepare_body_alignment.gd")
const InputImage = preload("res://tools/prepare_body_composite.gd")
const SOURCE := "res://art_sources/characters/references/human_male_base_v02.png"
const SOURCE_SHA := "9379e7c70b8de313247f937104ee626cc085f0f00d019864b3af1c601090bb39"
const SPEC := "res://tools/human_male_base_v02_landmarks.json"
const OUTPUT := "res://assets/characters/human_male_base_v02/"
const HEIGHTS: Array[int] = [256, 128, 64]


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	quit(0 if build(args[0] if not args.is_empty() else OUTPUT) else 1)


static func build(folder: String) -> bool:
	var destination: String = ProjectSettings.globalize_path(folder).replace("\\", "/").simplify_path()
	var project: String = ProjectSettings.globalize_path("res://").replace("\\", "/")
	if destination.to_lower().begins_with(project.to_lower()) \
		and destination != ProjectSettings.globalize_path(OUTPUT).replace("\\", "/").trim_suffix("/"):
		return false
	if FileAccess.get_sha256(SOURCE) != SOURCE_SHA or DirAccess.make_dir_recursive_absolute(destination) != OK:
		push_error("Исходник эталона не совпал по SHA-256 или каталог недоступен.")
		return false
	var source: Image = InputImage.read_png(SOURCE)
	if source == null or source.get_size() != Vector2i(1024, 1536):
		return false
	var annotation: Variant = JSON.parse_string(FileAccess.get_file_as_string(SPEC))
	if not annotation is Dictionary:
		return false
	var data: Dictionary = annotation
	var crop: Array = data["crop"]
	var origin := Vector2(crop[0], crop[1])
	# The original matte is suitable. Preserve even the transparent RGB in the master.
	if DirAccess.copy_absolute(ProjectSettings.globalize_path(SOURCE), destination.path_join("master.png")) != OK:
		return false
	var variants: Dictionary = {}
	for height: int in HEIGHTS:
		var factor: float = float(height) / float(crop[3])
		var size := Vector2i(ceili(float(crop[2]) * factor), height)
		var image: Image = Alignment._bake(source, Transform2D.IDENTITY, origin, size, factor)
		if image.save_png(destination.path_join("%d.png" % height)) != OK:
			return false
		var contact: Vector2 = (Alignment.point(data["contact"]) - origin) * factor
		variants[str(height)] = {"width": size.x, "height": size.y, "factor": factor, "contact": [contact.x, contact.y]}
	data["source"] = SOURCE
	data["source_sha256"] = SOURCE_SHA
	data["landmark_source"] = SPEC
	data["master_size"] = [source.get_width(), source.get_height()]
	data["variants"] = variants
	var manifest: FileAccess = FileAccess.open(destination.path_join("reference.json"), FileAccess.WRITE)
	if manifest == null:
		return false
	manifest.store_string(JSON.stringify(data, "\t", true, true) + "\n")
	return true
