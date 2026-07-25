extends SceneTree

const EXPECTED_MAIN_SCENE := "res://examples/empty_world/empty_world.tscn"
const EXPECTED_PHYSICS_ENGINE := "Jolt Physics"

var _failure_count := 0


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	_test_project_settings()
	_test_main_scene_contract()

	if _failure_count == 0:
		print("UNIT_TESTS_OK: 2 tests passed")
		quit(0)
		return

	printerr("UNIT_TESTS_FAILED: %d assertion(s) failed" % _failure_count)
	quit(1)


func _test_project_settings() -> void:
	_expect_equal(
		ProjectSettings.get_setting("application/run/main_scene"),
		EXPECTED_MAIN_SCENE,
		"the configured main scene should be the empty-world example",
	)
	_expect_equal(
		ProjectSettings.get_setting("physics/3d/physics_engine"),
		EXPECTED_PHYSICS_ENGINE,
		"Jolt should be the configured 3D physics engine",
	)


func _test_main_scene_contract() -> void:
	var packed_scene := load(EXPECTED_MAIN_SCENE) as PackedScene
	_expect_true(packed_scene != null, "the main scene should load")
	if packed_scene == null:
		return

	var scene := packed_scene.instantiate()
	_expect_equal(scene.name, "EmptyWorld", "the main scene should have a stable root name")
	_expect_true(scene.has_node("Camera3D"), "the main scene should include a camera")
	_expect_true(scene.has_node("Floor/CollisionShape3D"), "the main scene should include floor collision")
	_expect_true(scene.has_node("SimulationKernel"), "the main scene should include the simulation kernel")
	scene.free()


func _expect_equal(actual: Variant, expected: Variant, message: String) -> void:
	if actual == expected:
		return

	_failure_count += 1
	printerr("FAIL: %s (expected %s, got %s)" % [message, expected, actual])


func _expect_true(condition: bool, message: String) -> void:
	if condition:
		return

	_failure_count += 1
	printerr("FAIL: %s" % message)
