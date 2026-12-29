class_name SaveSlot
extends RefCounted

const DEFAULT_PATH: String = "user://living_world_save.json"
const MAX_FILE_BYTES: int = 64 * 1024 * 1024

var error: String = ""
var timings: Dictionary = {}
var _path: String


func _init(path: String = DEFAULT_PATH) -> void:
	_path = ProjectSettings.globalize_path(path)


func save(game: SavedSimulation) -> bool:
	error = ""
	timings = {}
	var codec := SimulationSnapshot.new()
	var start: int = Time.get_ticks_usec()
	var snapshot: Dictionary = codec.capture(game)
	timings["snapshot_usec"] = Time.get_ticks_usec() - start
	if snapshot.is_empty():
		error = codec.error
		return false
	if game.tutorial_flags != 0:
		snapshot["tutorial_flags"] = game.tutorial_flags

	start = Time.get_ticks_usec()
	var payload: PackedByteArray = JSON.stringify(snapshot, "", true, true).to_utf8_buffer()
	snapshot.clear()
	timings["serialize_usec"] = Time.get_ticks_usec() - start
	timings["file_bytes"] = payload.size()
	if payload.size() > MAX_FILE_BYTES:
		error = "Сохранение превышает допустимый размер"
		return false

	start = Time.get_ticks_usec()
	var temp: String = _path + ".tmp"
	if not _write_bytes(temp, payload):
		return false
	timings["write_usec"] = Time.get_ticks_usec() - start

	start = Time.get_ticks_usec()
	var check: SavedSimulation = _read(temp)
	if check == null:
		error = "Временное сохранение не прошло проверку. " + error
		return false
	check = null
	timings["verify_usec"] = Time.get_ticks_usec() - start

	start = Time.get_ticks_usec()
	if FileAccess.file_exists(_path):
		# Повреждённый основной файл не должен затереть исправную резервную копию.
		var old: SavedSimulation = _read(_path)
		if old != null:
			old = null
			var backup_temp: String = _path + ".bak.tmp"
			var copy_error: Error = DirAccess.copy_absolute(_path, backup_temp)
			if copy_error != OK or DirAccess.rename_absolute(backup_temp, _path + ".bak") != OK:
				error = "Не удалось обновить резервную копию сохранения"
				return false
	error = ""
	if DirAccess.rename_absolute(temp, _path) != OK:
		error = "Не удалось заменить основной файл сохранения"
		return false
	timings["replace_usec"] = Time.get_ticks_usec() - start
	return true


func load_game() -> SavedSimulation:
	error = ""
	timings = {}
	var start: int = Time.get_ticks_usec()
	var result: SavedSimulation = _read(_path)
	timings["load_usec"] = Time.get_ticks_usec() - start
	if result == null and FileAccess.file_exists(_path + ".bak"):
		error += " Доступна резервная копия (.bak). Она не загружена автоматически."
	return result


func _write_bytes(path: String, data: PackedByteArray) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		error = "Не удалось открыть временный файл для записи"
		return false
	var written: bool = file.store_buffer(data)
	file.flush()
	var write_error: Error = file.get_error()
	file.close()
	if not written or write_error != OK:
		error = "Не удалось записать временное сохранение"
		return false
	return true


func _read(path: String) -> SavedSimulation:
	if not FileAccess.file_exists(path):
		error = "Сохранение отсутствует"
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		error = "Не удалось прочитать файл сохранения"
		return null
	var length: int = file.get_length()
	if length <= 0 or length > MAX_FILE_BYTES:
		error = "Недопустимый размер файла сохранения"
		return null
	var payload: PackedByteArray = file.get_buffer(length)
	file.close()
	if payload.size() != length:
		error = "Файл сохранения прочитан не полностью"
		return null
	var json := JSON.new()
	if json.parse(payload.get_string_from_utf8()) != OK:
		error = "Повреждённый JSON сохранения. Строка %d" % json.get_error_line()
		return null
	var codec := SimulationSnapshot.new()
	var result: SavedSimulation = codec.restore(json.data)
	error = codec.error
	if result != null:
		var flags: Variant = json.data.get("tutorial_flags", 0)
		if (flags is float or flags is int) and flags >= 0 and flags <= 255 and flags == floorf(flags):
			result.tutorial_flags = int(flags)
	return result
