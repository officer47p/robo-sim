extends SceneTree

const CoordinatesScript := preload("res://addons/robo_sim_urdf/urdf_coordinates.gd")
const ImporterScript := preload("res://addons/robo_sim_urdf/urdf_importer.gd")
const ARM_FIXTURE := "res://tests/fixtures/urdf/articulated_arm.urdf"
const CLOSED_CHAIN_FIXTURE := "res://tests/fixtures/urdf/closed_chain.urdf.invalid"
const INVALID_FIXTURE := "res://tests/fixtures/urdf/invalid_robot.urdf.invalid"
const MOBILE_FIXTURE := "res://tests/fixtures/urdf/mobile_robot.urdf"
const PACKAGE_MESH_FIXTURE := "res://tests/fixtures/urdf/package_mesh.urdf.invalid"
const UNSUPPORTED_FIXTURE := "res://tests/fixtures/urdf/unsupported_features.urdf"

var _assertion_count := 0
var _failure_count := 0


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	_test_coordinate_conversion()
	_test_mobile_robot_scene()
	_test_articulated_arm_joints_and_mesh()
	_test_actionable_diagnostics()
	_test_package_mesh_resolution()
	_test_reimport_replaces_packed_scene()

	if _failure_count == 0:
		print("URDF_UNIT_TESTS_OK: %d assertions passed" % _assertion_count)
		quit(0)
		return

	printerr("URDF_UNIT_TESTS_FAILED: %d assertion(s) failed" % _failure_count)
	quit(1)


func _test_coordinate_conversion() -> void:
	var coordinates = CoordinatesScript.new()
	_expect_vector_approx(
		coordinates.vector_to_godot(Vector3(1.0, 2.0, 3.0)),
		Vector3(-2.0, 3.0, -1.0),
		"URDF forward/left/up should map to Godot forward/right/up",
	)
	var converted: Transform3D = coordinates.origin_to_godot(
		Vector3(1.0, 2.0, 3.0),
		Vector3.ZERO,
	)
	_expect_vector_approx(
		converted.origin,
		Vector3(-2.0, 3.0, -1.0),
		"origin translation should use the documented basis change",
	)
	_expect_vector_approx(
		coordinates.size_to_godot(Vector3(1.0, 2.0, 3.0)),
		Vector3(2.0, 3.0, 1.0),
		"box dimensions should follow converted axes",
	)


func _test_mobile_robot_scene() -> void:
	var importer = ImporterScript.new()
	var result: Dictionary = importer.import_file(MOBILE_FIXTURE)
	_expect_true(result["ok"], "mobile fixture should import")
	_expect_equal(_error_count(result["diagnostics"]), 0, "mobile fixture should have no errors")
	if not result["ok"]:
		return

	var root: Node3D = (result["packed_scene"] as PackedScene).instantiate()
	var links := root.get_node("Links")
	var joints := root.get_node("Joints")
	_expect_equal(root.name, "fixture_diff_drive", "robot name should become scene root name")
	_expect_equal(links.get_child_count(), 3, "mobile robot should contain three links")
	_expect_equal(joints.get_child_count(), 2, "mobile robot should contain two joints")

	var base := links.get_node("base_link") as RigidBody3D
	_expect_approx(base.mass, 8.0, "base inertial mass should be applied")
	_expect_equal(base.get_node("Visuals").get_child_count(), 1, "visual geometry stays separate")
	_expect_equal(base.get_node("Collisions").get_child_count(), 1, "collision geometry stays separate")

	var left_link := links.get_node("left_wheel") as RigidBody3D
	var right_link := links.get_node("right_wheel") as RigidBody3D
	_expect_vector_approx(
		left_link.position,
		Vector3(-0.205, 0.1, 0.0),
		"left wheel origin should convert from URDF coordinates",
	)
	_expect_vector_approx(
		right_link.position,
		Vector3(0.205, 0.1, 0.0),
		"right wheel origin should convert from URDF coordinates",
	)

	var left_joint := joints.get_node("left_wheel_joint") as Generic6DOFJoint3D
	_expect_equal(left_joint.get_meta("urdf_joint_type"), "continuous", "joint type metadata")
	_expect_vector_approx(
		left_joint.get_meta("urdf_axis"),
		Vector3.LEFT,
		"URDF positive Y axis should map to Godot negative X",
	)
	_expect_equal(
		left_joint.get("angular_limit_x/enabled"),
		false,
		"continuous joint should have an unlimited aligned angular axis",
	)
	_expect_equal(left_joint.node_a, NodePath("../../Links/base_link"), "joint parent path")
	_expect_equal(left_joint.node_b, NodePath("../../Links/left_wheel"), "joint child path")
	root.free()


func _test_articulated_arm_joints_and_mesh() -> void:
	var importer = ImporterScript.new()
	var result: Dictionary = importer.import_file(ARM_FIXTURE)
	_expect_true(result["ok"], "arm fixture should import")
	_expect_equal(_error_count(result["diagnostics"]), 0, "arm fixture should have no errors")
	if not result["ok"]:
		return

	var root: Node3D = (result["packed_scene"] as PackedScene).instantiate()
	_expect_equal(root.get_node("Links").get_child_count(), 4, "arm should contain four links")
	_expect_equal(root.get_node("Joints").get_child_count(), 3, "arm should contain three joints")

	var shoulder := root.get_node("Joints/shoulder_joint") as Generic6DOFJoint3D
	_expect_vector_approx(shoulder.get_meta("urdf_axis"), Vector3.UP, "revolute axis conversion")
	_expect_approx(
		shoulder.get("angular_limit_x/lower_angle"),
		-1.57,
		"revolute lower limit should be applied",
	)
	_expect_approx(
		shoulder.get("angular_limit_x/upper_angle"),
		1.2,
		"revolute upper limit should be applied",
	)
	_expect_approx(shoulder.get_meta("urdf_effort_limit"), 15.0, "effort metadata")
	_expect_approx(shoulder.get_meta("urdf_velocity_limit"), 2.5, "velocity metadata")

	var extension := root.get_node("Joints/extension_joint") as Generic6DOFJoint3D
	_expect_vector_approx(
		extension.get_meta("urdf_axis"),
		Vector3.FORWARD,
		"prismatic forward axis conversion",
	)
	_expect_approx(
		extension.get("linear_limit_x/lower_distance"),
		0.0,
		"prismatic lower limit should be applied",
	)
	_expect_approx(
		extension.get("linear_limit_x/upper_distance"),
		0.4,
		"prismatic upper limit should be applied",
	)
	_expect_equal(
		root.get_node("Joints/tool_fixed_joint").get_meta("urdf_joint_type"),
		"fixed",
		"fixed joint should be represented",
	)
	var tool_visuals := root.get_node("Links/tool_link/Visuals")
	var tool_collisions := root.get_node("Links/tool_link/Collisions")
	_expect_equal(tool_visuals.get_child_count(), 1, "OBJ visual should load")
	_expect_equal(tool_collisions.get_child_count(), 1, "OBJ collision should load")
	_expect_true(tool_visuals.get_child(0) is MeshInstance3D, "OBJ visual should become a mesh node")
	_expect_true(
		tool_collisions.get_child(0) is CollisionShape3D,
		"OBJ collision should become a collision shape",
	)
	_expect_true(
		(tool_collisions.get_child(0) as CollisionShape3D).shape != null,
		"OBJ collision should contain a triangle-mesh shape",
	)
	root.free()


func _test_actionable_diagnostics() -> void:
	var importer = ImporterScript.new()
	var unsupported: Dictionary = importer.import_file(UNSUPPORTED_FIXTURE)
	_expect_true(unsupported["ok"], "unsupported optional elements should warn, not abort")
	_expect_true(
		_has_diagnostic(unsupported["diagnostics"], "URDF_UNSUPPORTED_GAZEBO"),
		"Gazebo extension warning should have a stable code",
	)
	_expect_true(
		_has_diagnostic(unsupported["diagnostics"], "URDF_UNSUPPORTED_TRANSMISSION"),
		"transmission warning should have a stable code",
	)
	_expect_true(
		_has_diagnostic(unsupported["diagnostics"], "URDF_UNSUPPORTED_MIMIC"),
		"mimic warning should have a stable code",
	)
	_expect_true(
		_has_diagnostic(unsupported["diagnostics"], "URDF_UNSUPPORTED_MATERIAL_TEXTURE"),
		"complex material warning should have a stable code",
	)

	var invalid: Dictionary = importer.import_file(INVALID_FIXTURE)
	_expect_true(not invalid["ok"], "invalid fixture should fail")
	_expect_true(
		_has_diagnostic(invalid["diagnostics"], "URDF_DUPLICATE_LINK"),
		"duplicate link error should be actionable",
	)
	_expect_true(
		_has_diagnostic(invalid["diagnostics"], "URDF_UNSUPPORTED_JOINT_TYPE"),
		"unsupported joint type error should be actionable",
	)
	_expect_true(
		_has_diagnostic(invalid["diagnostics"], "URDF_UNKNOWN_CHILD_LINK"),
		"unknown child link error should be actionable",
	)
	var closed_chain: Dictionary = importer.import_file(CLOSED_CHAIN_FIXTURE)
	_expect_true(not closed_chain["ok"], "closed-chain fixture should fail")
	_expect_true(
		_has_diagnostic(closed_chain["diagnostics"], "URDF_CLOSED_CHAIN"),
		"closed kinematic chain should be diagnosed explicitly",
	)


func _test_package_mesh_resolution() -> void:
	var importer = ImporterScript.new()
	var unresolved: Dictionary = importer.import_file(PACKAGE_MESH_FIXTURE)
	_expect_true(not unresolved["ok"], "unconfigured package path should fail")
	_expect_true(
		_has_diagnostic(unresolved["diagnostics"], "URDF_PACKAGE_PATH_UNRESOLVED"),
		"unconfigured package path should explain which mapping is missing",
	)
	var configured: Dictionary = importer.import_file(
		PACKAGE_MESH_FIXTURE,
		{"package_roots": {"fixture_pkg": "res://tests/fixtures/urdf"}},
	)
	_expect_true(configured["ok"], "configured package root should resolve mesh resources")
	if configured["ok"]:
		var root: Node3D = (configured["packed_scene"] as PackedScene).instantiate()
		_expect_equal(
			root.get_node("Links/mesh_link/Visuals").get_child_count(),
			1,
			"package visual mesh should import",
		)
		_expect_equal(
			root.get_node("Links/mesh_link/Collisions").get_child_count(),
			1,
			"package collision mesh should import",
		)
		root.free()


func _test_reimport_replaces_packed_scene() -> void:
	var importer = ImporterScript.new()
	var destination := "user://robo_sim_urdf_reimport_test.scn"
	_expect_equal(
		importer.save_import(MOBILE_FIXTURE, destination),
		OK,
		"first resource import should save",
	)
	_expect_equal(
		importer.save_import(MOBILE_FIXTURE, destination),
		OK,
		"reimport should replace the same resource",
	)
	var packed := ResourceLoader.load(destination, "PackedScene", ResourceLoader.CACHE_MODE_REPLACE)
	_expect_true(packed is PackedScene, "reimport destination should remain one packed scene")
	if packed is PackedScene:
		var root: Node3D = packed.instantiate()
		_expect_equal(root.get_child_count(), 2, "reimport should not append duplicate robot roots")
		_expect_equal(root.get_node("Links").get_child_count(), 3, "reimport should retain one link set")
		_expect_equal(root.get_node("Joints").get_child_count(), 2, "reimport should retain one joint set")
		root.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(destination))


func _error_count(diagnostics: Array) -> int:
	var count := 0
	for diagnostic in diagnostics:
		if diagnostic["severity"] == "error":
			count += 1
	return count


func _has_diagnostic(diagnostics: Array, code: String) -> bool:
	for diagnostic in diagnostics:
		if diagnostic["code"] == code and not String(diagnostic["message"]).is_empty():
			return true
	return false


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
	tolerance := 0.0001,
) -> void:
	_assertion_count += 1
	if absf(actual - expected) <= tolerance:
		return
	_failure_count += 1
	printerr("FAIL: %s (expected %f, got %f)" % [message, expected, actual])


func _expect_vector_approx(actual: Vector3, expected: Vector3, message: String) -> void:
	_assertion_count += 1
	if actual.is_equal_approx(expected):
		return
	_failure_count += 1
	printerr("FAIL: %s (expected %s, got %s)" % [message, expected, actual])


func _expect_true(condition: bool, message: String) -> void:
	_assertion_count += 1
	if condition:
		return
	_failure_count += 1
	printerr("FAIL: %s" % message)
