extends SceneTree

const CliScript := preload("res://simulator/core/simulator_cli.gd")
const KernelScript := preload("res://simulator/core/simulation_kernel.gd")

var _assertion_count := 0
var _failure_count := 0


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	_test_valid_arguments()
	_test_invalid_arguments()

	if _failure_count == 0:
		print("CLI_UNIT_TESTS_OK: %d assertions passed" % _assertion_count)
		quit(0)
		return

	printerr("CLI_UNIT_TESTS_FAILED: %d assertion(s) failed" % _failure_count)
	quit(1)


func _test_valid_arguments() -> void:
	var cli = CliScript.new()
	var arguments: Array[String] = [
		"--steps",
		"12",
		"--fixed-dt",
		"0.02",
		"--mode",
		"fast",
		"--steps-per-tick",
		"8",
	]
	_expect_equal(cli.parse(arguments), OK, "valid CLI arguments should parse")
	_expect_equal(cli.requested_steps, 12, "CLI should parse the requested step count")
	_expect_approx(cli.fixed_delta, 0.02, "CLI should parse the fixed timestep")
	_expect_equal(cli.run_mode, KernelScript.RunMode.FAST_FORWARD, "CLI should parse fast mode")
	_expect_equal(cli.steps_per_tick, 8, "CLI should parse steps per tick")


func _test_invalid_arguments() -> void:
	var cli = CliScript.new()
	var arguments: Array[String] = ["--steps", "-1"]
	_expect_equal(
		cli.parse(arguments),
		ERR_INVALID_PARAMETER,
		"negative bounded step counts should be rejected",
	)
	_expect_true(not cli.error_message.is_empty(), "invalid CLI input should explain the error")

	var invalid_delta_cli = CliScript.new()
	var invalid_delta_arguments: Array[String] = ["--fixed-dt", "0.03"]
	_expect_equal(
		invalid_delta_cli.parse(invalid_delta_arguments),
		ERR_INVALID_PARAMETER,
		"fixed timesteps must map to an integral engine tick rate",
	)


func _expect_equal(actual: Variant, expected: Variant, message: String) -> void:
	_assertion_count += 1
	if actual == expected:
		return

	_failure_count += 1
	printerr("FAIL: %s (expected %s, got %s)" % [message, expected, actual])


func _expect_approx(actual: float, expected: float, message: String) -> void:
	_assertion_count += 1
	if is_equal_approx(actual, expected):
		return

	_failure_count += 1
	printerr("FAIL: %s (expected %f, got %f)" % [message, expected, actual])


func _expect_true(condition: bool, message: String) -> void:
	_assertion_count += 1
	if condition:
		return

	_failure_count += 1
	printerr("FAIL: %s" % message)
