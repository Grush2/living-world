class_name WorldCameraTest
extends RefCounted

var passed: int = 0
var failed: int = 0


func run() -> bool:
	passed = 0
	failed = 0

	print("")
	print("=== CTRL-004: ТЕСТЫ КАМЕРЫ ===")

	# Тест 1. Горизонтальная карта.
	_check(
		is_equal_approx(
			WorldCameraController.calculate_fit_scale(
				Vector2(1000, 500),
				Vector2(500, 500)
			),
			0.5
		),
		"Масштаб горизонтальной карты"
	)

	# Тест 2. Вертикальная карта.
	_check(
		is_equal_approx(
			WorldCameraController.calculate_fit_scale(
				Vector2(500, 1000),
				Vector2(500, 500)
			),
			0.5
		),
		"Масштаб вертикальной карты"
	)

	# Тест 3. Одинаковые пропорции.
	_check(
		is_equal_approx(
			WorldCameraController.calculate_fit_scale(
				Vector2(1000, 1000),
				Vector2(500, 500)
			),
			0.5
		),
		"Масштаб квадратной карты"
	)

	# Тест 4. Центрирование небольшой карты.
	_check(
		WorldCameraController.constrain_offset(
			Vector2.ZERO,
			Vector2(200, 200),
			Vector2(500, 500),
			1.0
		) == Vector2(150, 150),
		"Центрирование небольшой карты"
	)

	# Тест 5. Верхняя и левая границы.
	_check(
		WorldCameraController.constrain_offset(
			Vector2(100, 100),
			Vector2(1000, 1000),
			Vector2(500, 500),
			1.0
		) == Vector2.ZERO,
		"Ограничение верхней и левой границ"
	)

	# Тест 6. Нижняя и правая границы.
	_check(
		WorldCameraController.constrain_offset(
			Vector2(-1000, -1000),
			Vector2(1000, 1000),
			Vector2(500, 500),
			1.0
		) == Vector2(-500, -500),
		"Ограничение нижней и правой границ"
	)

	# Тест 7. Допустимое положение.
	_check(
		WorldCameraController.constrain_offset(
			Vector2(-200, -300),
			Vector2(1000, 1000),
			Vector2(500, 500),
			1.0
		) == Vector2(-200, -300),
		"Сохранение допустимой позиции"
	)

	# Тест 8. Масштабирование вокруг курсора.
	var anchor := Vector2(120, 180)
	var old_offset := Vector2(-200, -100)

	var new_offset: Vector2 = WorldCameraController.calculate_zoom_offset(
		old_offset,
		anchor,
		1.0,
		2.0
	)

	var old_world_point: Vector2 = (
		anchor - old_offset
	)

	var new_world_point: Vector2 = (
		anchor - new_offset
	) / 2.0

	_check(
		old_world_point.is_equal_approx(
			new_world_point
		),
		"Сохранение мировой точки под курсором"
	)

	# Тест 9. Минимальный масштаб.
	_check(
		is_equal_approx(
			WorldCameraController.clamp_zoom(
				0.01,
				0.2
			),
			0.2
		),
		"Ограничение минимального масштаба"
	)

	# Тест 10. Максимальный масштаб.
	_check(
		is_equal_approx(
			WorldCameraController.clamp_zoom(
				100.0,
				0.2
			),
			WorldCameraController.MAX_SCALE
		),
		"Ограничение максимального масштаба"
	)

	# Тест 11. Центрирование на персонаже.
	var character_position := Vector2(
		400,
		300
	)

	var viewport_size := Vector2(
		800,
		600
	)

	var focus_offset: Vector2 = WorldCameraController.calculate_center_offset(
		character_position,
		viewport_size,
		2.0
	)

	_check(
		(
			character_position * 2.0
			+ focus_offset
		).is_equal_approx(viewport_size / 2.0),
		"Центрирование на персонаже"
	)

	# Тест 12. Защита от некорректных размеров.
	_check(
		is_equal_approx(
			WorldCameraController.calculate_fit_scale(
				Vector2.ZERO,
				Vector2(800, 600)
			),
			1.0
		),
		"Защита от некорректных размеров"
	)

	print("")
	print("Пройдено: ", passed)
	print("Провалено: ", failed)
	print("========================================")
	print("")

	_test_follow_zoom()
	return failed == 0


func _test_follow_zoom() -> void:
	var controller := WorldCameraController.new()
	var registry := CharacterRegistry.new()
	var hero := registry.create_character()
	hero.position = Vector2(500, 500)
	controller.player_manager = PlayerManager.new(registry)
	controller.player_controller = PlayerController.new()
	var player := controller.player_manager.create_player()
	controller.player_id = player.id
	controller.player_manager.assign_character(player.id, hero.id)
	controller.world_renderer = WorldRenderer.new()
	controller._world_size = Vector2(1000, 1000)
	controller._viewport_size = Vector2(500, 500)
	controller._fit_scale = 0.5
	controller.toggle_follow()
	controller._zoom_at(Vector2(50, 50), 1.2)
	var center := controller.world_renderer.position + hero.position * controller.world_renderer.scale.x
	_check(controller._following and center.is_equal_approx(Vector2(250, 250)),
		"Зум сохраняет слежение и центрирование выбранного героя")
	controller._zoom_at(Vector2.ZERO, 10.0)
	_check(controller.player_controller.follow_controls and is_equal_approx(controller.world_renderer.scale.x, 5.0),
		"F3 сохраняет игровую мышь на новом пределе зума ×5")
	controller.toggle_follow()
	_check(not controller.player_controller.follow_controls, "Повторный F3 возвращает управление разработчика")
	controller.player_controller.free()
	controller.world_renderer.free()
	controller.free()


func _check(
	condition: bool,
	test_name: String
) -> void:
	if condition:
		passed += 1
		print("[OK] ", test_name)
	else:
		failed += 1
		push_error("[FAIL] " + test_name)
