class_name DifferentialDriveController
extends Node

@export var left_actuator_path := NodePath("LeftWheelActuator")
@export var left_joint_path := NodePath("LeftWheelJoint")
@export var left_wheel_visual_path := NodePath("../BaseLink/LeftWheel")
@export var right_actuator_path := NodePath("RightWheelActuator")
@export var right_joint_path := NodePath("RightWheelJoint")
@export var right_wheel_visual_path := NodePath("../BaseLink/RightWheel")

var angular_command := 0.0
var linear_command := 0.0

var _kinematics := DifferentialDriveKinematics.new()
var _left_actuator: WheelVelocityActuator
var _left_joint: RobotJoint
var _left_wheel_initial_transform := Transform3D.IDENTITY
var _left_wheel_visual: Node3D
var _right_actuator: WheelVelocityActuator
var _right_joint: RobotJoint
var _right_wheel_initial_transform := Transform3D.IDENTITY
var _right_wheel_visual: Node3D
var _robot: DifferentialDriveRobot


func _enter_tree() -> void:
	add_to_group(SimulationKernel.PARTICIPANT_GROUP)


func _ready() -> void:
	_robot = get_parent() as DifferentialDriveRobot
	_left_actuator = get_node(left_actuator_path) as WheelVelocityActuator
	_right_actuator = get_node(right_actuator_path) as WheelVelocityActuator
	_left_joint = get_node(left_joint_path) as RobotJoint
	_right_joint = get_node(right_joint_path) as RobotJoint
	_left_wheel_visual = get_node(left_wheel_visual_path) as Node3D
	_right_wheel_visual = get_node(right_wheel_visual_path) as Node3D
	_left_wheel_initial_transform = _left_wheel_visual.transform
	_right_wheel_initial_transform = _right_wheel_visual.transform


func configure(
	radius: float,
	separation: float,
	max_wheel_velocity: float,
	max_wheel_acceleration: float,
	motor_response_time: float,
) -> Error:
	var result := _kinematics.configure(radius, separation, max_wheel_velocity)
	if result != OK:
		return result
	result = _left_actuator.configure(
		max_wheel_velocity,
		max_wheel_acceleration,
		motor_response_time,
	)
	if result != OK:
		return result
	return _right_actuator.configure(
		max_wheel_velocity,
		max_wheel_acceleration,
		motor_response_time,
	)


func set_twist_command(linear_velocity: float, angular_velocity: float) -> void:
	linear_command = linear_velocity
	angular_command = angular_velocity
	var wheel_commands := _kinematics.wheel_targets(linear_velocity, angular_velocity)
	_left_actuator.set_velocity_command(wheel_commands.x)
	_right_actuator.set_velocity_command(wheel_commands.y)


func set_wheel_velocity_commands(left_velocity: float, right_velocity: float) -> void:
	_left_actuator.set_velocity_command(left_velocity)
	_right_actuator.set_velocity_command(right_velocity)
	var chassis_twist := _kinematics.chassis_twist(
		_left_actuator.target_velocity,
		_right_actuator.target_velocity,
	)
	linear_command = chassis_twist.x
	angular_command = chassis_twist.y


func simulation_initialize(_context: Dictionary) -> void:
	set_twist_command(0.0, 0.0)


func simulation_before_step(context: Dictionary) -> void:
	var clock: SimulationClock = context["clock"]
	var fixed_delta := clock.fixed_delta
	_left_actuator.advance(fixed_delta)
	_right_actuator.advance(fixed_delta)

	var left_position := _left_joint.position + _left_actuator.current_velocity * fixed_delta
	var right_position := _right_joint.position + _right_actuator.current_velocity * fixed_delta
	_left_joint.update_state(left_position, _left_actuator.current_velocity)
	_right_joint.update_state(right_position, _right_actuator.current_velocity)

	var chassis_twist := _kinematics.chassis_twist(
		_left_actuator.current_velocity,
		_right_actuator.current_velocity,
	)
	_robot.apply_drive_velocity(chassis_twist.x, chassis_twist.y)


func simulation_after_step(context: Dictionary) -> void:
	var clock: SimulationClock = context["clock"]
	_left_wheel_visual.rotate_object_local(
		Vector3.RIGHT,
		_left_actuator.current_velocity * clock.fixed_delta,
	)
	_right_wheel_visual.rotate_object_local(
		Vector3.RIGHT,
		_right_actuator.current_velocity * clock.fixed_delta,
	)


func simulation_reset(_context: Dictionary) -> void:
	linear_command = 0.0
	angular_command = 0.0
	_left_actuator.reset_actuator()
	_right_actuator.reset_actuator()
	_left_joint.reset_state()
	_right_joint.reset_state()
	_left_wheel_visual.transform = _left_wheel_initial_transform
	_right_wheel_visual.transform = _right_wheel_initial_transform
	_robot.apply_drive_velocity(0.0, 0.0)


func simulation_shutdown(_context: Dictionary) -> void:
	set_twist_command(0.0, 0.0)
	_robot.apply_drive_velocity(0.0, 0.0)


func get_wheel_state() -> Dictionary:
	return {
		"left": {
			"actuator": _left_actuator.get_actuator_state(),
			"joint": _left_joint.get_joint_state(),
		},
		"right": {
			"actuator": _right_actuator.get_actuator_state(),
			"joint": _right_joint.get_joint_state(),
		},
	}
