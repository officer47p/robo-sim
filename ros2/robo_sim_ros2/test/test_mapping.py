import math
import unittest

from robo_sim_ros2.mapping import (
    camera_matrix,
    joint_velocity_targets,
    qualified_frame,
    seconds_to_parts,
)


class MappingTest(unittest.TestCase):
    def test_seconds_to_parts_handles_rounding(self) -> None:
        self.assertEqual(seconds_to_parts(1.25), (1, 250_000_000))
        self.assertEqual(seconds_to_parts(1.9999999996), (2, 0))
        with self.assertRaises(ValueError):
            seconds_to_parts(-1.0)

    def test_camera_matrix_uses_horizontal_field_of_view(self) -> None:
        intrinsic, projection = camera_matrix(640, 480, 90.0)
        self.assertTrue(math.isclose(intrinsic[0], 320.0))
        self.assertTrue(math.isclose(intrinsic[4], 320.0))
        self.assertEqual(intrinsic[2], 319.5)
        self.assertEqual(intrinsic[5], 239.5)
        self.assertEqual(projection[0], intrinsic[0])

    def test_frame_prefix_is_normalized(self) -> None:
        self.assertEqual(qualified_frame("", "base_link"), "base_link")
        self.assertEqual(
            qualified_frame("/robot/", "/base_link"),
            "robot/base_link",
        )

    def test_joint_velocity_targets_validate_parallel_arrays(self) -> None:
        self.assertEqual(
            joint_velocity_targets(["left", "right"], [1.0, -2.0]),
            {"left": 1.0, "right": -2.0},
        )
        with self.assertRaises(ValueError):
            joint_velocity_targets(["left"], [])


if __name__ == "__main__":
    unittest.main()
