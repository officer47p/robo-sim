extends Node3D

const DEFAULT_BRIDGE_PORT := 4242
const SMOKE_TEST_ARGUMENT := "--bridge-smoke-test"

@onready var bridge: SimulatorBridgeServer = $SimulatorBridgeServer
@onready var kernel: SimulationKernel = $SimulationKernel

var _smoke_test_requested := false


func _ready() -> void:
	var arguments := OS.get_cmdline_user_args()
	var requested_port := _parse_bridge_port(arguments)
	_smoke_test_requested = SMOKE_TEST_ARGUMENT in arguments
	bridge.bind_address = _parse_bridge_bind(arguments)
	bridge.listen_port = requested_port
	bridge.request_processed.connect(_on_request_processed)

	var configure_result := kernel.configure(
		0.02,
		SimulationKernel.RunMode.REAL_TIME,
		1,
	)
	if configure_result != OK or not kernel.initialize_simulation():
		_fail("simulation initialization failed")
		return
	var bridge_result := bridge.start_server()
	if bridge_result != OK:
		_fail("bridge listen failed: %s" % error_string(bridge_result))
		return
	if not kernel.start_simulation():
		_fail("simulation start failed")
		return
	print("BRIDGE_SERVER_READY address=%s port=%d" % [bridge.bind_address, bridge.get_listen_port()])


func _on_request_processed(operation: String, response: Dictionary) -> void:
	if (
		_smoke_test_requested
		and operation == "reset"
		and response.get("ok", false)
	):
		call_deferred("_complete_smoke_test")


func _complete_smoke_test() -> void:
	await get_tree().process_frame
	print("BRIDGE_GODOT_TEST_OK")
	bridge.stop_server()
	kernel.shutdown_simulation()
	get_tree().quit(0)


func _parse_bridge_port(arguments: PackedStringArray) -> int:
	for index in arguments.size():
		if arguments[index] != "--bridge-port" or index + 1 >= arguments.size():
			continue
		var value := arguments[index + 1]
		if value.is_valid_int():
			var parsed := value.to_int()
			if parsed >= 1 and parsed <= 65535:
				return parsed
	return DEFAULT_BRIDGE_PORT


func _parse_bridge_bind(arguments: PackedStringArray) -> String:
	for index in arguments.size():
		if arguments[index] == "--bridge-bind" and index + 1 < arguments.size():
			return arguments[index + 1]
	return "127.0.0.1"


func _fail(message: String) -> void:
	printerr("BRIDGE_DEMO_FAILED: %s" % message)
	get_tree().quit(1)
