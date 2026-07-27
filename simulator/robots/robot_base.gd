class_name RobotBase
extends RigidBody3D

@export var robot_name := "robot"
@export var simulator_entity_id := ""


func _enter_tree() -> void:
	add_to_group(SimulationKernel.ENTITY_GROUP)
	if not simulator_entity_id.is_empty():
		set_meta(SimulationKernel.ENTITY_ID_METADATA, simulator_entity_id)


func set_twist_command(_linear_velocity: float, _angular_velocity: float) -> Error:
	return ERR_UNAVAILABLE


func set_joint_velocity_commands(_targets: Dictionary) -> Error:
	return ERR_UNAVAILABLE


func stop() -> void:
	set_twist_command(0.0, 0.0)


func get_robot_state() -> Dictionary:
	return {
		"angular_velocity": angular_velocity,
		"entity_id": String(get_meta(SimulationKernel.ENTITY_ID_METADATA, "")),
		"linear_velocity": linear_velocity,
		"name": robot_name,
		"pose": global_transform,
	}
