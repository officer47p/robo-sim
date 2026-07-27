extends SceneTree

const VALID_SCENARIO := {
	"duration": 1.0,
	"name": "unit-scenario",
	"physics": {"fixed_delta": 0.02},
	"recording": {"enabled": true, "file": "unit.jsonl"},
	"robot": {
		"entity_id": "robot.base",
		"rotation_degrees": [0, 10, 0],
		"scene": "res://simulator/robots/differential_drive_robot.tscn",
		"translation": [0, 0.24, 1],
	},
	"schema_version": 1,
	"seed": 41,
	"sensors": {
		"lidar": {
			"angular_resolution_degrees": 5,
			"enabled": true,
			"field_of_view_degrees": 270,
			"update_frequency_hz": 10,
		},
		"rgb_camera": {"enabled": false, "resolution": [160, 120]},
	},
	"world": {"scene": "res://examples/empty_world/empty_world.tscn"},
}

var _assertion_count := 0
var _failure_count := 0


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	_test_valid_definition()
	_test_invalid_definitions()
	_test_cli()
	_test_value_encoding()

	if _failure_count == 0:
		print("SCENARIO_UNIT_TESTS_OK: %d assertions passed" % _assertion_count)
		quit(0)
		return
	printerr("SCENARIO_UNIT_TESTS_FAILED: %d assertion(s) failed" % _failure_count)
	quit(1)


func _test_valid_definition() -> void:
	var definition := ScenarioDefinition.new()
	_expect_equal(
		definition.parse_dictionary(VALID_SCENARIO.duplicate(true)),
		OK,
		"valid scenario should parse",
	)
	_expect_equal(definition.step_count(), 50, "duration should produce exact steps")
	var normalized := definition.to_dictionary()
	_expect_equal(normalized["schema_version"], 1, "schema version should normalize")
	_expect_equal(normalized["seed"], 41, "seed should normalize as integer")
	_expect_approx(
		normalized["robot"]["translation"][1],
		0.24,
		"translation should normalize as floats",
	)


func _test_invalid_definitions() -> void:
	var unknown := VALID_SCENARIO.duplicate(true)
	unknown["unexpected"] = true
	_expect_invalid(unknown, "unknown field", "unknown fields should fail")

	var fractional_steps := VALID_SCENARIO.duplicate(true)
	fractional_steps["duration"] = 1.01
	_expect_invalid(
		fractional_steps,
		"exact supported number",
		"fractional step durations should fail",
	)

	var unsupported_version := VALID_SCENARIO.duplicate(true)
	unsupported_version["schema_version"] = 2
	_expect_invalid(
		unsupported_version,
		"unsupported scenario",
		"future schema versions should fail",
	)

	var invalid_sensor := VALID_SCENARIO.duplicate(true)
	invalid_sensor["sensors"] = {"lidar": {"unknown": 2}}
	_expect_invalid(invalid_sensor, "unknown field", "unknown sensor fields should fail")

	var invalid_json := ScenarioDefinition.new()
	_expect_equal(invalid_json.parse_json("{"), ERR_INVALID_DATA, "malformed JSON should fail")
	_expect_true(
		invalid_json.error_message.contains("invalid JSON"),
		"malformed JSON should explain the parse error",
	)


func _test_cli() -> void:
	var cli := ScenarioCli.new()
	var arguments: Array[String] = [
		"--scenario",
		"res://scenario.json",
		"--output",
		"/tmp/results",
		"--validate-only",
	]
	_expect_equal(cli.parse(arguments), OK, "scenario CLI should parse")
	_expect_equal(cli.scenario_path, "res://scenario.json", "CLI scenario path")
	_expect_equal(cli.output_directory, "/tmp/results", "CLI output directory")
	_expect_true(cli.validate_only, "CLI validate-only flag")

	var missing := ScenarioCli.new()
	_expect_equal(missing.parse([]), ERR_INVALID_PARAMETER, "scenario path is required")
	_expect_true(missing.error_message.contains("--scenario"), "missing scenario explanation")


func _test_value_encoding() -> void:
	var encoded: Dictionary = ScenarioValueEncoder.encode(
		{
			"basis": Basis.IDENTITY,
			"bytes": PackedByteArray([1, 2, 3]),
			"pose": Transform3D(Basis.IDENTITY, Vector3(1, 2, 3)),
			"quaternion": Quaternion.IDENTITY,
		}
	)
	_expect_equal(encoded["bytes"], [1, 2, 3], "packed arrays should encode")
	_expect_equal(encoded["pose"]["translation"], [1.0, 2.0, 3.0], "transform origin")
	_expect_equal(encoded["quaternion"], [0.0, 0.0, 0.0, 1.0], "quaternion encoding")
	var json := JSON.stringify(encoded)
	_expect_true(not json.is_empty(), "encoded values should stringify as JSON")


func _expect_invalid(value: Dictionary, fragment: String, message: String) -> void:
	var definition := ScenarioDefinition.new()
	_expect_equal(definition.parse_dictionary(value), ERR_INVALID_DATA, message)
	_expect_true(definition.error_message.contains(fragment), "%s explanation" % message)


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
