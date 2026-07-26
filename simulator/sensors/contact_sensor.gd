class_name ContactSensor
extends SimulationSensor

@export var target_path: NodePath

var _target: RigidBody3D


func _ready() -> void:
	_resolve_target()


func set_target(target: RigidBody3D) -> void:
	_target = target


func _on_sensor_initialize(_context: Dictionary) -> void:
	_resolve_target()


func _capture_sensor_data(_timestamp: float, _context: Dictionary) -> Dictionary:
	if not is_instance_valid(_target):
		return {"contact_count": 0, "contact_signal": 0.0, "contacts": [], "valid": false}

	var contacts: Array[Dictionary] = []
	for body in _target.get_colliding_bodies():
		contacts.append(
			{
				"entity_id": String(body.get_meta(SimulationKernel.ENTITY_ID_METADATA, "")),
				"name": String(body.name),
			}
		)
	contacts.sort_custom(
		func(first: Dictionary, second: Dictionary) -> bool:
			return first["name"] < second["name"]
	)
	return {
		"contact_count": contacts.size(),
		"contact_signal": apply_scalar_noise(float(contacts.size())),
		"contacts": contacts,
		"valid": true,
	}


func _resolve_target() -> void:
	if is_instance_valid(_target) or target_path.is_empty():
		return
	_target = get_node_or_null(target_path) as RigidBody3D
