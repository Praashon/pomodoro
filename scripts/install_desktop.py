#!/usr/bin/env python3
"""User-local Linux desktop installer for Pomodoro Pulse (Arch/CachyOS/Fedora/etc.).

Installs without requiring root privileges:
  - ``~/.local/bin/pomodoro``
  - ``~/.local/share/applications/pomodoro-pulse.desktop``
  - ``~/.local/share/icons/hicolor/scalable/apps/pomodoro-pulse.svg``
  - ``~/.local/share/icons/hicolor/256x256/apps/pomodoro-pulse.png``
  - Optional ``~/.config/autostart/pomodoro-pulse.desktop`` via ``--autostart``
"""

from __future__ import annotations

import argparse
import os
import shutil
import stat
import subprocess
import sys
from pathlib import Path


def _refresh_desktop_caches(prefix: Path) -> None:
    apps_dir = prefix / "share" / "applications"
    icons_dir = prefix / "share" / "icons" / "hicolor"
    if shutil.which("update-desktop-database") and apps_dir.is_dir():
        subprocess.run(
            ["update-desktop-database", "-q", str(apps_dir)],
            check=False,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    if shutil.which("gtk-update-icon-cache") and icons_dir.is_dir():
        subprocess.run(
            ["gtk-update-icon-cache", "-q", "-t", "-f", str(icons_dir)],
            check=False,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )


def install_desktop(
    repo_root: Path,
    prefix: Path | None = None,
    enable_autostart: bool = False,
    quiet: bool = False,
) -> dict[str, Path]:
    """Install launcher, icons, and desktop entry under ``prefix`` (default ``~/.local``)."""
    repo_root = Path(repo_root).resolve()
    target_prefix = Path(prefix).expanduser().resolve() if prefix else (Path.home() / ".local")

    bin_dir = target_prefix / "bin"
    apps_dir = target_prefix / "share" / "applications"
    svg_dir = target_prefix / "share" / "icons" / "hicolor" / "scalable" / "apps"
    png_dir = target_prefix / "share" / "icons" / "hicolor" / "256x256" / "apps"

    for d in (bin_dir, apps_dir, svg_dir, png_dir):
        d.mkdir(parents=True, exist_ok=True)

    # 1. Install executable launcher wrapper pointing at the repo entrypoint
    launcher_dst = bin_dir / "pomodoro"
    repo_bin = repo_root / "bin" / "pomodoro"
    wrapper = (
        "#!/bin/sh\n"
        f'exec "{repo_bin}" "$@"\n'
    )
    launcher_dst.write_text(wrapper, encoding="utf-8")
    launcher_dst.chmod(launcher_dst.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)

    # 2. Install hicolor icons
    icons_src = repo_root / "src" / "pomodoro" / "assets" / "icons"
    svg_dst = svg_dir / "pomodoro-pulse.svg"
    png_dst = png_dir / "pomodoro-pulse.png"
    shutil.copy2(icons_src / "pomodoro-pulse.svg", svg_dst)
    shutil.copy2(icons_src / "pomodoro-pulse.png", png_dst)

    # 3. Render & install desktop entry
    desktop_tpl = repo_root / "packaging" / "deb" / "pomodoro-pulse.desktop.in"
    desktop_dst = apps_dir / "pomodoro-pulse.desktop"
    desktop_text = (
        desktop_tpl.read_text(encoding="utf-8")
        .replace("@EXEC@", str(launcher_dst))
        .replace("@ICON@", "pomodoro-pulse")
    )
    desktop_dst.write_text(desktop_text, encoding="utf-8")

    installed = {
        "launcher": launcher_dst,
        "desktop": desktop_dst,
        "svg": svg_dst,
        "png": png_dst,
    }

    # 4. Optional login autostart
    if enable_autostart:
        sys.path.insert(0, str(repo_root / "src"))
        from pomodoro.linux.autostart import AutostartManager

        mgr = AutostartManager(exec_cmd=str(launcher_dst))
        installed["autostart"] = mgr.enable()

    _refresh_desktop_caches(target_prefix)

    if not quiet:
        print("Installed Pomodoro Pulse for the current user:")
        for key, path in installed.items():
            print(f"  {key:<10} {path}")
        path_dirs = os.environ.get("PATH", "").split(os.pathsep)
        if str(bin_dir) not in path_dirs:
            print(f"\nNote: Add {bin_dir} to your PATH to run `pomodoro` from any shell.")

    return installed


def uninstall_desktop(prefix: Path | None = None, quiet: bool = False) -> list[Path]:
    """Remove user-local Pomodoro Pulse desktop files."""
    target_prefix = Path(prefix).expanduser().resolve() if prefix else (Path.home() / ".local")
    targets = [
        target_prefix / "bin" / "pomodoro",
        target_prefix / "share" / "applications" / "pomodoro-pulse.desktop",
        target_prefix / "share" / "icons" / "hicolor" / "scalable" / "apps" / "pomodoro-pulse.svg",
        target_prefix / "share" / "icons" / "hicolor" / "256x256" / "apps" / "pomodoro-pulse.png",
    ]
    removed: list[Path] = []
    for path in targets:
        if path.exists() or path.is_symlink():
            path.unlink()
            removed.append(path)

    _refresh_desktop_caches(target_prefix)

    if not quiet:
        if removed:
            print("Removed Pomodoro Pulse desktop files:")
            for path in removed:
                print(f"  {path}")
        else:
            print("No installed files found.")
    return removed


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Install or uninstall Pomodoro Pulse desktop integration in ~/.local."
    )
    parser.add_argument(
        "--prefix",
        type=Path,
        default=None,
        help="Install prefix (default: ~/.local).",
    )
    parser.add_argument(
        "--autostart",
        action="store_true",
        help="Also enable launch-on-login in ~/.config/autostart.",
    )
    parser.add_argument(
        "--uninstall",
        action="store_true",
        help="Remove installed desktop files.",
    )
    parser.add_argument("--quiet", "-q", action="store_true", help="Suppress output.")
    args = parser.parse_args(argv)

    repo_root = Path(__file__).resolve().parent.parent
    if args.uninstall:
        uninstall_desktop(prefix=args.prefix, quiet=args.quiet)
    else:
        install_desktop(
            repo_root=repo_root,
            prefix=args.prefix,
            enable_autostart=args.autostart,
            quiet=args.quiet,
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
