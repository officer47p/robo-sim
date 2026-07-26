extends SceneTree

const LidarSensorScript := preload("res://simulator/sensors/raycast_lidar_sensor.gd")

var _assertion_count := 0
var _failure_count := 0


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	_test_partial_field_of_view_includes_endpoints()
	_test_full_rotation_does_not_duplicate_endpoint()
	_test_configuration_validation()

	if _failure_count == 0:
		print("LIDAR_UNIT_TESTS_OK: %d assertions passed" % _assertion_count)
		quit(0)
		return

	printerr("LIDAR_UNIT_TESTS_FAILED: %d assertion(s) failed" % _failure_count)
	quit(1)


func _test_partial_field_of_view_includes_endpoints() -> void:
	var sensor = LidarSensorScript.new()
	_expect_equal(
		sensor.configure_lidar(180.0, 45.0, 0.1, 10.0, 5),
		OK,
		"a valid partial scan should configure",
	)
	var angles: PackedFloat32Array = sensor.get_scan_angles()
	_expect_equal(angles.size(), 5, "a 180 degree scan at 45 degrees should use five rays")
	_expect_approx(rad_to_deg(angles[0]), -90.0, "partial scan should include its left endpoint")
	_expect_approx(rad_to_deg(angles[2]), 0.0, "partial scan should include forward")
	_expect_approx(rad_to_deg(angles[-1]), 90.0, "partial scan should include its right endpoint")
	_expect_vector_approx(
		sensor.get_local_ray_direction(2),
		Vector3.FORWARD,
		"zero degrees should point along Godot forward",
	)
	_expect_equal(sensor.collision_mask, 5, "collision mask should be retained")
	sensor.free()


func _test_full_rotation_does_not_duplicate_endpoint() -> void:
	var sensor = LidarSensorScript.new()
	_expect_equal(
		sensor.configure_lidar(360.0, 90.0, 0.2, 8.0, 1),
		OK,
		"a full scan should configure",
	)
	var angles: PackedFloat32Array = sensor.get_scan_angles()
	_expect_equal(angles.size(), 4, "a full scan should not duplicate the first direction")
	_expect_approx(rad_to_deg(angles[0]), -180.0, "full scan should begin at negative half-FOV")
	_expect_approx(rad_to_deg(angles[-1]), 90.0, "full scan should end one increment early")
	_expect_true(
		not sensor.get_local_ray_direction(0).is_equal_approx(
			sensor.get_local_ray_direction(angles.size() - 1)
		),
		"full scan endpoints should be distinct",
	)
	sensor.free()


func _test_configuration_validation() -> void:
	var sensor = LidarSensorScript.new()
	_expect_equal(
		sensor.configure_lidar(0.0, 1.0, 0.1, 10.0, 1),
		ERR_INVALID_PARAMETER,
		"field of view must be positive",
	)
	_expect_equal(
		sensor.configure_lidar(361.0, 1.0, 0.1, 10.0, 1),
		ERR_INVALID_PARAMETER,
		"field of view must not exceed one revolution",
	)
	_expect_equal(
		sensor.configure_lidar(180.0, 0.0, 0.1, 10.0, 1),
		ERR_INVALID_PARAMETER,
		"angular resolution must be positive",
	)
	_expect_equal(
		sensor.configure_lidar(100.0, 30.0, 0.1, 10.0, 1),
		ERR_INVALID_PARAMETER,
		"field of view must contain an integral number of increments",
	)
	_expect_equal(
		sensor.configure_lidar(180.0, 1.0, -0.1, 10.0, 1),
		ERR_INVALID_PARAMETER,
		"minimum range must not be negative",
	)
	_expect_equal(
		sensor.configure_lidar(180.0, 1.0, 10.0, 10.0, 1),
		ERR_INVALID_PARAMETER,
		"maximum range must exceed minimum range",
	)
	_expect_equal(
		sensor.configure_lidar(180.0, 1.0, 0.1, 10.0, 0),
		ERR_INVALID_PARAMETER,
		"collision mask must include at least one layer",
	)
	sensor.free()


func _expect_equal(actual: Variant, expected: Variant, message: String) -> void:
	_assertion_count += 1
	if actual == expected:
		return

	_failure_count += 1
	printerr("FAIL: %s (expected %s, got %s)" % [message, expected, actual])


func _expect_approx(
	actual: float,
	expected: float,
	message: String,
	tolerance := 0.0001,
) -> void:
	_assertion_count += 1
	if absf(actual - expected) <= tolerance:
		return

	_failure_count += 1
	printerr("FAIL: %s (expected %f, got %f)" % [message, expected, actual])


func _expect_vector_approx(actual: Vector3, expected: Vector3, message: String) -> void:
	_assertion_count += 1
	if actual.is_equal_approx(expected):
		return

	_failure_count += 1
	printerr("FAIL: %s (expected %s, got %s)" % [message, expected, actual])


func _expect_true(condition: bool, message: String) -> void:
	_assertion_count += 1
	if condition:
		return

	_failure_count += 1
	printerr("FAIL: %s" % message)
