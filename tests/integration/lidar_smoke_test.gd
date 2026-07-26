extends Node3D

const COMPLETE_STEP := 50
const EXPECTED_LAYER_ONE_RANGE := 2.5
const EXPECTED_LAYER_TWO_RANGE := 1.25
const RANGE_TOLERANCE := 0.02

@onready var layer_one_lidar: RaycastLidarSensor = $LayerOneLidar
@onready var layer_two_lidar: RaycastLidarSensor = $LayerTwoLidar
@onready var noisy_lidar_a: RaycastLidarSensor = $NoisyLidarA
@onready var noisy_lidar_b: RaycastLidarSensor = $NoisyLidarB
@onready var simulation_kernel: SimulationKernel = $SimulationKernel


func _ready() -> void:
	var configure_result := simulation_kernel.configure(
		0.02,
		SimulationKernel.RunMode.REAL_TIME,
		1,
	)
	if configure_result != OK or not simulation_kernel.initialize_simulation():
		_fail("simulation initialization failed")
		return

	simulation_kernel.step_completed.connect(_on_step_completed)
	if not simulation_kernel.start_simulation():
		_fail("simulation start failed")


func _on_step_completed(step_count: int, _simulation_time: float) -> void:
	if step_count == COMPLETE_STEP:
		_evaluate()


func _evaluate() -> void:
	var layer_one_data: Dictionary = layer_one_lidar.last_measurement["data"]
	var layer_two_data: Dictionary = layer_two_lidar.last_measurement["data"]
	var layer_one_ranges: PackedFloat32Array = layer_one_data["ranges"]
	var layer_two_ranges: PackedFloat32Array = layer_two_data["ranges"]
	var noisy_ranges_a: PackedFloat32Array = noisy_lidar_a.last_measurement["data"]["ranges"]
	var noisy_ranges_b: PackedFloat32Array = noisy_lidar_b.last_measurement["data"]["ranges"]
	var center_index := 1
	var layer_one_center := layer_one_ranges[center_index]
	var layer_two_center := layer_two_ranges[center_index]
	var noisy_center_a := noisy_ranges_a[center_index]
	var noisy_center_b := noisy_ranges_b[center_index]
	var visualization_state_valid := (
		(
			not layer_one_lidar.is_visualization_active()
			and not layer_two_lidar.is_visualization_active()
		)
		if DisplayServer.get_name() == "headless"
		else (
			layer_one_lidar.is_visualization_active()
			and layer_two_lidar.is_visualization_active()
		)
	)
	var passed: bool = (
		layer_one_lidar.measurement_count == 10
		and layer_two_lidar.measurement_count == 10
		and noisy_lidar_a.measurement_count == 10
		and noisy_lidar_b.measurement_count == 10
		and is_equal_approx(layer_one_lidar.last_measurement["timestamp"], 1.0)
		and is_equal_approx(layer_two_lidar.last_measurement["timestamp"], 1.0)
		and layer_one_data["ray_count"] == 3
		and layer_two_data["ray_count"] == 3
		and layer_one_data["valid"]
		and layer_two_data["valid"]
		and layer_one_data["collision_mask"] == 1
		and layer_two_data["collision_mask"] == 2
		and layer_one_data["hit_flags"][center_index] == 1
		and layer_two_data["hit_flags"][center_index] == 1
		and visualization_state_valid
		and absf(layer_one_center - EXPECTED_LAYER_ONE_RANGE) <= RANGE_TOLERANCE
		and absf(layer_two_center - EXPECTED_LAYER_TWO_RANGE) <= RANGE_TOLERANCE
		and is_equal_approx(noisy_center_a, noisy_center_b)
		and not is_equal_approx(noisy_center_a, layer_one_center)
		and _history_is_monotonic(layer_one_lidar.measurement_history)
		and _history_is_monotonic(layer_two_lidar.measurement_history)
	)

	print(
		(
			"LIDAR_SMOKE_SUMMARY scans=%d rays=%d layer_one=%.4f layer_two=%.4f "
			+ "seeded_noise=%.4f timestamp=%.4f"
		)
		% [
			layer_one_lidar.measurement_count,
			layer_one_data["ray_count"],
			layer_one_center,
			layer_two_center,
			noisy_center_a,
			layer_one_lidar.last_measurement["timestamp"],
		]
	)
	simulation_kernel.shutdown_simulation()
	if passed:
		print("LIDAR_SMOKE_TEST_OK")
		get_tree().quit(0)
	else:
		_fail("LiDAR output fell outside expected values")


func _history_is_monotonic(history: Array[Dictionary]) -> bool:
	for index in range(1, history.size()):
		if history[index]["timestamp"] <= history[index - 1]["timestamp"]:
			return false
	return true


func _fail(message: String) -> void:
	printerr("LIDAR_SMOKE_TEST_FAILED: %s" % message)
	get_tree().quit(1)
