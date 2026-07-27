# ROS 2 bridge

The optional `robo_sim_ros2` package is an external `rclpy` process. Robo Sim
continues to run without ROS installed. ROS 2 Lyrical is the primary validated
target; Jazzy is also supported by policy.

## Build

Install the Python client into the Python environment used by ROS:

```bash
python3 -m pip install -e /absolute/path/to/robo-sim/python
```

Put or link `ros2/robo_sim_ros2` into a ROS workspace, then build it:

```bash
mkdir -p ros_ws/src
ln -s /absolute/path/to/robo-sim/ros2/robo_sim_ros2 ros_ws/src/
cd ros_ws
rosdep install --from-paths src --ignore-src -y
colcon build --symlink-install
source install/setup.bash
```

If the editable Python installation is not appropriate for the host, add the
repository's `python/` directory to `PYTHONPATH` when starting the bridge.

## Run

Start the simulator bridge scene:

```bash
godot --path . res://examples/bridge/bridge_demo.tscn
```

In a sourced ROS workspace:

```bash
ros2 run robo_sim_ros2 bridge --ros-args \
  -p bridge_host:=127.0.0.1 \
  -p bridge_port:=4242
```

Optional parameters are `robot_id` (default `robot.base`), `frame_prefix`, and
`poll_period`. The default loopback endpoint is the only recommended bind.

## ROS graph

| Direction | ROS API | Type |
| --- | --- | --- |
| Publish | `/clock` | `rosgraph_msgs/msg/Clock` |
| Publish | `/tf` | `tf2_msgs/msg/TFMessage` |
| Publish | `/joint_states` | `sensor_msgs/msg/JointState` |
| Publish | `/odom` | `nav_msgs/msg/Odometry` |
| Publish | `/scan` | `sensor_msgs/msg/LaserScan` |
| Publish | `/camera/image_raw` | `sensor_msgs/msg/Image` |
| Publish | `/camera/camera_info` | `sensor_msgs/msg/CameraInfo` |
| Subscribe | `/cmd_vel` | `geometry_msgs/msg/Twist` |
| Subscribe | `/joint_commands` | `sensor_msgs/msg/JointState` |
| Service | `/reset_simulation` | `std_srvs/srv/Trigger` |
| Service | `/pause_simulation` | `std_srvs/srv/SetBool` |
| Service | `/single_step_simulation` | `std_srvs/srv/Trigger` |

All measurements use SI units and ROS REP-103 axes. Reset returns time to zero,
increments the transport reset epoch, clears old client events, and preserves
the prior running or paused state.

## Teleoperation and RViz

Any standard publisher can drive the differential robot:

```bash
ros2 topic pub --once /cmd_vel geometry_msgs/msg/Twist \
  "{linear: {x: 0.4}, angular: {z: 0.0}}"
```

For keyboard control, install and run the distribution's
`teleop_twist_keyboard` package. The last command remains active, so publish a
zero twist when a controller exits.

Set `use_sim_time` on ROS consumers. In RViz, use `odom` as the fixed frame and
add TF, Odometry (`/odom`), and LaserScan (`/scan`) displays:

```bash
rviz2 --ros-args -p use_sim_time:=true
```

Camera topics only receive frames when the source camera is enabled and Godot
is running with graphical rendering. The bridge demo keeps its camera disabled
by default.

Lifecycle examples:

```bash
ros2 service call /pause_simulation std_srvs/srv/SetBool "{data: true}"
ros2 service call /single_step_simulation std_srvs/srv/Trigger "{}"
ros2 service call /reset_simulation std_srvs/srv/Trigger "{}"
ros2 service call /pause_simulation std_srvs/srv/SetBool "{data: false}"
```

## Scope and security

Version 1 is a single-robot, local-development bridge using newline-delimited
JSON and base64 for images. It is not a high-throughput synthetic-data path.
There is no authentication, TLS, authorization, or hostile-network hardening.
Do not expose the simulator server to other machines or untrusted processes.

The package was built, tested, linted, and exercised end-to-end with the
official ROS 2 Lyrical base environment. The live check covered ROS clock,
odometry, TF, LiDAR, velocity teleoperation, pause, single-step, and reset.
