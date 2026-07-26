extends SceneTree

const ARM_FIXTURE := "res://tests/fixtures/urdf/articulated_arm.urdf"
const MOBILE_FIXTURE := "res://tests/fixtures/urdf/mobile_robot.urdf"

var _failure_count := 0


func _initialize() -> void:
	call_deferred("_run_test")


func _run_test() -> void:
	var mobile := load(MOBILE_FIXTURE) as PackedScene
	var arm := load(ARM_FIXTURE) as PackedScene
	_expect_true(mobile != null, "editor importer should expose mobile URDF as PackedScene")
	_expect_true(arm != null, "editor importer should expose arm URDF as PackedScene")
	if mobile != null:
		var mobile_root := mobile.instantiate()
		_expect_equal(mobile_root.get_node("Links").get_child_count(), 3, "mobile imported links")
		_expect_equal(mobile_root.get_node("Joints").get_child_count(), 2, "mobile imported joints")
		mobile_root.free()
	if arm != null:
		var arm_root := arm.instantiate()
		_expect_equal(arm_root.get_node("Links").get_child_count(), 4, "arm imported links")
		_expect_equal(arm_root.get_node("Joints").get_child_count(), 3, "arm imported joints")
		arm_root.free()

	if _failure_count == 0:
		print("URDF_EDITOR_IMPORT_TEST_OK")
		quit(0)
		return
	printerr("URDF_EDITOR_IMPORT_TEST_FAILED: %d assertion(s) failed" % _failure_count)
	quit(1)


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
