# URDF importer MVP

Robo Sim includes an enabled `EditorImportPlugin` for a deliberately limited
URDF subset. A `.urdf` file below `res://` is imported as one `PackedScene` and
can be loaded or instanced using its original source path.

The importer has no ROS or third-party addon dependency.

## Supported subset

- one named `<robot>` forming a single open kinematic tree
- named links with any number of visual and collision elements
- box, sphere, cylinder, and Godot-loadable mesh geometry
- simple global or inline RGBA materials
- mass, center of mass, and inertia tensor values
- fixed, revolute, continuous, and prismatic joints
- joint origins, normalized axes, position limits, effort, and velocity limits
- relative `res://` mesh paths and configured `package://` roots

Meters, kilograms, seconds, radians, and kg·m² are used without unit scaling.
Numeric values must be finite.

## Unsupported or approximated

- Gazebo extensions and transmissions emit warnings and are ignored.
- Mimic behavior and material textures emit warnings and are ignored.
- Floating and planar joints are rejected.
- Soft bodies are ignored with a warning.
- Closed kinematic chains, multiple parents, disconnected trees, and missing
  link references are rejected.
- The complete inertial dictionary is retained as `urdf_inertial` metadata,
  but Jolt receives its diagonal in the link frame. A rotated inertia frame or
  nonzero off-diagonal terms emit `URDF_INERTIA_TENSOR_APPROXIMATED`.
- Effort and velocity limits are retained as joint metadata; the importer does
  not create motors or transmissions.

## Coordinate conversion

URDF uses X forward, Y left, and Z up. Robo Sim maps that right-handed frame to
Godot's X right, Y up, and `-Z` forward frame:

| URDF vector | Godot vector |
| --- | --- |
| `+X` forward | `-Z` forward |
| `+Y` left | `-X` left |
| `+Z` up | `+Y` up |

Thus `(x, y, z)` becomes `(-y, z, -x)`. URDF roll-pitch-yaw is interpreted as
fixed-axis `Rz(yaw) * Ry(pitch) * Rx(roll)` and converted through the same
basis change. Primitive dimensions and joint axes use that mapping explicitly.

## Generated scene

The generated root uses the robot name and contains exactly:

```text
RobotName
├── Links
│   ├── link_name (RigidBody3D)
│   │   ├── Visuals
│   │   │   └── MeshInstance3D or imported Node3D
│   │   └── Collisions
│   │       └── CollisionShape3D
│   └── ...
└── Joints
    ├── joint_name (Generic6DOFJoint3D)
    └── ...
```

Links are siblings at their calculated zero-position transforms. Each joint's
local X axis is aligned to the converted URDF axis:

- fixed joints lock all six degrees of freedom
- revolute joints limit angular X
- continuous joints leave angular X unlimited
- prismatic joints limit linear X

Original names, joint type, axis, link references, limits, and inertial values
are retained as `urdf_*` metadata.

## Mesh paths

Relative paths are resolved from the URDF file. `res://` paths are accepted
directly. Absolute and `file://` paths are rejected so imported scenes remain
portable.

The builder accepts Godot `Mesh` resources and 3D `PackedScene` resources.
Collision import uses a triangle-mesh shape from the first mesh in the
resource. Formats available through the pinned Godot build, including OBJ and
glTF/GLB, therefore work when their imported resource contains a mesh.

For `package://robot_description/meshes/body.obj`, configure `package/name`
and `package/root` in the Import dock. The programmatic API accepts:

```gdscript
var options := {
    "package_roots": {
        "robot_description": "res://assets/robot_description",
    },
}
var result := UrdfImporter.new().import_file("res://robots/mobile.urdf", options)
```

## Diagnostics

Every diagnostic includes:

```text
severity    warning or error
code        stable URDF_* identifier
context     source element/link/joint
message     actionable explanation
```

Warnings preserve a usable import after dropping an optional unsupported
feature. Errors prevent a partial scene from being saved. Invalid numeric
values, duplicate names, missing geometry, missing mesh resources, unsupported
joint types, and invalid graph structure have dedicated codes.

## Reimport behavior

Godot assigns each source file one stable generated `.scn` destination below
`.godot/imported/`. Reimport parses and packs a fresh root, then replaces that
resource. It never appends nodes to an existing scene, so repeated import does
not duplicate links, joints, or robot roots.

The same replacement behavior is available programmatically:

```gdscript
var error := UrdfImporter.new().save_import(
    "res://robots/mobile.urdf",
    "user://mobile_robot.scn",
)
```
