extends SceneTree

const ActuatorScript := preload("res://simulator/robots/wheel_velocity_actuator.gd")
const KinematicsScript := preload("res://simulator/robots/differential_drive_kinematics.gd")
const LinkScript := preload("res://simulator/robots/robot_link.gd")
const JointScript := preload("res://simulator/robots/robot_joint.gd")

var _assertion_count := 0
var _failure_count := 0


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	_test_reusable_link_and_joint_state()
	_test_differential_drive_kinematics()
	_test_wheel_velocity_limits()
	_test_motor_response_and_stable_stop()
	_test_repeated_actuator_inputs_match()

	if _failure_count == 0:
		print("DIFFERENTIAL_DRIVE_UNIT_TESTS_OK: %d assertions passed" % _assertion_count)
		quit(0)
		return

	printerr("DIFFERENTIAL_DRIVE_UNIT_TESTS_FAILED: %d assertion(s) failed" % _failure_count)
	quit(1)


func _test_reusable_link_and_joint_state() -> void:
	var link = LinkScript.new()
	link.link_name = "base_link"
	_expect_equal(link.link_name, "base_link", "links should expose a robotics name")

	var joint = JointScript.new()
	joint.joint_name = "left_wheel_joint"
	joint.update_state(1.25, 3.5, 0.4)
	_expect_approx(joint.position, 1.25, "joints should expose position")
	_expect_approx(joint.velocity, 3.5, "joints should expose velocity")
	_expect_approx(joint.effort, 0.4, "joints should expose effort")
	link.free()
	joint.free()


func _test_differential_drive_kinematics() -> void:
	var kinematics = KinematicsScript.new()
	_expect_equal(kinematics.configure(0.1, 0.5, 20.0), OK, "valid geometry should configure")

	var forward_targets: Vector2 = kinematics.wheel_targets(0.5, 0.0)
	_expect_approx(forward_targets.x, 5.0, "forward motion should drive the left wheel forward")
	_expect_approx(forward_targets.y, 5.0, "forward motion should drive the right wheel forward")

	var reverse_targets: Vector2 = kinematics.wheel_targets(-0.5, 0.0)
	_expect_approx(reverse_targets.x, -5.0, "reverse motion should reverse the left wheel")
	_expect_approx(reverse_targets.y, -5.0, "reverse motion should reverse the right wheel")

	var rotation_targets: Vector2 = kinematics.wheel_targets(0.0, 2.0)
	_expect_approx(rotation_targets.x, -5.0, "positive rotation should reverse the left wheel")
	_expect_approx(rotation_targets.y, 5.0, "positive rotation should advance the right wheel")

	var recovered_twist: Vector2 = kinematics.chassis_twist(5.0, 5.0)
	_expect_approx(recovered_twist.x, 0.5, "equal wheels should recover linear velocity")
	_expect_approx(recovered_twist.y, 0.0, "equal wheels should recover zero angular velocity")

	kinematics.configure(0.1, 0.5, 3.0)
	var limited_targets: Vector2 = kinematics.wheel_targets(1.0, 0.0)
	_expect_approx(limited_targets.x, 3.0, "left target should obey the wheel velocity limit")
	_expect_approx(limited_targets.y, 3.0, "right target should obey the wheel velocity limit")


func _test_wheel_velocity_limits() -> void:
	var actuator = ActuatorScript.new()
	_expect_equal(actuator.configure(4.0, 10.0, 0.0), OK, "valid actuator limits should configure")
	actuator.set_velocity_command(10.0)
	_expect_approx(actuator.target_velocity, 4.0, "commands should clamp to maximum velocity")
	actuator.advance(0.1)
	_expect_approx(actuator.current_velocity, 1.0, "acceleration should be limited per step")
	actuator.advance(0.1)
	_expect_approx(actuator.current_velocity, 2.0, "limited acceleration should be repeatable")

	actuator.set_velocity_command(-10.0)
	_expect_approx(actuator.target_velocity, -4.0, "negative commands should clamp symmetrically")
	actuator.advance(0.1)
	_expect_approx(actuator.current_velocity, 1.0, "deceleration should obey the same limit")
	actuator.free()


func _test_motor_response_and_stable_stop() -> void:
	var actuator = ActuatorScript.new()
	actuator.configure(8.0, 100.0, 0.25)
	actuator.set_velocity_command(6.0)
	actuator.advance(0.02)
	_expect_true(
		actuator.current_velocity > 0.0 and actuator.current_velocity < 6.0,
		"motor response should approach rather than jump to the target",
	)
	for _step in 200:
		actuator.advance(0.02)
	_expect_approx(actuator.current_velocity, 6.0, "motor response should converge to its target", 0.001)

	actuator.set_velocity_command(0.0)
	for _step in 250:
		actuator.advance(0.02)
	_expect_approx(actuator.current_velocity, 0.0, "zero command should reach a stable stop", 0.0001)
	actuator.advance(0.02)
	_expect_approx(actuator.current_velocity, 0.0, "a stopped actuator should remain stopped")
	actuator.free()


func _test_repeated_actuator_inputs_match() -> void:
	var first_result := _run_actuator_sequence()
	var second_result := _run_actuator_sequence()
	_expect_equal(first_result, second_result, "identical actuator inputs should reproduce exactly")


func _run_actuator_sequence() -> Array[float]:
	var actuator = ActuatorScript.new()
	actuator.configure(12.0, 24.0, 0.15)
	var samples: Array[float] = []
	for command in [5.0, 5.0, -3.0, -3.0, 0.0, 0.0]:
		actuator.set_velocity_command(command)
		for _step in 5:
			actuator.advance(0.01)
			samples.append(actuator.current_velocity)
	actuator.free()
	return samples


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
	tolerance := 0.000001,
) -> void:
	_assertion_count += 1
	if absf(actual - expected) <= tolerance:
		return

	_failure_count += 1
	printerr("FAIL: %s (expected %f, got %f)" % [message, expected, actual])


func _expect_true(condition: bool, message: String) -> void:
	_assertion_count += 1
	if condition:
		return

	_failure_count += 1
	printerr("FAIL: %s" % message)
