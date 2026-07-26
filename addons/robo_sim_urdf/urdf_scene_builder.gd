class_name UrdfSceneBuilder
extends RefCounted

const CoordinatesScript := preload("res://addons/robo_sim_urdf/urdf_coordinates.gd")

var _coordinates = CoordinatesScript.new()


func build_scene(
	model: Dictionary,
	source_path: String,
	options: Dictionary = {},
) -> Dictionary:
	var diagnostics: Array[Dictionary] = []
	var root := Node3D.new()
	root.name = _safe_node_name(model["name"], "ImportedRobot")
	root.set_meta("urdf_robot_name", model["name"])
	root.set_meta("urdf_source_path", source_path)
	root.set_meta("urdf_import_version", 1)

	var links_container := Node3D.new()
	links_container.name = "Links"
	_add_owned(root, links_container, root)
	var joints_container := Node3D.new()
	joints_container.name = "Joints"
	_add_owned(root, joints_container, root)

	var node_names := _link_node_names(model["links"])
	var rest_transforms := _calculate_rest_transforms(model)
	for link in model["links"]:
		var body := _build_link(
			link,
			node_names[link["name"]],
			rest_transforms.get(link["name"], Transform3D.IDENTITY),
			source_path,
			options,
			diagnostics,
			root,
		)
		_add_owned_recursive(links_container, body, root)

	for joint in model["joints"]:
		var joint_node := _build_joint(joint, node_names, rest_transforms)
		_add_owned(joints_container, joint_node, root)

	return {
		"diagnostics": diagnostics,
		"ok": not _has_errors(diagnostics),
		"root": root,
	}


func _build_link(
	link: Dictionary,
	node_name: String,
	rest_transform: Transform3D,
	source_path: String,
	options: Dictionary,
	diagnostics: Array[Dictionary],
	scene_root: Node,
) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = node_name
	body.transform = rest_transform
	body.set_meta("urdf_link_name", link["name"])
	body.set_meta("urdf_inertial", link["inertial"].duplicate(true))
	_apply_inertial(body, link["inertial"])

	var visuals := Node3D.new()
	visuals.name = "Visuals"
	body.add_child(visuals)
	for index in link["visuals"].size():
		var visual: Node3D = _build_visual(
			link["visuals"][index],
			link["name"],
			index,
			source_path,
			options,
			diagnostics,
		)
		if visual != null:
			visuals.add_child(visual)

	var collisions := Node3D.new()
	collisions.name = "Collisions"
	body.add_child(collisions)
	for index in link["collisions"].size():
		var collision: CollisionShape3D = _build_collision(
			link["collisions"][index],
			link["name"],
			index,
			source_path,
			options,
			diagnostics,
		)
		if collision != null:
			collisions.add_child(collision)
	return body


func _apply_inertial(body: RigidBody3D, inertial: Dictionary) -> void:
	if inertial.is_empty():
		return
	body.mass = inertial["mass"]
	var origin: Dictionary = inertial["origin"]
	body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	body.center_of_mass = _coordinates.origin_to_godot(origin["xyz"], origin["rpy"]).origin
	var tensor: Dictionary = inertial["inertia"]
	body.inertia = Vector3(tensor["iyy"], tensor["izz"], tensor["ixx"])


func _build_visual(
	instance_data: Dictionary,
	link_name: String,
	index: int,
	source_path: String,
	options: Dictionary,
	diagnostics: Array[Dictionary],
) -> Node3D:
	var geometry: Dictionary = instance_data["geometry"]
	if geometry.is_empty():
		return null
	var visual_name := _instance_node_name(instance_data, link_name, "visual", index)
	var origin: Dictionary = instance_data["origin"]
	var origin_transform: Transform3D = _coordinates.origin_to_godot(
		origin["xyz"], origin["rpy"]
	)
	var visual: Node3D
	match geometry["type"]:
		"box":
			var mesh := BoxMesh.new()
			mesh.size = _coordinates.size_to_godot(geometry["size"])
			visual = _mesh_instance(mesh, visual_name)
		"sphere":
			var mesh := SphereMesh.new()
			mesh.radius = geometry["radius"]
			mesh.height = geometry["radius"] * 2.0
			visual = _mesh_instance(mesh, visual_name)
		"cylinder":
			var mesh := CylinderMesh.new()
			mesh.top_radius = geometry["radius"]
			mesh.bottom_radius = geometry["radius"]
			mesh.height = geometry["length"]
			visual = _mesh_instance(mesh, visual_name)
		"mesh":
			var resource_path := _resolve_mesh_path(
				geometry["filename"], source_path, options, diagnostics, link_name
			)
			if resource_path.is_empty():
				return null
			var resource := ResourceLoader.load(resource_path)
			if resource is Mesh:
				visual = _mesh_instance(resource, visual_name)
			elif resource is PackedScene:
				visual = resource.instantiate() as Node3D
				if visual == null:
					_error(
						diagnostics,
						"URDF_MESH_LOAD_FAILED",
						"Mesh scene '%s' does not instantiate as Node3D." % resource_path,
						link_name,
					)
					return null
				visual.name = visual_name
			else:
				_error(
					diagnostics,
					"URDF_MESH_LOAD_FAILED",
					"Resource '%s' is not a Godot Mesh or 3D PackedScene." % resource_path,
					link_name,
				)
				return null
			origin_transform = (
				origin_transform
				* Transform3D(_coordinates.mesh_basis_to_godot(geometry["scale"]), Vector3.ZERO)
			)
	visual.transform = origin_transform
	_apply_material(visual, instance_data["material"])
	visual.set_meta("urdf_geometry_type", geometry["type"])
	return visual


func _build_collision(
	instance_data: Dictionary,
	link_name: String,
	index: int,
	source_path: String,
	options: Dictionary,
	diagnostics: Array[Dictionary],
) -> CollisionShape3D:
	var geometry: Dictionary = instance_data["geometry"]
	if geometry.is_empty():
		return null
	var collision := CollisionShape3D.new()
	collision.name = _instance_node_name(instance_data, link_name, "collision", index)
	var origin: Dictionary = instance_data["origin"]
	var collision_transform: Transform3D = _coordinates.origin_to_godot(
		origin["xyz"], origin["rpy"]
	)
	match geometry["type"]:
		"box":
			var shape := BoxShape3D.new()
			shape.size = _coordinates.size_to_godot(geometry["size"])
			collision.shape = shape
		"sphere":
			var shape := SphereShape3D.new()
			shape.radius = geometry["radius"]
			collision.shape = shape
		"cylinder":
			var shape := CylinderShape3D.new()
			shape.radius = geometry["radius"]
			shape.height = geometry["length"]
			collision.shape = shape
		"mesh":
			var resource_path := _resolve_mesh_path(
				geometry["filename"], source_path, options, diagnostics, link_name
			)
			if resource_path.is_empty():
				collision.free()
				return null
			var mesh := _mesh_from_resource(ResourceLoader.load(resource_path))
			if mesh == null:
				_error(
					diagnostics,
					"URDF_COLLISION_MESH_UNAVAILABLE",
					"Collision mesh '%s' contains no loadable Mesh resource." % resource_path,
					link_name,
				)
				collision.free()
				return null
			collision.shape = mesh.create_trimesh_shape()
			collision_transform = (
				collision_transform
				* Transform3D(_coordinates.mesh_basis_to_godot(geometry["scale"]), Vector3.ZERO)
			)
	collision.transform = collision_transform
	collision.set_meta("urdf_geometry_type", geometry["type"])
	return collision


func _mesh_instance(mesh: Mesh, node_name: String) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	return instance


func _mesh_from_resource(resource: Resource) -> Mesh:
	if resource is Mesh:
		return resource
	if resource is PackedScene:
		var instance: Node = (resource as PackedScene).instantiate()
		var mesh := _find_first_mesh(instance)
		instance.free()
		return mesh
	return null


func _find_first_mesh(node: Node) -> Mesh:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return (node as MeshInstance3D).mesh
	for child in node.get_children():
		var mesh := _find_first_mesh(child)
		if mesh != null:
			return mesh
	return null


func _apply_material(visual: Node3D, material_data: Dictionary) -> void:
	if not material_data.has("color"):
		return
	var material := StandardMaterial3D.new()
	material.albedo_color = material_data["color"]
	if visual is MeshInstance3D:
		(visual as MeshInstance3D).material_override = material
		return
	for child in visual.find_children("*", "MeshInstance3D", true, false):
		(child as MeshInstance3D).material_override = material


func _build_joint(
	joint: Dictionary,
	node_names: Dictionary,
	rest_transforms: Dictionary,
) -> Generic6DOFJoint3D:
	var result := Generic6DOFJoint3D.new()
	result.name = _safe_node_name(joint["name"], "joint")
	result.node_a = NodePath("../../Links/%s" % node_names[joint["parent"]])
	result.node_b = NodePath("../../Links/%s" % node_names[joint["child"]])

	var parent_rest: Transform3D = rest_transforms.get(joint["parent"], Transform3D.IDENTITY)
	var origin: Dictionary = joint["origin"]
	var joint_rest := parent_rest * _coordinates.origin_to_godot(origin["xyz"], origin["rpy"])
	var converted_axis: Vector3 = _coordinates.vector_to_godot(joint["axis"]).normalized()
	var world_axis := (joint_rest.basis * converted_axis).normalized()
	result.transform = (
		Transform3D(_coordinates.alignment_from_x(world_axis), joint_rest.origin)
	)

	result.set_meta("urdf_axis", converted_axis)
	result.set_meta("urdf_joint_name", joint["name"])
	result.set_meta("urdf_joint_type", joint["type"])
	result.set_meta("urdf_parent_link", joint["parent"])
	result.set_meta("urdf_child_link", joint["child"])
	var limit: Dictionary = joint["limit"]
	result.set_meta("urdf_effort_limit", limit.get("effort", 0.0))
	result.set_meta("urdf_velocity_limit", limit.get("velocity", 0.0))
	if limit.has("lower"):
		result.set_meta("urdf_lower_limit", limit["lower"])
	if limit.has("upper"):
		result.set_meta("urdf_upper_limit", limit["upper"])

	match joint["type"]:
		"continuous":
			result.set("angular_limit_x/enabled", false)
		"revolute":
			result.set("angular_limit_x/lower_angle", limit["lower"])
			result.set("angular_limit_x/upper_angle", limit["upper"])
		"prismatic":
			result.set("linear_limit_x/lower_distance", limit["lower"])
			result.set("linear_limit_x/upper_distance", limit["upper"])
	return result


func _calculate_rest_transforms(model: Dictionary) -> Dictionary:
	var parent_for_child := {}
	var joints_by_parent := {}
	for joint in model["joints"]:
		parent_for_child[joint["child"]] = joint
		if not joints_by_parent.has(joint["parent"]):
			joints_by_parent[joint["parent"]] = []
		joints_by_parent[joint["parent"]].append(joint)

	var rest_transforms := {}
	var pending: Array[String] = []
	for link in model["links"]:
		if not parent_for_child.has(link["name"]):
			rest_transforms[link["name"]] = Transform3D.IDENTITY
			pending.append(link["name"])
	while not pending.is_empty():
		var parent_name := pending.pop_front()
		var parent_transform: Transform3D = rest_transforms[parent_name]
		for joint in joints_by_parent.get(parent_name, []):
			var origin: Dictionary = joint["origin"]
			rest_transforms[joint["child"]] = (
				parent_transform
				* _coordinates.origin_to_godot(origin["xyz"], origin["rpy"])
			)
			pending.append(joint["child"])
	return rest_transforms


func _link_node_names(links: Array) -> Dictionary:
	var names := {}
	var used := {}
	for link in links:
		var base_name := _safe_node_name(link["name"], "link")
		var candidate := base_name
		var suffix := 2
		while used.has(candidate):
			candidate = "%s_%d" % [base_name, suffix]
			suffix += 1
		used[candidate] = true
		names[link["name"]] = candidate
	return names


func _resolve_mesh_path(
	filename: String,
	source_path: String,
	options: Dictionary,
	diagnostics: Array[Dictionary],
	context: String,
) -> String:
	var resolved := ""
	if filename.begins_with("package://"):
		var package_reference := filename.trim_prefix("package://")
		var separator := package_reference.find("/")
		if separator <= 0:
			_error(
				diagnostics,
				"URDF_PACKAGE_PATH_UNRESOLVED",
				"Package mesh path '%s' must include a package and relative path." % filename,
				context,
			)
			return ""
		var package_name := package_reference.left(separator)
		var package_relative := package_reference.substr(separator + 1)
		var package_roots: Dictionary = options.get("package_roots", {})
		if not package_roots.has(package_name):
			_error(
				diagnostics,
				"URDF_PACKAGE_PATH_UNRESOLVED",
				"No package root was configured for '%s' while resolving '%s'."
				% [package_name, filename],
				context,
			)
			return ""
		resolved = String(package_roots[package_name]).path_join(package_relative).simplify_path()
	elif filename.begins_with("res://"):
		resolved = filename.simplify_path()
	elif filename.begins_with("file://") or filename.is_absolute_path():
		_error(
			diagnostics,
			"URDF_EXTERNAL_MESH_PATH",
			"Mesh '%s' is outside the Godot project; copy it under res://." % filename,
			context,
		)
		return ""
	else:
		resolved = source_path.get_base_dir().path_join(filename).simplify_path()

	if not resolved.begins_with("res://"):
		_error(
			diagnostics,
			"URDF_EXTERNAL_MESH_PATH",
			"Resolved mesh '%s' is outside res:// and cannot be imported." % resolved,
			context,
		)
		return ""
	if not ResourceLoader.exists(resolved):
		_error(
			diagnostics,
			"URDF_MESH_NOT_FOUND",
			"Mesh resource '%s' was not found. Check the path relative to the URDF." % resolved,
			context,
		)
		return ""
	return resolved


func _instance_node_name(
	instance_data: Dictionary,
	link_name: String,
	kind: String,
	index: int,
) -> String:
	var requested := String(instance_data["name"])
	if requested.is_empty():
		requested = "%s_%s_%d" % [link_name, kind, index]
	return _safe_node_name(requested, "%s_%d" % [kind, index])


func _safe_node_name(requested: String, fallback: String) -> String:
	var validated := requested.validate_node_name().strip_edges()
	return fallback if validated.is_empty() else validated


func _add_owned(parent: Node, child: Node, scene_root: Node) -> void:
	parent.add_child(child)
	child.owner = scene_root


func _add_owned_recursive(parent: Node, child: Node, scene_root: Node) -> void:
	parent.add_child(child)
	_set_owner_recursive(child, scene_root)


func _set_owner_recursive(node: Node, scene_root: Node) -> void:
	node.owner = scene_root
	for child in node.get_children():
		_set_owner_recursive(child, scene_root)


func _has_errors(diagnostics: Array[Dictionary]) -> bool:
	for diagnostic in diagnostics:
		if diagnostic["severity"] == "error":
			return true
	return false


func _error(
	diagnostics: Array[Dictionary],
	code: String,
	message: String,
	context: String,
) -> void:
	diagnostics.append(
		{"code": code, "context": context, "message": message, "severity": "error"}
	)
