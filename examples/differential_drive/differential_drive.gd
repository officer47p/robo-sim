extends Node3D

const ROBOT_SMOKE_TEST_ARGUMENT := "--robot-smoke-test"
const FORWARD_END_STEP := 60
const REVERSE_END_STEP := 120
const ROTATION_END_STEP := 200
const STOP_END_STEP := 280
const REPEAT_TOLERANCE := 0.03

@export var keyboard_angular_speed := 1.8
@export var keyboard_linear_speed := 0.6

@onready var robot: DifferentialDriveRobot = $DifferentialDriveRobot
@onready var simulation_kernel: SimulationKernel = $SimulationKernel

var _cycle_index := 0
var _cycle_metrics: Array[Dictionary] = []
var _cycle_start_transform := Transform3D.IDENTITY
var _forward_peak := 0.0
var _rotation_start := 0.0
var _smoke_test_active := false


func _ready() -> void:
	_smoke_test_active = ROBOT_SMOKE_TEST_ARGUMENT in OS.get_cmdline_user_args()
	var configure_result := simulation_kernel.configure(
		0.02,
		SimulationKernel.RunMode.REAL_TIME,
		1,
	)
	if configure_result != OK or not simulation_kernel.initialize_simulation():
		printerr("ROBOT_SMOKE_TEST_FAILED: simulation initialization failed")
		get_tree().quit(1)
		return

	if _smoke_test_active:
		simulation_kernel.step_completed.connect(_on_smoke_step_completed)
		_start_smoke_cycle()
	else:
		simulation_kernel.start_simulation()


func _process(_delta: float) -> void:
	if _smoke_test_active:
		return

	var linear_input := 0.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		linear_input += 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		linear_input -= 1.0

	var angular_input := 0.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		angular_input += 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		angular_input -= 1.0

	robot.set_twist_command(
		linear_input * keyboard_linear_speed,
		angular_input * keyboard_angular_speed,
	)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_tree().quit()
		return
	if not event.pressed or event.echo:
		return

	match event.physical_keycode:
		KEY_SPACE:
			if simulation_kernel.clock.state == SimulationClock.State.RUNNING:
				simulation_kernel.pause_simulation()
			elif simulation_kernel.clock.state == SimulationClock.State.PAUSED:
				simulation_kernel.resume_simulation()
		KEY_N:
			simulation_kernel.single_step_simulation()
		KEY_R:
			simulation_kernel.reset_simulation()
		KEY_ENTER:
			simulation_kernel.start_simulation()


func _start_smoke_cycle() -> void:
	_cycle_start_transform = robot.global_transform
	_forward_peak = 0.0
	_rotation_start = 0.0
	robot.set_twist_command(0.6, 0.0)
	if not simulation_kernel.start_simulation():
		printerr("ROBOT_SMOKE_TEST_FAILED: could not start cycle")
		get_tree().quit(1)


func _on_smoke_step_completed(step_count: int, _simulation_time: float) -> void:
	match step_count:
		FORWARD_END_STEP:
			_forward_peak = _forward_distance()
			robot.set_twist_command(-0.4, 0.0)
		REVERSE_END_STEP:
			_rotation_start = robot.rotation.y
			robot.set_twist_command(0.0, 1.5)
		ROTATION_END_STEP:
			robot.set_twist_command(0.0, 0.0)
		STOP_END_STEP:
			_complete_smoke_cycle()


func _complete_smoke_cycle() -> void:
	var state := robot.get_robot_state()
	var wheel_state: Dictionary = state["wheel_state"]
	var cycle_result := {
		"final_position": robot.global_position,
		"final_rotation": robot.rotation.y,
		"forward_distance": _forward_peak,
		"reverse_distance": _forward_peak - _forward_distance(),
		"rotation": absf(wrapf(robot.rotation.y - _rotation_start, -PI, PI)),
		"stop_angular_speed": absf(robot.angular_velocity.y),
		"stop_linear_speed": Vector2(robot.linear_velocity.x, robot.linear_velocity.z).length(),
		"stop_wheel_speed": maxf(
			absf(wheel_state["left"]["joint"]["velocity"]),
			absf(wheel_state["right"]["joint"]["velocity"]),
		),
	}
	_cycle_metrics.append(cycle_result)

	if _cycle_index == 0:
		_cycle_index = 1
		simulation_kernel.reset_simulation()
		call_deferred("_start_smoke_cycle")
		return

	_report_smoke_result()


func _report_smoke_result() -> void:
	var first := _cycle_metrics[0]
	var second := _cycle_metrics[1]
	var repeat_position_error: float = first["final_position"].distance_to(second["final_position"])
	var repeat_rotation_error := absf(
		wrapf(float(first["final_rotation"]) - float(second["final_rotation"]), -PI, PI)
	)
	var passed := (
		float(second["forward_distance"]) > 0.35
		and float(second["reverse_distance"]) > 0.2
		and float(second["rotation"]) > 1.0
		and float(second["stop_linear_speed"]) < 0.02
		and float(second["stop_angular_speed"]) < 0.02
		and float(second["stop_wheel_speed"]) < 0.02
		and repeat_position_error < REPEAT_TOLERANCE
		and repeat_rotation_error < REPEAT_TOLERANCE
	)

	print(
		(
			"ROBOT_MOTION_SUMMARY forward=%.4f reverse=%.4f rotation=%.4f "
			+ "stop=%.5f repeat_position_error=%.5f repeat_rotation_error=%.5f"
		)
		% [
			second["forward_distance"],
			second["reverse_distance"],
			second["rotation"],
			second["stop_linear_speed"],
			repeat_position_error,
			repeat_rotation_error,
		]
	)
	simulation_kernel.shutdown_simulation()
	if passed:
		print("ROBOT_SMOKE_TEST_OK")
		get_tree().quit(0)
	else:
		printerr("ROBOT_SMOKE_TEST_FAILED: motion fell outside documented tolerances")
		get_tree().quit(1)


func _forward_distance() -> float:
	var initial_forward := -_cycle_start_transform.basis.z.normalized()
	return (robot.global_position - _cycle_start_transform.origin).dot(initial_forward)
