class_name UrdfParser
extends RefCounted

const SUPPORTED_JOINT_TYPES := ["fixed", "revolute", "continuous", "prismatic"]


func parse_file(source_path: String) -> Dictionary:
	var diagnostics: Array[Dictionary] = []
	var document_result := _read_document(source_path, diagnostics)
	if not document_result["ok"]:
		return {"diagnostics": diagnostics, "ok": false, "robot": {}}

	var document: Dictionary = document_result["document"]
	if document["name"] != "robot":
		_error(
			diagnostics,
			"URDF_ROOT_NOT_ROBOT",
			"Expected <robot> as the document root, found <%s>." % document["name"],
			"/",
		)
		return {"diagnostics": diagnostics, "ok": false, "robot": {}}

	var robot_name := String(document["attributes"].get("name", "")).strip_edges()
	if robot_name.is_empty():
		_error(diagnostics, "URDF_MISSING_ROBOT_NAME", "<robot> requires a nonempty name.", "/robot")

	var materials := _parse_global_materials(document, diagnostics)
	var links: Array[Dictionary] = []
	var joints: Array[Dictionary] = []
	for child in document["children"]:
		match child["name"]:
			"material":
				pass
			"link":
				links.append(_parse_link(child, materials, diagnostics))
			"joint":
				joints.append(_parse_joint(child, diagnostics))
			"gazebo":
				_warning(
					diagnostics,
					"URDF_UNSUPPORTED_GAZEBO",
					"Gazebo-specific <gazebo> content is ignored.",
					"/robot/gazebo",
				)
			"transmission":
				_warning(
					diagnostics,
					"URDF_UNSUPPORTED_TRANSMISSION",
					"<transmission> is not imported; configure actuators in Robo Sim.",
					"/robot/transmission",
				)
			_:
				_warning(
					diagnostics,
					"URDF_UNSUPPORTED_ELEMENT",
					"Unsupported top-level <%s> element is ignored." % child["name"],
					"/robot/%s" % child["name"],
				)

	_validate_model(links, joints, diagnostics)
	var robot := {
		"joints": joints,
		"links": links,
		"materials": materials,
		"name": robot_name,
		"source_path": source_path,
	}
	return {
		"diagnostics": diagnostics,
		"ok": not _has_errors(diagnostics),
		"robot": robot,
	}


func _read_document(source_path: String, diagnostics: Array[Dictionary]) -> Dictionary:
	var parser := XMLParser.new()
	var open_result := parser.open(source_path)
	if open_result != OK:
		_error(
			diagnostics,
			"URDF_FILE_OPEN_FAILED",
			"Could not open URDF '%s': %s." % [source_path, error_string(open_result)],
			source_path,
		)
		return {"document": {}, "ok": false}

	var document: Dictionary = {}
	var stack: Array[Dictionary] = []
	while true:
		var read_result := parser.read()
		if read_result == ERR_FILE_EOF:
			break
		if read_result != OK:
			_error(
				diagnostics,
				"URDF_XML_PARSE_FAILED",
				"Malformed XML near line %d: %s."
				% [parser.get_current_line(), error_string(read_result)],
				source_path,
			)
			return {"document": {}, "ok": false}

		match parser.get_node_type():
			XMLParser.NODE_ELEMENT:
				var element := {
					"attributes": _current_attributes(parser),
					"children": [],
					"line": parser.get_current_line(),
					"name": parser.get_node_name(),
				}
				if stack.is_empty():
					if document.is_empty():
						document = element
					else:
						_error(
							diagnostics,
							"URDF_MULTIPLE_ROOTS",
							"URDF XML must contain exactly one root element.",
							source_path,
						)
				else:
					var siblings: Array = stack[-1]["children"]
					siblings.append(element)
				if not parser.is_empty():
					stack.append(element)
			XMLParser.NODE_ELEMENT_END:
				if not stack.is_empty():
					stack.pop_back()

	if document.is_empty():
		_error(diagnostics, "URDF_EMPTY_DOCUMENT", "URDF document is empty.", source_path)
		return {"document": {}, "ok": false}
	return {"document": document, "ok": not _has_errors(diagnostics)}


func _current_attributes(parser: XMLParser) -> Dictionary:
	var attributes := {}
	for index in parser.get_attribute_count():
		attributes[parser.get_attribute_name(index)] = parser.get_attribute_value(index)
	return attributes


func _parse_global_materials(
	document: Dictionary,
	diagnostics: Array[Dictionary],
) -> Dictionary:
	var materials := {}
	for material_node in _children_named(document, "material"):
		var material_name := String(material_node["attributes"].get("name", "")).strip_edges()
		if material_name.is_empty():
			_error(
				diagnostics,
				"URDF_MISSING_MATERIAL_NAME",
				"Top-level <material> requires a name.",
				"/robot/material",
			)
			continue
		var material := _parse_material(material_node, diagnostics, "/robot/material")
		if material.has("color"):
			materials[material_name] = material
	return materials


func _parse_link(
	node: Dictionary,
	materials: Dictionary,
	diagnostics: Array[Dictionary],
) -> Dictionary:
	var link_name := String(node["attributes"].get("name", "")).strip_edges()
	var context := "/robot/link[%s]" % link_name
	if link_name.is_empty():
		_error(diagnostics, "URDF_MISSING_LINK_NAME", "<link> requires a name.", "/robot/link")

	var visuals: Array[Dictionary] = []
	for visual_node in _children_named(node, "visual"):
		visuals.append(_parse_geometry_instance(visual_node, true, materials, diagnostics, context))
	var collisions: Array[Dictionary] = []
	for collision_node in _children_named(node, "collision"):
		collisions.append(
			_parse_geometry_instance(collision_node, false, materials, diagnostics, context)
		)

	for child in node["children"]:
		if child["name"] == "soft_body":
			_warning(
				diagnostics,
				"URDF_UNSUPPORTED_SOFT_BODY",
				"Soft-body data on link '%s' is ignored." % link_name,
				context,
			)

	return {
		"collisions": collisions,
		"inertial": _parse_inertial(_first_child(node, "inertial"), diagnostics, context),
		"name": link_name,
		"visuals": visuals,
	}


func _parse_geometry_instance(
	node: Dictionary,
	is_visual: bool,
	materials: Dictionary,
	diagnostics: Array[Dictionary],
	link_context: String,
) -> Dictionary:
	var kind := "visual" if is_visual else "collision"
	var instance_name := String(node["attributes"].get("name", ""))
	var context := "%s/%s[%s]" % [link_context, kind, instance_name]
	var geometry_node := _first_child(node, "geometry")
	var geometry := {}
	if geometry_node.is_empty():
		_error(
			diagnostics,
			"URDF_MISSING_GEOMETRY",
			"<%s> requires one <geometry> child." % kind,
			context,
		)
	else:
		geometry = _parse_geometry(geometry_node, diagnostics, context)

	var material := {}
	if is_visual:
		var material_node := _first_child(node, "material")
		if not material_node.is_empty():
			var material_name := String(material_node["attributes"].get("name", ""))
			material = _parse_material(material_node, diagnostics, "%s/material" % context)
			if not material.has("color") and materials.has(material_name):
				material = materials[material_name].duplicate(true)
			elif not material.has("color") and not material_name.is_empty():
				_warning(
					diagnostics,
					"URDF_UNKNOWN_MATERIAL",
					"Material '%s' is not defined; the default material will be used."
					% material_name,
					"%s/material" % context,
				)

	return {
		"geometry": geometry,
		"material": material,
		"name": instance_name,
		"origin": _parse_origin(_first_child(node, "origin"), diagnostics, context),
	}


func _parse_geometry(
	geometry_node: Dictionary,
	diagnostics: Array[Dictionary],
	context: String,
) -> Dictionary:
	if geometry_node["children"].size() != 1:
		_error(
			diagnostics,
			"URDF_INVALID_GEOMETRY_COUNT",
			"<geometry> requires exactly one primitive or mesh.",
			"%s/geometry" % context,
		)
		return {}

	var shape: Dictionary = geometry_node["children"][0]
	var attributes: Dictionary = shape["attributes"]
	match shape["name"]:
		"box":
			var size := _vector_attribute(
				attributes,
				"size",
				Vector3.ZERO,
				diagnostics,
				"URDF_INVALID_BOX_SIZE",
				"%s/geometry/box" % context,
			)
			if size.x <= 0.0 or size.y <= 0.0 or size.z <= 0.0:
				_error(
					diagnostics,
					"URDF_INVALID_BOX_SIZE",
					"Box size components must be positive.",
					"%s/geometry/box" % context,
				)
			return {"size": size, "type": "box"}
		"sphere":
			var radius := _float_attribute(
				attributes,
				"radius",
				-1.0,
				diagnostics,
				"URDF_INVALID_SPHERE_RADIUS",
				"%s/geometry/sphere" % context,
			)
			if radius <= 0.0:
				_error(
					diagnostics,
					"URDF_INVALID_SPHERE_RADIUS",
					"Sphere radius must be positive.",
					"%s/geometry/sphere" % context,
				)
			return {"radius": radius, "type": "sphere"}
		"cylinder":
			var radius := _float_attribute(
				attributes,
				"radius",
				-1.0,
				diagnostics,
				"URDF_INVALID_CYLINDER",
				"%s/geometry/cylinder" % context,
			)
			var length := _float_attribute(
				attributes,
				"length",
				-1.0,
				diagnostics,
				"URDF_INVALID_CYLINDER",
				"%s/geometry/cylinder" % context,
			)
			if radius <= 0.0 or length <= 0.0:
				_error(
					diagnostics,
					"URDF_INVALID_CYLINDER",
					"Cylinder radius and length must be positive.",
					"%s/geometry/cylinder" % context,
				)
			return {"length": length, "radius": radius, "type": "cylinder"}
		"mesh":
			var filename := String(attributes.get("filename", "")).strip_edges()
			if filename.is_empty():
				_error(
					diagnostics,
					"URDF_MISSING_MESH_FILENAME",
					"Mesh geometry requires a filename.",
					"%s/geometry/mesh" % context,
				)
			var scale := _vector_attribute(
				attributes,
				"scale",
				Vector3.ONE,
				diagnostics,
				"URDF_INVALID_MESH_SCALE",
				"%s/geometry/mesh" % context,
			)
			if scale.x <= 0.0 or scale.y <= 0.0 or scale.z <= 0.0:
				_error(
					diagnostics,
					"URDF_INVALID_MESH_SCALE",
					"Mesh scale components must be positive.",
					"%s/geometry/mesh" % context,
				)
			return {"filename": filename, "scale": scale, "type": "mesh"}
		_:
			_error(
				diagnostics,
				"URDF_UNSUPPORTED_GEOMETRY",
				"Geometry type <%s> is not supported." % shape["name"],
				"%s/geometry/%s" % [context, shape["name"]],
			)
			return {}


func _parse_material(
	node: Dictionary,
	diagnostics: Array[Dictionary],
	context: String,
) -> Dictionary:
	var material := {"name": String(node["attributes"].get("name", ""))}
	var color_node := _first_child(node, "color")
	if not color_node.is_empty():
		var rgba := _float_components(
			String(color_node["attributes"].get("rgba", "")),
			4,
			diagnostics,
			"URDF_INVALID_MATERIAL_COLOR",
			"%s/color" % context,
		)
		if rgba.size() == 4:
			material["color"] = Color(rgba[0], rgba[1], rgba[2], rgba[3])
	if not _first_child(node, "texture").is_empty():
		_warning(
			diagnostics,
			"URDF_UNSUPPORTED_MATERIAL_TEXTURE",
			"Material textures are not imported; use a simple RGBA color.",
			"%s/texture" % context,
		)
	return material


func _parse_inertial(
	node: Dictionary,
	diagnostics: Array[Dictionary],
	link_context: String,
) -> Dictionary:
	if node.is_empty():
		return {}
	var context := "%s/inertial" % link_context
	var mass_node := _first_child(node, "mass")
	var inertia_node := _first_child(node, "inertia")
	if mass_node.is_empty() or inertia_node.is_empty():
		_error(
			diagnostics,
			"URDF_INCOMPLETE_INERTIAL",
			"<inertial> requires both <mass> and <inertia>.",
			context,
		)
		return {}
	var mass := _float_attribute(
		mass_node["attributes"],
		"value",
		-1.0,
		diagnostics,
		"URDF_INVALID_MASS",
		"%s/mass" % context,
	)
	if mass <= 0.0:
		_error(
			diagnostics,
			"URDF_INVALID_MASS",
			"Inertial mass must be positive kilograms.",
			"%s/mass" % context,
		)
	var inertia := {}
	for key in ["ixx", "ixy", "ixz", "iyy", "iyz", "izz"]:
		inertia[key] = _float_attribute(
			inertia_node["attributes"],
			key,
			NAN,
			diagnostics,
			"URDF_INVALID_INERTIA",
			"%s/inertia" % context,
		)
	if inertia.get("ixx", 0.0) <= 0.0 or inertia.get("iyy", 0.0) <= 0.0 or inertia.get(
		"izz", 0.0
	) <= 0.0:
		_error(
			diagnostics,
			"URDF_INVALID_INERTIA",
			"Inertia diagonal values must be positive kg·m².",
			"%s/inertia" % context,
		)
	var inertial_origin := _parse_origin(_first_child(node, "origin"), diagnostics, context)
	if (
		absf(inertia.get("ixy", 0.0)) > 0.000000001
		or absf(inertia.get("ixz", 0.0)) > 0.000000001
		or absf(inertia.get("iyz", 0.0)) > 0.000000001
		or not (inertial_origin["rpy"] as Vector3).is_zero_approx()
	):
		_warning(
			diagnostics,
			"URDF_INERTIA_TENSOR_APPROXIMATED",
			(
				"Godot receives the diagonal inertia in the link frame; the full URDF tensor "
				+ "and inertial rotation remain available as metadata."
			),
			context,
		)
	return {
		"inertia": inertia,
		"mass": mass,
		"origin": inertial_origin,
	}


func _parse_joint(node: Dictionary, diagnostics: Array[Dictionary]) -> Dictionary:
	var attributes: Dictionary = node["attributes"]
	var joint_name := String(attributes.get("name", "")).strip_edges()
	var joint_type := String(attributes.get("type", "")).strip_edges()
	var context := "/robot/joint[%s]" % joint_name
	if joint_name.is_empty():
		_error(diagnostics, "URDF_MISSING_JOINT_NAME", "<joint> requires a name.", context)
	if joint_type not in SUPPORTED_JOINT_TYPES:
		_error(
			diagnostics,
			"URDF_UNSUPPORTED_JOINT_TYPE",
			"Joint '%s' has unsupported type '%s'; supported types are %s."
			% [joint_name, joint_type, ", ".join(SUPPORTED_JOINT_TYPES)],
			context,
		)

	var parent_node := _first_child(node, "parent")
	var child_node := _first_child(node, "child")
	var parent_name := String(parent_node.get("attributes", {}).get("link", "")).strip_edges()
	var child_name := String(child_node.get("attributes", {}).get("link", "")).strip_edges()
	if parent_name.is_empty():
		_error(
			diagnostics,
			"URDF_MISSING_PARENT_LINK",
			"Joint '%s' requires <parent link=\"...\">." % joint_name,
			context,
		)
	if child_name.is_empty():
		_error(
			diagnostics,
			"URDF_MISSING_CHILD_LINK",
			"Joint '%s' requires <child link=\"...\">." % joint_name,
			context,
		)

	var axis := Vector3.RIGHT
	var axis_node := _first_child(node, "axis")
	if not axis_node.is_empty():
		axis = _vector_attribute(
			axis_node["attributes"],
			"xyz",
			Vector3.RIGHT,
			diagnostics,
			"URDF_INVALID_JOINT_AXIS",
			"%s/axis" % context,
		)
	if axis.is_zero_approx():
		_error(
			diagnostics,
			"URDF_INVALID_JOINT_AXIS",
			"Joint axis must be nonzero.",
			"%s/axis" % context,
		)
	else:
		axis = axis.normalized()

	var limit := {}
	if joint_type in ["revolute", "continuous", "prismatic"]:
		var limit_node := _first_child(node, "limit")
		if limit_node.is_empty():
			_error(
				diagnostics,
				"URDF_MISSING_JOINT_LIMIT",
				"Joint '%s' requires a <limit> element." % joint_name,
				context,
			)
		else:
			limit = _parse_limit(limit_node, joint_type, diagnostics, context)
	if not _first_child(node, "mimic").is_empty():
		_warning(
			diagnostics,
			"URDF_UNSUPPORTED_MIMIC",
			"Mimic behavior on joint '%s' is ignored." % joint_name,
			"%s/mimic" % context,
		)

	return {
		"axis": axis,
		"child": child_name,
		"limit": limit,
		"name": joint_name,
		"origin": _parse_origin(_first_child(node, "origin"), diagnostics, context),
		"parent": parent_name,
		"type": joint_type,
	}


func _parse_limit(
	node: Dictionary,
	joint_type: String,
	diagnostics: Array[Dictionary],
	joint_context: String,
) -> Dictionary:
	var attributes: Dictionary = node["attributes"]
	var limit := {
		"effort": _float_attribute(
			attributes,
			"effort",
			NAN,
			diagnostics,
			"URDF_INVALID_JOINT_LIMIT",
			"%s/limit" % joint_context,
		),
		"velocity": _float_attribute(
			attributes,
			"velocity",
			NAN,
			diagnostics,
			"URDF_INVALID_JOINT_LIMIT",
			"%s/limit" % joint_context,
		),
	}
	if joint_type != "continuous":
		limit["lower"] = _float_attribute(
			attributes,
			"lower",
			NAN,
			diagnostics,
			"URDF_INVALID_JOINT_LIMIT",
			"%s/limit" % joint_context,
		)
		limit["upper"] = _float_attribute(
			attributes,
			"upper",
			NAN,
			diagnostics,
			"URDF_INVALID_JOINT_LIMIT",
			"%s/limit" % joint_context,
		)
		if limit["lower"] > limit["upper"]:
			_error(
				diagnostics,
				"URDF_INVALID_JOINT_LIMIT",
				"Joint lower limit must not exceed its upper limit.",
				"%s/limit" % joint_context,
			)
	if limit["effort"] < 0.0 or limit["velocity"] < 0.0:
		_error(
			diagnostics,
			"URDF_INVALID_JOINT_LIMIT",
			"Joint effort and velocity limits must be nonnegative.",
			"%s/limit" % joint_context,
		)
	return limit


func _parse_origin(
	node: Dictionary,
	diagnostics: Array[Dictionary],
	context: String,
) -> Dictionary:
	if node.is_empty():
		return {"rpy": Vector3.ZERO, "xyz": Vector3.ZERO}
	return {
		"rpy": _vector_attribute(
			node["attributes"],
			"rpy",
			Vector3.ZERO,
			diagnostics,
			"URDF_INVALID_ORIGIN",
			"%s/origin" % context,
		),
		"xyz": _vector_attribute(
			node["attributes"],
			"xyz",
			Vector3.ZERO,
			diagnostics,
			"URDF_INVALID_ORIGIN",
			"%s/origin" % context,
		),
	}


func _validate_model(
	links: Array[Dictionary],
	joints: Array[Dictionary],
	diagnostics: Array[Dictionary],
) -> void:
	var link_names := {}
	for link in links:
		var link_name: String = link["name"]
		if link_names.has(link_name):
			_error(
				diagnostics,
				"URDF_DUPLICATE_LINK",
				"Link name '%s' is duplicated." % link_name,
				"/robot/link[%s]" % link_name,
			)
		link_names[link_name] = true
	if links.is_empty():
		_error(diagnostics, "URDF_NO_LINKS", "Robot must contain at least one link.", "/robot")

	var joint_names := {}
	var parent_for_child := {}
	for joint in joints:
		var joint_name: String = joint["name"]
		if joint_names.has(joint_name):
			_error(
				diagnostics,
				"URDF_DUPLICATE_JOINT",
				"Joint name '%s' is duplicated." % joint_name,
				"/robot/joint[%s]" % joint_name,
			)
		joint_names[joint_name] = true
		if not link_names.has(joint["parent"]):
			_error(
				diagnostics,
				"URDF_UNKNOWN_PARENT_LINK",
				"Joint '%s' references unknown parent link '%s'."
				% [joint_name, joint["parent"]],
				"/robot/joint[%s]" % joint_name,
			)
		if not link_names.has(joint["child"]):
			_error(
				diagnostics,
				"URDF_UNKNOWN_CHILD_LINK",
				"Joint '%s' references unknown child link '%s'." % [joint_name, joint["child"]],
				"/robot/joint[%s]" % joint_name,
			)
		if parent_for_child.has(joint["child"]):
			_error(
				diagnostics,
				"URDF_CLOSED_CHAIN",
				"Link '%s' has multiple parent joints; closed chains are unsupported."
				% joint["child"],
				"/robot/joint[%s]" % joint_name,
			)
		parent_for_child[joint["child"]] = joint["parent"]

	if _has_errors(diagnostics):
		return
	var roots: Array[String] = []
	for link_name in link_names:
		if not parent_for_child.has(link_name):
			roots.append(link_name)
	if roots.is_empty():
		_error(
			diagnostics,
			"URDF_CLOSED_CHAIN",
			"Robot has no root link and contains a kinematic cycle; closed chains are unsupported.",
			"/robot",
		)
		return
	if roots.size() != 1:
		_error(
			diagnostics,
			"URDF_NOT_A_SINGLE_TREE",
			"Robot must form one open kinematic tree; found %d root links." % roots.size(),
			"/robot",
		)
		return

	var visited := {}
	var visiting := {}
	var children_by_parent := {}
	for joint in joints:
		if not children_by_parent.has(joint["parent"]):
			children_by_parent[joint["parent"]] = []
		children_by_parent[joint["parent"]].append(joint["child"])
	if _visit_link(roots[0], children_by_parent, visiting, visited):
		_error(
			diagnostics,
			"URDF_CLOSED_CHAIN",
			"Robot contains a kinematic cycle; closed chains are unsupported.",
			"/robot",
		)
	elif visited.size() != link_names.size():
		_error(
			diagnostics,
			"URDF_NOT_A_SINGLE_TREE",
			"All links must be connected to the root link.",
			"/robot",
		)


func _visit_link(
	link_name: String,
	children_by_parent: Dictionary,
	visiting: Dictionary,
	visited: Dictionary,
) -> bool:
	if visiting.has(link_name):
		return true
	if visited.has(link_name):
		return false
	visiting[link_name] = true
	for child in children_by_parent.get(link_name, []):
		if _visit_link(child, children_by_parent, visiting, visited):
			return true
	visiting.erase(link_name)
	visited[link_name] = true
	return false


func _vector_attribute(
	attributes: Dictionary,
	key: String,
	default_value: Vector3,
	diagnostics: Array[Dictionary],
	code: String,
	context: String,
) -> Vector3:
	if not attributes.has(key):
		return default_value
	var components := _float_components(
		String(attributes[key]),
		3,
		diagnostics,
		code,
		context,
	)
	if components.size() != 3:
		return default_value
	return Vector3(components[0], components[1], components[2])


func _float_attribute(
	attributes: Dictionary,
	key: String,
	default_value: float,
	diagnostics: Array[Dictionary],
	code: String,
	context: String,
) -> float:
	if not attributes.has(key):
		_error(diagnostics, code, "Required numeric attribute '%s' is missing." % key, context)
		return default_value
	var text := String(attributes[key]).strip_edges()
	if not text.is_valid_float():
		_error(
			diagnostics,
			code,
			"Attribute '%s' must be a finite number, got '%s'." % [key, text],
			context,
		)
		return default_value
	var value := text.to_float()
	if is_nan(value) or is_inf(value):
		_error(diagnostics, code, "Attribute '%s' must be finite." % key, context)
		return default_value
	return value


func _float_components(
	text: String,
	expected_count: int,
	diagnostics: Array[Dictionary],
	code: String,
	context: String,
) -> PackedFloat64Array:
	var normalized := text.replace("\t", " ").replace("\n", " ").strip_edges()
	var tokens := normalized.split(" ", false)
	var values := PackedFloat64Array()
	if tokens.size() != expected_count:
		_error(
			diagnostics,
			code,
			"Expected %d numeric components, got %d in '%s'."
			% [expected_count, tokens.size(), text],
			context,
		)
		return values
	for token in tokens:
		if not token.is_valid_float():
			_error(diagnostics, code, "Invalid numeric component '%s'." % token, context)
			return PackedFloat64Array()
		var value := token.to_float()
		if is_nan(value) or is_inf(value):
			_error(diagnostics, code, "Numeric components must be finite.", context)
			return PackedFloat64Array()
		values.append(value)
	return values


func _first_child(node: Dictionary, child_name: String) -> Dictionary:
	if node.is_empty():
		return {}
	for child in node["children"]:
		if child["name"] == child_name:
			return child
	return {}


func _children_named(node: Dictionary, child_name: String) -> Array[Dictionary]:
	var matches: Array[Dictionary] = []
	for child in node["children"]:
		if child["name"] == child_name:
			matches.append(child)
	return matches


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


func _warning(
	diagnostics: Array[Dictionary],
	code: String,
	message: String,
	context: String,
) -> void:
	diagnostics.append(
		{"code": code, "context": context, "message": message, "severity": "warning"}
	)
