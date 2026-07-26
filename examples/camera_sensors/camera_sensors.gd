extends Node3D

const CAMERA_TEST_ARGUMENT := "--camera-smoke-test"
const TEST_TIMEOUT_MILLISECONDS := 8000

@onready var disabled_camera: RgbCameraSensor = $DisabledCamera
@onready var fast_camera: RgbCameraSensor = $FastCamera
@onready var fast_mount: Node3D = $FastCameraMount
@onready var fast_preview: TextureRect = $Hud/Panel/Rows/Fast/Preview
@onready var kernel: SimulationKernel = $SimulationKernel
@onready var main_camera: Camera3D = $MainCamera
@onready var slow_camera: RgbCameraSensor = $SlowCamera
@onready var slow_mount: Node3D = $SlowCameraMount
@onready var slow_preview: TextureRect = $Hud/Panel/Rows/Slow/Preview

var _deadline_milliseconds := 0
var _test_requested := false


func _ready() -> void:
	main_camera.look_at(Vector3(0.0, 0.5, 0.0))
	fast_mount.look_at(Vector3(0.0, 0.55, 0.0))
	slow_mount.look_at(Vector3(0.0, 0.45, 0.0))

	_test_requested = CAMERA_TEST_ARGUMENT in OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless":
		if _test_requested:
			call_deferred("_run_headless_test")
		return

	fast_preview.texture = fast_camera.get_viewport_texture()
	slow_preview.texture = slow_camera.get_viewport_texture()
	if _test_requested:
		_deadline_milliseconds = Time.get_ticks_msec() + TEST_TIMEOUT_MILLISECONDS


func _process(_delta: float) -> void:
	if not _test_requested or DisplayServer.get_name() == "headless":
		return
	if Time.get_ticks_msec() > _deadline_milliseconds:
		_fail("timed out waiting for rendered camera frames")
		return
	if fast_camera.measurement_count < 5 or slow_camera.measurement_count < 2:
		return

	var fast_data: Dictionary = fast_camera.last_measurement["data"]
	var slow_data: Dictionary = slow_camera.last_measurement["data"]
	if not _require(fast_data["resolution"] == Vector2i(160, 120), "fast camera resolution"):
		return
	if not _require(slow_data["resolution"] == Vector2i(80, 60), "slow camera resolution"):
		return
	if not _require(is_equal_approx(fast_camera.last_measurement["timestamp"], 0.5), "fast timestamp"):
		return
	if not _require(is_equal_approx(slow_camera.last_measurement["timestamp"], 0.5), "slow timestamp"):
		return
	if not _require(fast_camera.rendered_frame_count >= 5, "fast camera completed renders"):
		return
	if not _require(slow_camera.rendered_frame_count >= 2, "slow camera completed renders"):
		return
	if not _require(not disabled_camera.has_render_resources(), "disabled camera has no viewport"):
		return
	if not _require(
		_image_has_scene_contrast(fast_data["image"]),
		"fast camera sees reference geometry",
	):
		return
	if not _require(
		_image_has_scene_contrast(slow_data["image"]),
		"slow camera sees reference geometry",
	):
		return

	print(
		"CAMERA_GRAPHICAL_SUMMARY fast=%d slow=%d fast_size=%s slow_size=%s time=%.2f"
		% [
			fast_camera.measurement_count,
			slow_camera.measurement_count,
			fast_data["resolution"],
			slow_data["resolution"],
			kernel.clock.simulation_time,
		]
	)
	print("CAMERA_GRAPHICAL_TEST_OK")
	get_tree().quit(0)


func _run_headless_test() -> void:
	kernel.reset_simulation()
	kernel.start_simulation()
	var completed_steps := kernel.run_steps(50)
	if not _require(completed_steps == 50, "headless camera example completed 50 steps"):
		return
	if not _require(is_equal_approx(kernel.clock.simulation_time, 0.5), "headless simulation timestamp"):
		return
	if not _require(fast_camera.measurement_count == 0, "headless fast camera publishes no pixels"):
		return
	if not _require(slow_camera.measurement_count == 0, "headless slow camera publishes no pixels"):
		return
	if not _require(
		fast_camera.dropped_frame_count == 5,
		"headless fast camera tracks five due frames",
	):
		return
	if not _require(
		slow_camera.dropped_frame_count == 2,
		"headless slow camera tracks two due frames",
	):
		return
	if not _require(not fast_camera.has_render_resources(), "headless fast camera has no viewport"):
		return
	if not _require(not slow_camera.has_render_resources(), "headless slow camera has no viewport"):
		return
	if not _require(disabled_camera.dropped_frame_count == 0, "disabled camera schedules no frames"):
		return
	print(
		"CAMERA_HEADLESS_SUMMARY steps=%d time=%.2f fast_dropped=%d slow_dropped=%d"
		% [
			completed_steps,
			kernel.clock.simulation_time,
			fast_camera.dropped_frame_count,
			slow_camera.dropped_frame_count,
		]
	)
	print("CAMERA_HEADLESS_TEST_OK")
	get_tree().quit(0)


func _image_has_scene_contrast(image: Image) -> bool:
	if not is_instance_valid(image) or image.is_empty():
		return false
	var corner := image.get_pixel(2, 2)
	var center := image.get_pixel(image.get_width() / 2, image.get_height() / 2)
	return not corner.is_equal_approx(center)


func _require(condition: bool, message: String) -> bool:
	if condition:
		return true
	_fail(message)
	return false


func _fail(message: String) -> void:
	printerr("CAMERA_EXAMPLE_TEST_FAILED: %s" % message)
	get_tree().quit(1)
