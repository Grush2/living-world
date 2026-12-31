extends SceneTree


func _initialize() -> void:
	quit(0 if await TestSuiteRunner.run() else 1)
