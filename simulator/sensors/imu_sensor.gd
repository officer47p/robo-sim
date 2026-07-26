class_name ImuSensor
extends SimulationSensor

@export var target_path: NodePath

var _previous_linear_velocity := Vector3.ZERO
var _previous_sample_time := 0.0
var _target: Node3D


func _ready() -> void:
	_resolve_target()


func set_target(target: Node3D) -> void:
	_target = target


func _on_sensor_initialize(context: Dictionary) -> void:
	_resolve_target()
	_previous_linear_velocity = _target_velocity()
	var clock: SimulationClock = context["clock"]
	_previous_sample_time = clock.simulation_time


func _capture_sensor_data(timestamp: float, _context: Dictionary) -> Dictionary:
	if not is_instance_valid(_target):
		return {"valid": false}

	var current_linear_velocity := _target_velocity()
	var sample_delta := timestamp - _previous_sample_time
	var world_acceleration := Vector3.ZERO
	if sample_delta > 0.0:
		world_acceleration = (current_linear_velocity - _previous_linear_velocity) / sample_delta
	_previous_linear_velocity = current_linear_velocity
	_previous_sample_time = timestamp

	var inverse_basis := _target.global_transform.basis.orthonormalized().inverse()
	var local_angular_velocity := Vector3.ZERO
	if _target is RigidBody3D:
		local_angular_velocity = inverse_basis * _target.angular_velocity
	return {
		"angular_velocity": apply_vector_noise(local_angular_velocity),
		"linear_acceleration": apply_vector_noise(inverse_basis * world_acceleration),
		"orientation": _target.global_transform.basis.get_rotation_quaternion(),
		"valid": true,
	}


func _target_velocity() -> Vector3:
	if _target is RigidBody3D:
		return _target.linear_velocity
	return Vector3.ZERO


func _resolve_target() -> void:
	if is_instance_valid(_target) or target_path.is_empty():
		return
	_target = get_node_or_null(target_path) as Node3D
