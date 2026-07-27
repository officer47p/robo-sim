extends SceneTree

const RobotScene := preload("res://simulator/robots/differential_drive_robot.tscn")

var _assertion_count := 0
var _failure_count := 0


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	_test_coordinate_conversion()
	_test_request_validation_and_discovery()
	_test_snapshot_and_commands()
	_test_lifecycle_and_reset_epoch()

	if _failure_count == 0:
		print("BRIDGE_PROTOCOL_UNIT_TESTS_OK: %d assertions passed" % _assertion_count)
		quit(0)
		return

	printerr("BRIDGE_PROTOCOL_UNIT_TESTS_FAILED: %d assertion(s) failed" % _failure_count)
	quit(1)


func _test_coordinate_conversion() -> void:
	_expect_vector_approx(
		BridgeCoordinates.godot_to_ros_vector(Vector3(1.0, 2.0, 3.0)),
		Vector3(-3.0, -1.0, 2.0),
		"Godot vectors should convert to ROS REP-103 axes",
	)
	_expect_vector_approx(
		BridgeCoordinates.godot_to_ros_vector(Vector3.FORWARD),
		Vector3.RIGHT,
		"Godot forward should become ROS forward",
	)
	_expect_vector_approx(
		BridgeCoordinates.godot_to_ros_vector(Vector3.UP),
		Vector3.BACK,
		"Godot up should become ROS +Z",
	)
	var identity := BridgeCoordinates.godot_to_ros_basis(Basis.IDENTITY)
	_expect_true(identity.is_equal_approx(Basis.IDENTITY), "identity orientation should stay identity")
	var godot_yaw := Basis(Vector3.UP, PI * 0.5)
	var ros_yaw := BridgeCoordinates.godot_to_ros_basis(godot_yaw)
	_expect_vector_approx(
		ros_yaw * Vector3.RIGHT,
		Vector3.UP,
		"Godot positive yaw should become ROS positive yaw",
	)
	var optical := BridgeCoordinates.godot_camera_to_ros_optical_transform(
		Transform3D.IDENTITY
	)
	_expect_vector_approx(
		optical.basis * Vector3.BACK,
		Vector3.RIGHT,
		"ROS optical forward should align with base forward",
	)


func _test_request_validation_and_discovery() -> void:
	var fixture := _new_protocol_fixture()
	var protocol: BridgeProtocol = fixture["protocol"]
	var invalid_type := protocol.handle_request([])
	_expect_error(invalid_type, "invalid_request", "non-object request")
	var invalid_version := protocol.handle_request({"args": {}, "id": 1, "op": "hello", "version": 2})
	_expect_error(invalid_version, "unsupported_version", "unsupported protocol version")
	var missing_id := protocol.handle_request({"args": {}, "op": "hello", "version": 1})
	_expect_error(missing_id, "invalid_request", "request id is required")
	var unknown := protocol.handle_request({"args": {}, "id": "a", "op": "missing", "version": 1})
	_expect_error(unknown, "unknown_operation", "unknown operation")

	var hello := protocol.handle_request({"args": {}, "id": 2, "op": "hello", "version": 1})
	_expect_true(hello["ok"], "hello should succeed")
	_expect_equal(hello["id"], 2, "response should echo request id")
	_expect_equal(hello["result"]["protocol_version"], 1, "hello protocol version")
	_expect_true(hello["result"]["capabilities"]["twist"], "native robot supports twist")
	_expect_true(hello["result"]["capabilities"]["joint_velocity"], "native wheel commands")
	_expect_equal(
		hello["result"]["channels"],
		["camera", "clock", "scan", "state"],
		"channel discovery should be stable",
	)

	var channels := protocol.validate_channels(["state", "clock", "state"])
	_expect_true(channels["ok"], "supported subscription channels should validate")
	_expect_equal(channels["channels"], ["clock", "state"], "channels should deduplicate and sort")
	_expect_true(
		not protocol.validate_channels(["unknown"])["ok"],
		"unknown subscription channels should fail",
	)
	_free_protocol_fixture(fixture)


func _test_snapshot_and_commands() -> void:
	var fixture := _new_protocol_fixture()
	var protocol: BridgeProtocol = fixture["protocol"]
	var robot: DifferentialDriveRobot = fixture["robot"]
	robot.global_position = Vector3(1.0, 2.0, 3.0)
	robot.linear_velocity = Vector3(4.0, 5.0, 6.0)
	robot.angular_velocity = Vector3(0.1, 0.2, 0.3)

	var snapshot_response := protocol.handle_request(
		{"args": {}, "id": 3, "op": "snapshot", "version": 1}
	)
	var snapshot: Dictionary = snapshot_response["result"]
	_expect_equal(snapshot["robot"]["entity_id"], "robot.base", "snapshot entity id")
	_expect_float_array_approx(
		snapshot["robot"]["pose"]["translation"],
		[-3.0, -1.0, 2.0],
		"snapshot pose axes",
	)
	_expect_float_array_approx(
		snapshot["robot"]["twist"]["linear"],
		[-6.0, -4.0, 5.0],
		"snapshot linear velocity axes",
	)
	_expect_equal(snapshot["joints"].size(), 2, "snapshot should include both native wheel joints")
	_expect_equal(snapshot["frames"][0]["parent"], "odom", "base transform parent")
	_expect_equal(snapshot["frames"][0]["child"], "base_link", "base transform child")
	_expect_true(snapshot["sensors"]["scan"] == null, "no LiDAR fixture should yield null scan")

	var twist := protocol.handle_request(
		{
			"args": {"angular": 20.0, "linear": 20.0, "robot": "robot.base"},
			"id": 4,
			"op": "set_twist",
			"version": 1,
		}
	)
	_expect_true(twist["ok"], "twist command should succeed")
	_expect_approx(twist["result"]["command"]["linear"], 0.8, "linear command should clamp")
	_expect_approx(twist["result"]["command"]["angular"], 3.0, "angular command should clamp")

	var joint_command := protocol.handle_request(
		{
			"args": {
				"robot": "differential_drive_robot",
				"targets": {"left_wheel_joint": 2.5, "right_wheel_joint": -1.5},
			},
			"id": 5,
			"op": "set_joint_velocities",
			"version": 1,
		}
	)
	_expect_true(joint_command["ok"], "native joint velocity command should succeed")
	var wheel_state: Dictionary = robot.get_robot_state()["wheel_state"]
	_expect_approx(
		wheel_state["left"]["actuator"]["target_velocity"],
		2.5,
		"left wheel velocity target",
	)
	_expect_approx(
		wheel_state["right"]["actuator"]["target_velocity"],
		-1.5,
		"right wheel velocity target",
	)

	var unknown_robot := protocol.handle_request(
		{
			"args": {"angular": 0.0, "linear": 0.0, "robot": "missing"},
			"id": 6,
			"op": "set_twist",
			"version": 1,
		}
	)
	_expect_error(unknown_robot, "unknown_robot", "unknown robot command")
	var unknown_joint := protocol.handle_request(
		{
			"args": {"robot": "robot.base", "targets": {"shoulder": 1.0}},
			"id": 7,
			"op": "set_joint_velocities",
			"version": 1,
		}
	)
	_expect_error(unknown_joint, "unknown_joint", "unknown joint command")
	_free_protocol_fixture(fixture)


func _test_lifecycle_and_reset_epoch() -> void:
	var fixture := _new_protocol_fixture()
	var protocol: BridgeProtocol = fixture["protocol"]
	var kernel: SimulationKernel = fixture["kernel"]
	var robot: DifferentialDriveRobot = fixture["robot"]

	var pause := protocol.handle_request({"args": {}, "id": 8, "op": "pause", "version": 1})
	_expect_true(pause["ok"], "running simulation should pause")
	_expect_equal(pause["result"]["clock"]["state"], "paused", "paused clock state")
	var step := protocol.handle_request(
		{"args": {}, "id": 9, "op": "single_step", "version": 1}
	)
	_expect_true(step["ok"], "paused simulation should accept single step")
	_expect_equal(step["result"]["accepted_step_count"], 1, "accepted step target")

	robot.global_position = Vector3(9.0, 9.0, 9.0)
	var reset := protocol.handle_request({"args": {}, "id": 10, "op": "reset", "version": 1})
	_expect_true(reset["ok"], "initialized simulation should reset")
	_expect_equal(reset["result"]["reset_epoch"], 1, "reset should advance epoch")
	_expect_equal(reset["result"]["clock"]["step_count"], 0, "reset step count")
	_expect_approx(reset["result"]["clock"]["simulation_time"], 0.0, "reset simulation time")
	_expect_equal(reset["result"]["clock"]["state"], "paused", "reset should preserve pause state")
	_expect_vector_approx(robot.global_position, Vector3.ZERO, "reset should restore robot pose")

	var resume_after_reset := protocol.handle_request(
		{"args": {}, "id": 11, "op": "resume", "version": 1}
	)
	_expect_true(resume_after_reset["ok"], "paused reset should remain resumable")
	var second_reset := protocol.handle_request(
		{"args": {}, "id": 12, "op": "reset", "version": 1}
	)
	_expect_true(second_reset["ok"], "running simulation should reset")
	_expect_equal(second_reset["result"]["reset_epoch"], 2, "second reset epoch")
	_expect_equal(
		second_reset["result"]["clock"]["state"],
		"running",
		"reset should preserve running state",
	)
	var second_pause := protocol.handle_request(
		{"args": {}, "id": 12, "op": "pause", "version": 1}
	)
	_expect_true(second_pause["ok"], "restarted simulation should pause")
	_free_protocol_fixture(fixture)


func _new_protocol_fixture() -> Dictionary:
	var robot := RobotScene.instantiate() as DifferentialDriveRobot
	get_root().add_child(robot)
	var kernel := SimulationKernel.new()
	kernel.auto_initialize = false
	get_root().add_child(kernel)
	kernel.configure(0.01, SimulationKernel.RunMode.REAL_TIME, 1)
	kernel.initialize_simulation()
	kernel.start_simulation()
	var protocol := BridgeProtocol.new()
	protocol.configure(kernel, robot)
	return {"kernel": kernel, "protocol": protocol, "robot": robot}


func _free_protocol_fixture(fixture: Dictionary) -> void:
	var kernel: SimulationKernel = fixture["kernel"]
	kernel.shutdown_simulation()
	kernel.free()
	var robot: DifferentialDriveRobot = fixture["robot"]
	robot.free()


func _expect_error(response: Dictionary, code: String, message: String) -> void:
	_expect_true(not response["ok"], "%s should fail" % message)
	_expect_equal(response["error"]["code"], code, "%s error code" % message)


func _expect_equal(actual: Variant, expected: Variant, message: String) -> void:
	_assertion_count += 1
	if actual == expected:
		return
	_failure_count += 1
	printerr("FAIL: %s (expected %s, got %s)" % [message, expected, actual])


func _expect_approx(actual: float, expected: float, message: String) -> void:
	_assertion_count += 1
	if is_equal_approx(actual, expected):
		return
	_failure_count += 1
	printerr("FAIL: %s (expected %f, got %f)" % [message, expected, actual])


func _expect_vector_approx(actual: Vector3, expected: Vector3, message: String) -> void:
	_assertion_count += 1
	if actual.is_equal_approx(expected):
		return
	_failure_count += 1
	printerr("FAIL: %s (expected %s, got %s)" % [message, expected, actual])


func _expect_float_array_approx(actual: Array, expected: Array, message: String) -> void:
	_assertion_count += 1
	if actual.size() == expected.size():
		var matches := true
		for index in actual.size():
			if not is_equal_approx(float(actual[index]), float(expected[index])):
				matches = false
				break
		if matches:
			return
	_failure_count += 1
	printerr("FAIL: %s (expected %s, got %s)" % [message, expected, actual])


func _expect_true(condition: bool, message: String) -> void:
	_assertion_count += 1
	if condition:
		return
	_failure_count += 1
	printerr("FAIL: %s" % message)
