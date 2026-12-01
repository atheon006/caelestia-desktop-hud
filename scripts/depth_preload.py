#!/usr/bin/env python3
"""
depth_preload.py — Démon de pré-génération instantanée des cutouts pour Caelestia Depth Clock.
- Surveille ~/.local/state/caelestia/wallpaper/path.txt pour traiter le wallpaper courant immédiatement.
- Pré-calcule en arrière-plan tous les wallpapers du dossier ~/Images/Wallpapers.
- Détecte dynamiquement le modèle IA configuré dans shell.json (isnet-anime, u2net, etc.).
"""
import os
import sys
import time
import glob
import json
import hashlib
import subprocess

WALLPAPER_PATH_FILE = os.path.expanduser("~/.local/state/caelestia/wallpaper/path.txt")
SHELL_CONFIG_FILE   = os.path.expanduser("~/.config/caelestia/shell.json")
LEGACY_CONFIG_FILE  = os.path.expanduser("~/.config/quickshell/caelestia/shell.json")
WALLPAPERS_DIR      = os.path.expanduser("~/Images/Wallpapers")
CACHE_DIR           = os.path.expanduser("~/.cache/caelestia/cutouts")
REMOVE_SCRIPT       = os.path.join(os.path.dirname(os.path.abspath(__file__)), "depth_remove.py")
EXTENSIONS          = ("*.png", "*.jpg", "*.jpeg", "*.webp", "*.PNG", "*.JPG", "*.gif", "*.GIF")
RESCAN_INTERVAL     = 60

os.environ.setdefault("XDG_DATA_HOME", os.path.expanduser("~/.local/share"))
if not os.environ.get("U2NET_HOME"):
    os.environ.setdefault("REMBG_HOME", os.path.expanduser("~/.local/share/rembg"))

os.makedirs(CACHE_DIR, exist_ok=True)


def get_current_wall() -> str:
    try:
        with open(WALLPAPER_PATH_FILE, "r") as f:
            return f.read().strip()
    except Exception:
        return ""


def get_configured_model() -> str:
    for cfg_path in (SHELL_CONFIG_FILE, LEGACY_CONFIG_FILE):
        try:
            with open(cfg_path, "r") as f:
                cfg = json.load(f)
                model = cfg.get("background", {}).get("depthClock", {}).get("model")
                if model:
                    return model
        except Exception:
            continue
    return "birefnet-general"


def md5_of(path: str, model: str) -> str:
    return hashlib.md5(f"{path}_{model}".encode()).hexdigest()


def is_cached(path: str, model: str) -> bool:
    h = md5_of(path, model)
    return (
        os.path.isfile(os.path.join(CACHE_DIR, f"{h}.png"))
        and os.path.isfile(os.path.join(CACHE_DIR, f"{h}.json"))
    )


def scan_walls() -> list:
    walls = []
    if os.path.isdir(WALLPAPERS_DIR):
        for ext in EXTENSIONS:
            walls.extend(glob.glob(os.path.join(WALLPAPERS_DIR, "**", ext), recursive=True))
            walls.extend(glob.glob(os.path.join(WALLPAPERS_DIR, ext)))
    return sorted(set(walls))


def process_single(wall_path: str, model: str) -> bool:
    if not wall_path or not os.path.isfile(wall_path):
        return False

    h = md5_of(wall_path, model)
    cutout_png  = os.path.join(CACHE_DIR, f"{h}.png")
    cutout_json = os.path.join(CACHE_DIR, f"{h}.json")

    if os.path.isfile(cutout_png) and os.path.isfile(cutout_json):
        return True

    import fcntl
    lock_path = "/tmp/caelestia-rembg.lock"
    with open(lock_path, "w") as lock_f:
        fcntl.flock(lock_f, fcntl.LOCK_EX)
        if os.path.isfile(cutout_png) and os.path.isfile(cutout_json):
            return True

        print(f"[depth-preload] Détourage ({model}): {os.path.basename(wall_path)}", flush=True)

        try:
            subprocess.run(
                [sys.executable, REMOVE_SCRIPT, model, wall_path, cutout_png, cutout_json],
                timeout=300,
                check=True,
            )
            print(f"[depth-preload] Cutout et analyse OK: {os.path.basename(cutout_png)}", flush=True)
        except Exception as e:
            print(f"[depth-preload] Erreur rembg/analyse: {e}", flush=True)
            return False

    return True


def main():
    try:
        os.nice(15)
    except Exception:
        pass

    current_model = get_configured_model()
    print(f"[depth-preload] Service prêt (modèle configuré : {current_model}, mode à la demande)", flush=True)

    last_wall = ""

    while True:
        model = get_configured_model()
        if model != current_model:
            print(f"[depth-preload] Changement de modèle détecté : {current_model} -> {model}", flush=True)
            current_model = model
            last_wall = ""

        current = get_current_wall()
        if current and current != last_wall:
            if not is_cached(current, current_model):
                print(f"[depth-preload] Nouveau wallpaper à traiter: {os.path.basename(current)}", flush=True)
                process_single(current, current_model)
            last_wall = current

        time.sleep(1.5)


if __name__ == "__main__":
    main()
