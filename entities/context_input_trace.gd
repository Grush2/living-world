extends RefCounted

const MARKER: String = "res://.godot/ctrl005-input-trace.enable"
const LOG: String = "res://.godot/ctrl005-input-trace.log"

var _file: FileAccess


func start(window: Window, scene: String) -> void:
	_file = FileAccess.open(LOG, FileAccess.WRITE)
	print("CTRL-005 TRACE v1 | ", ProjectSettings.globalize_path(LOG))
	if _file == null:
		push_warning("CTRL-005: журнал недоступен, диагностика выводится в консоль")
	record("START", {
		"trace_version": 1, "scene": scene, "configured_main": ProjectSettings.get_setting("application/run/main_scene"),
		"project": ProjectSettings.globalize_path("res://"), "engine": Engine.get_version_info()["string"],
		"os": OS.get_name(), "display": DisplayServer.get_name(), "editor_feature": OS.has_feature("editor"),
		"editor_debugger": EngineDebugger.is_active(), "process_id": OS.get_process_id(),
		"window_id_arg": "--wid" in OS.get_cmdline_args(), "embedded_arg": "--embedded" in OS.get_cmdline_args(),
		"editor_pid_arg": "--editor-pid" in OS.get_cmdline_args(),
		"window_id": window.get_window_id(), "embedded_window": window.is_embedded(),
		"controller_sha256": FileAccess.get_sha256("res://entities/player_controller.gd"),
	})
	for action: StringName in [&"world_context_menu", &"world_stop", &"world_context_primary"]:
		var bindings: Array[String] = []
		if InputMap.has_action(action):
			for binding: InputEvent in InputMap.action_get_events(action):
				bindings.append(binding.as_text() + " device=" + str(binding.device))
		record("BINDING", {"action": str(action), "registered": InputMap.has_action(action), "bindings": bindings})


func key(stage: String, event: InputEventKey, viewport: Viewport, data: Dictionary = {}) -> void:
	var focus: Control = viewport.gui_get_focus_owner()
	var layout: int = DisplayServer.keyboard_get_current_layout()
	data.merge({
		"event_id": event.get_instance_id(), "keycode": event.keycode,
		"physical_keycode": event.physical_keycode, "unicode": event.unicode, "device": event.device,
		"pressed": event.pressed, "echo": event.echo, "shift": event.shift_pressed,
		"ctrl": event.ctrl_pressed, "alt": event.alt_pressed, "meta": event.meta_pressed,
		"layout_index": layout,
		"layout_language": DisplayServer.keyboard_get_layout_language(layout) if layout >= 0 and layout < DisplayServer.keyboard_get_layout_count() else "",
		"focus": str(focus.get_path()) + " (" + focus.get_class() + ")" if focus != null else "",
		"inputmap_menu": InputMap.has_action(&"world_context_menu") and event.is_action(&"world_context_menu"),
		"inputmap_menu_pressed": InputMap.has_action(&"world_context_menu") and event.is_action_pressed(&"world_context_menu"),
	}, true)
	record(stage, data)


func record(stage: String, data: Dictionary) -> void:
	var line: String = "%d %s %s" % [Time.get_ticks_msec(), stage, JSON.stringify(data)]
	if _file == null:
		print(line)
		return
	_file.store_line(line)
	_file.flush()
