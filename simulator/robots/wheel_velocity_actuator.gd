class_name WheelVelocityActuator
extends RobotActuator

const STOP_EPSILON := 0.000001

@export var maximum_acceleration := 30.0
@export var maximum_velocity := 12.0
@export var motor_response_time := 0.12


func configure(max_velocity: float, max_acceleration: float, response_time: float) -> Error:
	if (
		max_velocity <= 0.0
		or max_acceleration <= 0.0
		or response_time < 0.0
		or is_nan(max_velocity)
		or is_nan(max_acceleration)
		or is_nan(response_time)
		or is_inf(max_velocity)
		or is_inf(max_acceleration)
		or is_inf(response_time)
	):
		return ERR_INVALID_PARAMETER

	maximum_velocity = max_velocity
	maximum_acceleration = max_acceleration
	motor_response_time = response_time
	set_velocity_command(target_velocity)
	return OK


func set_velocity_command(command: float) -> void:
	target_velocity = clampf(command, -maximum_velocity, maximum_velocity)


func advance(fixed_delta: float) -> void:
	if fixed_delta <= 0.0:
		return

	var requested_velocity := target_velocity if enabled else 0.0
	var response_velocity := requested_velocity
	if motor_response_time > 0.0:
		var response_fraction := 1.0 - exp(-fixed_delta / motor_response_time)
		response_velocity = lerpf(current_velocity, requested_velocity, response_fraction)

	var maximum_change := maximum_acceleration * fixed_delta
	var velocity_change := clampf(
		response_velocity - current_velocity,
		-maximum_change,
		maximum_change,
	)
	current_velocity = clampf(
		current_velocity + velocity_change,
		-maximum_velocity,
		maximum_velocity,
	)
	if is_zero_approx(requested_velocity) and absf(current_velocity) <= STOP_EPSILON:
		current_velocity = 0.0


func get_actuator_state() -> Dictionary:
	var state := super.get_actuator_state()
	state["maximum_acceleration"] = maximum_acceleration
	state["maximum_velocity"] = maximum_velocity
	state["motor_response_time"] = motor_response_time
	return state
