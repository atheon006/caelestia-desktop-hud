# Caelestia Desktop HUD

Borderless, Material You–synced desktop widgets, an iOS-style AI depth-effect clock, live synced lyrics, and animated companions for **[Caelestia Shell](https://github.com/caelestia-dots/shell)** (Quickshell + Hyprland).

![Caelestia Desktop HUD Demo](assets/demo.gif)

> **[▶ Watch full 1080p MP4 recording (with audio)](assets/demo.mp4)** · [Static screenshot](preview.jpg)

## Features

- **Material You Theme Sync** — Every widget uses Caelestia's `Colours.palette` (`m3primary`, `m3onSurface`, `m3onSurfaceVariant`, `m3tertiaryContainer`) with smooth `CAnim` transitions whenever you change wallpapers.
- **Depth-Effect Clock (`DepthClock.qml`)**
  - Layers the wallpaper subject in front of the desktop clock using `rembg` (`birefnet-general` by default, or `u2net` / `isnet-anime` / `bria-rmbg`).
  - Smart placement algorithm (`depth_analyse.py`) positions the clock cleanly around the subject (`auto`, `random`, or `fixed`), with 5 clock styles (`ios`, `cyberpunk`, `minimal`, `kanji`, `neon`) and 5 sizes (`mini`, `compact`, `standard`, `large`, `huge`).
  - On-demand `systemd --user` preload service (`CPUQuota=60%`, `MemoryMax=3G`) — processes wallpaper changes only, bounds cutout generation to 2048 px per side, and limits retries after repeated failures.
  - A resource-saving button in the dock's date/clock controls stops the preload service, cancels in-flight depth inference, and pauses widget polling/visualisation until re-enabled. Widgets remain loaded but hidden, so some baseline shell memory (including the audio beat-tracker reference) remains in use.
- **Left Column Widgets (`x=110`, `width=380`)**
  - **Weather (`DesktopWeather.qml`)**: Current temp, feels-like, humidity & 4-day forecast via `wttr.in` (IP-based, 30-min refresh + offline cache) + Caelestia's session animated mascot (`kurukuru.gif`).
  - **Todo (`DesktopTodo.qml`)**: Plain-text checklist backed by `~/.config/desktop-todo.txt` (`x ` prefix marks completed items).
  - **Live Synced Lyrics (`DesktopLyrics.qml`)**: Connects directly to Caelestia's `Lyrics` service (LRCLIB / NetEase) and scrolls synced lyrics above the player.
  - **Now Playing (`DesktopNowPlaying.qml`)**: MPRIS integration (`Players.active`), round album art, clickable **Previous / Play-Pause / Next / Lyrics toggle** controls, beat-synced **Bongo Cat** when playing, plus **ShigurePls / konataPls** (from 7TV) dancing directly on the *EN LECTURE* underline and alternating randomly on track change or lyrics toggle.
- **Right Column Widgets (`rightMargin=50`)**
  - **Agenda (`DesktopAgenda.qml`)**: Plain-text schedule backed by `~/.config/desktop-agenda.txt` (`HH:MM|Title|Day`).
  - **System Monitor (`DesktopSystem.qml`)**: CPU, RAM, Disk, Temperature bars + network throughput (`↓ / ↑`) and uptime via `/proc`, `df`, and `sensors` (2s refresh).
  - **GitHub Activity (`GithubActivity.qml`)**: 16-week contribution heatmap, yearly total, longest streak, repos/stars/followers, and recent commits via `gh api graphql` with full offline cache (`~/.cache/caelestia/github_activity.json`).

---

## Prerequisites

- Working **[Caelestia Shell](https://github.com/caelestia-dots/shell)** install at `~/.config/quickshell/caelestia`
- `quickshell`, `python3`, `curl`
- **Recommended:**
  - `ttf-rubik` (or Rubik font installed)
  - `lm_sensors` (`sensors` command for CPU temperature)
  - `gh` ([GitHub CLI](https://cli.github.com/)) authenticated via `gh auth login` (for the GitHub widget)
  - `playerctl` / MPRIS-compatible music player (Feishin, Spotify, mpv-mpris, etc.)

---

## Installation

```bash
git clone https://github.com/atheon006/caelestia-desktop-hud.git
cd caelestia-desktop-hud
./install.sh
```

### Installer Options

```bash
# Use the lighter/faster u2net model instead of birefnet-general (~170 MB vs ~928 MB)
./install.sh --model u2net

# Install widgets only (skip Python rembg venv, AI model download, and depth service)
./install.sh --no-depth
```

`install.sh` automatically backs up your existing `~/.config/quickshell/caelestia/modules/background/` and `shell.json` before copying anything, so you can revert anytime with:

```bash
./uninstall.sh
```

---

## Configuration & Customization

### Depth Clock (`~/.config/caelestia/shell.json`)

```json
{
  "background": {
    "wallpaperEnabled": true,
    "depthClock": {
      "enabled": true,
      "depthEffect": true,
      "mode": "auto",
      "style": "ios",
      "size": "mini",
      "model": "birefnet-general"
    }
  }
}
```

- `style`: `"ios"`, `"cyberpunk"`, `"minimal"`, `"kanji"`, `"neon"`
- `size`: `"mini"`, `"compact"`, `"standard"`, `"large"`, `"huge"`
- `mode`: `"auto"`, `"random"`, `"fixed"`
- `model`: `"birefnet-general"`, `"u2net"`, `"isnet-anime"`, `"isnet-general-use"`, `"bria-rmbg"`, `"silueta"`

### Todo & Agenda Files

- **`~/.config/desktop-todo.txt`** (one task per line; prefix `x ` to mark done):
  ```text
  x Done task example
  Pending task example
  ```
- **`~/.config/desktop-agenda.txt`** (`HH:MM|Title|Day`):
  ```text
  09:30|Morning Coffee & Focus|Today
  14:00|Code Review|Today
  19:00|Evening Walk|Tomorrow
  ```

### GitHub Activity Widget

No configuration needed — the widget automatically fetches **your own** GitHub activity based on whoever is authenticated with the GitHub CLI on your machine. Just run once:

```bash
gh auth login
```

> [!NOTE]
> If `gh` is not installed or not authenticated, the widget silently falls back to the last cached data (`~/.cache/caelestia/github_activity.json`). No crash, just stale data.

### Dancing Mascots & Language

- Mascot GIFs/WebPs live in `~/.config/quickshell/caelestia/assets/` (`shigurepls.webp`, `konatapls.gif`) and are listed in `danceMascot.mascots` inside `modules/background/Background.qml`. Drop more 7TV transparent `.webp`/`.gif` files there and add them to the array!
- Widget headers and weather strings currently default to French (`MÉTÉO`, `À FAIRE`, `EN LECTURE`, `lang=fr` in `DesktopWeather.qml`). You can easily edit the `title:` strings in `Desktop*.qml` and switch `lang=fr` to `lang=en` in `DesktopWeather.qml` if preferred.
- Widget positions in `Background.qml` are tuned for **1920×1080**; adjust `x` / `y` / `rightMargin` if you run a different resolution.

---

## Tested on

| Component | Version |
|-----------|---------|
| **Distro** | CachyOS (Arch-based) |
| **Compositor** | Hyprland |
| **Shell** | Caelestia Shell (Quickshell 0.2.x) |
| **Display** | 1920×1080 |
| **Qt** | 6.11.x |

> [!NOTE]
> Positions are tuned for **1920×1080**. If you run a different resolution, adjust `x` / `y` / `rightMargin` values in `modules/background/Background.qml`.

---

## Credits

- Built on top of **[Caelestia Shell](https://github.com/caelestia-dots/shell)**
- Depth cutout powered by **[rembg](https://github.com/danielgatis/rembg)**
- Dancing mascots from **[7TV](https://7tv.app/emotes)**:
  - [ShigurePls](https://7tv.app/emotes/01HBCFJVK0000ECTPKPBM88H60)
  - [konataPls](https://7tv.app/emotes/01FKX0KY6G0004X8QJ9S80KCRD)
