"""ROS-independent conversion helpers used by the adapter."""

from __future__ import annotations

import math


def seconds_to_parts(seconds: float) -> tuple[int, int]:
    if not math.isfinite(seconds) or seconds < 0.0:
        raise ValueError("simulation time must be a finite non-negative value")
    whole_seconds = math.floor(seconds)
    nanoseconds = round((seconds - whole_seconds) * 1_000_000_000)
    if nanoseconds == 1_000_000_000:
        whole_seconds += 1
        nanoseconds = 0
    return whole_seconds, nanoseconds


def camera_matrix(
    width: int,
    height: int,
    horizontal_field_of_view_degrees: float,
) -> tuple[list[float], list[float]]:
    if width <= 0 or height <= 0:
        raise ValueError("camera dimensions must be positive")
    if not 0.0 < horizontal_field_of_view_degrees < 180.0:
        raise ValueError("camera field of view must be between 0 and 180 degrees")
    focal_length = (width * 0.5) / math.tan(
        math.radians(horizontal_field_of_view_degrees) * 0.5
    )
    center_x = (width - 1) * 0.5
    center_y = (height - 1) * 0.5
    intrinsic = [
        focal_length,
        0.0,
        center_x,
        0.0,
        focal_length,
        center_y,
        0.0,
        0.0,
        1.0,
    ]
    projection = [
        focal_length,
        0.0,
        center_x,
        0.0,
        0.0,
        focal_length,
        center_y,
        0.0,
        0.0,
        0.0,
        1.0,
        0.0,
    ]
    return intrinsic, projection


def qualified_frame(prefix: str, frame: str) -> str:
    normalized_prefix = prefix.strip("/")
    normalized_frame = frame.strip("/")
    if not normalized_prefix:
        return normalized_frame
    return f"{normalized_prefix}/{normalized_frame}"


def joint_velocity_targets(
    names: list[str],
    velocities: list[float],
) -> dict[str, float]:
    if not names or len(names) != len(velocities):
        raise ValueError("joint command names and velocities must have equal non-zero length")
    targets: dict[str, float] = {}
    for name, velocity in zip(names, velocities):
        if not name or not math.isfinite(velocity):
            raise ValueError("joint names must be non-empty and velocities finite")
        targets[name] = float(velocity)
    return targets
