from __future__ import annotations

from collections import deque
import json
import socket
import threading
import time
from typing import Any


PROTOCOL_VERSION = 1
DEFAULT_HOST = "127.0.0.1"
DEFAULT_PORT = 4242
MAX_MESSAGE_BYTES = 1024 * 1024


class BridgeConnectionError(RuntimeError):
    """Raised when the local simulator bridge cannot be reached or closes."""


class BridgeProtocolError(RuntimeError):
    """A stable error returned by the simulator bridge."""

    def __init__(self, code: str, message: str) -> None:
        super().__init__(f"{code}: {message}")
        self.code = code
        self.message = message


class SimulatorClient:
    """Synchronous request/event client for Robo Sim protocol version 1."""

    def __init__(
        self,
        host: str = DEFAULT_HOST,
        port: int = DEFAULT_PORT,
        timeout: float = 5.0,
    ) -> None:
        self.host = host
        self.port = port
        self.timeout = timeout
        self._buffer = bytearray()
        self._events: deque[dict[str, Any]] = deque()
        self._next_request_id = 1
        self._pending_responses: dict[Any, dict[str, Any]] = {}
        self._socket: socket.socket | None = None
        self._lock = threading.RLock()

    def __enter__(self) -> SimulatorClient:
        return self.connect()

    def __exit__(self, *_exc_info: object) -> None:
        self.close()

    @property
    def connected(self) -> bool:
        return self._socket is not None

    def connect(self) -> SimulatorClient:
        with self._lock:
            if self.connected:
                return self
            try:
                connection = socket.create_connection(
                    (self.host, self.port),
                    timeout=self.timeout,
                )
            except OSError as error:
                raise BridgeConnectionError(
                    f"could not connect to {self.host}:{self.port}: {error}"
                ) from error
            connection.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
            self._socket = connection
            self._buffer.clear()
            self._events.clear()
            self._pending_responses.clear()
            return self

    def close(self) -> None:
        with self._lock:
            if self._socket is not None:
                try:
                    self._socket.shutdown(socket.SHUT_RDWR)
                except OSError:
                    pass
                self._socket.close()
            self._socket = None
            self._buffer.clear()
            self._events.clear()
            self._pending_responses.clear()

    def request(
        self,
        operation: str,
        arguments: dict[str, Any] | None = None,
        timeout: float | None = None,
    ) -> dict[str, Any]:
        with self._lock:
            request_id = self._next_request_id
            self._next_request_id += 1
            message = {
                "version": PROTOCOL_VERSION,
                "id": request_id,
                "op": operation,
                "args": arguments or {},
            }
            self._send_message(message)
            response = self._wait_for_response(
                request_id,
                self.timeout if timeout is None else timeout,
            )
            if not response.get("ok", False):
                error = response.get("error", {})
                raise BridgeProtocolError(
                    str(error.get("code", "unknown_error")),
                    str(error.get("message", "bridge request failed")),
                )
            return response

    def hello(self) -> dict[str, Any]:
        return self.request("hello")["result"]

    def snapshot(self) -> dict[str, Any]:
        return self.request("snapshot")["result"]

    def set_twist(
        self,
        robot: str,
        linear: float,
        angular: float,
    ) -> dict[str, Any]:
        return self.request(
            "set_twist",
            {"robot": robot, "linear": linear, "angular": angular},
        )["result"]

    def set_joint_velocities(
        self,
        robot: str,
        targets: dict[str, float],
    ) -> dict[str, Any]:
        return self.request(
            "set_joint_velocities",
            {"robot": robot, "targets": targets},
        )["result"]

    def pause(self) -> dict[str, Any]:
        return self.request("pause")["result"]

    def resume(self) -> dict[str, Any]:
        return self.request("resume")["result"]

    def reset(self) -> dict[str, Any]:
        result = self.request("reset")["result"]
        with self._lock:
            self._events.clear()
        return result

    def subscribe(self, channels: list[str]) -> list[str]:
        return self.request("subscribe", {"channels": channels})["result"]["channels"]

    def unsubscribe(self, channels: list[str]) -> list[str]:
        return self.request("unsubscribe", {"channels": channels})["result"]["channels"]

    def single_step(self, timeout: float | None = None) -> dict[str, Any]:
        response = self.request("single_step", timeout=timeout)["result"]
        target_step = int(response["accepted_step_count"])
        deadline = time.monotonic() + (self.timeout if timeout is None else timeout)
        while True:
            remaining = deadline - time.monotonic()
            if remaining <= 0.0:
                raise TimeoutError(f"timed out waiting for simulation step {target_step}")
            event = self.next_event("clock", timeout=remaining)
            if (
                event is not None
                and int(event["data"]["step_count"]) >= target_step
                and int(event["data"]["reset_epoch"]) == int(response["reset_epoch"])
            ):
                return event["data"]

    def next_event(
        self,
        channel: str | None = None,
        timeout: float = 0.0,
    ) -> dict[str, Any] | None:
        with self._lock:
            queued = self._pop_queued_event(channel)
            if queued is not None:
                return queued
            deadline = time.monotonic() + timeout
            while True:
                remaining = max(0.0, deadline - time.monotonic())
                message = self._receive_message(remaining)
                if message is None:
                    return None
                if "event" in message:
                    if channel is None or message["event"] == channel:
                        return message
                    self._events.append(message)
                elif "id" in message:
                    self._pending_responses[message["id"]] = message
                if timeout == 0.0:
                    return self._pop_queued_event(channel)

    def _wait_for_response(
        self,
        request_id: int,
        timeout: float,
    ) -> dict[str, Any]:
        if request_id in self._pending_responses:
            return self._pending_responses.pop(request_id)
        deadline = time.monotonic() + timeout
        while True:
            remaining = deadline - time.monotonic()
            if remaining <= 0.0:
                raise TimeoutError(f"timed out waiting for request {request_id}")
            message = self._receive_message(remaining)
            if message is None:
                continue
            if "event" in message:
                self._events.append(message)
                continue
            response_id = message.get("id")
            if response_id == request_id:
                return message
            self._pending_responses[response_id] = message

    def _pop_queued_event(self, channel: str | None) -> dict[str, Any] | None:
        for index, event in enumerate(self._events):
            if channel is None or event.get("event") == channel:
                del self._events[index]
                return event
        return None

    def _send_message(self, message: dict[str, Any]) -> None:
        if self._socket is None:
            raise BridgeConnectionError("client is not connected")
        payload = json.dumps(
            message,
            ensure_ascii=True,
            separators=(",", ":"),
            allow_nan=False,
        ).encode("utf-8") + b"\n"
        if len(payload) > MAX_MESSAGE_BYTES:
            raise ValueError("request exceeds 1 MiB")
        try:
            self._socket.sendall(payload)
        except OSError as error:
            raise BridgeConnectionError(f"failed to send bridge request: {error}") from error

    def _receive_message(self, timeout: float) -> dict[str, Any] | None:
        if self._socket is None:
            raise BridgeConnectionError("client is not connected")
        while b"\n" not in self._buffer:
            self._socket.settimeout(timeout)
            try:
                chunk = self._socket.recv(65536)
            except (TimeoutError, BlockingIOError):
                return None
            except OSError as error:
                raise BridgeConnectionError(f"failed to read bridge response: {error}") from error
            if not chunk:
                raise BridgeConnectionError("simulator bridge closed the connection")
            self._buffer.extend(chunk)
            if len(self._buffer) > MAX_MESSAGE_BYTES:
                raise BridgeConnectionError("bridge message exceeds 1 MiB")
        line, _, remaining = self._buffer.partition(b"\n")
        self._buffer = bytearray(remaining)
        try:
            message = json.loads(line)
        except (UnicodeDecodeError, json.JSONDecodeError) as error:
            raise BridgeConnectionError(f"bridge sent invalid JSON: {error}") from error
        if not isinstance(message, dict):
            raise BridgeConnectionError("bridge message must be a JSON object")
        return message
