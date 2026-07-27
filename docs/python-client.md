# Python client

The Python SDK controls a running Robo Sim process through the same versioned
local protocol used by the ROS 2 adapter. The simulator itself does not embed
Python and does not require Python to run.

## Install

Python 3.10 or newer is supported. From the repository root:

```bash
python3 -m venv .venv
source .venv/bin/activate
python3 -m pip install -e python
```

On Windows, activate the environment with
`.venv\Scripts\activate` instead.

## Start the simulator

Run the bridge demonstration in one terminal:

```bash
godot --path . res://examples/bridge/bridge_demo.tscn
```

The server listens on `127.0.0.1:4242`. Keep it on loopback; version 1 has no
authentication or encryption.

In a second terminal, run the bounded control example:

```bash
python3 examples/bridge/control_robot.py --speed 0.35 --duration 2.0
```

## Write a program

```python
from robo_sim_client import SimulatorClient


with SimulatorClient() as simulator:
    print(simulator.hello())
    simulator.subscribe(["clock", "state", "scan"])
    simulator.set_twist("robot.base", linear=0.4, angular=0.0)

    while True:
        event = simulator.next_event("clock", timeout=5.0)
        if event["data"]["simulation_time"] >= 2.0:
            break

    simulator.set_twist("robot.base", linear=0.0, angular=0.0)
    print(simulator.snapshot()["robot"]["pose"])
```

Use simulation-time events for program timing instead of `time.sleep()`. This
keeps a controller meaningful if the simulator later runs faster or slower
than wall time.

The synchronous client provides:

- discovery and snapshots with `hello()` and `snapshot()`;
- chassis control with `set_twist()`;
- native wheel targets with `set_joint_velocities()`;
- `pause()`, `resume()`, `single_step()`, and `reset()`;
- event subscriptions for `clock`, `state`, `scan`, and `camera`.

`single_step()` waits for completion, not only request acceptance. `reset()`
clears queued events from the previous reset epoch. Protocol errors raise
`BridgeProtocolError` with a stable `code`.

## Use a custom scene

Instance `SimulatorBridgeServer` in the scene and assign its kernel, robot,
LiDAR, and optional camera paths. The server only exposes the explicit bridge
operations; it cannot invoke arbitrary Godot methods.

Version 1 controls the native differential-drive robot through
`robot.base`. General imported URDF joints do not yet have motors. Camera
events require an enabled RGB sensor and a graphical renderer; native Godot
headless mode intentionally does not fabricate images.

The complete wire contract is in
[Simulator bridge protocol](bridge-protocol.md).
