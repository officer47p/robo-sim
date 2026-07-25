class_name DifferentialDriveKinematics
extends RefCounted

var maximum_wheel_velocity := 12.0
var wheel_radius := 0.1
var wheel_separation := 0.5


func configure(radius: float, separation: float, max_wheel_velocity: float) -> Error:
	if (
		radius <= 0.0
		or separation <= 0.0
		or max_wheel_velocity <= 0.0
		or is_nan(radius)
		or is_nan(separation)
		or is_nan(max_wheel_velocity)
		or is_inf(radius)
		or is_inf(separation)
		or is_inf(max_wheel_velocity)
	):
		return ERR_INVALID_PARAMETER

	wheel_radius = radius
	wheel_separation = separation
	maximum_wheel_velocity = max_wheel_velocity
	return OK


func wheel_targets(linear_velocity: float, angular_velocity: float) -> Vector2:
	var half_separation := wheel_separation * 0.5
	var left_velocity := (linear_velocity - angular_velocity * half_separation) / wheel_radius
	var right_velocity := (linear_velocity + angular_velocity * half_separation) / wheel_radius
	return Vector2(
		clampf(left_velocity, -maximum_wheel_velocity, maximum_wheel_velocity),
		clampf(right_velocity, -maximum_wheel_velocity, maximum_wheel_velocity),
	)


func chassis_twist(left_wheel_velocity: float, right_wheel_velocity: float) -> Vector2:
	var linear_velocity := wheel_radius * (left_wheel_velocity + right_wheel_velocity) * 0.5
	var angular_velocity := (
		wheel_radius * (right_wheel_velocity - left_wheel_velocity) / wheel_separation
	)
	return Vector2(linear_velocity, angular_velocity)
