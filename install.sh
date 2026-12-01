#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
QS_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/caelestia"
CAELESTIA_CFG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/caelestia"
VENV_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/caelestia-rembg"
REMBG_HOME="${XDG_DATA_HOME:-$HOME/.local/share}/rembg"
SYSTEMD_USER_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
BACKUP_RECORD="${XDG_STATE_HOME:-$HOME/.local/state}/caelestia-desktop-hud-backup"
RESOURCE_SAVER_STATE="$HOME/.local/state/caelestia/resource-saving"

INSTALL_DEPTH=1
AI_MODEL="birefnet-general"
AUTO_YES=0

usage() {
    cat <<'EOF'
Usage: ./install.sh [OPTIONS]

Install Caelestia Desktop HUD (depth-effect clock + Material You desktop widgets).

Options:
  --no-depth         Skip Python rembg venv, AI model download, and depth service
  --model <name>     AI segmentation model to pre-download (default: birefnet-general)
                     Alternatives: u2net (smaller/faster), isnet-anime, silueta
  -y, --yes          Non-interactive mode (assume yes to prompts)
  -h, --help         Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --no-depth) INSTALL_DEPTH=0; shift ;;
        --model) AI_MODEL="${2:?Missing model name}"; shift 2 ;;
        -y|--yes) AUTO_YES=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) echo "Unknown option: $1"; usage; exit 1 ;;
    esac
done

info()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
ok()    { printf '\033[1;32m  ✓\033[0m %s\n' "$*"; }
warn()  { printf '\033[1;33m  !\033[0m %s\n' "$*"; }
err()   { printf '\033[1;31m  ✗\033[0m %s\n' "$*" >&2; }

if [[ ! -d "$QS_DIR" ]]; then
    err "Caelestia Quickshell config not found at: $QS_DIR"
    echo "Please install Caelestia shell first: https://github.com/caelestia-dots/shell"
    exit 1
fi

info "Checking dependencies..."
missing_req=()
for cmd in python3 curl qs; do
    command -v "$cmd" >/dev/null 2>&1 || missing_req+=("$cmd")
done
if (( ${#missing_req[@]} > 0 )); then
    err "Missing required commands: ${missing_req[*]}"
    exit 1
fi

command -v sensors >/dev/null 2>&1 || warn "'sensors' (lm_sensors) not found — CPU temp widget will read sysfs/fallback."
command -v gh >/dev/null 2>&1 || warn "'gh' (GitHub CLI) not found — GitHub widget needs 'gh auth login' to fetch your stats."
if command -v fc-list >/dev/null 2>&1; then
    fc-list : family | grep -qi "Rubik" || warn "Font 'Rubik' not found — install ttf-rubik (or google-fonts) for exact typography."
fi

# Backup existing files before modifying
TS="$(date +%Y%m%d-%H%M%S)"
BACKUP_DIR="$QS_DIR/.backup-desktop-hud-$TS"
info "Backing up existing files to $BACKUP_DIR..."
mkdir -p "$BACKUP_DIR/modules/background" "$BACKUP_DIR/modules/bar/components" "$BACKUP_DIR/scripts" "$BACKUP_DIR/systemd" "$(dirname "$BACKUP_RECORD")"

for f in "$REPO_DIR"/modules/background/*.qml; do
    base="$(basename "$f")"
    if [[ -f "$QS_DIR/modules/background/$base" ]]; then
        cp -a "$QS_DIR/modules/background/$base" "$BACKUP_DIR/modules/background/$base"
    fi
done
for f in "$REPO_DIR"/scripts/*.py; do
    base="$(basename "$f")"
    if [[ -f "$QS_DIR/scripts/$base" ]]; then
        cp -a "$QS_DIR/scripts/$base" "$BACKUP_DIR/scripts/$base"
    fi
done
[[ -f "$QS_DIR/modules/bar/Bar.qml" ]] && cp -a "$QS_DIR/modules/bar/Bar.qml" "$BACKUP_DIR/modules/bar/Bar.qml"
[[ -f "$QS_DIR/modules/bar/components/ResourceSaverButton.qml" ]] && cp -a "$QS_DIR/modules/bar/components/ResourceSaverButton.qml" "$BACKUP_DIR/modules/bar/components/ResourceSaverButton.qml"
[[ -f "$QS_DIR/modules/bar/components/Clock.qml" ]] && cp -a "$QS_DIR/modules/bar/components/Clock.qml" "$BACKUP_DIR/modules/bar/components/Clock.qml"
[[ -f "$SYSTEMD_USER_DIR/caelestia-depth-preload.service" ]] && cp -a "$SYSTEMD_USER_DIR/caelestia-depth-preload.service" "$BACKUP_DIR/systemd/caelestia-depth-preload.service"
[[ -f "$CAELESTIA_CFG_DIR/shell.json" ]] && cp -a "$CAELESTIA_CFG_DIR/shell.json" "$BACKUP_DIR/caelestia-shell.json"
[[ -f "$QS_DIR/shell.json" ]] && cp -a "$QS_DIR/shell.json" "$BACKUP_DIR/qs-shell.json"
echo "$BACKUP_DIR" > "$BACKUP_RECORD"
ok "Backup saved"

info "Installing QML modules, Python scripts, and mascot assets..."
mkdir -p "$QS_DIR/modules/background" "$QS_DIR/modules/bar/components" "$QS_DIR/scripts" "$QS_DIR/assets"
cp -f "$REPO_DIR"/modules/background/*.qml "$QS_DIR/modules/background/"
cp -f "$REPO_DIR/modules/bar/components/ResourceSaverButton.qml" "$QS_DIR/modules/bar/components/"
cp -f "$REPO_DIR"/scripts/*.py "$QS_DIR/scripts/"
chmod +x "$QS_DIR"/scripts/*.py
python3 "$REPO_DIR/tools/patch_resource_toggle.py" "$QS_DIR/modules/bar/Bar.qml" "$QS_DIR/modules/bar/components/Clock.qml"
if [[ ! -f "$RESOURCE_SAVER_STATE" ]]; then
    mkdir -p "$(dirname "$RESOURCE_SAVER_STATE")"
    printf 'false\n' > "$RESOURCE_SAVER_STATE"
fi
cp -f "$REPO_DIR"/assets/shigurepls.webp "$REPO_DIR"/assets/konatapls.gif "$QS_DIR/assets/"
ok "Overlay files installed into $QS_DIR"

# Sample todo & agenda files (only if absent)
mkdir -p "${XDG_CONFIG_HOME:-$HOME/.config}"
if [[ ! -f "${XDG_CONFIG_HOME:-$HOME/.config}/desktop-todo.txt" ]]; then
    cp "$REPO_DIR/examples/desktop-todo.txt" "${XDG_CONFIG_HOME:-$HOME/.config}/desktop-todo.txt"
    ok "Created sample ~/.config/desktop-todo.txt"
fi
if [[ ! -f "${XDG_CONFIG_HOME:-$HOME/.config}/desktop-agenda.txt" ]]; then
    cp "$REPO_DIR/examples/desktop-agenda.txt" "${XDG_CONFIG_HOME:-$HOME/.config}/desktop-agenda.txt"
    ok "Created sample ~/.config/desktop-agenda.txt"
fi

# Merge depthClock config safely into shell.json without clobbering user settings
info "Updating Caelestia shell configuration..."
merge_json() {
    local target="$1"
    local model="$2"
    local depth_enabled="$3"
    mkdir -p "$(dirname "$target")"
    python3 - "$target" "$model" "$depth_enabled" <<'PY'
import json, os, sys

path, model, depth_flag = sys.argv[1], sys.argv[2], (sys.argv[3] == "1")
data = {}
if os.path.isfile(path):
    try:
        with open(path, "r") as f:
            data = json.load(f)
    except Exception:
        data = {}

bg = data.setdefault("background", {})
bg.setdefault("wallpaperEnabled", True)
bg.setdefault("desktopClock", {})["enabled"] = False
dc = bg.setdefault("depthClock", {})
dc.setdefault("enabled", True)
dc["depthEffect"] = depth_flag
dc.setdefault("mode", "auto")
dc.setdefault("style", "ios")
dc.setdefault("size", "mini")
dc["model"] = model

tmp = path + ".tmp"
with open(tmp, "w") as f:
    json.dump(data, f, indent=4)
    f.write("\n")
os.replace(tmp, path)
PY
}

merge_json "$CAELESTIA_CFG_DIR/shell.json" "$AI_MODEL" "$INSTALL_DEPTH"
merge_json "$QS_DIR/shell.json" "$AI_MODEL" "$INSTALL_DEPTH"
ok "Merged depthClock settings into shell.json"

if (( INSTALL_DEPTH == 1 )); then
    info "Setting up isolated Python environment for Depth Clock ($VENV_DIR)..."
    if [[ ! -x "$VENV_DIR/bin/python3" ]]; then
        python3 -m venv "$VENV_DIR"
    fi
    "$VENV_DIR/bin/pip" install --upgrade pip >/dev/null
    "$VENV_DIR/bin/pip" install "rembg[cpu]" onnxruntime pillow numpy scipy
    ok "Python rembg environment ready"

    info "Pre-downloading AI segmentation model '$AI_MODEL' (first time may take a few minutes)..."
    mkdir -p "$REMBG_HOME"
    REMBG_HOME="$REMBG_HOME" "$VENV_DIR/bin/python3" -c "from rembg import new_session; new_session('$AI_MODEL')"
    ok "Model '$AI_MODEL' ready in $REMBG_HOME"

    info "Installing systemd user service for on-demand wallpaper cutout generation..."
    mkdir -p "$SYSTEMD_USER_DIR"
    cp -f "$REPO_DIR/systemd/caelestia-depth-preload.service" "$SYSTEMD_USER_DIR/caelestia-depth-preload.service"
    if command -v systemctl >/dev/null 2>&1; then
        systemctl --user daemon-reload
        if [[ -f "$RESOURCE_SAVER_STATE" ]] && [[ "$(<"$RESOURCE_SAVER_STATE")" == "true" ]]; then
            systemctl --user disable --now caelestia-depth-preload.service
            ok "Service left disabled because resource-saving mode is active"
        else
            systemctl --user enable --now caelestia-depth-preload.service
            ok "Service caelestia-depth-preload.service enabled & started"
        fi
    else
        warn "systemctl not found — start $QS_DIR/scripts/depth_preload.py manually."
    fi
else
    warn "Skipping depth cutout venv & service (--no-depth)."
fi

# Prime caches if tools are available
mkdir -p "${XDG_CACHE_HOME:-$HOME/.cache}/caelestia"
if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
    info "Fetching initial GitHub activity cache..."
    python3 "$QS_DIR/scripts/github_activity.py" || warn "GitHub cache fetch failed (will retry on schedule)"
fi

if [[ -n "${WAYLAND_DISPLAY:-}" ]]; then
    info "Restarting Caelestia shell..."
    qs -c caelestia kill >/dev/null 2>&1 || true
    sleep 0.5
    setsid caelestia shell -d >/dev/null 2>&1 < /dev/null &
    ok "Caelestia restarted"
else
    warn "No WAYLAND_DISPLAY detected in this shell — restart Caelestia manually with: caelestia shell -d"
fi

echo
ok "Installation complete!"
echo "   • Todo list : ~/.config/desktop-todo.txt"
echo "   • Agenda    : ~/.config/desktop-agenda.txt"
echo "   • Clock cfg : ~/.config/caelestia/shell.json (style, size, model)"
echo "   • Restore   : ./uninstall.sh"
