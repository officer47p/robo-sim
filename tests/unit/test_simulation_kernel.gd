extends SceneTree

const ClockScript := preload("res://simulator/core/simulation_clock.gd")
const EntityRegistryScript := preload("res://simulator/core/entity_registry.gd")
const KernelScript := preload("res://simulator/core/simulation_kernel.gd")
const LoggerScript := preload("res://simulator/core/simulation_logger.gd")

var _assertion_count := 0
var _failure_count := 0


class LifecycleProbe extends Node:
	var events: Array[String] = []

	func simulation_initialize(_context: Dictionary) -> void:
		events.append("initialize")

	func simulation_before_step(_context: Dictionary) -> void:
		events.append("before_step")

	func simulation_after_step(_context: Dictionary) -> void:
		events.append("after_step")

	func simulation_reset(_context: Dictionary) -> void:
		events.append("reset")

	func simulation_shutdown(_context: Dictionary) -> void:
		events.append("shutdown")


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	_test_clock_controls()
	_test_clock_rejects_invalid_timestep()
	_test_clock_is_repeatable()
	_test_entity_identifiers_are_stable()
	_test_kernel_pause_and_single_step()
	_test_kernel_lifecycle_and_reset()
	_test_structured_logging()

	if _failure_count == 0:
		print("SIMULATION_UNIT_TESTS_OK: %d assertions passed" % _assertion_count)
		quit(0)
		return

	printerr("SIMULATION_UNIT_TESTS_FAILED: %d assertion(s) failed" % _failure_count)
	quit(1)


func _test_clock_controls() -> void:
	var clock = ClockScript.new()
	_expect_equal(clock.configure_fixed_delta(0.02), OK, "a positive fixed timestep is valid")
	_expect_true(clock.start(), "a stopped clock should start")
	_expect_true(clock.advance(), "a running clock should advance")
	_expect_true(clock.advance(), "a running clock should advance repeatedly")
	_expect_equal(clock.step_count, 2, "the clock should count completed steps")
	_expect_approx(clock.simulation_time, 0.04, "time should derive from step count")

	_expect_true(clock.pause(), "a running clock should pause")
	_expect_false(clock.advance(), "a paused clock should not advance normally")
	_expect_equal(clock.step_count, 2, "pause should preserve the step count")
	_expect_true(clock.single_step(), "single-step should work while paused")
	_expect_equal(clock.step_count, 3, "single-step should advance exactly once")
	_expect_approx(clock.simulation_time, 0.06, "single-step should use the fixed timestep")
	_expect_equal(clock.state, ClockScript.State.PAUSED, "single-step should leave the clock paused")

	_expect_true(clock.resume(), "a paused clock should resume")
	_expect_true(clock.advance(), "a resumed clock should advance")
	_expect_equal(
		clock.configure_fixed_delta(0.01),
		ERR_BUSY,
		"the fixed timestep should not change during a run",
	)
	clock.reset()
	_expect_equal(clock.step_count, 0, "reset should clear the step count")
	_expect_approx(clock.simulation_time, 0.0, "reset should clear simulation time")
	_expect_equal(clock.state, ClockScript.State.STOPPED, "reset should stop the clock")


func _test_clock_rejects_invalid_timestep() -> void:
	var clock = ClockScript.new()
	_expect_equal(
		clock.configure_fixed_delta(0.0),
		ERR_INVALID_PARAMETER,
		"a zero fixed timestep should be rejected",
	)
	_expect_equal(
		clock.configure_fixed_delta(-0.1),
		ERR_INVALID_PARAMETER,
		"a negative fixed timestep should be rejected",
	)


func _test_clock_is_repeatable() -> void:
	var first_clock = ClockScript.new()
	var second_clock = ClockScript.new()
	first_clock.configure_fixed_delta(1.0 / 120.0)
	second_clock.configure_fixed_delta(1.0 / 120.0)
	first_clock.start()
	second_clock.start()

	for step in 37:
		_expect_true(first_clock.advance(), "first repeated run should advance at step %d" % step)
		_expect_true(second_clock.advance(), "second repeated run should advance at step %d" % step)

	_expect_equal(first_clock.snapshot(), second_clock.snapshot(), "identical clock inputs should match")


func _test_entity_identifiers_are_stable() -> void:
	var first_registry = EntityRegistryScript.new()
	var first_entity := Node.new()
	var second_entity := Node.new()
	first_entity.name = "First"
	second_entity.name = "Second"

	_expect_equal(
		first_registry.register_entity(first_entity),
		"entity-000001",
		"the first generated identifier should be stable",
	)
	_expect_equal(
		first_registry.register_entity(second_entity, "world.obstacle"),
		"world.obstacle",
		"an explicit valid identifier should be preserved",
	)
	_expect_equal(
		first_registry.register_entity(first_entity),
		"entity-000001",
		"registering the same entity twice should be idempotent",
	)

	var repeated_registry = EntityRegistryScript.new()
	var repeated_first := Node.new()
	_expect_equal(
		repeated_registry.register_entity(repeated_first),
		"entity-000001",
		"equivalent registration order should reproduce generated identifiers",
	)

	first_entity.free()
	second_entity.free()
	repeated_first.free()


func _test_kernel_pause_and_single_step() -> void:
	var kernel = KernelScript.new()
	kernel.auto_initialize = false
	get_root().add_child(kernel)
	_expect_equal(kernel.configure(0.01, KernelScript.RunMode.REAL_TIME, 1), OK, "kernel config")
	_expect_true(kernel.initialize_simulation(), "single-step kernel should initialize")
	_expect_true(kernel.start_simulation(), "single-step kernel should start")
	kernel._physics_process(0.01)
	_expect_equal(kernel.clock.step_count, 1, "running kernel should advance during physics processing")
	_expect_true(kernel.pause_simulation(), "running kernel should pause")
	kernel._physics_process(0.01)
	_expect_equal(kernel.clock.step_count, 1, "paused kernel should not advance")
	_expect_true(kernel.single_step_simulation(), "paused kernel should accept one step")
	kernel._physics_process(0.01)
	_expect_equal(kernel.clock.step_count, 2, "pending single-step should advance exactly once")
	_expect_equal(
		kernel.clock.state,
		ClockScript.State.PAUSED,
		"kernel single-step should leave the clock paused",
	)
	kernel.shutdown_simulation()
	kernel.queue_free()


func _test_kernel_lifecycle_and_reset() -> void:
	var previous_tick_rate := Engine.physics_ticks_per_second
	var kernel = KernelScript.new()
	kernel.auto_initialize = false
	var entity := Node3D.new()
	entity.name = "ResettableEntity"
	entity.position = Vector3(1.0, 2.0, 3.0)
	entity.add_to_group("simulator_entity")
	var probe := LifecycleProbe.new()
	probe.add_to_group("simulation_participant")
	kernel.add_child(entity)
	kernel.add_child(probe)
	get_root().add_child(kernel)

	_expect_equal(kernel.configure(0.01, KernelScript.RunMode.REAL_TIME, 1), OK, "kernel config")
	_expect_true(kernel.initialize_simulation(), "kernel should initialize once")
	_expect_equal(Engine.physics_ticks_per_second, 100, "real-time mode should align physics ticks")
	_expect_equal(probe.events, ["initialize"], "participants should initialize")
	_expect_equal(kernel.get_entity_id(entity), "entity-000001", "kernel should register entities")
	_expect_equal(kernel.run_steps(3), 3, "bounded execution should run the requested steps")
	_expect_equal(kernel.clock.step_count, 3, "bounded execution should update the clock")
	_expect_equal(
		probe.events,
		[
			"initialize",
			"before_step",
			"after_step",
			"before_step",
			"after_step",
			"before_step",
			"after_step",
		],
		"participants should receive ordered step callbacks",
	)

	entity.position = Vector3(9.0, 9.0, 9.0)
	kernel.reset_simulation()
	_expect_equal(entity.position, Vector3(1.0, 2.0, 3.0), "reset should restore initial transforms")
	_expect_equal(kernel.clock.step_count, 0, "kernel reset should reset the clock")
	_expect_equal(probe.events[-1], "reset", "participants should receive reset")

	kernel.shutdown_simulation()
	_expect_equal(probe.events[-1], "shutdown", "participants should shut down")
	_expect_equal(
		Engine.physics_ticks_per_second,
		previous_tick_rate,
		"shutdown should restore the previous physics tick rate",
	)
	kernel.queue_free()


func _test_structured_logging() -> void:
	var clock = ClockScript.new()
	var logger = LoggerScript.new(clock, false)
	clock.configure_fixed_delta(0.25)
	clock.start()
	clock.advance()
	var record: Dictionary = logger.info("test_event", {"entity_id": "entity-000001"})

	_expect_equal(record["level"], "info", "structured logs should include a level")
	_expect_equal(record["event"], "test_event", "structured logs should include an event name")
	_expect_equal(record["step_count"], 1, "structured logs should include the simulation step")
	_expect_approx(record["simulation_time"], 0.25, "logs should use simulation time")
	_expect_equal(
		record["fields"]["entity_id"],
		"entity-000001",
		"structured logs should retain event fields",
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


func _expect_false(condition: bool, message: String) -> void:
	_expect_true(not condition, message)
