extends Node3D

const SMOKE_TEST_ARGUMENT := "--smoke-test"
const SMOKE_TEST_FRAMES := 2

@onready var simulation_kernel: SimulationKernel = $SimulationKernel

var _bounded_target_steps := -1
var _cli := SimulatorCli.new()
var _smoke_frames_remaining := -1


func _ready() -> void:
	var user_arguments := OS.get_cmdline_user_args()
	var simulation_arguments: Array[String] = []
	for argument in user_arguments:
		if argument == SMOKE_TEST_ARGUMENT:
			_smoke_frames_remaining = SMOKE_TEST_FRAMES
		else:
			simulation_arguments.append(argument)

	var parse_result := _cli.parse(simulation_arguments)
	if parse_result != OK:
		printerr("CLI_ERROR: %s" % _cli.error_message)
		printerr(_cli.usage())
		get_tree().quit(2)
		return
	if _cli.show_help:
		print(_cli.usage())
		get_tree().quit(0)
		return

	var configure_result := simulation_kernel.configure(
		_cli.fixed_delta,
		_cli.run_mode,
		_cli.steps_per_tick,
	)
	if configure_result != OK or not simulation_kernel.initialize_simulation():
		printerr("SIMULATION_ERROR: failed to initialize the simulation kernel")
		get_tree().quit(1)
		return

	_bounded_target_steps = _cli.requested_steps
	if _bounded_target_steps >= 0:
		if _bounded_target_steps == 0:
			call_deferred("_complete_bounded_run")
		elif _cli.run_mode == SimulationKernel.RunMode.FAST_FORWARD:
			call_deferred("_run_bounded_fast")
		else:
			simulation_kernel.step_completed.connect(_on_bounded_step_completed)
			simulation_kernel.start_simulation()
	else:
		simulation_kernel.start_simulation()


func _run_bounded_fast() -> void:
	var completed_steps := simulation_kernel.run_steps(_bounded_target_steps)
	if completed_steps != _bounded_target_steps:
		printerr(
			"SIMULATION_ERROR: requested %d steps but completed %d"
			% [_bounded_target_steps, completed_steps]
		)
		get_tree().quit(1)
		return
	_complete_bounded_run()


func _on_bounded_step_completed(step_count: int, _simulation_time: float) -> void:
	if step_count >= _bounded_target_steps:
		_complete_bounded_run()


func _complete_bounded_run() -> void:
	print(
		"ROBO_SIM_COMPLETE steps=%d simulation_time=%.9f fixed_delta=%.9f mode=%s"
		% [
			simulation_kernel.clock.step_count,
			simulation_kernel.clock.simulation_time,
			simulation_kernel.clock.fixed_delta,
			simulation_kernel.run_mode_name(),
		]
	)
	simulation_kernel.shutdown_simulation()
	get_tree().quit(0)


func _process(_delta: float) -> void:
	if _smoke_frames_remaining < 0:
		return

	_smoke_frames_remaining -= 1
	if _smoke_frames_remaining == 0:
		print("ROBO_SIM_SMOKE_TEST_OK")
		get_tree().quit(0)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_tree().quit()
		return
	if not event.pressed or event.echo:
		return

	match event.physical_keycode:
		KEY_SPACE:
			if simulation_kernel.clock.state == SimulationClock.State.RUNNING:
				simulation_kernel.pause_simulation()
			elif simulation_kernel.clock.state == SimulationClock.State.PAUSED:
				simulation_kernel.resume_simulation()
		KEY_N:
			simulation_kernel.single_step_simulation()
		KEY_R:
			simulation_kernel.reset_simulation()
		KEY_S:
			simulation_kernel.start_simulation()
