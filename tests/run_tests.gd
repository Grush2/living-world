extends SceneTree


func _initialize() -> void:
	quit(0 if TestSuiteRunner.run() else 1)
