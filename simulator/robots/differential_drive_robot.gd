class_name DifferentialDriveRobot
extends RobotBase

@export var maximum_angular_command := 3.0
@export var maximum_linear_command := 0.8
@export var maximum_wheel_acceleration := 30.0
@export var maximum_wheel_velocity := 12.0
@export var motor_response_time := 0.12
@export var wheel_radius := 0.1
@export var wheel_separation := 0.5

@onready var drive_controller: DifferentialDriveController = $DriveController


func _ready() -> void:
	var result := drive_controller.configure(
		wheel_radius,
		wheel_separation,
		maximum_wheel_velocity,
		maximum_wheel_acceleration,
		motor_response_time,
	)
	if result != OK:
		push_error("Invalid differential-drive configuration: %s" % error_string(result))


func set_twist_command(linear_velocity: float, angular_velocity: float) -> Error:
	if not is_instance_valid(drive_controller):
		return ERR_UNCONFIGURED
	if (
		is_nan(linear_velocity)
		or is_inf(linear_velocity)
		or is_nan(angular_velocity)
		or is_inf(angular_velocity)
	):
		return ERR_INVALID_PARAMETER

	drive_controller.set_twist_command(
		clampf(linear_velocity, -maximum_linear_command, maximum_linear_command),
		clampf(angular_velocity, -maximum_angular_command, maximum_angular_command),
	)
	return OK


func apply_drive_velocity(linear_speed: float, angular_speed: float) -> void:
	var forward := -global_transform.basis.z.normalized()
	linear_velocity = Vector3(
		forward.x * linear_speed,
		linear_velocity.y,
		forward.z * linear_speed,
	)
	angular_velocity = Vector3(0.0, angular_speed, 0.0)
	if not is_zero_approx(linear_speed) or not is_zero_approx(angular_speed):
		sleeping = false


func get_robot_state() -> Dictionary:
	var state := super.get_robot_state()
	state["command"] = {
		"angular_velocity": drive_controller.angular_command,
		"linear_velocity": drive_controller.linear_command,
	}
	state["wheel_state"] = drive_controller.get_wheel_state()
	return state
