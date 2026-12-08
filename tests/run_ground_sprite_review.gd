extends "res://tests/run_plant_sprite_review.gd"


func _run() -> void:
	sprite_files.assign(["branches_01", "branches_02", "stones_01", "stones_02", "boulder_01"])
	sprite_widths.assign([20.8, 27.2, 20.8, 27.2, 40.0])
	size_by_long_side = true
	report_label = "Ground sprites"
	await super._run()
