"""Single-instance local IPC layer using Qt QLocalServer/QLocalSocket.

Protocol: newline-delimited JSON over a per-user local Unix socket named
``pomodoro-pulse-<uid>``:
    Request:  {"cmd": "<command>", "args": {...}}\n
    Response: {"ok": true, "data": ...}\n
"""

from __future__ import annotations

import json
import os
import socket
import tempfile
from pathlib import Path
from typing import Any, Callable

from PyQt6.QtCore import QCoreApplication, QObject, pyqtSignal
from PyQt6.QtNetwork import QLocalServer, QLocalSocket

VALID_COMMANDS = frozenset(
    {
        "show",
        "hide",
        "toggle",
        "start",
        "pause",
        "skip",
        "reset",
        "pip",
        "quit",
        "status",
        "ping",
    }
)


def default_socket_name() -> str:
    """Return the per-user socket name for Pomodoro Pulse."""
    return f"pomodoro-pulse-{os.getuid()}"


def resolve_socket_path(socket_name: str | None = None) -> Path:
    """Resolve the filesystem path that QLocalServer uses on Linux."""
    name = socket_name or default_socket_name()
    path = Path(name)
    if path.is_absolute():
        return path
    return Path(tempfile.gettempdir()) / name


def send_ipc_command_raw(
    cmd: str,
    args: dict[str, Any] | None = None,
    socket_name: str | None = None,
    timeout_sec: float = 0.8,
) -> dict[str, Any] | None:
    """Send a JSON command over the local Unix socket using pure Python stdlib.

    Returns the parsed JSON response dict, or ``None`` if no instance is listening.
    """
    sock_path = resolve_socket_path(socket_name)
    if not sock_path.exists():
        return None

    payload = (json.dumps({"cmd": cmd, "args": args or {}}) + "\n").encode("utf-8")
    client = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    client.settimeout(timeout_sec)
    try:
        client.connect(str(sock_path))
        client.sendall(payload)
        chunks: list[bytes] = []
        while True:
            chunk = client.recv(4096)
            if not chunk:
                break
            chunks.append(chunk)
            if b"\n" in chunk:
                break
    except OSError:
        return None
    finally:
        try:
            client.close()
        except OSError:
            pass

    raw = b"".join(chunks).split(b"\n", 1)[0].strip()
    if not raw:
        return None
    try:
        data = json.loads(raw.decode("utf-8"))
        return data if isinstance(data, dict) else {"ok": False, "error": "invalid_response"}
    except (UnicodeDecodeError, json.JSONDecodeError):
        return {"ok": False, "error": "invalid_json"}


def send_command(
    cmd: str,
    args: dict[str, Any] | None = None,
    socket_name: str | None = None,
    timeout_ms: int = 800,
) -> dict[str, Any] | None:
    """Send a JSON command to a running Pomodoro Pulse instance.

    Uses ``QLocalSocket`` when a Qt application instance is active, or falls back
    to the fast pure-Python Unix socket helper for lightweight CLI calls.
    """
    name = socket_name or default_socket_name()
    if QCoreApplication.instance() is None:
        return send_ipc_command_raw(cmd, args=args, socket_name=name, timeout_sec=timeout_ms / 1000.0)

    sock = QLocalSocket()
    sock.connectToServer(name)
    if not sock.waitForConnected(min(timeout_ms, 300)):
        sock.abort()
        return None

    payload = (json.dumps({"cmd": cmd, "args": args or {}}) + "\n").encode("utf-8")
    sock.write(payload)
    sock.flush()
    sock.waitForBytesWritten(timeout_ms)

    buffer = bytearray()
    while b"\n" not in buffer:
        if not sock.waitForReadyRead(timeout_ms):
            break
        buffer.extend(bytes(sock.readAll()))

    sock.disconnectFromServer()
    sock.close()

    line = bytes(buffer).split(b"\n", 1)[0].strip()
    if not line:
        return None
    try:
        parsed = json.loads(line.decode("utf-8"))
        return parsed if isinstance(parsed, dict) else {"ok": False, "error": "invalid_response"}
    except (UnicodeDecodeError, json.JSONDecodeError):
        return {"ok": False, "error": "invalid_json"}


class SingleInstanceIPC(QObject):
    """Single-instance lock and local IPC command server."""

    commandReceived = pyqtSignal(str, dict)

    def __init__(
        self,
        socket_name: str | None = None,
        handler: Callable[[str, dict[str, Any]], dict[str, Any] | None] | None = None,
        parent: QObject | None = None,
    ) -> None:
        super().__init__(parent)
        self.socket_name = socket_name or default_socket_name()
        self._handler = handler
        self._server: QLocalServer | None = None
        self._buffers: dict[QLocalSocket, bytearray] = {}

    @property
    def is_listening(self) -> bool:
        return self._server is not None and self._server.isListening()

    @property
    def full_server_name(self) -> str:
        if self._server is not None and self._server.isListening():
            return self._server.fullServerName()
        return str(resolve_socket_path(self.socket_name))

    def set_handler(self, handler: Callable[[str, dict[str, Any]], dict[str, Any] | None]) -> None:
        self._handler = handler

    def is_another_instance_running(self, timeout_ms: int = 200) -> bool:
        """Probe whether an active server is already bound to ``self.socket_name``."""
        probe = QLocalSocket()
        probe.connectToServer(self.socket_name)
        connected = probe.waitForConnected(timeout_ms)
        if connected:
            probe.disconnectFromServer()
            probe.close()
            return True
        probe.abort()
        return False

    def try_start(
        self,
        handler: Callable[[str, dict[str, Any]], dict[str, Any] | None] | None = None,
    ) -> bool:
        """Acquire the single-instance lock and start listening for IPC commands.

        Returns ``False`` if another live instance already owns the socket.
        Cleans up stale socket files left behind by crashed processes.
        """
        if handler is not None:
            self._handler = handler

        if self.is_listening:
            return True

        if self.is_another_instance_running():
            return False

        # Clean up any stale socket from an unclean exit.
        QLocalServer.removeServer(self.socket_name)

        server = QLocalServer(self)
        server.setSocketOptions(QLocalServer.SocketOption.UserAccessOption)
        server.newConnection.connect(self._on_new_connection)

        if not server.listen(self.socket_name):
            # Retry once after explicit stale file removal in case of race.
            stale_path = resolve_socket_path(self.socket_name)
            if stale_path.exists():
                try:
                    stale_path.unlink()
                except OSError:
                    pass
            QLocalServer.removeServer(self.socket_name)
            if not server.listen(self.socket_name):
                server.deleteLater()
                return False

        self._server = server
        return True

    def stop(self) -> None:
        """Stop listening and remove the socket cleanly."""
        for client in list(self._buffers.keys()):
            try:
                client.disconnectFromServer()
                client.close()
            except RuntimeError:
                pass
        self._buffers.clear()

        if self._server is not None:
            self._server.close()
            self._server.deleteLater()
            self._server = None
            QLocalServer.removeServer(self.socket_name)

    def _on_new_connection(self) -> None:
        if self._server is None:
            return
        while self._server.hasPendingConnections():
            client = self._server.nextPendingConnection()
            if client is None:
                continue
            self._buffers[client] = bytearray()
            client.readyRead.connect(lambda c=client: self._on_ready_read(c))
            client.disconnected.connect(lambda c=client: self._cleanup_client(c))

    def _on_ready_read(self, client: QLocalSocket) -> None:
        buf = self._buffers.get(client)
        if buf is None:
            return
        buf.extend(bytes(client.readAll()))
        if b"\n" not in buf:
            if len(buf) > 65536:
                self._write_response(client, {"ok": False, "error": "request_too_large"})
                client.disconnectFromServer()
            return

        raw_line, remainder = bytes(buf).split(b"\n", 1)
        self._buffers[client] = bytearray(remainder)

        response = self._process_message(raw_line)
        self._write_response(client, response)
        client.disconnectFromServer()

    def _process_message(self, raw_line: bytes) -> dict[str, Any]:
        try:
            payload = json.loads(raw_line.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError):
            return {"ok": False, "error": "invalid_json"}

        if not isinstance(payload, dict):
            return {"ok": False, "error": "invalid_payload"}

        cmd = str(payload.get("cmd", "")).strip().lower()
        args = payload.get("args")
        if not isinstance(args, dict):
            args = {}

        if not cmd or cmd not in VALID_COMMANDS:
            return {"ok": False, "error": f"unknown_command:{cmd}"}

        if cmd == "ping":
            return {"ok": True, "data": {"pong": True}}

        self.commandReceived.emit(cmd, args)

        if self._handler is not None:
            try:
                result = self._handler(cmd, args)
                if isinstance(result, dict) and "ok" in result:
                    return result
                return {"ok": True, "data": result}
            except Exception as exc:  # pragma: no cover - defensive guard
                return {"ok": False, "error": str(exc)}

        return {"ok": True, "data": {"cmd": cmd}}

    @staticmethod
    def _write_response(client: QLocalSocket, response: dict[str, Any]) -> None:
        data = (json.dumps(response) + "\n").encode("utf-8")
        client.write(data)
        client.flush()

    def _cleanup_client(self, client: QLocalSocket) -> None:
        self._buffers.pop(client, None)
        client.deleteLater()
