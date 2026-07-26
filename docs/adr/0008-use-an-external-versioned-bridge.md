# ADR-0008: Use an external versioned bridge for Python and ROS 2

- Status: Accepted
- Date: 2026-07-26

## Context

External controllers need simulation time, robot state, sensor output, motion
commands, and lifecycle control. The simulator must still run when Python or
ROS 2 is not installed. Linking `rclcpp` into Godot would couple engine builds
and exports to one ROS distribution, while embedding a Python runtime would
create a second lifecycle and packaging system inside the application.

The first bridge must support deterministic local tests, standard-library
Python clients, and a separately installable `rclpy` adapter. It also needs an
explicit conversion from Godot's right-handed `-Z`-forward, `+Y`-up world to
ROS REP-103's `+X`-forward, `+Z`-up convention.

## Decision

Expose a versioned, transport-neutral request/event protocol from a Godot node.
Use newline-delimited JSON over a loopback TCP socket as the first transport.
Keep request dispatch and coordinate conversion separate from socket polling
so deterministic protocol tests require no network or ROS installation.

Ship a dependency-free Python client for direct control. Ship the ROS 2 bridge
as a separate `ament_python` package that uses the same client and maps
protocol channels onto standard ROS messages.

Protocol version 1 supports:

- handshake and capability discovery;
- snapshots, simulation clock, robot pose/twist, joint state, LiDAR, and RGB;
- differential-drive twist and native wheel-velocity commands;
- pause, resume, reset, and asynchronous single-step;
- per-client channel subscription.

Bind to `127.0.0.1` by default. Do not add authentication, encryption, remote
asset access, arbitrary scene calls, or arbitrary node/property mutation to
the MVP protocol.

Target ROS 2 Lyrical and Jazzy. Lyrical is the current LTS; Jazzy remains
important for Ubuntu 24.04 deployments. Keep ROS dependencies entirely below
`ros2/`.

## Consequences

- Godot, headless checks, and the Python SDK run without ROS.
- Python and ROS use one semantic contract instead of separate control paths.
- The wire protocol can be tested without DDS discovery or a graphical
  environment.
- ROS distribution upgrades do not require rebuilding Godot.
- JSON and base64 camera payloads favor maintainability over maximum
  throughput. A measured bottleneck may justify a binary transport later.
- Loopback TCP is not a security boundary. Non-loopback binding is an explicit
  operator decision and is unsuitable for untrusted networks.
- The native differential-drive robot accepts twist and wheel-velocity
  targets. Imported URDF constraints still have no general
  position/velocity/effort drive implementation.

## References

- [Godot `TCPServer` documentation](https://docs.godotengine.org/en/stable/classes/class_tcpserver.html)
- [ROS 2 Lyrical release information](https://docs.ros.org/en/kilted/Releases/Release-Lyrical-Luth.html)
- [ROS 2 distribution support dates](https://docs.ros.org/en/humble/Releases.html)
