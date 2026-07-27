"""Translate the versioned Robo Sim bridge into conventional ROS 2 APIs."""

from __future__ import annotations

import base64
from typing import Any

from builtin_interfaces.msg import Time
from geometry_msgs.msg import TransformStamped, Twist
from nav_msgs.msg import Odometry
import rclpy
from rclpy.executors import ExternalShutdownException
from rclpy.node import Node
from rclpy.qos import qos_profile_sensor_data, QoSProfile, ReliabilityPolicy
from robo_sim_client import BridgeProtocolError, SimulatorClient
from rosgraph_msgs.msg import Clock
from sensor_msgs.msg import CameraInfo, Image, JointState, LaserScan
from std_srvs.srv import SetBool, Trigger
from tf2_ros import TransformBroadcaster

from .mapping import (
    camera_matrix,
    joint_velocity_targets,
    qualified_frame,
    seconds_to_parts,
)


class RoboSimBridgeNode(Node):
    """One ROS node that owns a single connection to a simulator process."""

    def __init__(self) -> None:
        super().__init__("robo_sim_bridge")
        self.declare_parameter("bridge_host", "127.0.0.1")
        self.declare_parameter("bridge_port", 4242)
        self.declare_parameter("robot_id", "robot.base")
        self.declare_parameter("frame_prefix", "")
        self.declare_parameter("poll_period", 0.005)

        host = str(self.get_parameter("bridge_host").value)
        port = int(self.get_parameter("bridge_port").value)
        self._robot_id = str(self.get_parameter("robot_id").value)
        self._frame_prefix = str(self.get_parameter("frame_prefix").value)
        poll_period = float(self.get_parameter("poll_period").value)
        if poll_period <= 0.0:
            raise ValueError("poll_period must be positive")

        self._client = SimulatorClient(host, port)
        self._client.connect()
        discovery = self._client.hello()
        if int(discovery["protocol_version"]) != 1:
            raise RuntimeError("the simulator does not support bridge protocol version 1")
        self._client.subscribe(["camera", "clock", "scan", "state"])

        reliable = QoSProfile(depth=10)
        reliable.reliability = ReliabilityPolicy.RELIABLE
        self._clock_publisher = self.create_publisher(Clock, "/clock", reliable)
        self._joint_publisher = self.create_publisher(
            JointState, "joint_states", qos_profile_sensor_data
        )
        self._odom_publisher = self.create_publisher(
            Odometry, "odom", qos_profile_sensor_data
        )
        self._scan_publisher = self.create_publisher(
            LaserScan, "scan", qos_profile_sensor_data
        )
        self._image_publisher = self.create_publisher(
            Image, "camera/image_raw", qos_profile_sensor_data
        )
        self._camera_info_publisher = self.create_publisher(
            CameraInfo, "camera/camera_info", qos_profile_sensor_data
        )
        self._tf_broadcaster = TransformBroadcaster(self)

        self.create_subscription(Twist, "cmd_vel", self._on_cmd_vel, reliable)
        self.create_subscription(
            JointState,
            "joint_commands",
            self._on_joint_command,
            reliable,
        )
        self.create_service(Trigger, "reset_simulation", self._on_reset)
        self.create_service(SetBool, "pause_simulation", self._on_pause)
        self.create_service(Trigger, "single_step_simulation", self._on_single_step)

        self._clock_seconds = 0.0
        snapshot = self._client.snapshot()
        self._publish_clock(snapshot["clock"])
        self._publish_state(snapshot)
        if snapshot["sensors"]["scan"] is not None:
            self._publish_scan(snapshot["sensors"]["scan"])
        if snapshot["sensors"]["camera"] is not None:
            self._publish_camera(snapshot["sensors"]["camera"])
        self.create_timer(poll_period, self._drain_events)
        self.get_logger().info(
            f"connected to Robo Sim at {host}:{port} as {self._robot_id}"
        )

    def destroy_node(self) -> bool:
        self._client.close()
        return super().destroy_node()

    def _drain_events(self) -> None:
        for _ in range(256):
            event = self._client.next_event(timeout=0.0)
            if event is None:
                return
            channel = event["event"]
            data = event["data"]
            if channel == "clock":
                self._publish_clock(data)
            elif channel == "state":
                self._publish_state(data)
            elif channel == "scan" and data is not None:
                self._publish_scan(data)
            elif channel == "camera" and data is not None:
                self._publish_camera(data)

    def _publish_clock(self, data: dict[str, Any]) -> None:
        self._clock_seconds = float(data["simulation_time"])
        message = Clock()
        message.clock = self._stamp(self._clock_seconds)
        self._clock_publisher.publish(message)

    def _publish_state(self, data: dict[str, Any]) -> None:
        stamp = self._stamp(self._clock_seconds)
        joints = JointState()
        joints.header.stamp = stamp
        joints.name = [joint["name"] for joint in data["joints"]]
        joints.position = [float(joint["position"]) for joint in data["joints"]]
        joints.velocity = [float(joint["velocity"]) for joint in data["joints"]]
        joints.effort = [float(joint["effort"]) for joint in data["joints"]]
        self._joint_publisher.publish(joints)

        robot = data["robot"]
        odometry = Odometry()
        odometry.header.stamp = stamp
        odometry.header.frame_id = self._frame("odom")
        odometry.child_frame_id = self._frame("base_link")
        self._set_vector(odometry.pose.pose.position, robot["pose"]["translation"])
        self._set_quaternion(
            odometry.pose.pose.orientation,
            robot["pose"]["rotation"],
        )
        self._set_vector(odometry.twist.twist.linear, robot["twist"]["linear"])
        self._set_vector(odometry.twist.twist.angular, robot["twist"]["angular"])
        self._odom_publisher.publish(odometry)

        transforms = []
        for frame in data["frames"]:
            transform = TransformStamped()
            transform.header.stamp = stamp
            transform.header.frame_id = self._frame(frame["parent"])
            transform.child_frame_id = self._frame(frame["child"])
            self._set_vector(transform.transform.translation, frame["translation"])
            self._set_quaternion(transform.transform.rotation, frame["rotation"])
            transforms.append(transform)
        if transforms:
            self._tf_broadcaster.sendTransform(transforms)

    def _publish_scan(self, data: dict[str, Any]) -> None:
        scan = LaserScan()
        scan.header.stamp = self._stamp(float(data["timestamp"]))
        scan.header.frame_id = self._frame(data["frame_id"])
        scan.angle_min = float(data["angle_min"])
        scan.angle_max = float(data["angle_max"])
        scan.angle_increment = float(data["angle_increment"])
        scan.range_min = float(data["minimum_range"])
        scan.range_max = float(data["maximum_range"])
        scan.ranges = [float(value) for value in data["ranges"]]
        self._scan_publisher.publish(scan)

    def _publish_camera(self, data: dict[str, Any]) -> None:
        stamp = self._stamp(float(data["timestamp"]))
        frame_id = self._frame(data["frame_id"])
        width = int(data["width"])
        height = int(data["height"])

        image = Image()
        image.header.stamp = stamp
        image.header.frame_id = frame_id
        image.width = width
        image.height = height
        image.encoding = str(data["encoding"])
        image.is_bigendian = 0
        image.step = int(data["step"])
        image.data = base64.b64decode(data["data_base64"], validate=True)
        self._image_publisher.publish(image)

        intrinsic, projection = camera_matrix(
            width,
            height,
            float(data["field_of_view_degrees"]),
        )
        camera_info = CameraInfo()
        camera_info.header = image.header
        camera_info.width = width
        camera_info.height = height
        camera_info.distortion_model = "plumb_bob"
        camera_info.d = []
        camera_info.k = intrinsic
        camera_info.r = [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0]
        camera_info.p = projection
        self._camera_info_publisher.publish(camera_info)

    def _on_cmd_vel(self, command: Twist) -> None:
        try:
            self._client.set_twist(
                self._robot_id,
                float(command.linear.x),
                float(command.angular.z),
            )
        except BridgeProtocolError as error:
            self.get_logger().error(f"cmd_vel rejected: {error}")

    def _on_joint_command(self, command: JointState) -> None:
        try:
            targets = joint_velocity_targets(
                list(command.name),
                list(command.velocity),
            )
            self._client.set_joint_velocities(self._robot_id, targets)
        except (ValueError, BridgeProtocolError) as error:
            self.get_logger().error(f"joint command rejected: {error}")

    def _on_reset(self, _request: Trigger.Request, response: Trigger.Response):
        try:
            snapshot = self._client.reset()
            self._publish_clock(snapshot["clock"])
            self._publish_state(snapshot)
            response.success = True
            response.message = f"reset epoch {snapshot['reset_epoch']}"
        except (BridgeProtocolError, TimeoutError) as error:
            response.success = False
            response.message = str(error)
        return response

    def _on_pause(self, request: SetBool.Request, response: SetBool.Response):
        try:
            state = self._client.snapshot()["clock"]["state"]
            if request.data and state != "paused":
                result = self._client.pause()
            elif not request.data and state != "running":
                result = self._client.resume()
            else:
                result = {"clock": {"state": state}}
            response.success = True
            response.message = f"simulation is {result['clock']['state']}"
        except (BridgeProtocolError, TimeoutError) as error:
            response.success = False
            response.message = str(error)
        return response

    def _on_single_step(
        self,
        _request: Trigger.Request,
        response: Trigger.Response,
    ):
        try:
            clock = self._client.single_step()
            self._publish_clock(clock)
            response.success = True
            response.message = f"completed step {clock['step_count']}"
        except (BridgeProtocolError, TimeoutError) as error:
            response.success = False
            response.message = str(error)
        return response

    def _stamp(self, seconds: float) -> Time:
        stamp = Time()
        stamp.sec, stamp.nanosec = seconds_to_parts(seconds)
        return stamp

    def _frame(self, name: str) -> str:
        return qualified_frame(self._frame_prefix, name)

    @staticmethod
    def _set_vector(message: Any, values: list[float]) -> None:
        message.x, message.y, message.z = map(float, values)

    @staticmethod
    def _set_quaternion(message: Any, values: list[float]) -> None:
        message.x, message.y, message.z, message.w = map(float, values)


def main(arguments: list[str] | None = None) -> None:
    rclpy.init(args=arguments)
    node = RoboSimBridgeNode()
    try:
        rclpy.spin(node)
    except (ExternalShutdownException, KeyboardInterrupt):
        pass
    finally:
        node.destroy_node()
        if rclpy.ok():
            rclpy.shutdown()


if __name__ == "__main__":
    main()
