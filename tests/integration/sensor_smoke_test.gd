extends Node3D

const DISABLE_JOINT_STEP := 50
const STOP_ROBOT_STEP := 100
const COMPLETE_STEP := 150

@onready var contact_sensor: ContactSensor = $DifferentialDriveRobot/Sensors/Contact
@onready var encoder_sensor: WheelEncoderSensor = $DifferentialDriveRobot/Sensors/WheelEncoder
@onready var imu_sensor: ImuSensor = $DifferentialDriveRobot/Sensors/Imu
@onready var joint_sensor: JointStateSensor = $DifferentialDriveRobot/Sensors/JointState
@onready var pose_sensor: GroundTruthPoseSensor = $DifferentialDriveRobot/Sensors/GroundTruthPose
@onready var robot: DifferentialDriveRobot = $DifferentialDriveRobot
@onready var simulation_kernel: SimulationKernel = $SimulationKernel

var _initial_position := Vector3.ZERO
var _peak_imu_acceleration := 0.0


func _ready() -> void:
	_initial_position = robot.global_position
	imu_sensor.measurement_published.connect(_on_imu_measurement)
	var configure_result := simulation_kernel.configure(
		0.02,
		SimulationKernel.RunMode.REAL_TIME,
		1,
	)
	if configure_result != OK or not simulation_kernel.initialize_simulation():
		_fail("simulation initialization failed")
		return

	simulation_kernel.step_completed.connect(_on_step_completed)
	robot.set_twist_command(0.5, 0.0)
	if not simulation_kernel.start_simulation():
		_fail("simulation start failed")


func _on_imu_measurement(measurement: Dictionary) -> void:
	var acceleration: Vector3 = measurement["data"]["linear_acceleration"]
	_peak_imu_acceleration = maxf(_peak_imu_acceleration, acceleration.length())


func _on_step_completed(step_count: int, _simulation_time: float) -> void:
	match step_count:
		DISABLE_JOINT_STEP:
			joint_sensor.enabled = false
		STOP_ROBOT_STEP:
			joint_sensor.enabled = true
			robot.set_twist_command(0.0, 0.0)
		COMPLETE_STEP:
			_evaluate()


func _evaluate() -> void:
	var encoder_data: Dictionary = encoder_sensor.last_measurement["data"]
	var robot_wheels: Dictionary = robot.get_robot_state()["wheel_state"]
	var left_joint: Dictionary = robot_wheels["left"]["joint"]
	var right_joint: Dictionary = robot_wheels["right"]["joint"]
	var traveled_distance := robot.global_position.distance_to(_initial_position)
	var contact_count: int = contact_sensor.last_measurement["data"]["contact_count"]
	var passed := (
		encoder_sensor.measurement_count == 150
		and joint_sensor.measurement_count == 50
		and pose_sensor.measurement_count == 60
		and imu_sensor.measurement_count == 150
		and contact_sensor.measurement_count == 30
		and _history_is_monotonic(encoder_sensor.measurement_history)
		and _history_is_monotonic(joint_sensor.measurement_history)
		and _history_is_monotonic(pose_sensor.measurement_history)
		and _history_is_monotonic(imu_sensor.measurement_history)
		and _history_is_monotonic(contact_sensor.measurement_history)
		and absf(encoder_data["left_position"] - left_joint["position"]) < 0.000001
		and absf(encoder_data["right_position"] - right_joint["position"]) < 0.000001
		and absf(encoder_data["left_ticks"] - encoder_data["right_ticks"]) <= 1
		and traveled_distance > 0.25
		and _peak_imu_acceleration > 0.2
		and contact_count > 0
	)

	print(
		(
			"SENSOR_SMOKE_SUMMARY encoder=%d joint=%d pose=%d imu=%d contact=%d "
			+ "distance=%.4f peak_acceleration=%.4f contacts=%d"
		)
		% [
			encoder_sensor.measurement_count,
			joint_sensor.measurement_count,
			pose_sensor.measurement_count,
			imu_sensor.measurement_count,
			contact_sensor.measurement_count,
			traveled_distance,
			_peak_imu_acceleration,
			contact_count,
		]
	)
	simulation_kernel.shutdown_simulation()
	if passed:
		print("SENSOR_SMOKE_TEST_OK")
		get_tree().quit(0)
	else:
		_fail("sensor measurements fell outside expected values")


func _history_is_monotonic(history: Array[Dictionary]) -> bool:
	for index in range(1, history.size()):
		if history[index]["timestamp"] <= history[index - 1]["timestamp"]:
			return false
	return true


func _fail(message: String) -> void:
	printerr("SENSOR_SMOKE_TEST_FAILED: %s" % message)
	get_tree().quit(1)
