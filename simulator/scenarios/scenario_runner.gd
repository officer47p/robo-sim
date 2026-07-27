extends Node

@onready var contents: Node3D = $Contents
@onready var kernel: SimulationKernel = $SimulationKernel

var _cli := ScenarioCli.new()
var _definition := ScenarioDefinition.new()
var _recorder: ScenarioRecorder
var _scenario: Dictionary
var _target_steps := 0


func _ready() -> void:
	var arguments: Array[String] = []
	arguments.assign(OS.get_cmdline_user_args())
	var cli_result := _cli.parse(arguments)
	if cli_result != OK:
		_fail(_cli.error_message, 2)
		return
	if _cli.show_help:
		print(_cli.usage())
		get_tree().quit(0)
		return

	var definition_result := _definition.load_file(_cli.scenario_path)
	if definition_result != OK:
		_fail(_definition.error_message, 2)
		return
	_scenario = _definition.to_dictionary()
	_target_steps = _definition.step_count()
	if _cli.validate_only:
		print(
			"SCENARIO_VALID name=%s steps=%d"
			% [_scenario["name"], _target_steps]
		)
		get_tree().quit(0)
		return

	var builder := ScenarioRuntimeBuilder.new()
	var build_result := builder.build(_scenario, contents)
	if build_result != OK:
		_fail(builder.error_message, 1)
		return

	_recorder = ScenarioRecorder.new()
	_recorder.name = "ScenarioRecorder"
	add_child(_recorder)
	var recorder_result := _recorder.configure(
		kernel,
		builder.robot,
		builder.sensors,
		_scenario,
		_cli.output_directory,
	)
	if recorder_result != OK:
		_fail(_recorder.error_message, 1)
		return

	var configure_result := kernel.configure(
		_scenario["physics"]["fixed_delta"],
		SimulationKernel.RunMode.REAL_TIME,
		1,
	)
	if configure_result != OK or not kernel.initialize_simulation():
		_fail("simulation kernel initialization failed", 1)
		return
	kernel.step_completed.connect(_on_step_completed)
	if not kernel.start_simulation():
		_fail("simulation kernel start failed", 1)


func _on_step_completed(step_count: int, _simulation_time: float) -> void:
	if step_count < _target_steps:
		return
	kernel.pause_simulation()
	var recorder_result := _recorder.complete()
	if recorder_result != OK:
		_fail("recording write failed: %s" % error_string(recorder_result), 1)
		return
	var output_path := _recorder.get_output_path()
	print(
		"ROBO_SCENARIO_COMPLETE name=%s steps=%d simulation_time=%.9f recording=%s"
		% [
			_scenario["name"],
			kernel.clock.step_count,
			kernel.clock.simulation_time,
			output_path if not output_path.is_empty() else "disabled",
		]
	)
	kernel.shutdown_simulation()
	get_tree().quit(0)


func _fail(message: String, exit_code: int) -> void:
	printerr("SCENARIO_ERROR: %s" % message)
	if is_instance_valid(_recorder):
		_recorder.close()
	if is_instance_valid(kernel) and kernel.is_initialized():
		kernel.shutdown_simulation()
	get_tree().quit(exit_code)
