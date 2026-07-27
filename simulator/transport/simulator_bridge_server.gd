class_name SimulatorBridgeServer
extends Node

signal server_started(port: int)
signal server_stopped
signal client_connected
signal client_disconnected
signal request_processed(operation: String, response: Dictionary)

const MAX_CLIENTS := 16
const MAX_MESSAGE_BYTES := 1024 * 1024
const MAX_MESSAGES_PER_CLIENT_PER_FRAME := 64

@export var auto_start := true
@export var bind_address := "127.0.0.1"
@export_range(0, 65535, 1) var listen_port := 4242
@export var camera_path: NodePath
@export var kernel_path: NodePath
@export var lidar_path: NodePath
@export var robot_path: NodePath

var _camera: RgbCameraSensor
var _clients: Array[Dictionary] = []
var _kernel: SimulationKernel
var _lidar: RaycastLidarSensor
var _protocol := BridgeProtocol.new()
var _robot: RobotBase
var _server := TCPServer.new()


func _ready() -> void:
	_resolve_dependencies()
	_connect_event_sources()
	if auto_start:
		var result := start_server()
		if result != OK:
			push_error("Bridge server failed to listen: %s" % error_string(result))


func _process(_delta: float) -> void:
	if not is_listening():
		return
	_accept_connections()
	_poll_clients()


func _exit_tree() -> void:
	stop_server()


func configure_dependencies(
	kernel: SimulationKernel,
	robot: RobotBase,
	lidar: RaycastLidarSensor = null,
	camera: RgbCameraSensor = null,
) -> Error:
	_disconnect_event_sources()
	_kernel = kernel
	_robot = robot
	_lidar = lidar
	_camera = camera
	var result := _protocol.configure(kernel, robot, lidar, camera)
	if result == OK and is_inside_tree():
		_connect_event_sources()
	return result


func start_server() -> Error:
	if is_listening():
		return ERR_ALREADY_IN_USE
	_resolve_dependencies()
	var configure_result := _protocol.configure(_kernel, _robot, _lidar, _camera)
	if configure_result != OK:
		return configure_result
	var result := _server.listen(listen_port, bind_address)
	if result == OK:
		server_started.emit(get_listen_port())
	return result


func stop_server() -> void:
	for client in _clients:
		var peer: StreamPeerTCP = client["peer"]
		peer.disconnect_from_host()
	_clients.clear()
	if is_listening():
		_server.stop()
		server_stopped.emit()


func is_listening() -> bool:
	return _server.is_listening()


func get_listen_port() -> int:
	return _server.get_local_port() if is_listening() else 0


func get_client_count() -> int:
	return _clients.size()


func broadcast_event(channel: String, data: Variant) -> void:
	if channel not in BridgeProtocol.SUPPORTED_CHANNELS:
		return
	var event := {
		"data": data,
		"event": channel,
		"version": BridgeProtocol.PROTOCOL_VERSION,
	}
	for client in _clients:
		var subscriptions: Array = client["subscriptions"]
		if channel in subscriptions:
			_send_message(client["peer"], event)


func _resolve_dependencies() -> void:
	if not is_instance_valid(_kernel) and not kernel_path.is_empty():
		_kernel = get_node_or_null(kernel_path) as SimulationKernel
	if not is_instance_valid(_robot) and not robot_path.is_empty():
		_robot = get_node_or_null(robot_path) as RobotBase
	if not is_instance_valid(_lidar) and not lidar_path.is_empty():
		_lidar = get_node_or_null(lidar_path) as RaycastLidarSensor
	if not is_instance_valid(_camera) and not camera_path.is_empty():
		_camera = get_node_or_null(camera_path) as RgbCameraSensor


func _connect_event_sources() -> void:
	if (
		is_instance_valid(_kernel)
		and not _kernel.step_completed.is_connected(_on_step_completed)
	):
		_kernel.step_completed.connect(_on_step_completed)
	if (
		is_instance_valid(_lidar)
		and not _lidar.measurement_published.is_connected(_on_lidar_measurement)
	):
		_lidar.measurement_published.connect(_on_lidar_measurement)
	if (
		is_instance_valid(_camera)
		and not _camera.measurement_published.is_connected(_on_camera_measurement)
	):
		_camera.measurement_published.connect(_on_camera_measurement)


func _disconnect_event_sources() -> void:
	if (
		is_instance_valid(_kernel)
		and _kernel.step_completed.is_connected(_on_step_completed)
	):
		_kernel.step_completed.disconnect(_on_step_completed)
	if (
		is_instance_valid(_lidar)
		and _lidar.measurement_published.is_connected(_on_lidar_measurement)
	):
		_lidar.measurement_published.disconnect(_on_lidar_measurement)
	if (
		is_instance_valid(_camera)
		and _camera.measurement_published.is_connected(_on_camera_measurement)
	):
		_camera.measurement_published.disconnect(_on_camera_measurement)


func _accept_connections() -> void:
	while _server.is_connection_available():
		var peer := _server.take_connection()
		if peer == null:
			return
		if _clients.size() >= MAX_CLIENTS:
			peer.disconnect_from_host()
			continue
		peer.set_no_delay(true)
		_clients.append(
			{
				"buffer": PackedByteArray(),
				"peer": peer,
				"subscriptions": [],
			}
		)
		client_connected.emit()


func _poll_clients() -> void:
	for index in range(_clients.size() - 1, -1, -1):
		var client: Dictionary = _clients[index]
		var peer: StreamPeerTCP = client["peer"]
		peer.poll()
		if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			_clients.remove_at(index)
			client_disconnected.emit()
			continue

		var available := peer.get_available_bytes()
		if available > 0:
			var read_result := peer.get_data(available)
			if read_result[0] != OK:
				peer.disconnect_from_host()
				_clients.remove_at(index)
				client_disconnected.emit()
				continue
			var buffer: PackedByteArray = client["buffer"]
			buffer.append_array(read_result[1])
			client["buffer"] = buffer

		_process_client_messages(client)
		var remaining_buffer: PackedByteArray = client["buffer"]
		if remaining_buffer.size() > MAX_MESSAGE_BYTES:
			_send_protocol_error(peer, "message_too_large", "message exceeds 1 MiB")
			peer.disconnect_from_host()


func _process_client_messages(client: Dictionary) -> void:
	var processed := 0
	var buffer: PackedByteArray = client["buffer"]
	var newline_index := buffer.find(10)
	while newline_index >= 0 and processed < MAX_MESSAGES_PER_CLIENT_PER_FRAME:
		if newline_index > MAX_MESSAGE_BYTES:
			_send_protocol_error(client["peer"], "message_too_large", "message exceeds 1 MiB")
			(client["peer"] as StreamPeerTCP).disconnect_from_host()
			client["buffer"] = PackedByteArray()
			return
		var line_bytes := buffer.slice(0, newline_index)
		buffer = buffer.slice(newline_index + 1)
		if not line_bytes.is_empty() and line_bytes[-1] == 13:
			line_bytes.resize(line_bytes.size() - 1)
		if not line_bytes.is_empty():
			_process_request_line(client, line_bytes.get_string_from_utf8())
		processed += 1
		newline_index = buffer.find(10)
	client["buffer"] = buffer


func _process_request_line(client: Dictionary, line: String) -> void:
	var parser := JSON.new()
	if parser.parse(line) != OK:
		_send_protocol_error(
			client["peer"],
			"invalid_json",
			"request line is not valid JSON",
		)
		return

	var request: Variant = parser.data
	var response := _protocol.handle_request(request)
	if (
		response["ok"]
		and typeof(request) == TYPE_DICTIONARY
		and request.get("op") in ["subscribe", "unsubscribe"]
	):
		_update_subscriptions(client, request, response)
	_send_message(client["peer"], response)
	if typeof(request) == TYPE_DICTIONARY:
		request_processed.emit(String(request.get("op", "")), response)


func _update_subscriptions(
	client: Dictionary,
	request: Dictionary,
	response: Dictionary,
) -> void:
	var requested_channels: Array = response["result"]["channels"]
	var subscriptions: Array = client["subscriptions"]
	if request["op"] == "subscribe":
		for channel in requested_channels:
			if channel not in subscriptions:
				subscriptions.append(channel)
	else:
		for channel in requested_channels:
			subscriptions.erase(channel)
	subscriptions.sort()
	client["subscriptions"] = subscriptions
	response["result"]["channels"] = subscriptions.duplicate()


func _send_protocol_error(peer: StreamPeerTCP, code: String, message: String) -> void:
	_send_message(
		peer,
		{
			"error": {"code": code, "message": message},
			"id": null,
			"ok": false,
			"simulation_time": _kernel.clock.simulation_time
			if is_instance_valid(_kernel)
			else 0.0,
			"step_count": _kernel.clock.step_count if is_instance_valid(_kernel) else 0,
			"version": BridgeProtocol.PROTOCOL_VERSION,
		},
	)


func _send_message(peer: StreamPeerTCP, message: Dictionary) -> Error:
	if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return ERR_CONNECTION_ERROR
	var payload := (
		JSON.stringify(message, "", true, true) + "\n"
	).to_utf8_buffer()
	return peer.put_data(payload)


func _on_step_completed(_step_count: int, _simulation_time: float) -> void:
	broadcast_event("clock", _protocol.clock_event_data())
	broadcast_event("state", _protocol.state_event_data())


func _on_lidar_measurement(measurement: Dictionary) -> void:
	broadcast_event("scan", _protocol.encode_scan_measurement(measurement))


func _on_camera_measurement(measurement: Dictionary) -> void:
	broadcast_event("camera", _protocol.encode_camera_measurement(measurement))
