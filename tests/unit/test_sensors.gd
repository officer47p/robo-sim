extends SceneTree

const ContactSensorScript := preload("res://simulator/sensors/contact_sensor.gd")
const EncoderSensorScript := preload("res://simulator/sensors/wheel_encoder_sensor.gd")
const GroundTruthSensorScript := preload("res://simulator/sensors/ground_truth_pose_sensor.gd")
const ImuSensorScript := preload("res://simulator/sensors/imu_sensor.gd")
const JointStateSensorScript := preload("res://simulator/sensors/joint_state_sensor.gd")
const RobotScene := preload("res://simulator/robots/differential_drive_robot.tscn")

var _assertion_count := 0
var _failure_count := 0


class CountingSensor extends SimulationSensor:
	func _capture_sensor_data(_timestamp: float, _context: Dictionary) -> Dictionary:
		return {"value": apply_scalar_noise(0.0)}


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	_test_rate_and_monotonic_simulation_timestamps()
	_test_disabled_sensor_does_not_backfill()
	_test_seeded_noise_is_reproducible()
	_test_wheel_encoders_and_joint_state()
	_test_ground_truth_and_imu()
	_test_contact_sensor_schema()

	if _failure_count == 0:
		print("SENSOR_UNIT_TESTS_OK: %d assertions passed" % _assertion_count)
		quit(0)
		return

	printerr("SENSOR_UNIT_TESTS_FAILED: %d assertion(s) failed" % _failure_count)
	quit(1)


func _test_rate_and_monotonic_simulation_timestamps() -> void:
	var clock := _new_running_clock(0.01)
	var sensor := CountingSensor.new()
	sensor.history_capacity = 32
	_expect_equal(sensor.configure(20.0, 0.0, 0.0, 7), OK, "valid sensor config")
	sensor.simulation_initialize({"clock": clock})
	_advance_sensor(clock, sensor, 100)

	_expect_equal(sensor.measurement_count, 20, "20 Hz should emit 20 samples in one second")
	_expect_approx(
		sensor.measurement_history[0]["timestamp"],
		0.05,
		"the first sample should use its scheduled simulation time",
	)
	_expect_approx(
		sensor.measurement_history[-1]["timestamp"],
		1.0,
		"the last sample should land at one simulation second",
	)
	for index in range(1, sensor.measurement_history.size()):
		_expect_true(
			sensor.measurement_history[index]["timestamp"]
			> sensor.measurement_history[index - 1]["timestamp"],
			"sensor timestamps should be strictly monotonic",
		)
	sensor.free()


func _test_disabled_sensor_does_not_backfill() -> void:
	var clock := _new_running_clock(0.01)
	var sensor := CountingSensor.new()
	sensor.history_capacity = 32
	sensor.configure(20.0, 0.0, 0.0, 8)
	sensor.simulation_initialize({"clock": clock})
	_advance_sensor(clock, sensor, 50)
	_expect_equal(sensor.measurement_count, 10, "enabled sensor should publish")

	sensor.enabled = false
	_advance_sensor(clock, sensor, 50)
	_expect_equal(sensor.measurement_count, 10, "disabled sensor should stop publishing")

	sensor.enabled = true
	_advance_sensor(clock, sensor, 10)
	_expect_equal(sensor.measurement_count, 12, "reenabled sensor should resume without backfill")
	_expect_approx(
		sensor.last_measurement["timestamp"],
		1.1,
		"reenabled sensor should follow the current schedule",
	)
	sensor.free()


func _test_seeded_noise_is_reproducible() -> void:
	var first_clock := _new_running_clock(0.01)
	var second_clock := _new_running_clock(0.01)
	var first_sensor := CountingSensor.new()
	var second_sensor := CountingSensor.new()
	first_sensor.history_capacity = 8
	second_sensor.history_capacity = 8
	first_sensor.configure(100.0, 0.4, 0.2, 42)
	second_sensor.configure(100.0, 0.4, 0.2, 42)
	first_sensor.simulation_initialize({"clock": first_clock})
	second_sensor.simulation_initialize({"clock": second_clock})
	for _step in 5:
		first_clock.advance()
		second_clock.advance()
		first_sensor.simulation_after_step({"clock": first_clock})
		second_sensor.simulation_after_step({"clock": second_clock})

	var first_values: Array[float] = []
	var second_values: Array[float] = []
	for measurement in first_sensor.measurement_history:
		first_values.append(measurement["data"]["value"])
	for measurement in second_sensor.measurement_history:
		second_values.append(measurement["data"]["value"])
	_expect_equal(first_values, second_values, "equal seeds should reproduce identical noise")
	_expect_true(first_values[0] != 0.4, "nonzero noise should perturb the configured bias")

	first_clock.reset()
	first_clock.start()
	first_sensor.simulation_reset({"clock": first_clock})
	_advance_sensor(first_clock, first_sensor, 5)
	var reset_values: Array[float] = []
	for measurement in first_sensor.measurement_history:
		reset_values.append(measurement["data"]["value"])
	_expect_equal(first_values, reset_values, "sensor reset should rewind the seeded noise sequence")
	first_sensor.free()
	second_sensor.free()


func _test_wheel_encoders_and_joint_state() -> void:
	var robot := RobotScene.instantiate() as DifferentialDriveRobot
	get_root().add_child(robot)
	var left_joint: RobotJoint = robot.get_node("DriveController/LeftWheelJoint")
	var right_joint: RobotJoint = robot.get_node("DriveController/RightWheelJoint")
	left_joint.update_state(TAU, 2.0)
	right_joint.update_state(-TAU * 0.5, -1.0)

	var clock := _new_running_clock(0.1)
	var encoder = EncoderSensorScript.new()
	encoder.history_capacity = 2
	encoder.ticks_per_revolution = 2048
	encoder.set_robot(robot)
	encoder.configure(10.0, 0.0, 0.0, 10)
	encoder.simulation_initialize({"clock": clock})
	clock.advance()
	encoder.simulation_after_step({"clock": clock})
	var encoder_data: Dictionary = encoder.last_measurement["data"]
	_expect_equal(encoder_data["left_ticks"], 2048, "one left revolution should map to encoder ticks")
	_expect_equal(
		encoder_data["right_ticks"],
		-1024,
		"half a reverse revolution should map to negative ticks",
	)
	_expect_approx(encoder_data["left_velocity"], 2.0, "encoder should expose left velocity")

	var joint_sensor = JointStateSensorScript.new()
	joint_sensor.set_robot(robot)
	joint_sensor.configure(10.0, 0.0, 0.0, 11)
	joint_sensor.simulation_initialize({"clock": clock})
	clock.reset()
	clock.start()
	clock.advance()
	joint_sensor.simulation_after_step({"clock": clock})
	var joints: Array = joint_sensor.last_measurement["data"]["joints"]
	_expect_equal(joints.size(), 2, "joint-state sensor should publish both wheels")
	_expect_equal(joints[0]["name"], "left_wheel_joint", "joint order should be stable")
	_expect_approx(joints[1]["position"], -TAU * 0.5, "joint position should match robot state")

	encoder.free()
	joint_sensor.free()
	robot.queue_free()


func _test_ground_truth_and_imu() -> void:
	var body := RigidBody3D.new()
	body.position = Vector3(1.0, 2.0, 3.0)
	get_root().add_child(body)
	var clock := _new_running_clock(0.1)

	var pose_sensor = GroundTruthSensorScript.new()
	pose_sensor.set_target(body)
	pose_sensor.configure(10.0, 0.0, 0.0, 12)
	pose_sensor.simulation_initialize({"clock": clock})

	var imu_sensor = ImuSensorScript.new()
	imu_sensor.set_target(body)
	imu_sensor.configure(10.0, 0.0, 0.0, 13)
	imu_sensor.simulation_initialize({"clock": clock})

	body.linear_velocity = Vector3(0.0, 0.0, -1.0)
	body.angular_velocity = Vector3(0.0, 2.0, 0.0)
	clock.advance()
	var context := {"clock": clock}
	pose_sensor.simulation_after_step(context)
	imu_sensor.simulation_after_step(context)

	_expect_equal(
		pose_sensor.last_measurement["data"]["position"],
		Vector3(1.0, 2.0, 3.0),
		"ground-truth sensor should expose global position",
	)
	_expect_approx(
		imu_sensor.last_measurement["data"]["linear_acceleration"].z,
		-10.0,
		"IMU should approximate velocity change over sample time",
	)
	_expect_approx(
		imu_sensor.last_measurement["data"]["angular_velocity"].y,
		2.0,
		"IMU should expose body-frame angular velocity",
	)
	pose_sensor.free()
	imu_sensor.free()
	body.queue_free()


func _test_contact_sensor_schema() -> void:
	var body := RigidBody3D.new()
	body.contact_monitor = true
	body.max_contacts_reported = 4
	get_root().add_child(body)
	var clock := _new_running_clock(0.1)
	var sensor = ContactSensorScript.new()
	sensor.set_target(body)
	sensor.configure(10.0, 0.0, 0.0, 14)
	sensor.simulation_initialize({"clock": clock})
	clock.advance()
	sensor.simulation_after_step({"clock": clock})

	var data: Dictionary = sensor.last_measurement["data"]
	_expect_equal(data["contact_count"], 0, "isolated body should have no contacts")
	_expect_equal(data["contacts"], [], "isolated body should publish an empty contact list")
	sensor.free()
	body.queue_free()


func _new_running_clock(fixed_delta: float) -> SimulationClock:
	var clock := SimulationClock.new()
	clock.configure_fixed_delta(fixed_delta)
	clock.start()
	return clock


func _advance_sensor(clock: SimulationClock, sensor: SimulationSensor, steps: int) -> void:
	for _step in steps:
		clock.advance()
		sensor.simulation_after_step({"clock": clock})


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
