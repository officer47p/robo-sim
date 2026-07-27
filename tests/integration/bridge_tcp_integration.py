from __future__ import annotations

import math
import os
from pathlib import Path
import socket
import subprocess
import sys
import time

from robo_sim_client import BridgeConnectionError, SimulatorClient


PROJECT_ROOT = Path(__file__).resolve().parents[2]
GODOT_BIN = os.environ.get("GODOT_BIN", "godot")


def available_port() -> int:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as listener:
        listener.bind(("127.0.0.1", 0))
        return int(listener.getsockname()[1])


def connect_with_retry(port: int, timeout: float = 8.0) -> SimulatorClient:
    deadline = time.monotonic() + timeout
    last_error: Exception | None = None
    while time.monotonic() < deadline:
        client = SimulatorClient(port=port, timeout=1.0)
        try:
            return client.connect()
        except BridgeConnectionError as error:
            last_error = error
            client.close()
            time.sleep(0.05)
    raise RuntimeError(f"bridge did not accept connections: {last_error}")


def wait_for_motion_and_scan(
    client: SimulatorClient,
    initial_x: float,
    timeout: float = 8.0,
) -> tuple[dict, dict]:
    deadline = time.monotonic() + timeout
    moved_state: dict | None = None
    scan: dict | None = None
    while time.monotonic() < deadline:
        event = client.next_event(timeout=min(0.5, deadline - time.monotonic()))
        if event is None:
            continue
        if event["event"] == "state":
            state = event["data"]
            x_position = float(state["robot"]["pose"]["translation"][0])
            if x_position > initial_x + 0.08:
                moved_state = state
        elif event["event"] == "scan" and event["data"] is not None:
            scan = event["data"]
        if moved_state is not None and scan is not None:
            return moved_state, scan
    raise TimeoutError("timed out waiting for Python-driven motion and LiDAR")


def run_integration() -> None:
    port = available_port()
    command = [
        GODOT_BIN,
        "--headless",
        "--path",
        str(PROJECT_ROOT),
        "res://examples/bridge/bridge_demo.tscn",
        "--",
        "--bridge-smoke-test",
        "--bridge-port",
        str(port),
    ]
    process = subprocess.Popen(
        command,
        cwd=PROJECT_ROOT,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
    )
    output = ""
    try:
        client = connect_with_retry(port)
        with client:
            hello = client.hello()
            if hello["protocol_version"] != 1 or not hello["capabilities"]["twist"]:
                raise AssertionError("bridge discovery did not expose protocol/twist support")

            subscriptions = client.subscribe(["clock", "state", "scan"])
            if subscriptions != ["clock", "scan", "state"]:
                raise AssertionError(f"unexpected subscription set: {subscriptions}")

            initial = client.snapshot()
            initial_x = float(initial["robot"]["pose"]["translation"][0])
            client.set_twist("robot.base", 0.45, 0.0)
            moved_state, scan = wait_for_motion_and_scan(client, initial_x)
            if not scan["ranges"] or scan["timestamp"] <= 0.0:
                raise AssertionError("LiDAR event did not contain scheduled ranges")

            paused = client.pause()["clock"]
            paused_step = int(paused["step_count"])
            completed_clock = client.single_step(timeout=4.0)
            if int(completed_clock["step_count"]) != paused_step + 1:
                raise AssertionError("single-step did not advance exactly one step")

            reset = client.reset()
            if reset["reset_epoch"] != 1:
                raise AssertionError("reset epoch did not advance")
            if reset["clock"]["step_count"] != 0 or reset["clock"]["simulation_time"] != 0.0:
                raise AssertionError("reset did not restore zero simulation time")
            if reset["clock"]["state"] != "paused":
                raise AssertionError("reset did not preserve the paused state")
            reset_translation = reset["robot"]["pose"]["translation"]
            authored_translation = [-1.0, 0.0, 0.24]
            if not all(
                math.isclose(float(actual), expected, abs_tol=1e-5)
                for actual, expected in zip(reset_translation, authored_translation)
            ):
                raise AssertionError(
                    "reset did not restore the authored robot pose: "
                    f"{reset_translation}"
                )
            if client.next_event(timeout=0.0) is not None:
                raise AssertionError("reset left stale pre-reset events in the client")

            moved_x = float(moved_state["robot"]["pose"]["translation"][0])
            print(
                "BRIDGE_TCP_SUMMARY "
                f"initial_x={initial_x:.4f} moved_x={moved_x:.4f} "
                f"paused_step={paused_step} reset_epoch={reset['reset_epoch']} "
                f"scan_rays={len(scan['ranges'])}"
            )

        output, _ = process.communicate(timeout=8.0)
        if process.returncode != 0:
            raise RuntimeError(f"Godot bridge scene failed:\n{output}")
        if "BRIDGE_GODOT_TEST_OK" not in output:
            raise RuntimeError(f"Godot bridge success marker missing:\n{output}")
        if "SCRIPT ERROR:" in output or "ERROR:" in output:
            raise RuntimeError(f"Godot bridge emitted an error:\n{output}")
        print("BRIDGE_TCP_INTEGRATION_OK")
    finally:
        if process.poll() is None:
            process.terminate()
            try:
                remaining, _ = process.communicate(timeout=3.0)
                output += remaining
            except subprocess.TimeoutExpired:
                process.kill()
                process.communicate()
        if process.returncode not in (0, None) and output:
            print(output, file=sys.stderr)


if __name__ == "__main__":
    run_integration()
