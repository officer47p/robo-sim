"""Drive the bridge demo from Python using simulation-time telemetry."""

from __future__ import annotations

import argparse

from robo_sim_client import SimulatorClient


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=4242)
    parser.add_argument("--speed", type=float, default=0.35)
    parser.add_argument("--duration", type=float, default=2.0)
    arguments = parser.parse_args()

    with SimulatorClient(arguments.host, arguments.port) as simulator:
        discovery = simulator.hello()
        if not discovery["capabilities"]["twist"]:
            raise RuntimeError("the active robot does not support twist commands")

        simulator.subscribe(["clock"])
        start_time = float(simulator.snapshot()["clock"]["simulation_time"])
        simulator.set_twist("robot.base", arguments.speed, 0.0)
        try:
            while True:
                event = simulator.next_event("clock", timeout=5.0)
                if event is None:
                    raise TimeoutError("timed out waiting for simulator clock")
                elapsed = float(event["data"]["simulation_time"]) - start_time
                if elapsed >= arguments.duration:
                    break
        finally:
            simulator.set_twist("robot.base", 0.0, 0.0)

        pose = simulator.snapshot()["robot"]["pose"]
        print(
            "Python control complete: "
            f"translation={pose['translation']} rotation={pose['rotation']}"
        )


if __name__ == "__main__":
    main()
