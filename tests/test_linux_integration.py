"""Integration tests for Linux IPC, tray rendering, D-Bus notifications,
autostart management, SVG/PNG icon assets, desktop installer, and .deb builder.
"""

from __future__ import annotations

import hashlib
import io
import json
import os
import socket
import subprocess
import sys
import tarfile
import tempfile
import threading
import time
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

from PyQt6.QtCore import QCoreApplication
from PyQt6.QtGui import QImage
from PyQt6.QtSvg import QSvgRenderer
from PyQt6.QtWidgets import QApplication, QSystemTrayIcon

from pomodoro.linux.autostart import AutostartManager, render_desktop_entry
from pomodoro.linux.ipc import (
    SingleInstanceIPC,
    resolve_socket_path,
    send_command,
    send_ipc_command_raw,
)
from pomodoro.linux.notifications import NotificationService
from pomodoro.linux.tray import TrayController, render_tray_pixmap

REPO_ROOT = Path(__file__).resolve().parent.parent
ICONS_DIR = REPO_ROOT / "src" / "pomodoro" / "assets" / "icons"

REQUIRED_UI_ICONS = (
    "play",
    "pause",
    "skip",
    "reset",
    "sound",
    "mute",
    "palette",
    "sparkle",
    "stats",
    "settings",
    "pip",
    "zen",
    "flame",
    "task",
    "check",
    "close",
    "tray",
    "plus",
)


def _ensure_qapp() -> QApplication:
    app = QApplication.instance()
    if app is None:
        app = QApplication(["pomodoro-test"])
    assert isinstance(app, QApplication)
    return app


def _pump_until(done_event: threading.Event, timeout: float = 3.0) -> None:
    deadline = time.monotonic() + timeout
    while not done_event.is_set() and time.monotonic() < deadline:
        QCoreApplication.processEvents()
        time.sleep(0.005)


class TestSingleInstanceIPC(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.app = _ensure_qapp()

    def setUp(self) -> None:
        self.socket_name = f"pomodoro-test-{os.getpid()}-{time.time_ns()}"
        self.received: list[tuple[str, dict]] = []

        def handler(cmd: str, args: dict) -> dict:
            self.received.append((cmd, args))
            if cmd == "status":
                return {
                    "ok": True,
                    "data": {
                        "phase": "focus",
                        "state": "running",
                        "displayTime": "24:10",
                        "progress": 0.42,
                        "cycleIndex": 2,
                        "cyclesBeforeLongBreak": 4,
                        "activeTask": "Write integration tests",
                    },
                }
            return {"ok": True, "data": {"handled": cmd}}

        self.server = SingleInstanceIPC(socket_name=self.socket_name, handler=handler)

    def tearDown(self) -> None:
        self.server.stop()
        sock_path = resolve_socket_path(self.socket_name)
        if sock_path.exists():
            try:
                sock_path.unlink()
            except OSError:
                pass

    def test_single_instance_lock_and_round_trip(self) -> None:
        self.assertTrue(self.server.try_start())
        self.assertTrue(self.server.is_listening)

        # A second instance must not steal the active socket.
        second = SingleInstanceIPC(socket_name=self.socket_name)
        self.assertFalse(second.try_start())
        self.assertFalse(second.is_listening)

        # Round-trip status command using pure-stdlib client from worker thread
        # while the Qt event loop pumps the server.
        result_box: dict[str, object] = {}
        done = threading.Event()

        def worker() -> None:
            result_box["status"] = send_ipc_command_raw("status", socket_name=self.socket_name)
            result_box["toggle"] = send_ipc_command_raw("toggle", socket_name=self.socket_name)
            result_box["bad"] = send_ipc_command_raw("bogus_cmd", socket_name=self.socket_name)
            done.set()

        t = threading.Thread(target=worker, daemon=True)
        t.start()
        _pump_until(done)
        t.join(timeout=2.0)

        status_resp = result_box.get("status")
        self.assertIsInstance(status_resp, dict)
        assert isinstance(status_resp, dict)
        self.assertTrue(status_resp["ok"])
        self.assertEqual(status_resp["data"]["displayTime"], "24:10")
        self.assertEqual(status_resp["data"]["activeTask"], "Write integration tests")

        toggle_resp = result_box.get("toggle")
        assert isinstance(toggle_resp, dict)
        self.assertTrue(toggle_resp["ok"])
        self.assertEqual(toggle_resp["data"]["handled"], "toggle")

        bad_resp = result_box.get("bad")
        assert isinstance(bad_resp, dict)
        self.assertFalse(bad_resp["ok"])

        self.assertEqual([cmd for cmd, _ in self.received], ["status", "toggle"])

    def test_stale_socket_cleanup_on_startup(self) -> None:
        # Simulate a stale socket left behind by a crashed process.
        sock_path = resolve_socket_path(self.socket_name)
        stale = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        stale.bind(str(sock_path))
        stale.close()  # File remains on disk, nobody listening.
        self.assertTrue(sock_path.exists())

        self.assertTrue(self.server.try_start())
        self.assertTrue(self.server.is_listening)

    def test_cli_waybar_and_json_status_via_ipc(self) -> None:
        self.assertTrue(self.server.try_start())
        cli = str(REPO_ROOT / "bin" / "pomodoro")

        out_box: dict[str, subprocess.CompletedProcess[str]] = {}
        done = threading.Event()

        def run_cli() -> None:
            out_box["waybar"] = subprocess.run(
                [sys.executable, cli, "--socket", self.socket_name, "status", "--waybar"],
                capture_output=True,
                text=True,
                check=False,
            )
            out_box["json"] = subprocess.run(
                [sys.executable, cli, "--socket", self.socket_name, "status", "--json"],
                capture_output=True,
                text=True,
                check=False,
            )
            done.set()

        t = threading.Thread(target=run_cli, daemon=True)
        t.start()
        _pump_until(done)
        t.join(timeout=2.0)

        waybar_proc = out_box["waybar"]
        self.assertEqual(waybar_proc.returncode, 0, waybar_proc.stderr)
        waybar_data = json.loads(waybar_proc.stdout)
        self.assertEqual(waybar_data["text"], "24:10")
        self.assertEqual(waybar_data["percentage"], 42)
        self.assertIn("focus", waybar_data["class"])
        self.assertIn("running", waybar_data["class"])

        json_proc = out_box["json"]
        self.assertEqual(json_proc.returncode, 0, json_proc.stderr)
        json_data = json.loads(json_proc.stdout)
        self.assertEqual(json_data["phase"], "focus")


class TestTrayController(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.app = _ensure_qapp()

    @staticmethod
    def _image_digest(pixmap) -> tuple[int, str]:
        img = pixmap.toImage().convertToFormat(QImage.Format.Format_ARGB32)
        ptr = img.bits()
        ptr.setsize(img.sizeInBytes())
        raw = bytes(ptr)
        # Count non-transparent pixels (alpha byte at index 3 in BGRA/ARGB32)
        non_transparent = sum(1 for i in range(3, len(raw), 4) if raw[i] > 0)
        return non_transparent, hashlib.sha256(raw).hexdigest()

    def test_dynamic_tray_icon_painting_states(self) -> None:
        pm_running = render_tray_pixmap(
            progress=0.65,
            phase="focus",
            state="running",
            remaining_seconds=520.0,
            accent_color="#FF5A3D",
        )
        pm_paused = render_tray_pixmap(
            progress=0.65,
            phase="focus",
            state="paused",
            remaining_seconds=520.0,
            accent_color="#FF5A3D",
        )
        pm_overtime = render_tray_pixmap(
            progress=1.0,
            phase="focus",
            state="overtime",
            remaining_seconds=0.0,
            overtime_seconds=185,
            accent_color="#FF5A3D",
        )

        for pm in (pm_running, pm_paused, pm_overtime):
            self.assertFalse(pm.isNull())
            self.assertEqual(pm.width(), 64)
            self.assertEqual(pm.height(), 64)

        px_run, hash_run = self._image_digest(pm_running)
        px_pause, hash_pause = self._image_digest(pm_paused)
        px_over, hash_over = self._image_digest(pm_overtime)

        self.assertGreater(px_run, 1500)
        self.assertGreater(px_pause, 1500)
        self.assertGreater(px_over, 1500)
        self.assertNotEqual(hash_run, hash_pause)
        self.assertNotEqual(hash_run, hash_over)

    def test_tray_repaint_throttling_tooltip_and_signals(self) -> None:
        tray = TrayController()
        self.assertFalse(tray.current_icon().isNull())

        # Initial update at 20%
        repainted = tray.update_state(
            phase="focus",
            state="running",
            progress=0.20,
            remaining_seconds=1200.0,
            display_time="20:00",
            active_task="Deep reading",
            accent_color="#FF5A3D",
        )
        self.assertTrue(repainted)
        self.assertIn("20:00", tray.current_tooltip())
        self.assertIn("Deep reading", tray.current_tooltip())

        # Tiny delta (<2%) within same displayed minute -> must NOT repaint
        repainted_small = tray.update_state(
            phase="focus",
            state="running",
            progress=0.21,
            remaining_seconds=1185.0,
            display_time="19:45",
            active_task="Deep reading",
            accent_color="#FF5A3D",
        )
        self.assertFalse(repainted_small)

        # >=2% progress delta -> MUST repaint
        repainted_step = tray.update_state(
            phase="focus",
            state="running",
            progress=0.23,
            remaining_seconds=1155.0,
            display_time="19:15",
            active_task="Deep reading",
            accent_color="#FF5A3D",
        )
        self.assertTrue(repainted_step)

        # Left-click toggles window, middle-click toggles Play/Pause
        events: list[str] = []
        tray.toggleWindowRequested.connect(lambda: events.append("window"))
        tray.toggleTimerRequested.connect(lambda: events.append("timer"))
        tray._on_activated(QSystemTrayIcon.ActivationReason.Trigger)
        tray._on_activated(QSystemTrayIcon.ActivationReason.MiddleClick)
        self.assertEqual(events, ["window", "timer"])


class TestNotificationService(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.app = _ensure_qapp()

    def test_notify_message_structure_and_graceful_fallback(self) -> None:
        svc = NotificationService()
        payload = svc.build_notify_payload(
            title="Focus session complete",
            body="Ready for a short break.",
            actions=[("start_break", "Start Break"), ("overtime_5", "+5 min")],
            urgency="critical",
            timeout_ms=0,
            replaces_id=42,
        )
        self.assertEqual(payload["app_name"], "Pomodoro Pulse")
        self.assertEqual(payload["replaces_id"], 42)
        self.assertEqual(payload["title"], "Focus session complete")
        self.assertEqual(payload["actions"], ["start_break", "Start Break", "overtime_5", "+5 min"])
        hints = payload["hints"]
        assert isinstance(hints, dict)
        self.assertEqual(hints["urgency"], 2)
        self.assertEqual(hints["desktop-entry"], "pomodoro-pulse")

        msg = svc.build_notify_message(
            title="Focus session complete",
            body="Ready for a short break.",
            actions=[("start_break", "Start Break"), ("overtime_5", "+5 min")],
            urgency="critical",
            timeout_ms=0,
            replaces_id=42,
        )
        self.assertEqual(msg.service(), "org.freedesktop.Notifications")
        self.assertEqual(msg.path(), "/org/freedesktop/Notifications")
        self.assertEqual(msg.interface(), "org.freedesktop.Notifications")
        self.assertEqual(msg.member(), "Notify")

        # ActionInvoked signal routing
        invoked: list[str] = []
        svc.actionInvoked.connect(invoked.append)
        svc._last_notification_id = 77
        svc._on_dbus_action_invoked(99, "skip")  # mismatched ID ignored
        svc._on_dbus_action_invoked(77, "start_break")
        self.assertEqual(invoked, ["start_break"])

        # Graceful behavior when session bus is unavailable
        if not svc.is_available():
            nid = svc.notify_phase_complete("focus", "short_break", task="Draft notes", urgent=True)
            self.assertEqual(nid, 0)


class TestAutostartManager(unittest.TestCase):
    def test_autostart_enable_disable_and_hidden_flag(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            autostart_dir = Path(tmp) / "autostart"
            mgr = AutostartManager(autostart_dir=autostart_dir, exec_cmd="/usr/bin/pomodoro")

            self.assertFalse(mgr.is_enabled())

            created = mgr.enable()
            self.assertTrue(created.is_file())
            self.assertTrue(mgr.is_enabled())

            content = created.read_text(encoding="utf-8")
            self.assertIn("Exec=/usr/bin/pomodoro --background", content)
            self.assertIn("StartupWMClass=pomodoro-pulse", content)
            self.assertIn("X-GNOME-Autostart-enabled=true", content)

            # Desktop files with Hidden=true must be treated as disabled
            created.write_text(content + "Hidden=true\n", encoding="utf-8")
            self.assertFalse(mgr.is_enabled())

            mgr.disable()
            self.assertFalse(created.exists())
            self.assertFalse(mgr.is_enabled())

    def test_render_desktop_entry_with_actions(self) -> None:
        text = render_desktop_entry("/usr/bin/pomodoro", include_actions=True)
        self.assertIn("[Desktop Action Toggle]", text)
        self.assertIn("Exec=/usr/bin/pomodoro toggle", text)


class TestIconAssets(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.app = _ensure_qapp()

    def test_all_ui_svgs_and_app_icons_valid(self) -> None:
        for name in REQUIRED_UI_ICONS:
            path = ICONS_DIR / f"{name}.svg"
            self.assertTrue(path.is_file(), f"Missing UI icon: {path}")
            raw = path.read_text(encoding="utf-8")
            self.assertIn('viewBox="0 0 24 24"', raw)
            self.assertIn('stroke="#FFFFFF"', raw)
            self.assertIn('fill="none"', raw)
            renderer = QSvgRenderer(str(path))
            self.assertTrue(renderer.isValid(), f"Invalid SVG: {path}")

        app_svg = ICONS_DIR / "pomodoro-pulse.svg"
        self.assertTrue(app_svg.is_file())
        self.assertTrue(QSvgRenderer(str(app_svg)).isValid())

        app_png = ICONS_DIR / "pomodoro-pulse.png"
        self.assertTrue(app_png.is_file())
        img = QImage(str(app_png))
        self.assertFalse(img.isNull())
        self.assertEqual(img.width(), 256)
        self.assertEqual(img.height(), 256)


class TestDebBuilderAndDesktopInstaller(unittest.TestCase):
    def test_build_deb_archive_structure_and_md5sums(self) -> None:
        sys.path.insert(0, str(REPO_ROOT / "scripts"))
        import build_deb as deb_mod

        with tempfile.TemporaryDirectory() as tmp:
            out_deb = Path(tmp) / "pomodoro-pulse_1.0.0_all.deb"
            built = deb_mod.build_deb(REPO_ROOT, output_path=out_deb, quiet=True)
            self.assertEqual(built, out_deb)
            self.assertTrue(out_deb.is_file())

            members = deb_mod.parse_ar(out_deb.read_bytes())
            self.assertEqual(
                [name for name, _ in members],
                ["debian-binary", "control.tar.gz", "data.tar.gz"],
            )
            self.assertEqual(members[0][1], b"2.0\n")

            # Inspect control.tar.gz
            control_files: dict[str, tuple[int, bytes]] = {}
            with tarfile.open(fileobj=io.BytesIO(members[1][1]), mode="r:gz") as ctar:
                for info in ctar.getmembers():
                    if info.isfile():
                        f = ctar.extractfile(info)
                        assert f is not None
                        control_files[info.name] = (info.mode, f.read())

            self.assertIn("./control", control_files)
            self.assertIn("./md5sums", control_files)
            self.assertIn("./postinst", control_files)
            self.assertIn("./postrm", control_files)
            self.assertEqual(control_files["./postinst"][0], 0o755)
            self.assertEqual(control_files["./postrm"][0], 0o755)

            control_text = control_files["./control"][1].decode("utf-8")
            self.assertIn("Package: pomodoro-pulse", control_text)
            self.assertIn("Architecture: all", control_text)
            self.assertIn("Depends: python3", control_text)

            # Inspect data.tar.gz and verify md5sums match payload byte-for-byte
            data_files: dict[str, tuple[int, bytes]] = {}
            with tarfile.open(fileobj=io.BytesIO(members[2][1]), mode="r:gz") as dtar:
                for info in dtar.getmembers():
                    if info.isfile():
                        f = dtar.extractfile(info)
                        assert f is not None
                        data_files[info.name] = (info.mode, f.read())

            required_paths = [
                "./usr/bin/pomodoro",
                "./usr/share/applications/pomodoro-pulse.desktop",
                "./usr/share/icons/hicolor/scalable/apps/pomodoro-pulse.svg",
                "./usr/share/icons/hicolor/256x256/apps/pomodoro-pulse.png",
                "./usr/share/metainfo/io.github.pomodoro_pulse.metainfo.xml",
                "./usr/lib/pomodoro-pulse/src/pomodoro/linux/ipc.py",
            ]
            for req in required_paths:
                self.assertIn(req, data_files, f"Missing from data.tar.gz: {req}")

            self.assertEqual(data_files["./usr/bin/pomodoro"][0], 0o755)

            # Validate AppStream XML is well-formed
            metainfo_xml = data_files[
                "./usr/share/metainfo/io.github.pomodoro_pulse.metainfo.xml"
            ][1].decode("utf-8")
            root = ET.fromstring(metainfo_xml)
            self.assertEqual(root.tag, "component")
            self.assertEqual(root.findtext("name"), "Pomodoro Pulse")

            # Verify every md5sum line matches the exact file content in data.tar.gz
            md5_lines = control_files["./md5sums"][1].decode("utf-8").strip().splitlines()
            self.assertEqual(len(md5_lines), len(data_files))
            for line in md5_lines:
                expected_hash, rel_path = line.split("  ", 1)
                tar_key = f"./{rel_path}"
                self.assertIn(tar_key, data_files)
                actual_hash = hashlib.md5(data_files[tar_key][1]).hexdigest()
                self.assertEqual(actual_hash, expected_hash)

    def test_user_local_desktop_installer_and_uninstaller(self) -> None:
        sys.path.insert(0, str(REPO_ROOT / "scripts"))
        import install_desktop as inst_mod

        with tempfile.TemporaryDirectory() as tmp:
            prefix = Path(tmp) / "local"
            installed = inst_mod.install_desktop(REPO_ROOT, prefix=prefix, quiet=True)
            self.assertTrue(installed["launcher"].is_file())
            self.assertTrue(os.access(installed["launcher"], os.X_OK))
            self.assertTrue(installed["desktop"].is_file())
            self.assertTrue(installed["svg"].is_file())
            self.assertTrue(installed["png"].is_file())

            removed = inst_mod.uninstall_desktop(prefix=prefix, quiet=True)
            self.assertEqual(len(removed), 4)
            self.assertFalse(installed["launcher"].exists())


if __name__ == "__main__":
    unittest.main()
