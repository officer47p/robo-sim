extends Node3D

const BENCHMARK_CASES: Array[Dictionary] = [
	{"name": "coarse", "resolution": 4.0, "rays": 90},
	{"name": "standard", "resolution": 1.0, "rays": 360},
	{"name": "dense", "resolution": 0.25, "rays": 1440},
]
const FIXED_DELTA := 0.02
const SCANS_PER_CASE := 10
const SCAN_FREQUENCY_HZ := 50.0

@onready var scan_origin: Marker3D = $ScanOrigin


func _ready() -> void:
	call_deferred("_run_benchmark")


func _run_benchmark() -> void:
	await get_tree().physics_frame
	for benchmark_case in BENCHMARK_CASES:
		if not _run_case(benchmark_case):
			get_tree().quit(1)
			return

	print("LIDAR_BENCHMARK_OK")
	get_tree().quit(0)


func _run_case(benchmark_case: Dictionary) -> bool:
	var sensor := RaycastLidarSensor.new()
	sensor.history_capacity = 0
	sensor.sensor_name = "lidar_benchmark_%s" % benchmark_case["name"]
	sensor.visualization_enabled = false
	add_child(sensor)
	sensor.set_target(scan_origin)
	if sensor.configure(SCAN_FREQUENCY_HZ, 0.0, 0.0, 101) != OK:
		printerr("LIDAR_BENCHMARK_FAILED: shared sensor configuration failed")
		sensor.free()
		return false
	if (
		sensor.configure_lidar(
			360.0,
			benchmark_case["resolution"],
			0.1,
			20.0,
			1,
		)
		!= OK
	):
		printerr("LIDAR_BENCHMARK_FAILED: LiDAR configuration failed")
		sensor.free()
		return false

	var clock := SimulationClock.new()
	if clock.configure_fixed_delta(FIXED_DELTA) != OK or not clock.start():
		printerr("LIDAR_BENCHMARK_FAILED: clock configuration failed")
		sensor.free()
		return false
	sensor.simulation_initialize({"clock": clock})

	var started_usec := Time.get_ticks_usec()
	for _scan in SCANS_PER_CASE:
		clock.advance()
		sensor.simulation_after_step({"clock": clock})
	var elapsed_usec := Time.get_ticks_usec() - started_usec

	var rays_per_scan: int = sensor.last_measurement["data"]["ray_count"]
	var scan_count := sensor.measurement_count
	var total_rays := rays_per_scan * scan_count
	var elapsed_seconds := maxf(float(elapsed_usec) / 1_000_000.0, 0.000001)
	var rays_per_second := float(total_rays) / elapsed_seconds
	var valid: bool = (
		rays_per_scan == benchmark_case["rays"]
		and scan_count == SCANS_PER_CASE
		and sensor.last_measurement["data"]["valid"]
	)
	print(
		(
			"LIDAR_BENCHMARK_CASE name=%s rays_per_scan=%d scans=%d total_rays=%d "
			+ "elapsed_ms=%.3f rays_per_second=%.0f"
		)
		% [
			benchmark_case["name"],
			rays_per_scan,
			scan_count,
			total_rays,
			float(elapsed_usec) / 1000.0,
			rays_per_second,
		]
	)
	sensor.free()
	if not valid:
		printerr("LIDAR_BENCHMARK_FAILED: benchmark output shape was invalid")
	return valid
