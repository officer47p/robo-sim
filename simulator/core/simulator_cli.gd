class_name SimulatorCli
extends RefCounted

const DEFAULT_FIXED_DELTA := 1.0 / 60.0
const DEFAULT_FAST_FORWARD_STEPS_PER_TICK := 4

var error_message := ""
var fixed_delta := DEFAULT_FIXED_DELTA
var requested_steps := -1
var run_mode := SimulationKernel.RunMode.REAL_TIME
var show_help := false
var steps_per_tick := DEFAULT_FAST_FORWARD_STEPS_PER_TICK


func parse(arguments: Array[String]) -> Error:
	_reset()
	var index := 0
	while index < arguments.size():
		var argument := arguments[index]
		match argument:
			"--help", "-h":
				show_help = true
				index += 1
			"--steps":
				var value_result := _require_value(arguments, index, argument)
				if value_result != OK:
					return value_result
				var value := arguments[index + 1]
				if not value.is_valid_int() or value.to_int() < 0:
					return _fail("--steps must be a non-negative integer")
				requested_steps = value.to_int()
				index += 2
			"--fixed-dt":
				var value_result := _require_value(arguments, index, argument)
				if value_result != OK:
					return value_result
				var value := arguments[index + 1]
				if not value.is_valid_float():
					return _fail("--fixed-dt must be a positive number")
				fixed_delta = value.to_float()
				if fixed_delta <= 0.0 or is_nan(fixed_delta) or is_inf(fixed_delta):
					return _fail("--fixed-dt must be a positive finite number")
				var requested_tick_rate := 1.0 / fixed_delta
				var integral_tick_rate := roundi(requested_tick_rate)
				if (
					integral_tick_rate < 1
					or integral_tick_rate > 1000
					or not is_equal_approx(requested_tick_rate, float(integral_tick_rate))
				):
					return _fail("--fixed-dt must be the reciprocal of a whole tick rate from 1 to 1000")
				index += 2
			"--mode":
				var value_result := _require_value(arguments, index, argument)
				if value_result != OK:
					return value_result
				var value := arguments[index + 1]
				match value:
					"real-time":
						run_mode = SimulationKernel.RunMode.REAL_TIME
					"fast":
						run_mode = SimulationKernel.RunMode.FAST_FORWARD
					_:
						return _fail("--mode must be 'real-time' or 'fast'")
				index += 2
			"--steps-per-tick":
				var value_result := _require_value(arguments, index, argument)
				if value_result != OK:
					return value_result
				var value := arguments[index + 1]
				if not value.is_valid_int() or value.to_int() < 1 or value.to_int() > 1024:
					return _fail("--steps-per-tick must be an integer from 1 to 1024")
				steps_per_tick = value.to_int()
				index += 2
			_:
				return _fail("unknown simulator argument: %s" % argument)

	return OK


func usage() -> String:
	return "\n".join(
		[
			"Robo Sim command-line options:",
			"  --steps COUNT           Run exactly COUNT steps and exit.",
			"  --fixed-dt SECONDS      Set the fixed simulation timestep.",
			"  --mode MODE             Use 'real-time' or 'fast' execution.",
			"  --steps-per-tick COUNT  Steps per physics tick in unbounded fast mode.",
			"  --help                   Show this help and exit.",
		]
	)


func _require_value(arguments: Array[String], index: int, option: String) -> Error:
	if index + 1 < arguments.size():
		return OK
	return _fail("%s requires a value" % option)


func _fail(message: String) -> Error:
	error_message = message
	return ERR_INVALID_PARAMETER


func _reset() -> void:
	error_message = ""
	fixed_delta = DEFAULT_FIXED_DELTA
	requested_steps = -1
	run_mode = SimulationKernel.RunMode.REAL_TIME
	show_help = false
	steps_per_tick = DEFAULT_FAST_FORWARD_STEPS_PER_TICK
