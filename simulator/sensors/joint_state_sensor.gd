class_name JointStateSensor
extends SimulationSensor

@export var robot_path: NodePath

var _robot: DifferentialDriveRobot


func _ready() -> void:
	_resolve_robot()


func set_robot(robot: DifferentialDriveRobot) -> void:
	_robot = robot


func _on_sensor_initialize(_context: Dictionary) -> void:
	_resolve_robot()


func _capture_sensor_data(_timestamp: float, _context: Dictionary) -> Dictionary:
	if not is_instance_valid(_robot):
		return {"joints": [], "valid": false}

	var robot_state := _robot.get_robot_state()
	var wheel_state: Dictionary = robot_state["wheel_state"]
	var joints: Array[Dictionary] = []
	for side in ["left", "right"]:
		var joint: Dictionary = wheel_state[side]["joint"]
		joints.append(
			{
				"effort": joint["effort"],
				"name": joint["name"],
				"position": apply_scalar_noise(joint["position"]),
				"velocity": apply_scalar_noise(joint["velocity"]),
			}
		)
	return {"joints": joints, "valid": true}


func _resolve_robot() -> void:
	if is_instance_valid(_robot) or robot_path.is_empty():
		return
	_robot = get_node_or_null(robot_path) as DifferentialDriveRobot
