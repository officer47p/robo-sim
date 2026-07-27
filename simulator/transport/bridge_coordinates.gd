class_name BridgeCoordinates
extends RefCounted

# Columns map ROS basis vectors (+X forward, +Y left, +Z up) into Godot.
const ROS_TO_GODOT := Basis(
	Vector3(0.0, 0.0, -1.0),
	Vector3(-1.0, 0.0, 0.0),
	Vector3(0.0, 1.0, 0.0),
)

# Columns map ROS optical vectors (+X right, +Y down, +Z forward) into
# Camera3D local vectors (+X right, +Y up, -Z forward).
const ROS_OPTICAL_TO_GODOT_CAMERA := Basis(
	Vector3(1.0, 0.0, 0.0),
	Vector3(0.0, -1.0, 0.0),
	Vector3(0.0, 0.0, -1.0),
)


static func godot_to_ros_vector(value: Vector3) -> Vector3:
	return ROS_TO_GODOT.inverse() * value


static func godot_to_ros_basis(value: Basis) -> Basis:
	return ROS_TO_GODOT.inverse() * value * ROS_TO_GODOT


static func godot_to_ros_transform(value: Transform3D) -> Transform3D:
	return Transform3D(
		godot_to_ros_basis(value.basis),
		godot_to_ros_vector(value.origin),
	)


static func godot_camera_to_ros_optical_transform(value: Transform3D) -> Transform3D:
	return Transform3D(
		ROS_TO_GODOT.inverse() * value.basis * ROS_OPTICAL_TO_GODOT_CAMERA,
		godot_to_ros_vector(value.origin),
	)


static func vector_array(value: Vector3) -> Array[float]:
	return [value.x, value.y, value.z]


static func quaternion_array(value: Quaternion) -> Array[float]:
	var normalized := value.normalized()
	return [normalized.x, normalized.y, normalized.z, normalized.w]


static func transform_dictionary(value: Transform3D) -> Dictionary:
	return {
		"rotation": quaternion_array(value.basis.get_rotation_quaternion()),
		"translation": vector_array(value.origin),
	}
