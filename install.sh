#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
QS_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/caelestia"
CAELESTIA_CFG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/caelestia"
VENV_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/caelestia-rembg"
REMBG_HOME="${XDG_DATA_HOME:-$HOME/.local/share}/rembg"
SYSTEMD_USER_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
BACKUP_RECORD="${XDG_STATE_HOME:-$HOME/.local/state}/caelestia-desktop-hud-backup"
# Written when the installer had to copy a system-wide (e.g. pacman) config into
# $QS_DIR, so uninstall.sh knows it may offer to remove that copy again.
SEEDED_MARKER="$QS_DIR/.seeded-from-system"
BACKUP_NAME_RE='^\.backup-desktop-hud-[0-9]{8}-[0-9]{6}$'

INSTALL_DEPTH=1
AI_MODEL="birefnet-general"
AUTO_YES=0   # accepted for compatibility; the installer never prompts

# Temp dir used while copying a system-wide config; removed on any exit.
SEED_TMP=""
cleanup() {
    if [[ -n "$SEED_TMP" && -e "$SEED_TMP" ]]; then
        chmod -R u+w -- "$SEED_TMP" 2>/dev/null || true
        rm -rf -- "$SEED_TMP"
    fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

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

# Merge the depthClock settings into a shell.json.
#   merge_json <file> <model> <depth 0|1> [write|check]
# "check" validates the file (and the parts we are about to touch) without
# writing anything. "write" edits atomically and keeps the file's mode. Symlinks
# (e.g. dotfile managers) are followed, so the link itself is preserved.
merge_json() {
    local target="$1" model="$2" depth_enabled="$3" mode="${4:-write}"
    if [[ "$mode" == write ]]; then
        mkdir -p "$(dirname "$(realpath -m -- "$target")")"
    fi
    python3 - "$target" "$model" "$depth_enabled" "$mode" <<'PY'
import json, os, stat, sys

path = os.path.realpath(sys.argv[1])
model, depth_flag, mode = sys.argv[2], (sys.argv[3] == "1"), sys.argv[4]

def fail(msg):
    sys.exit(f"{path}: {msg}")

data = {}
if os.path.isfile(path):
    try:
        with open(path, "r") as f:
            raw = f.read()
    except OSError as e:
        fail(f"cannot read file: {e}")
    if raw.strip():
        try:
            data = json.loads(raw)
        except ValueError as e:
            fail(f"not valid JSON ({e})")
if not isinstance(data, dict):
    fail("top-level value is not a JSON object")

def sub(parent, key):
    value = parent.setdefault(key, {})
    if not isinstance(value, dict):
        fail(f"'{key}' is not a JSON object")
    return value

bg = sub(data, "background")
bg.setdefault("wallpaperEnabled", True)
sub(bg, "desktopClock")["enabled"] = False
dc = sub(bg, "depthClock")
dc.setdefault("enabled", True)
dc["depthEffect"] = depth_flag
dc.setdefault("mode", "auto")
dc.setdefault("style", "ios")
dc.setdefault("size", "mini")
dc["model"] = model

if mode == "check":
    sys.exit(0)

tmp = f"{path}.tmp.{os.getpid()}"
try:
    with open(tmp, "w") as f:
        json.dump(data, f, indent=4)
        f.write("\n")
    if os.path.exists(path):
        os.chmod(tmp, stat.S_IMODE(os.stat(path).st_mode))
    os.replace(tmp, path)
except BaseException:
    if os.path.exists(tmp):
        os.remove(tmp)
    raise
PY
}

# Refuse to continue if an existing shell.json cannot be merged safely.
preflight_json() {
    local f="$1"
    [[ -e "$f" ]] || return 0
    if ! merge_json "$f" "$AI_MODEL" "$INSTALL_DEPTH" check; then
        err "Refusing to modify $f (see the message above)."
        err "Fix or move that file, then re-run the installer. Nothing has been changed."
        return 1
    fi
}

# Look for a system-wide Caelestia Quickshell config (e.g. the pacman package
# installs to /etc/xdg/quickshell/caelestia). Prints the path, or returns 1.
find_system_qs_dir() {
    local -a dirs
    local d
    IFS=: read -ra dirs <<< "${XDG_CONFIG_DIRS:-/etc/xdg}"
    for d in "${dirs[@]}"; do
        [[ -n "$d" && -d "$d/quickshell/caelestia" ]] || continue
        printf '%s\n' "$d/quickshell/caelestia"
        return 0
    done
    return 1
}

# Copy a (possibly root-owned) config into the user's config dir as a real,
# writable directory. Quickshell prefers $XDG_CONFIG_HOME over XDG_CONFIG_DIRS,
# so this copy takes precedence over the packaged one.
#
# The copy is built in a temp dir (with the marker already inside) and moved
# into place in one step, so an interrupted copy can never leave a half-seeded
# $QS_DIR behind that later runs would mistake for a real user config.
seed_user_config() {
    local src="$1" parent
    preflight_json "$src/shell.json" || exit 1
    parent="$(dirname "$QS_DIR")"
    mkdir -p "$parent"
    SEED_TMP="$parent/.caelestia-seed.$$"
    rm -rf -- "$SEED_TMP"
    mkdir -- "$SEED_TMP"
    cp -rL -- "$src/." "$SEED_TMP/"
    chmod -R u+rwX -- "$SEED_TMP"
    printf '%s\n' "$src" > "$SEED_TMP/.seeded-from-system"
    if [[ -L "$QS_DIR" ]]; then
        rm -f -- "$QS_DIR"
    fi
    mv -T -- "$SEED_TMP" "$QS_DIR"
    SEED_TMP=""
    ok "Copied $src -> $QS_DIR"
}

# Print the existing backup dir if a previous install left a valid one. On a
# re-install the files in $QS_DIR are already the HUD's, so backing them up
# again would overwrite the pristine backup and break uninstall.
find_reusable_backup() {
    local prev="" real_qs real_parent
    [[ -f "$BACKUP_RECORD" ]] || return 1
    IFS= read -r prev < "$BACKUP_RECORD" || true
    [[ -n "$prev" && "$(basename -- "$prev")" =~ $BACKUP_NAME_RE ]] || return 1
    [[ -d "$prev" && ! -L "$prev" ]] || return 1
    real_qs="$(realpath -e -- "$QS_DIR" 2>/dev/null)" || return 1
    real_parent="$(realpath -e -- "$(dirname -- "$prev")" 2>/dev/null)" || return 1
    [[ "$real_parent" == "$real_qs" ]] || return 1
    printf '%s\n' "$prev"
}

# Keep a copy of a JSON config (contents, following symlinks), or remember that
# it did not exist so uninstall can remove what we add.
backup_json() {
    local src="$1" name="$2"
    if [[ -e "$src" ]]; then
        cp -L --preserve=mode,timestamps -- "$src" "$BACKUP_DIR/$name"
    else
        : > "$BACKUP_DIR/$name.absent"
    fi
}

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

preflight_json "$CAELESTIA_CFG_DIR/shell.json" || exit 1

# A symlink into a root-owned location (e.g. ~/.config/quickshell/caelestia ->
# /etc/xdg/quickshell/caelestia) passes the checks below, but every write after
# that would hit a read-only directory. Replace it with a real copy.
if [[ -L "$QS_DIR" ]]; then
    link_target="$(readlink -f -- "$QS_DIR" || true)"
    if [[ -n "$link_target" && -d "$link_target" && ! -w "$link_target" ]]; then
        warn "$QS_DIR is a symlink to read-only $link_target"
        warn "Replacing the symlink with a writable copy."
        seed_user_config "$link_target"
    fi
fi

if [[ ! -d "$QS_DIR" ]]; then
    if sys_dir="$(find_system_qs_dir)"; then
        warn "No user-level config at $QS_DIR; found system-wide Caelestia at $sys_dir"
        warn "Copying it so it can be modified without root."
        warn "The copy takes precedence over the package, so caelestia-shell updates won't apply until it is removed (./uninstall.sh offers to do this)."
        seed_user_config "$sys_dir"
    else
        err "Caelestia Quickshell config not found at: $QS_DIR"
        err "(also searched XDG_CONFIG_DIRS: ${XDG_CONFIG_DIRS:-/etc/xdg})"
        echo "Please install Caelestia shell first: https://github.com/caelestia-dots/shell"
        exit 1
    fi
fi

if [[ ! -w "$QS_DIR" ]]; then
    err "$QS_DIR is not writable by the current user."
    exit 1
fi

preflight_json "$QS_DIR/shell.json" || exit 1

mkdir -p "$(dirname "$BACKUP_RECORD")"

if BACKUP_DIR="$(find_reusable_backup)"; then
    info "Keeping the existing backup of your original files: $BACKUP_DIR"
    # A backup made by an older installer has no manifest and no ".absent"
    # markers; a missing saved shell.json there means it did not exist.
    if [[ ! -f "$BACKUP_DIR/manifest.txt" ]]; then
        for name in caelestia-shell.json qs-shell.json; do
            if [[ ! -f "$BACKUP_DIR/$name" ]]; then : > "$BACKUP_DIR/$name.absent"; fi
        done
    fi
else
    TS="$(date +%Y%m%d-%H%M%S)"
    BACKUP_DIR="$QS_DIR/.backup-desktop-hud-$TS"
    info "Backing up existing files to $BACKUP_DIR..."
    mkdir -p "$BACKUP_DIR/modules/background" "$BACKUP_DIR/scripts"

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
    backup_json "$CAELESTIA_CFG_DIR/shell.json" caelestia-shell.json
    backup_json "$QS_DIR/shell.json" qs-shell.json
fi

# List everything this version installs, so uninstall removes exactly that 
# (and keeps working if the repo gains or drops files between versions).
MANIFEST="$BACKUP_DIR/manifest.txt"
{
    if [[ -f "$MANIFEST" ]]; then cat "$MANIFEST"; fi
    for f in "$REPO_DIR"/modules/background/*.qml; do printf 'modules/background/%s\n' "$(basename "$f")"; done
    for f in "$REPO_DIR"/scripts/*.py; do printf 'scripts/%s\n' "$(basename "$f")"; done
    printf 'assets/shigurepls.webp\nassets/konatapls.gif\n'
} | sort -u > "$MANIFEST.new"
mv -f -- "$MANIFEST.new" "$MANIFEST"

echo "$BACKUP_DIR" > "$BACKUP_RECORD"
ok "Backup saved"

info "Installing QML modules, Python scripts, and mascot assets..."
mkdir -p "$QS_DIR/modules/background" "$QS_DIR/scripts" "$QS_DIR/assets"
cp -f "$REPO_DIR"/modules/background/*.qml "$QS_DIR/modules/background/"
cp -f "$REPO_DIR"/scripts/*.py "$QS_DIR/scripts/"
chmod +x "$QS_DIR"/scripts/*.py
cp -f "$REPO_DIR"/assets/shigurepls.webp "$REPO_DIR"/assets/konatapls.gif "$QS_DIR/assets/"
ok "Overlay files installed into $QS_DIR"

mkdir -p "${XDG_CONFIG_HOME:-$HOME/.config}"
if [[ ! -f "${XDG_CONFIG_HOME:-$HOME/.config}/desktop-todo.txt" ]]; then
    cp "$REPO_DIR/examples/desktop-todo.txt" "${XDG_CONFIG_HOME:-$HOME/.config}/desktop-todo.txt"
    ok "Created sample ~/.config/desktop-todo.txt"
fi
if [[ ! -f "${XDG_CONFIG_HOME:-$HOME/.config}/desktop-agenda.txt" ]]; then
    cp "$REPO_DIR/examples/desktop-agenda.txt" "${XDG_CONFIG_HOME:-$HOME/.config}/desktop-agenda.txt"
    ok "Created sample ~/.config/desktop-agenda.txt"
fi

info "Updating Caelestia shell configuration..."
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
    REMBG_HOME="$REMBG_HOME" "$VENV_DIR/bin/python3" -c "import sys; from rembg import new_session; new_session(sys.argv[1])" "$AI_MODEL"
    ok "Model '$AI_MODEL' ready in $REMBG_HOME"

    info "Installing systemd user service for on-demand wallpaper cutout generation..."
    mkdir -p "$SYSTEMD_USER_DIR"
    cp -f "$REPO_DIR/systemd/caelestia-depth-preload.service" "$SYSTEMD_USER_DIR/caelestia-depth-preload.service"
    if command -v systemctl >/dev/null 2>&1; then
        if systemctl --user daemon-reload && systemctl --user enable --now caelestia-depth-preload.service; then
            ok "Service caelestia-depth-preload.service enabled & started"
        else
            warn "Could not enable the systemd user service (no user session running?)."
            warn "Enable it later with: systemctl --user enable --now caelestia-depth-preload.service"
        fi
    else
        warn "systemctl not found — start $QS_DIR/scripts/depth_preload.py manually."
    fi
else
    warn "Skipping depth cutout venv & service (--no-depth)."
fi

mkdir -p "${XDG_CACHE_HOME:-$HOME/.cache}/caelestia"
if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
    info "Fetching initial GitHub activity cache..."
    python3 "$QS_DIR/scripts/github_activity.py" || warn "GitHub cache fetch failed (will retry on schedule)"
fi

if [[ -z "${WAYLAND_DISPLAY:-}" ]]; then
    warn "No WAYLAND_DISPLAY detected in this shell — restart Caelestia manually with: caelestia shell -d"
elif ! command -v caelestia >/dev/null 2>&1; then
    warn "'caelestia' command not found — restart the shell manually once it is available."
else
    info "Restarting Caelestia shell..."
    qs -c caelestia kill >/dev/null 2>&1 || true
    sleep 0.5
    setsid caelestia shell -d >/dev/null 2>&1 < /dev/null &
    ok "Caelestia restarted"
fi

echo
ok "Installation complete!"
echo "   • Todo list : ~/.config/desktop-todo.txt"
echo "   • Agenda    : ~/.config/desktop-agenda.txt"
echo "   • Clock cfg : ~/.config/caelestia/shell.json (style, size, model)"
echo "   • Restore   : ./uninstall.sh"
