#!/usr/bin/env python3
"""Pure-Python Debian (.deb) package builder for Pomodoro Pulse.

Builds a spec-compliant Debian binary package (``deb(5)`` ``ar`` archive with
``debian-binary``, ``control.tar.gz``, and ``data.tar.gz``) using only Python's
standard library, so it runs identically on Arch/CachyOS, Fedora, and
Debian/Ubuntu without requiring ``dpkg-deb``.
"""

from __future__ import annotations

import argparse
import gzip
import hashlib
import io
import math
import os
import sys
import tarfile
import time
import tomllib
from dataclasses import dataclass
from pathlib import Path

PACKAGE_NAME = "pomodoro-pulse"
APPSTREAM_ID = "io.github.pomodoro_pulse"

EXCLUDED_DIRS = frozenset({"__pycache__", ".pytest_cache", ".git"})
EXCLUDED_SUFFIXES = (".pyc", ".pyo", ".qmlc", ".jsc")


@dataclass(frozen=True)
class StagedFile:
    """Single file entry to embed into ``data.tar.gz``."""

    archive_path: str  # relative path without leading slash, e.g. "usr/bin/pomodoro"
    data: bytes
    mode: int = 0o644


class _Ansi:
    def __init__(self, enabled: bool) -> None:
        self.on = enabled

    def wrap(self, code: str, text: str) -> str:
        return f"\033[{code}m{text}\033[0m" if self.on else text

    def bold(self, text: str) -> str:
        return self.wrap("1", text)

    def dim(self, text: str) -> str:
        return self.wrap("2", text)

    def coral(self, text: str) -> str:
        return self.wrap("38;5;203", text)

    def green(self, text: str) -> str:
        return self.wrap("38;5;78", text)

    def cyan(self, text: str) -> str:
        return self.wrap("38;5;110", text)


def read_project_version(repo_root: Path) -> str:
    """Read package version from ``pyproject.toml``."""
    pyproject = repo_root / "pyproject.toml"
    if pyproject.is_file():
        data = tomllib.loads(pyproject.read_text(encoding="utf-8"))
        version = data.get("project", {}).get("version")
        if isinstance(version, str) and version.strip():
            return version.strip()
    return "1.0.0"


def render_appstream_metainfo(version: str, release_date: str | None = None) -> str:
    """Generate Freedesktop AppStream XML for GNOME Software and KDE Discover."""
    date_str = release_date or time.strftime("%Y-%m-%d", time.gmtime())
    return f"""<?xml version="1.0" encoding="UTF-8"?>
<component type="desktop-application">
  <id>{APPSTREAM_ID}</id>
  <metadata_license>CC0-1.0</metadata_license>
  <project_license>MIT</project_license>
  <name>Pomodoro Pulse</name>
  <summary>Native Linux Pomodoro focus timer with ambient soundscapes</summary>
  <url type="homepage">https://github.com/praashon/pomodoro</url>
  <url type="bugtracker">https://github.com/praashon/pomodoro/issues</url>
  <description>
    <p>
      Pomodoro Pulse is a native Linux focus timer built with Python, PyQt6,
      and Qt Quick. It pairs four GPU-accelerated visualizers with tactile UI
      feedback, procedural ambient soundscapes, and local SQLite session history.
    </p>
    <ul>
      <li>Four 60fps visualizers: Radiant Halo, Liquid Vessel, Tomato Bloom, and Horological Dial</li>
      <li>Gentle Overtime and Strict Focus modes with task and tag tracking</li>
      <li>Procedural ambient audio mixer (brown noise, rain, lo-fi hum, fireplace) and four chimes</li>
      <li>System tray progress ring, interactive D-Bus notifications, floating mini-timer, and Waybar CLI</li>
    </ul>
  </description>
  <launchable type="desktop-id">pomodoro-pulse.desktop</launchable>
  <icon type="stock">pomodoro-pulse</icon>
  <categories>
    <category>Utility</category>
    <category>Office</category>
    <category>Clock</category>
  </categories>
  <keywords>
    <keyword>pomodoro</keyword>
    <keyword>timer</keyword>
    <keyword>focus</keyword>
    <keyword>productivity</keyword>
  </keywords>
  <provides>
    <binary>pomodoro</binary>
  </provides>
  <content_rating type="oars-1.1"/>
  <releases>
    <release version="{version}" date="{date_str}">
      <description>
        <p>Initial release of Pomodoro Pulse for Linux.</p>
      </description>
    </release>
  </releases>
</component>
"""


def _build_tar_gz(entries: list[StagedFile], mtime: int) -> bytes:
    """Build a deterministic GNU/ustar gzipped tar archive with parent directories."""
    raw_buf = io.BytesIO()
    with gzip.GzipFile(filename="", mode="wb", fileobj=raw_buf, mtime=mtime) as gz:
        with tarfile.open(fileobj=gz, mode="w", format=tarfile.GNU_FORMAT) as tar:
            created_dirs: set[str] = set()

            def ensure_dir(rel_dir: str) -> None:
                if rel_dir in created_dirs:
                    return
                if rel_dir != ".":
                    parent = str(Path(rel_dir).parent)
                    if parent and parent != rel_dir:
                        ensure_dir(parent)
                info = tarfile.TarInfo(name=f"./{rel_dir.lstrip('./')}" if rel_dir != "." else "./")
                info.type = tarfile.DIRTYPE
                info.mode = 0o755
                info.uid = 0
                info.gid = 0
                info.uname = "root"
                info.gname = "root"
                info.mtime = mtime
                tar.addfile(info)
                created_dirs.add(rel_dir)

            ensure_dir(".")

            for entry in sorted(entries, key=lambda e: e.archive_path):
                rel = entry.archive_path.lstrip("./")
                parent = str(Path(rel).parent)
                if parent and parent != ".":
                    ensure_dir(parent)

                info = tarfile.TarInfo(name=f"./{rel}")
                info.type = tarfile.REGTYPE
                info.size = len(entry.data)
                info.mode = entry.mode
                info.uid = 0
                info.gid = 0
                info.uname = "root"
                info.gname = "root"
                info.mtime = mtime
                tar.addfile(info, io.BytesIO(entry.data))

    return raw_buf.getvalue()


def _pack_ar(members: list[tuple[str, bytes]], mtime: int) -> bytes:
    """Pack members into a standard Unix ``ar`` archive per ``deb(5)``."""
    out = bytearray(b"!<arch>\n")
    for name, payload in members:
        if len(name) > 16:
            raise ValueError(f"ar member name exceeds 16 bytes: {name!r}")
        header = (
            f"{name:<16}"
            f"{mtime:<12d}"
            f"{0:<6d}"
            f"{0:<6d}"
            f"{'100644':<8}"
            f"{len(payload):<10d}"
            "`\n"
        ).encode("ascii")
        assert len(header) == 60
        out.extend(header)
        out.extend(payload)
        if len(payload) % 2 == 1:
            out.extend(b"\n")
    return bytes(out)


def parse_ar(deb_bytes: bytes) -> list[tuple[str, bytes]]:
    """Parse a Debian ``ar`` archive into ``[(name, payload), ...]`` for validation."""
    if not deb_bytes.startswith(b"!<arch>\n"):
        raise ValueError("Invalid ar magic header")
    members: list[tuple[str, bytes]] = []
    pos = 8
    total = len(deb_bytes)
    while pos < total:
        if pos + 60 > total:
            raise ValueError("Truncated ar member header")
        header = deb_bytes[pos : pos + 60]
        if header[58:60] != b"`\n":
            raise ValueError(f"Corrupt ar header trailer at offset {pos}")
        name = header[0:16].decode("ascii").rstrip(" /")
        size = int(header[48:58].decode("ascii").strip())
        pos += 60
        payload = deb_bytes[pos : pos + size]
        if len(payload) != size:
            raise ValueError(f"Truncated payload for {name}")
        members.append((name, payload))
        pos += size
        if size % 2 == 1 and pos < total:
            pos += 1
    return members


def collect_data_files(repo_root: Path, version: str) -> list[StagedFile]:
    """Collect all payload files that belong inside ``data.tar.gz``."""
    files: list[StagedFile] = []

    # 1. Python package + QML + icon assets -> usr/lib/pomodoro-pulse/src/pomodoro/...
    pkg_src = repo_root / "src" / "pomodoro"
    if not pkg_src.is_dir():
        raise FileNotFoundError(f"Missing package source directory: {pkg_src}")

    for path in sorted(pkg_src.rglob("*")):
        if path.is_dir():
            continue
        if any(part in EXCLUDED_DIRS for part in path.parts):
            continue
        if path.name.endswith(EXCLUDED_SUFFIXES):
            continue
        rel = path.relative_to(repo_root / "src")
        archive_path = f"usr/lib/{PACKAGE_NAME}/src/{rel.as_posix()}"
        files.append(StagedFile(archive_path=archive_path, data=path.read_bytes(), mode=0o644))

    # 2. Executable CLI launcher -> usr/bin/pomodoro
    bin_path = repo_root / "bin" / "pomodoro"
    if not bin_path.is_file():
        raise FileNotFoundError(f"Missing CLI launcher: {bin_path}")
    files.append(StagedFile(archive_path="usr/bin/pomodoro", data=bin_path.read_bytes(), mode=0o755))

    # 3. Desktop entry -> usr/share/applications/pomodoro-pulse.desktop
    desktop_tpl = repo_root / "packaging" / "deb" / "pomodoro-pulse.desktop.in"
    desktop_content = (
        desktop_tpl.read_text(encoding="utf-8")
        .replace("@EXEC@", "/usr/bin/pomodoro")
        .replace("@ICON@", "pomodoro-pulse")
    )
    files.append(
        StagedFile(
            archive_path="usr/share/applications/pomodoro-pulse.desktop",
            data=desktop_content.encode("utf-8"),
            mode=0o644,
        )
    )

    # 4. Hicolor scalable + 256x256 PNG app icons
    svg_icon = pkg_src / "assets" / "icons" / "pomodoro-pulse.svg"
    png_icon = pkg_src / "assets" / "icons" / "pomodoro-pulse.png"
    if not svg_icon.is_file() or not png_icon.is_file():
        raise FileNotFoundError("Missing pomodoro-pulse.svg or pomodoro-pulse.png icon asset")
    files.append(
        StagedFile(
            archive_path="usr/share/icons/hicolor/scalable/apps/pomodoro-pulse.svg",
            data=svg_icon.read_bytes(),
            mode=0o644,
        )
    )
    files.append(
        StagedFile(
            archive_path="usr/share/icons/hicolor/256x256/apps/pomodoro-pulse.png",
            data=png_icon.read_bytes(),
            mode=0o644,
        )
    )

    # 5. AppStream metainfo -> usr/share/metainfo/io.github.pomodoro_pulse.metainfo.xml
    metainfo = render_appstream_metainfo(version=version)
    files.append(
        StagedFile(
            archive_path=f"usr/share/metainfo/{APPSTREAM_ID}.metainfo.xml",
            data=metainfo.encode("utf-8"),
            mode=0o644,
        )
    )

    # 6. Package documentation -> usr/share/doc/pomodoro-pulse/README.md
    readme = repo_root / "README.md"
    if readme.is_file():
        files.append(
            StagedFile(
                archive_path=f"usr/share/doc/{PACKAGE_NAME}/README.md",
                data=readme.read_bytes(),
                mode=0o644,
            )
        )

    return files


def _format_size(num_bytes: int) -> str:
    if num_bytes < 1024:
        return f"{num_bytes} B"
    if num_bytes < 1024 * 1024:
        return f"{num_bytes / 1024:.1f} KiB"
    return f"{num_bytes / (1024 * 1024):.2f} MiB"


def build_deb(
    repo_root: Path,
    output_path: Path | None = None,
    version: str | None = None,
    quiet: bool = False,
    use_color: bool | None = None,
) -> Path:
    """Build the ``.deb`` package and return the path to the generated artifact."""
    repo_root = Path(repo_root).resolve()
    ver = version or read_project_version(repo_root)
    out = (
        Path(output_path).resolve()
        if output_path is not None
        else repo_root / "dist" / f"{PACKAGE_NAME}_{ver}_all.deb"
    )
    out.parent.mkdir(parents=True, exist_ok=True)

    color_enabled = (
        use_color
        if use_color is not None
        else (sys.stdout.isatty() and os.environ.get("NO_COLOR") is None)
    )
    ansi = _Ansi(color_enabled)

    def step(idx: int, total: int, msg: str) -> None:
        if not quiet:
            tag = ansi.coral(f"[{idx}/{total}]")
            print(f"  {tag} {msg}")

    if not quiet:
        print()
        print(f"  {ansi.bold('Pomodoro Pulse')}  {ansi.dim(f'Debian Package Builder  v{ver}')}")
        print(f"  {ansi.dim('-' * 54)}")

    mtime = int(os.environ.get("SOURCE_DATE_EPOCH", str(int(time.time()))))

    # Step 1: Stage payload files
    step(1, 4, "Staging application sources, icons, desktop entry, and AppStream metadata")
    data_files = collect_data_files(repo_root, version=ver)
    total_payload_bytes = sum(len(f.data) for f in data_files)
    installed_size_kb = max(1, math.ceil(total_payload_bytes / 1024))

    # Step 2: Build control archive
    step(2, 4, f"Generating control metadata & md5sums ({len(data_files)} files)")
    control_tpl = repo_root / "packaging" / "deb" / "control.in"
    control_text = (
        control_tpl.read_text(encoding="utf-8")
        .replace("@VERSION@", ver)
        .replace("@INSTALLED_SIZE@", str(installed_size_kb))
    )
    if not control_text.endswith("\n"):
        control_text += "\n"

    md5_lines = [
        f"{hashlib.md5(f.data).hexdigest()}  {f.archive_path}"
        for f in sorted(data_files, key=lambda x: x.archive_path)
    ]
    md5sums_text = "\n".join(md5_lines) + "\n"

    postinst_bytes = (repo_root / "packaging" / "deb" / "postinst").read_bytes()
    postrm_bytes = (repo_root / "packaging" / "deb" / "postrm").read_bytes()

    control_entries = [
        StagedFile(archive_path="control", data=control_text.encode("utf-8"), mode=0o644),
        StagedFile(archive_path="md5sums", data=md5sums_text.encode("utf-8"), mode=0o644),
        StagedFile(archive_path="postinst", data=postinst_bytes, mode=0o755),
        StagedFile(archive_path="postrm", data=postrm_bytes, mode=0o755),
    ]
    control_tar_gz = _build_tar_gz(control_entries, mtime=mtime)

    # Step 3: Compress data archive
    step(3, 4, "Compressing data.tar.gz payload")
    data_tar_gz = _build_tar_gz(data_files, mtime=mtime)

    # Step 4: Assemble .deb ar archive
    step(4, 4, f"Writing {out.name}")
    deb_bytes = _pack_ar(
        [
            ("debian-binary", b"2.0\n"),
            ("control.tar.gz", control_tar_gz),
            ("data.tar.gz", data_tar_gz),
        ],
        mtime=mtime,
    )
    out.write_bytes(deb_bytes)

    sha256 = hashlib.sha256(deb_bytes).hexdigest()

    if not quiet:
        try:
            rel_display = f"./{out.relative_to(Path.cwd()).as_posix()}"
        except ValueError:
            rel_display = str(out)

        print(f"  {ansi.dim('-' * 54)}")
        print(f"  {ansi.green('Built')}    {ansi.bold(rel_display)}")
        print(
            f"  {ansi.dim('Size')}     {_format_size(len(deb_bytes))} "
            f"{ansi.dim(f'({installed_size_kb} KiB installed, {len(data_files)} files)')}"
        )
        print(f"  {ansi.dim('SHA-256')}  {sha256}")
        print(f"  {ansi.dim('Install')}  {ansi.cyan(f'sudo apt install {rel_display}')}")
        print()

    return out


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Build a Debian (.deb) package for Pomodoro Pulse using pure Python."
    )
    parser.add_argument(
        "--output",
        "-o",
        type=Path,
        default=None,
        help="Destination .deb path (default: dist/pomodoro-pulse_<version>_all.deb).",
    )
    parser.add_argument(
        "--version",
        default=None,
        help="Override package version (defaults to pyproject.toml).",
    )
    parser.add_argument(
        "--quiet",
        "-q",
        action="store_true",
        help="Suppress progress output.",
    )
    parser.add_argument(
        "--no-color",
        action="store_true",
        help="Disable ANSI color output.",
    )
    args = parser.parse_args(argv)

    repo_root = Path(__file__).resolve().parent.parent
    build_deb(
        repo_root=repo_root,
        output_path=args.output,
        version=args.version,
        quiet=args.quiet,
        use_color=False if args.no_color else None,
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
