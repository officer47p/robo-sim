class_name WheelEncoderSensor
extends SimulationSensor

@export var robot_path: NodePath
@export_range(1, 1048576, 1) var ticks_per_revolution := 2048

var _robot: DifferentialDriveRobot


func _ready() -> void:
	_resolve_robot()


func set_robot(robot: DifferentialDriveRobot) -> void:
	_robot = robot


func _on_sensor_initialize(_context: Dictionary) -> void:
	_resolve_robot()


func _capture_sensor_data(_timestamp: float, _context: Dictionary) -> Dictionary:
	if not is_instance_valid(_robot):
		return {"valid": false}

	var robot_state := _robot.get_robot_state()
	var wheel_state: Dictionary = robot_state["wheel_state"]
	var left_joint: Dictionary = wheel_state["left"]["joint"]
	var right_joint: Dictionary = wheel_state["right"]["joint"]
	var left_position := apply_scalar_noise(left_joint["position"])
	var right_position := apply_scalar_noise(right_joint["position"])
	return {
		"left_position": left_position,
		"left_ticks": roundi(left_position * ticks_per_revolution / TAU),
		"left_velocity": apply_scalar_noise(left_joint["velocity"]),
		"right_position": right_position,
		"right_ticks": roundi(right_position * ticks_per_revolution / TAU),
		"right_velocity": apply_scalar_noise(right_joint["velocity"]),
		"ticks_per_revolution": ticks_per_revolution,
		"valid": true,
	}


func _resolve_robot() -> void:
	if is_instance_valid(_robot) or robot_path.is_empty():
		return
	_robot = get_node_or_null(robot_path) as DifferentialDriveRobot
