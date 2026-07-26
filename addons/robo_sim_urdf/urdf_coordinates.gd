class_name UrdfCoordinates
extends RefCounted

const URDF_TO_GODOT_BASIS := Basis(Vector3.FORWARD, Vector3.LEFT, Vector3.UP)


func vector_to_godot(value: Vector3) -> Vector3:
	return URDF_TO_GODOT_BASIS * value


func size_to_godot(value: Vector3) -> Vector3:
	var converted := vector_to_godot(value)
	return Vector3(absf(converted.x), absf(converted.y), absf(converted.z))


func origin_to_godot(xyz: Vector3, rpy: Vector3) -> Transform3D:
	var converted_rotation := (
		Basis(Vector3.UP, rpy.z)
		* Basis(Vector3.LEFT, rpy.y)
		* Basis(Vector3.FORWARD, rpy.x)
	)
	return Transform3D(converted_rotation, vector_to_godot(xyz))


func mesh_basis_to_godot(scale: Vector3) -> Basis:
	return URDF_TO_GODOT_BASIS * Basis.from_scale(scale)


func alignment_from_x(axis: Vector3) -> Basis:
	var aligned_x := axis.normalized()
	if aligned_x.is_zero_approx():
		return Basis.IDENTITY
	var helper := Vector3.UP
	if absf(aligned_x.dot(helper)) > 0.99:
		helper = Vector3.FORWARD
	var aligned_z := aligned_x.cross(helper).normalized()
	var aligned_y := aligned_z.cross(aligned_x).normalized()
	return Basis(aligned_x, aligned_y, aligned_z)
