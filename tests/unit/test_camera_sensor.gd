extends SceneTree

const CameraSensorScript := preload("res://simulator/sensors/rgb_camera_sensor.gd")

var _assertion_count := 0
var _failure_count := 0


class TestCameraSensor extends RgbCameraSensor:
	var render_request_count := 0

	func _can_render() -> bool:
		return true

	func _ensure_render_resources() -> void:
		pass

	func _request_render() -> void:
		render_request_count += 1


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	_test_configuration_validation()
	_test_scheduled_delivery_and_dimensions()
	_test_disabled_camera_does_not_backfill()
	_test_independent_camera_schedules()
	_test_headless_camera_does_not_allocate_or_publish()

	if _failure_count == 0:
		print("CAMERA_UNIT_TESTS_OK: %d assertions passed" % _assertion_count)
		quit(0)
		return

	printerr("CAMERA_UNIT_TESTS_FAILED: %d assertion(s) failed" % _failure_count)
	quit(1)


func _test_configuration_validation() -> void:
	var sensor = CameraSensorScript.new()
	_expect_equal(
		sensor.configure_camera(Vector2i(160, 120), 70.0, 0.1, 50.0, 5),
		OK,
		"a valid camera configuration should be accepted",
	)
	_expect_equal(sensor.resolution, Vector2i(160, 120), "resolution should be retained")
	_expect_approx(sensor.field_of_view_degrees, 70.0, "field of view should be retained")
	_expect_approx(sensor.near_clip, 0.1, "near clip should be retained")
	_expect_approx(sensor.far_clip, 50.0, "far clip should be retained")
	_expect_equal(sensor.cull_mask, 5, "render cull mask should be retained")
	_expect_equal(
		sensor.configure_camera(Vector2i(1, 120), 70.0, 0.1, 50.0, 1),
		ERR_INVALID_PARAMETER,
		"both resolution dimensions must be at least two pixels",
	)
	_expect_equal(
		sensor.configure_camera(Vector2i(4097, 120), 70.0, 0.1, 50.0, 1),
		ERR_INVALID_PARAMETER,
		"camera dimensions should have a documented upper bound",
	)
	_expect_equal(
		sensor.configure_camera(Vector2i(160, 120), 180.0, 0.1, 50.0, 1),
		ERR_INVALID_PARAMETER,
		"perspective field of view must be below 180 degrees",
	)
	_expect_equal(
		sensor.configure_camera(Vector2i(160, 120), 70.0, 0.0, 50.0, 1),
		ERR_INVALID_PARAMETER,
		"near clip must be positive",
	)
	_expect_equal(
		sensor.configure_camera(Vector2i(160, 120), 70.0, 2.0, 2.0, 1),
		ERR_INVALID_PARAMETER,
		"far clip must exceed near clip",
	)
	_expect_equal(
		sensor.configure_camera(Vector2i(160, 120), 70.0, 0.1, 50.0, 0),
		ERR_INVALID_PARAMETER,
		"render cull mask must include at least one layer",
	)
	sensor.free()


func _test_scheduled_delivery_and_dimensions() -> void:
	var clock := _new_running_clock(0.01)
	var sensor := TestCameraSensor.new()
	sensor.history_capacity = 8
	sensor.configure(10.0, 0.0, 0.0, 21)
	sensor.configure_camera(Vector2i(160, 120), 75.0, 0.05, 25.0, 1)
	sensor.simulation_initialize({"clock": clock})
	_advance_sensor(clock, sensor, 35)

	_expect_equal(sensor.render_request_count, 1, "due samples should coalesce into one render")
	_expect_equal(sensor.get_pending_capture_count(), 3, "three timestamps should await delivery")
	_expect_equal(sensor.measurement_count, 0, "render requests should not publish synchronously")

	var first_image := Image.create(160, 120, false, Image.FORMAT_RGBA8)
	sensor._complete_rendered_frame(first_image)
	_expect_equal(sensor.measurement_count, 3, "one completed render should deliver all due samples")
	_expect_approx(sensor.measurement_history[0]["timestamp"], 0.1, "first frame timestamp")
	_expect_approx(sensor.measurement_history[1]["timestamp"], 0.2, "second frame timestamp")
	_expect_approx(sensor.measurement_history[2]["timestamp"], 0.3, "third frame timestamp")
	_expect_equal(sensor.last_measurement["data"]["width"], 160, "captured frame width")
	_expect_equal(sensor.last_measurement["data"]["height"], 120, "captured frame height")
	_expect_equal(
		sensor.last_measurement["data"]["resolution"],
		Vector2i(160, 120),
		"captured frame resolution",
	)
	_expect_equal(sensor.last_measurement["data"]["frame_id"], 0, "coalesced frame identifier")
	_expect_true(
		sensor.last_measurement["data"]["image"] is Image,
		"camera output should contain an immutable CPU image",
	)

	_advance_sensor(clock, sensor, 10)
	_expect_equal(sensor.render_request_count, 2, "the next due sample should request a new render")
	sensor._complete_rendered_frame(first_image)
	_expect_equal(sensor.measurement_count, 4, "the next render should publish one sample")
	_expect_approx(sensor.last_measurement["timestamp"], 0.4, "schedule should not drift")
	_expect_equal(sensor.last_measurement["data"]["frame_id"], 1, "render identifiers should advance")
	sensor.free()


func _test_disabled_camera_does_not_backfill() -> void:
	var clock := _new_running_clock(0.01)
	var sensor := TestCameraSensor.new()
	sensor.configure(10.0, 0.0, 0.0, 22)
	sensor.simulation_initialize({"clock": clock})
	sensor.enabled = false
	_advance_sensor(clock, sensor, 20)
	_expect_equal(sensor.render_request_count, 0, "disabled cameras should not request rendering")
	_expect_equal(sensor.measurement_count, 0, "disabled cameras should not publish")

	sensor.enabled = true
	_advance_sensor(clock, sensor, 10)
	_expect_equal(sensor.render_request_count, 1, "reenabled cameras should resume at the next due time")
	sensor._complete_rendered_frame(Image.create(320, 240, false, Image.FORMAT_RGBA8))
	_expect_equal(sensor.measurement_count, 1, "reenabled camera should publish only the new sample")
	_expect_approx(sensor.last_measurement["timestamp"], 0.3, "reenable should not backfill")

	_advance_sensor(clock, sensor, 10)
	_expect_equal(sensor.get_pending_capture_count(), 1, "next frame should await rendering")
	sensor.enabled = false
	_advance_sensor(clock, sensor, 1)
	_expect_equal(sensor.get_pending_capture_count(), 0, "disabling should discard pending capture work")
	_expect_equal(sensor.dropped_frame_count, 1, "discarded pending frame should be counted")
	_expect_equal(sensor.measurement_count, 1, "discarded frame should not publish")
	sensor.free()


func _test_independent_camera_schedules() -> void:
	var clock := _new_running_clock(0.01)
	var fast_camera := TestCameraSensor.new()
	var slow_camera := TestCameraSensor.new()
	fast_camera.history_capacity = 8
	slow_camera.history_capacity = 8
	fast_camera.configure(10.0, 0.0, 0.0, 23)
	slow_camera.configure(4.0, 0.0, 0.0, 24)
	fast_camera.configure_camera(Vector2i(80, 60), 60.0, 0.1, 10.0, 1)
	slow_camera.configure_camera(Vector2i(40, 30), 60.0, 0.1, 10.0, 1)
	fast_camera.simulation_initialize({"clock": clock})
	slow_camera.simulation_initialize({"clock": clock})

	for _step in 50:
		clock.advance()
		var context := {"clock": clock}
		fast_camera.simulation_after_step(context)
		slow_camera.simulation_after_step(context)

	_expect_equal(fast_camera.get_pending_capture_count(), 5, "10 Hz camera independent schedule")
	_expect_equal(slow_camera.get_pending_capture_count(), 2, "4 Hz camera independent schedule")
	fast_camera._complete_rendered_frame(Image.create(80, 60, false, Image.FORMAT_RGBA8))
	slow_camera._complete_rendered_frame(Image.create(40, 30, false, Image.FORMAT_RGBA8))
	_expect_equal(fast_camera.measurement_count, 5, "fast camera sample count")
	_expect_equal(slow_camera.measurement_count, 2, "slow camera sample count")
	_expect_approx(fast_camera.last_measurement["timestamp"], 0.5, "fast camera last timestamp")
	_expect_approx(slow_camera.last_measurement["timestamp"], 0.5, "slow camera last timestamp")
	_expect_equal(fast_camera.last_measurement["data"]["width"], 80, "fast camera width")
	_expect_equal(slow_camera.last_measurement["data"]["width"], 40, "slow camera width")
	fast_camera.free()
	slow_camera.free()


func _test_headless_camera_does_not_allocate_or_publish() -> void:
	var clock := _new_running_clock(0.01)
	var sensor = CameraSensorScript.new()
	sensor.configure(10.0, 0.0, 0.0, 25)
	sensor.simulation_initialize({"clock": clock})
	_advance_sensor(clock, sensor, 20)

	_expect_true(not sensor.is_rendering_available(), "unit tests should detect native headless mode")
	_expect_true(not sensor.has_render_resources(), "headless camera should not allocate a viewport")
	_expect_equal(sensor.measurement_count, 0, "headless camera should not publish dummy pixels")
	_expect_equal(sensor.dropped_frame_count, 2, "headless due frames should be counted as dropped")
	_expect_equal(clock.step_count, 20, "camera unavailability should not stop simulation time")
	sensor.free()


func _new_running_clock(fixed_delta: float) -> SimulationClock:
	var clock := SimulationClock.new()
	clock.configure_fixed_delta(fixed_delta)
	clock.start()
	return clock


func _advance_sensor(clock: SimulationClock, sensor: SimulationSensor, steps: int) -> void:
	for _step in steps:
		clock.advance()
		sensor.simulation_after_step({"clock": clock})


func _expect_equal(actual: Variant, expected: Variant, message: String) -> void:
	_assertion_count += 1
	if actual == expected:
		return

	_failure_count += 1
	printerr("FAIL: %s (expected %s, got %s)" % [message, expected, actual])


func _expect_approx(
	actual: float,
	expected: float,
	message: String,
	tolerance := 0.000001,
) -> void:
	_assertion_count += 1
	if absf(actual - expected) <= tolerance:
		return

	_failure_count += 1
	printerr("FAIL: %s (expected %f, got %f)" % [message, expected, actual])


func _expect_true(condition: bool, message: String) -> void:
	_assertion_count += 1
	if condition:
		return

	_failure_count += 1
	printerr("FAIL: %s" % message)
