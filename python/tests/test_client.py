from __future__ import annotations

import json
import socket
import threading
import unittest

from robo_sim_client import BridgeProtocolError, SimulatorClient


class FakeBridge:
    def __init__(self) -> None:
        self.client_socket, self.server_socket = socket.socketpair()
        self.requests: list[dict] = []
        self.thread: threading.Thread | None = None

    def start(self, responses: list[dict]) -> None:
        def serve() -> None:
            stream = self.server_socket.makefile("rwb")
            for response in responses:
                request = json.loads(stream.readline())
                self.requests.append(request)
                if "event_before_response" in response:
                    event = response.pop("event_before_response")
                    stream.write(json.dumps(event).encode() + b"\n")
                response["id"] = request["id"]
                stream.write(json.dumps(response).encode() + b"\n")
                stream.flush()
            stream.close()

        self.thread = threading.Thread(target=serve, daemon=True)
        self.thread.start()

    def client(self) -> SimulatorClient:
        client = SimulatorClient(timeout=1.0)
        client._socket = self.client_socket
        return client

    def close(self) -> None:
        self.client_socket.close()
        self.server_socket.close()
        if self.thread is not None:
            self.thread.join(timeout=1.0)


class SimulatorClientTest(unittest.TestCase):
    def test_request_and_convenience_methods(self) -> None:
        fake = FakeBridge()
        fake.start(
            [
                {"ok": True, "result": {"protocol_version": 1}, "version": 1},
                {
                    "ok": True,
                    "result": {"command": {"linear": 0.4, "angular": 0.2}},
                    "version": 1,
                },
            ]
        )
        client = fake.client()
        self.assertEqual(client.hello()["protocol_version"], 1)
        result = client.set_twist("robot.base", 0.4, 0.2)
        self.assertEqual(result["command"]["linear"], 0.4)
        self.assertEqual(fake.requests[0]["version"], 1)
        self.assertEqual(fake.requests[1]["op"], "set_twist")
        self.assertEqual(fake.requests[1]["args"]["robot"], "robot.base")
        client.close()
        fake.close()

    def test_protocol_error_exposes_stable_code(self) -> None:
        fake = FakeBridge()
        fake.start(
            [
                {
                    "ok": False,
                    "error": {"code": "unknown_robot", "message": "not found"},
                    "version": 1,
                }
            ]
        )
        client = fake.client()
        with self.assertRaises(BridgeProtocolError) as context:
            client.set_twist("missing", 0.0, 0.0)
        self.assertEqual(context.exception.code, "unknown_robot")
        client.close()
        fake.close()

    def test_interleaved_event_is_queued(self) -> None:
        fake = FakeBridge()
        fake.start(
            [
                {
                    "event_before_response": {
                        "version": 1,
                        "event": "clock",
                        "data": {"step_count": 5},
                    },
                    "ok": True,
                    "result": {"clock": {"state": "paused"}},
                    "version": 1,
                }
            ]
        )
        client = fake.client()
        self.assertEqual(client.pause()["clock"]["state"], "paused")
        event = client.next_event("clock")
        self.assertIsNotNone(event)
        self.assertEqual(event["data"]["step_count"], 5)
        client.close()
        fake.close()

    def test_subscribe_returns_complete_set(self) -> None:
        fake = FakeBridge()
        fake.start(
            [
                {
                    "ok": True,
                    "result": {"channels": ["clock", "state"]},
                    "version": 1,
                }
            ]
        )
        client = fake.client()
        self.assertEqual(client.subscribe(["state", "clock"]), ["clock", "state"])
        self.assertEqual(fake.requests[0]["args"]["channels"], ["state", "clock"])
        client.close()
        fake.close()

    def test_reset_discards_events_from_the_previous_epoch(self) -> None:
        fake = FakeBridge()
        fake.start(
            [
                {
                    "event_before_response": {
                        "version": 1,
                        "event": "state",
                        "data": {"reset_epoch": 0},
                    },
                    "ok": True,
                    "result": {"reset_epoch": 1},
                    "version": 1,
                }
            ]
        )
        client = fake.client()
        self.assertEqual(client.reset()["reset_epoch"], 1)
        self.assertIsNone(client.next_event())
        client.close()
        fake.close()


if __name__ == "__main__":
    unittest.main()
