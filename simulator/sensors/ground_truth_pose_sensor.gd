class_name GroundTruthPoseSensor
extends SimulationSensor

@export var target_path: NodePath

var _target: Node3D


func _ready() -> void:
	_resolve_target()


func set_target(target: Node3D) -> void:
	_target = target


func _on_sensor_initialize(_context: Dictionary) -> void:
	_resolve_target()


func _capture_sensor_data(_timestamp: float, _context: Dictionary) -> Dictionary:
	if not is_instance_valid(_target):
		return {"valid": false}

	var orientation_euler := apply_vector_noise(_target.global_transform.basis.get_euler())
	var linear_velocity := Vector3.ZERO
	var angular_velocity := Vector3.ZERO
	if _target is RigidBody3D:
		linear_velocity = _target.linear_velocity
		angular_velocity = _target.angular_velocity
	return {
		"angular_velocity": apply_vector_noise(angular_velocity),
		"linear_velocity": apply_vector_noise(linear_velocity),
		"orientation": Basis.from_euler(orientation_euler).get_rotation_quaternion(),
		"orientation_euler": orientation_euler,
		"position": apply_vector_noise(_target.global_position),
		"valid": true,
	}


func _resolve_target() -> void:
	if is_instance_valid(_target) or target_path.is_empty():
		return
	_target = get_node_or_null(target_path) as Node3D
