<p align="center">
  <img src="src/pomodoro/assets/icons/pomodoro-pulse.png" alt="Pomodoro Pulse logo" width="104" />
</p>

<h1 align="center">Pomodoro Pulse</h1>

<p align="center">
  A native Linux Pomodoro focus timer built with Python, PyQt6, and Qt Quick 6, combining 60fps GPU visualizers, procedural ambient audio, local SQLite analytics, and Waybar CLI integration.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Python-3.11%2B-3776AB?style=flat-square&labelColor=181715" alt="Python 3.11+" />
  <img src="https://img.shields.io/badge/UI-PyQt6%20%2F%20Qt%20Quick%206-41CD52?style=flat-square&labelColor=181715" alt="PyQt6 / Qt Quick 6" />
  <img src="https://img.shields.io/badge/Linux-Wayland%20%26%20X11-4A5568?style=flat-square&labelColor=181715" alt="Linux Wayland and X11" />
  <img src="https://img.shields.io/badge/Package-Debian%20.deb-A81D33?style=flat-square&labelColor=181715" alt="Debian .deb Package" />
  <img src="https://img.shields.io/badge/License-MIT-D64527?style=flat-square&labelColor=181715" alt="MIT License" />
</p>

<p align="center">
  <img src="docs/screenshots/01_studio_paper_horological.png" alt="Pomodoro Pulse main window in default Studio Paper light theme with Horological Dial visualizer" width="420" />
</p>

---

## Visual Showcase

### Default Light Theme, Palettes, and Visualizers

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/01_studio_paper_horological.png" alt="Studio Paper default light theme with Horological Dial visualizer" width="360" /><br />
      <strong>Studio Paper (Default) + Horological Dial</strong><br />
      <sub>Warm drafting paper, Braun vermilion, and 60-minute chronograph</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/02_studio_paper_radiant_halo.png" alt="Studio Paper light theme with Radiant Halo visualizer" width="360" /><br />
      <strong>Studio Paper + Radiant Halo</strong><br />
      <sub>Clean orbital progress ring on warm archival paper</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/03_matcha_zen_liquid_vessel.png" alt="Matcha Zen warm light theme with Liquid Vessel visualizer" width="360" /><br />
      <strong>Matcha Zen + Liquid Vessel</strong><br />
      <sub>Washi paper palette with frosted glass fluid vessel</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/04_tomato_ember_radiant_halo.png" alt="Tomato Ember dark theme with Radiant Halo visualizer" width="360" /><br />
      <strong>Tomato Ember + Radiant Halo</strong><br />
      <sub>Warm espresso dark mode with trailing ember ring</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/05_catppuccin_tomato_bloom.png" alt="Catppuccin Mocha dark theme with Tomato Bloom visualizer" width="360" /><br />
      <strong>Catppuccin Mocha + Tomato Bloom</strong><br />
      <sub>Botanical medallion dial that ripens to completion</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/06_midnight_neon_celebration.png" alt="Midnight Studio dark theme showing particle celebration overlay" width="360" /><br />
      <strong>Midnight Studio + Particle Celebration</strong><br />
      <sub>Session completion burst and elapsed summary</sub>
    </td>
  </tr>
</table>

### Drawers, Soundscape, and Analytics

<table>
  <tr>
    <td align="center" width="33%">
      <img src="docs/screenshots/08_theme_drawer.png" alt="Appearance and Visualizer drawer in Studio Paper light theme" width="260" /><br />
      <strong>Appearance &amp; Visualizers</strong><br />
      <sub>7 curated themes and 4 visualizers</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/09_sound_drawer.png" alt="Procedural Audio and Soundscape Mixer drawer in Studio Paper light theme" width="260" /><br />
      <strong>Audio &amp; Soundscape Mixer</strong><br />
      <sub>Synthesized chimes and 4 ambient loops</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/07_stats_drawer.png" alt="Focus History and 7-Day Analytics drawer in Studio Paper light theme" width="260" /><br />
      <strong>History &amp; 7-Day Analytics</strong><br />
      <sub>Goals, streaks, tags, and JSON/CSV export</sub>
    </td>
  </tr>
</table>

### Floating Always-on-Top Mini-Timer (PiP)

<p align="center">
  <img src="docs/screenshots/10_mini_pip.png" alt="Floating always-on-top Mini-Timer PiP pill in Studio Paper light theme" width="260" /><br />
  <strong>Floating Mini-Timer (PiP)</strong><br />
  <sub>Compact draggable always-on-top pill for active focus blocks</sub>
</p>

---

## Why Native PyQt6 + Qt Quick 6

Pomodoro Pulse is designed as a quiet, long-running Linux desktop utility rather than an Electron web wrapper:

- **Zero pip dependencies**: Runs directly on Python 3.11+ and your distribution's system PyQt6 / Qt Quick 6 packages.
- **Low background overhead**: Uses a monotonic clock (`time.monotonic`) for drift-free timing and throttles its update loop from 33ms (active window) down to 500ms when minimized to the tray.
- **Native Wayland and X11 rendering**: Renders crisp HiDPI vector geometry, shaders, and system tray icons across KDE Plasma 6, GNOME, Sway, and Hyprland.
- **Offline by default**: All audio assets are synthesized locally to disk on first run, and all configuration and session history remain strictly local under XDG directories.

---

## Features

### Four 60fps GPU-Accelerated Visualizers
- **Radiant Halo**: Orbital progress ring with an animated ember head and subtle glow.
- **Liquid Vessel**: Frosted glass sphere with animated fluid level and wave motion that drains across the session.
- **Tomato Bloom**: Botanical heirloom medallion that ripens as focus time accumulates.
- **Horological Dial**: 60-minute chronograph dial with chapter ring and sweeping hand.

### 7 Curated Themes with Animated Transitions
- **Light palettes**: *Studio Paper* (default: warm drafting paper, deep graphite ink, and Braun signal vermilion), *Matcha Zen* (warm washi paper and ceremonial matcha), and *Frost Minimal* (matte porcelain and signal orange).
- **Dark palettes**: *Tomato Ember* (espresso and vermilion), *Midnight Studio* (obsidian and electric cobalt), *Catppuccin Mocha* (velvet charcoal and peach), and *Sunset Amber* (smoked walnut and brass).
- Accent colors transition smoothly between Focus, Short Break, and Long Break phases, with an optional Reduced Motion setting and Zen Mode that fades peripheral chrome.

### Gentle Overtime and Strict Mode Workflows
- **Gentle Overtime**: Allows focus sessions to roll into `+MM:SS` overtime when you are mid-thought instead of cutting you off abruptly.
- **Strict Mode**: Locks pause and skip controls during active focus blocks and records abandoned sessions with an optional reason.
- **Presets and custom intervals**: Switch between Classic (25/5/15 min), Deep Work (50/10/25 min), Sprint (15/3/10 min), or custom durations (1-180 min focus, 1-60 min short break, 1-90 min long break, 1-12 cycles).

### Zero-Network Procedural Audio and Soundscape Mixer
- Synthesizes 44.1kHz 16-bit PCM WAV assets locally using Python's standard library and caches them under `~/.cache/pomodoro/audio/` (`XDG_CACHE_HOME`).
- **Four completion chimes**: *Tibetan Bowl*, *Warm Marimba*, *Glass Bell*, and *Studio Bell*.
- **Tactile feedback and escapement ticks**: Damped mechanical UI clicks and optional alternating clock ticks.
- **Four-channel ambient mixer**: Independent volume sliders for *Brown Noise*, *Rain*, *Warm Lo-Fi Hum*, and *Fireplace Crackle*, equal-power crossfaded into 6-second loops with automatic mute during breaks.

### Native Linux Background Daemon
- **Dynamic system tray icon**: Renders a live HiDPI progress ring in the KDE Plasma / Freedesktop system tray and supports close-to-tray persistence.
- **Interactive D-Bus notifications**: Sends replaceable `org.freedesktop.Notifications` alerts with direct action buttons (`Start Break`, `+5 min`, `Skip`, `Start Focus`, `+2 min`).
- **Single-instance Unix socket IPC**: Prevents duplicate windows and lets the CLI raise or control the active daemon.
- **Floating PiP mini-timer and XDG autostart**: Toggle a compact always-on-top window anytime (`P`) and optionally start hidden in the tray on login (`~/.config/autostart/pomodoro-pulse.desktop`).

### Local SQLite History and Analytics
- Persists every session to `~/.local/share/pomodoro/history.db` (respecting `XDG_DATA_HOME`), with preferences stored in `~/.config/pomodoro/config.json` (`XDG_CONFIG_HOME`).
- Tracks active tasks, tags, daily focus goals, current streaks, and 7-day focus charts.
- Exports complete session history to JSON or CSV directly from the Stats drawer.

---

## Installation

### System Prerequisites

Install Python 3.11+ and the system PyQt6 / Qt Quick 6 runtime for your distribution:

- **Arch / CachyOS**:
  ```bash
  sudo pacman -S python-pyqt6 qt6-declarative qt6-multimedia qt6-svg
  ```
- **Debian / Ubuntu**:
  ```bash
  sudo apt install python3-pyqt6 python3-pyqt6.qtquick python3-pyqt6.qtmultimedia python3-pyqt6.qtsvg \
    qml6-module-qtquick qml6-module-qtquick-controls qml6-module-qtquick-layouts \
    qml6-module-qtquick-effects qml6-module-qtquick-particles qml6-module-qtquick-shapes \
    qml6-module-qtquick-window
  ```
- **Fedora**:
  ```bash
  sudo dnf install python3-pyqt6 qt6-qtdeclarative qt6-qtmultimedia qt6-qtsvg
  ```

### Method 1: Debian / Ubuntu `.deb` Package

If you downloaded `pomodoro-pulse_1.0.0_all.deb` from GitHub Releases:

```bash
sudo apt install ./pomodoro-pulse_1.0.0_all.deb
```

Or build the `.deb` locally from a clone of this repository and install it:

```bash
git clone https://github.com/praashon/pomodoro.git
cd pomodoro
python3 scripts/build_deb.py
sudo apt install ./dist/pomodoro-pulse_1.0.0_all.deb
```

### Method 2: Arch / CachyOS / Fedora User-Local Desktop Install

Installs `~/.local/bin/pomodoro`, the `.desktop` launcher, and hicolor icons without requiring root privileges:

```bash
git clone https://github.com/praashon/pomodoro.git
cd pomodoro
python3 scripts/install_desktop.py
```

Optional flags:

```bash
# Also enable launch-on-login hidden in the system tray (~/.config/autostart)
python3 scripts/install_desktop.py --autostart

# Remove installed user-local files
python3 scripts/install_desktop.py --uninstall
```

Make sure `~/.local/bin` is on your `PATH`.

### Method 3: Run Directly from Source

```bash
git clone https://github.com/praashon/pomodoro.git
cd pomodoro

# Launch the main window
./bin/pomodoro

# Start hidden in the system tray
./bin/pomodoro --background
```

---

## Keyboard Shortcuts

| Key | Action |
| --- | --- |
| `Space` | Play / Pause timer (or advance out of overtime) |
| `S` | Skip to next phase |
| `R` | Reset current phase (when idle or paused) |
| `M` | Mute / unmute all audio |
| `Z` | Toggle Zen Mode |
| `P` | Toggle floating Mini-Timer (PiP) |
| `1-7` | Switch between the 7 themes |
| `Esc` | Close active drawer or exit Zen Mode |

Note: In the main control bar, press and hold the Reset button for one second to prevent accidental resets during a running focus session.

---

## CLI and Waybar Integration

The `pomodoro` CLI communicates with the running instance over a per-user Unix domain socket (`pomodoro-pulse-<uid>`). Status and control commands run purely on Python's standard library without loading Qt, so Waybar polling completes in a few milliseconds.

```bash
pomodoro                   # Launch or raise the main window
pomodoro --background      # Start hidden in the system tray
pomodoro toggle            # Play / Pause (or advance after overtime)
pomodoro start             # Start or resume
pomodoro pause             # Pause
pomodoro skip              # Advance to next phase
pomodoro reset             # Reset current phase
pomodoro pip               # Toggle floating Mini-Timer (PiP)
pomodoro show              # Show main window
pomodoro hide              # Hide main window to system tray
pomodoro quit              # Exit cleanly

pomodoro status            # One-line human-readable status
pomodoro status --json     # Full JSON state dump
pomodoro status --waybar   # Single-line JSON formatted for Waybar
```

### Waybar Configuration Example

Add this module to `~/.config/waybar/config.jsonc`:

```jsonc
"custom/pomodoro": {
  "exec": "pomodoro status --waybar",
  "return-type": "json",
  "interval": 1,
  "format": "{icon} {text}",
  "format-icons": {
    "focus": "[F]",
    "short_break": "[B]",
    "long_break": "[L]",
    "paused": "||",
    "overtime": "+",
    "stopped": ""
  },
  "on-click": "pomodoro toggle",
  "on-click-right": "pomodoro show",
  "on-click-middle": "pomodoro skip"
}
```

---

## Building the `.deb` Package

`scripts/build_deb.py` builds a spec-compliant Debian binary package (`debian-binary`, `control.tar.gz`, `data.tar.gz`, `md5sums`, maintainer scripts, hicolor icons, and Freedesktop AppStream metadata) using only Python's standard library. It runs identically on Arch, CachyOS, Fedora, Debian, and Ubuntu without requiring `dpkg-deb`.

```bash
python3 scripts/build_deb.py
```

The resulting archive is written to `dist/pomodoro-pulse_1.0.0_all.deb`.

---

## Running Tests

Run the unit and headless Qt Quick smoke test suite:

```bash
QT_QPA_PLATFORM=offscreen PYTHONPATH=src python3 -m unittest discover -s tests -v
```

To also render fresh UI showcase screenshots during the QML smoke test:

```bash
POMODORO_SCREENSHOT_DIR=./docs/screenshots \
  QT_QPA_PLATFORM=offscreen \
  PYTHONPATH=src \
  python3 -m unittest discover -s tests -v
```

---

## Project Structure

```text
pomodoro/
|-- bin/
|   `-- pomodoro                  # Fast stdlib CLI & launcher entrypoint
|-- docs/
|   `-- screenshots/              # Rendered QML UI showcase PNGs
|-- packaging/
|   `-- deb/                      # Debian control template, desktop entry, maintainer scripts
|-- scripts/
|   |-- build_deb.py              # Pure-Python .deb archive & AppStream builder
|   `-- install_desktop.py        # User-local ~/.local desktop & autostart installer
|-- src/pomodoro/
|   |-- assets/icons/             # App icon (SVG/PNG) and custom UI vector icons
|   |-- audio/
|   |   |-- synth.py              # Procedural 44.1kHz PCM WAV synthesizer & disk cache
|   |   `-- mixer.py              # Qt Multimedia chime, click, tick, and ambient mixer
|   |-- core/
|   |   |-- config.py             # XDG-compliant JSON configuration store
|   |   |-- engine.py             # Monotonic timer state machine (overtime & strict mode)
|   |   |-- storage.py            # SQLite session history, analytics, and JSON/CSV export
|   |   `-- themes.py             # Seven curated palettes and four visualizer definitions
|   |-- linux/
|   |   |-- autostart.py          # XDG autostart desktop entry manager
|   |   |-- ipc.py                # Single-instance Unix domain socket IPC server/client
|   |   |-- notifications.py      # Freedesktop D-Bus notifications with action callbacks
|   |   `-- tray.py               # Dynamic HiDPI progress ring system tray controller
|   |-- qml/
|   |   |-- Main.qml              # Primary application window & keyboard bindings
|   |   |-- MiniTimerWindow.qml   # Floating always-on-top PiP mini-timer
|   |   |-- components/           # ControlBar, TaskPill, IconButton, ThemePalette, CelebrationOverlay
|   |   |-- drawers/              # ThemeDrawer, SoundDrawer, StatsDrawer, SettingsDrawer
|   |   `-- visualizers/          # RadiantHalo, LiquidVessel, TomatoBloom, HorologicalDial
|   `-- main.py                   # Qt application bootstrap and signal wiring
|-- tests/                        # Unit tests for engine, storage, synth, Linux IPC/tray, and QML smoke
`-- pyproject.toml                # Package metadata and setuptools configuration
```

---

## License

Released under the MIT License.
