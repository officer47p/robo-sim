class_name BridgeProtocol
extends RefCounted

const PROTOCOL_VERSION := 1
const SERVER_NAME := "robo-sim"
const SUPPORTED_CHANNELS: Array[String] = ["camera", "clock", "scan", "state"]

var reset_epoch := 0

var _camera: RgbCameraSensor
var _kernel: SimulationKernel
var _lidar: RaycastLidarSensor
var _robot: RobotBase


func configure(
	kernel: SimulationKernel,
	robot: RobotBase,
	lidar: RaycastLidarSensor = null,
	camera: RgbCameraSensor = null,
) -> Error:
	if not is_instance_valid(kernel) or not is_instance_valid(robot):
		return ERR_INVALID_PARAMETER
	_kernel = kernel
	_robot = robot
	_lidar = lidar
	_camera = camera
	return OK


func handle_request(request: Variant) -> Dictionary:
	var request_id: Variant = null
	if typeof(request) == TYPE_DICTIONARY:
		request_id = (request as Dictionary).get("id")
	if typeof(request) != TYPE_DICTIONARY:
		return _error_response(request_id, "invalid_request", "request must be an object")

	var request_dictionary := request as Dictionary
	if int(request_dictionary.get("version", -1)) != PROTOCOL_VERSION:
		return _error_response(
			request_id,
			"unsupported_version",
			"protocol version must be %d" % PROTOCOL_VERSION,
		)
	if not request_dictionary.has("id") or not _is_valid_request_id(request_id):
		return _error_response(null, "invalid_request", "id must be a string or finite number")

	var operation: Variant = request_dictionary.get("op")
	if typeof(operation) != TYPE_STRING or String(operation).is_empty():
		return _error_response(request_id, "invalid_request", "op must be a non-empty string")
	var arguments: Variant = request_dictionary.get("args", {})
	if typeof(arguments) != TYPE_DICTIONARY:
		return _error_response(request_id, "invalid_request", "args must be an object")
	if not is_instance_valid(_kernel) or not is_instance_valid(_robot):
		return _error_response(request_id, "unconfigured", "bridge dependencies are unavailable")

	match String(operation):
		"hello":
			return _success_response(request_id, _hello())
		"snapshot":
			return _success_response(request_id, snapshot())
		"set_twist":
			return _set_twist(request_id, arguments)
		"set_joint_velocities":
			return _set_joint_velocities(request_id, arguments)
		"pause":
			if not _kernel.pause_simulation():
				return _invalid_state(request_id, "simulation must be running")
			return _success_response(request_id, {"clock": _clock_dictionary()})
		"resume":
			if not _kernel.resume_simulation():
				return _invalid_state(request_id, "simulation must be paused")
			return _success_response(request_id, {"clock": _clock_dictionary()})
		"reset":
			var previous_state := _kernel.clock.state
			if not _kernel.reset_simulation():
				return _invalid_state(request_id, "simulation must be initialized")
			if previous_state in [
				SimulationClock.State.RUNNING,
				SimulationClock.State.PAUSED,
			]:
				_kernel.start_simulation()
			if previous_state == SimulationClock.State.PAUSED:
				_kernel.pause_simulation()
			reset_epoch += 1
			return _success_response(request_id, snapshot())
		"single_step":
			if not _kernel.single_step_simulation():
				return _invalid_state(request_id, "simulation must be paused")
			return _success_response(
				request_id,
				{
					"accepted_step_count": _kernel.clock.step_count + 1,
					"reset_epoch": reset_epoch,
				},
			)
		"subscribe", "unsubscribe":
			var channel_result := validate_channels(arguments.get("channels"))
			if not channel_result["ok"]:
				return _error_response(
					request_id,
					channel_result["error"]["code"],
					channel_result["error"]["message"],
				)
			return _success_response(request_id, {"channels": channel_result["channels"]})
		_:
			return _error_response(
				request_id,
				"unknown_operation",
				"unsupported operation: %s" % operation,
			)


func validate_channels(value: Variant) -> Dictionary:
	if typeof(value) != TYPE_ARRAY:
		return {
			"error": {
				"code": "invalid_argument",
				"message": "channels must be an array",
			},
			"ok": false,
		}

	var normalized: Array[String] = []
	for channel: Variant in value:
		if typeof(channel) != TYPE_STRING or channel not in SUPPORTED_CHANNELS:
			return {
				"error": {
					"code": "invalid_argument",
					"message": "unsupported channel: %s" % channel,
				},
				"ok": false,
			}
		var channel_name := String(channel)
		if channel_name not in normalized:
			normalized.append(channel_name)
	normalized.sort()
	return {"channels": normalized, "ok": true}


func snapshot() -> Dictionary:
	return {
		"clock": _clock_dictionary(),
		"frames": _frame_dictionaries(),
		"joints": _joint_dictionaries(),
		"reset_epoch": reset_epoch,
		"robot": _robot_dictionary(),
		"sensors": {
			"camera": encode_camera_measurement(_camera.last_measurement)
			if is_instance_valid(_camera)
			else null,
			"scan": encode_scan_measurement(_lidar.last_measurement)
			if is_instance_valid(_lidar)
			else null,
		},
	}


func state_event_data() -> Dictionary:
	return {
		"frames": _frame_dictionaries(),
		"joints": _joint_dictionaries(),
		"reset_epoch": reset_epoch,
		"robot": _robot_dictionary(),
	}


func clock_event_data() -> Dictionary:
	var data := _clock_dictionary()
	data["reset_epoch"] = reset_epoch
	return data


func encode_scan_measurement(measurement: Dictionary) -> Variant:
	if measurement.is_empty():
		return null
	var data: Dictionary = measurement.get("data", {})
	if not data.get("valid", false):
		return null

	var ranges: Array[float] = []
	for value: float in data["ranges"]:
		ranges.append(value)
	var hit_flags: Array[int] = []
	for value: int in data["hit_flags"]:
		hit_flags.append(value)
	var hit_points: Array[Array] = []
	for point: Vector3 in data["hit_points"]:
		hit_points.append(
			BridgeCoordinates.vector_array(BridgeCoordinates.godot_to_ros_vector(point))
		)
	return {
		"angle_increment": data["angle_increment"],
		"angle_max": data["angle_max"],
		"angle_min": data["angle_min"],
		"frame_id": "lidar_link",
		"hit_flags": hit_flags,
		"hit_points": hit_points,
		"maximum_range": data["maximum_range"],
		"minimum_range": data["minimum_range"],
		"ranges": ranges,
		"sequence": measurement["sequence"],
		"timestamp": measurement["timestamp"],
	}


func encode_camera_measurement(measurement: Dictionary) -> Variant:
	if measurement.is_empty():
		return null
	var data: Dictionary = measurement.get("data", {})
	if not data.get("available", false):
		return null
	var source_image: Image = data.get("image")
	if not is_instance_valid(source_image) or source_image.is_empty():
		return null
	var rgb_image := source_image.duplicate() as Image
	rgb_image.convert(Image.FORMAT_RGB8)
	return {
		"data_base64": Marshalls.raw_to_base64(rgb_image.get_data()),
		"encoding": "rgb8",
		"far_clip": data["far_clip"],
		"field_of_view_degrees": data["field_of_view_degrees"],
		"frame_id": "camera_optical_frame",
		"height": rgb_image.get_height(),
		"near_clip": data["near_clip"],
		"sequence": measurement["sequence"],
		"step": rgb_image.get_width() * 3,
		"timestamp": measurement["timestamp"],
		"width": rgb_image.get_width(),
	}


func _hello() -> Dictionary:
	return {
		"capabilities": {
			"camera": is_instance_valid(_camera),
			"joint_velocity": _robot is DifferentialDriveRobot,
			"lidar": is_instance_valid(_lidar),
			"simulation_control": true,
			"twist": _robot is DifferentialDriveRobot,
		},
		"channels": SUPPORTED_CHANNELS,
		"coordinate_convention": "ros_rep_103",
		"protocol_version": PROTOCOL_VERSION,
		"server": SERVER_NAME,
	}


func _set_twist(request_id: Variant, arguments: Dictionary) -> Dictionary:
	var robot_error := _validate_robot_argument(arguments)
	if not robot_error.is_empty():
		return _error_response(request_id, robot_error["code"], robot_error["message"])
	var linear: Variant = arguments.get("linear")
	var angular: Variant = arguments.get("angular")
	if not _is_finite_number(linear) or not _is_finite_number(angular):
		return _error_response(
			request_id,
			"invalid_argument",
			"linear and angular must be finite numbers",
		)
	var result := _robot.set_twist_command(float(linear), float(angular))
	if result != OK:
		return _error_response(request_id, "unsupported_command", error_string(result))
	return _success_response(request_id, {"command": _robot_dictionary()["command"]})


func _set_joint_velocities(request_id: Variant, arguments: Dictionary) -> Dictionary:
	var robot_error := _validate_robot_argument(arguments)
	if not robot_error.is_empty():
		return _error_response(request_id, robot_error["code"], robot_error["message"])
	var targets: Variant = arguments.get("targets")
	if typeof(targets) != TYPE_DICTIONARY or (targets as Dictionary).is_empty():
		return _error_response(request_id, "invalid_argument", "targets must be a non-empty object")
	var result := _robot.set_joint_velocity_commands(targets)
	match result:
		OK:
			return _success_response(request_id, {"joints": _joint_dictionaries()})
		ERR_DOES_NOT_EXIST:
			return _error_response(request_id, "unknown_joint", "target contains an unknown joint")
		ERR_UNAVAILABLE:
			return _error_response(
				request_id,
				"unsupported_command",
				"robot does not support joint velocity commands",
			)
		_:
			return _error_response(request_id, "invalid_argument", error_string(result))


func _validate_robot_argument(arguments: Dictionary) -> Dictionary:
	var requested_robot: Variant = arguments.get("robot")
	if typeof(requested_robot) != TYPE_STRING:
		return {"code": "invalid_argument", "message": "robot must be a string"}
	var robot_id := String(_robot.get_meta(SimulationKernel.ENTITY_ID_METADATA, ""))
	if requested_robot not in [robot_id, _robot.robot_name]:
		return {"code": "unknown_robot", "message": "robot was not found"}
	return {}


func _clock_dictionary() -> Dictionary:
	var state_name: String = String(
		SimulationClock.State.keys()[_kernel.clock.state]
	).to_lower()
	return {
		"fixed_delta": _kernel.clock.fixed_delta,
		"simulation_time": _kernel.clock.simulation_time,
		"state": state_name,
		"step_count": _kernel.clock.step_count,
	}


func _robot_dictionary() -> Dictionary:
	var state := _robot.get_robot_state()
	var pose: Transform3D = state["pose"]
	var ros_pose := BridgeCoordinates.godot_to_ros_transform(pose)
	var command: Dictionary = state.get("command", {})
	return {
		"command": {
			"angular": command.get("angular_velocity", 0.0),
			"linear": command.get("linear_velocity", 0.0),
		},
		"entity_id": state["entity_id"],
		"name": state["name"],
		"pose": BridgeCoordinates.transform_dictionary(ros_pose),
		"twist": {
			"angular": BridgeCoordinates.vector_array(
				BridgeCoordinates.godot_to_ros_vector(state["angular_velocity"])
			),
			"linear": BridgeCoordinates.vector_array(
				BridgeCoordinates.godot_to_ros_vector(state["linear_velocity"])
			),
		},
	}


func _joint_dictionaries() -> Array[Dictionary]:
	var joints: Array[Dictionary] = []
	var state := _robot.get_robot_state()
	var wheel_state: Dictionary = state.get("wheel_state", {})
	for side in ["left", "right"]:
		if not wheel_state.has(side):
			continue
		var joint: Dictionary = wheel_state[side]["joint"]
		joints.append(
			{
				"effort": joint["effort"],
				"name": joint["name"],
				"position": joint["position"],
				"velocity": joint["velocity"],
			}
		)
	return joints


func _frame_dictionaries() -> Array[Dictionary]:
	var frames: Array[Dictionary] = []
	var robot_transform := BridgeCoordinates.godot_to_ros_transform(_robot.global_transform)
	frames.append(_frame_dictionary("odom", "base_link", robot_transform))
	if is_instance_valid(_lidar):
		var lidar_transform := Transform3D(Basis.IDENTITY, _lidar.sensor_offset)
		frames.append(
			_frame_dictionary(
				"base_link",
				"lidar_link",
				BridgeCoordinates.godot_to_ros_transform(lidar_transform),
			)
		)
	if is_instance_valid(_camera):
		frames.append(
			_frame_dictionary(
				"base_link",
				"camera_optical_frame",
				BridgeCoordinates.godot_camera_to_ros_optical_transform(
					_camera.mount_transform
				),
			)
		)
	return frames


func _frame_dictionary(
	parent_frame: String,
	child_frame: String,
	transform: Transform3D,
) -> Dictionary:
	var encoded := BridgeCoordinates.transform_dictionary(transform)
	encoded["child"] = child_frame
	encoded["parent"] = parent_frame
	return encoded


func _success_response(request_id: Variant, result: Dictionary) -> Dictionary:
	return {
		"id": request_id,
		"ok": true,
		"result": result,
		"simulation_time": _simulation_time(),
		"step_count": _step_count(),
		"version": PROTOCOL_VERSION,
	}


func _error_response(
	request_id: Variant,
	code: String,
	message: String,
) -> Dictionary:
	return {
		"error": {"code": code, "message": message},
		"id": request_id,
		"ok": false,
		"simulation_time": _simulation_time(),
		"step_count": _step_count(),
		"version": PROTOCOL_VERSION,
	}


func _invalid_state(request_id: Variant, message: String) -> Dictionary:
	return _error_response(request_id, "invalid_state", message)


func _simulation_time() -> float:
	return _kernel.clock.simulation_time if is_instance_valid(_kernel) else 0.0


func _step_count() -> int:
	return _kernel.clock.step_count if is_instance_valid(_kernel) else 0


func _is_valid_request_id(value: Variant) -> bool:
	return typeof(value) == TYPE_STRING or _is_finite_number(value)


func _is_finite_number(value: Variant) -> bool:
	return (
		typeof(value) in [TYPE_INT, TYPE_FLOAT]
		and not is_nan(float(value))
		and not is_inf(float(value))
	)
