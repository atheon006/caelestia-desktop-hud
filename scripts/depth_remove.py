#!/usr/bin/env python3
"""Generate a cutout and its placement analysis in a serialized worker process."""
import fcntl
import os
import signal
import subprocess
import sys

from PIL import Image

MAX_IMAGE_SIDE = 2048
LOCK_PATH = "/tmp/caelestia-rembg.lock"
WORKER_SHUTDOWN_TIMEOUT = 5


def terminate_worker(worker: subprocess.Popen) -> None:
    try:
        os.killpg(worker.pid, signal.SIGTERM)
    except ProcessLookupError:
        worker.wait()
        return

    try:
        worker.wait(timeout=WORKER_SHUTDOWN_TIMEOUT)
    except subprocess.TimeoutExpired:
        pass

    try:
        os.killpg(worker.pid, signal.SIGKILL)
    except ProcessLookupError:
        pass

    if worker.poll() is None:
        worker.wait()


def run_worker(command: list[str], timeout: int) -> None:
    worker = subprocess.Popen(command, start_new_session=True)

    def handle_termination(signum, _frame):
        terminate_worker(worker)
        raise SystemExit(128 + signum)

    previous_handler = signal.signal(signal.SIGTERM, handle_termination)
    try:
        try:
            return_code = worker.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            terminate_worker(worker)
            raise
        if return_code:
            raise subprocess.CalledProcessError(return_code, command)
    finally:
        signal.signal(signal.SIGTERM, previous_handler)


def process_image(model: str, input_path: str, output_path: str) -> None:
    os.environ.setdefault("REMBG_HOME", os.path.expanduser("~/.local/share/rembg"))
    import onnxruntime as ort
    from rembg import new_session, remove

    os.nice(10)
    options = ort.SessionOptions()
    options.intra_op_num_threads = 2
    options.inter_op_num_threads = 1
    options.enable_cpu_mem_arena = False
    options.enable_mem_pattern = False

    session = new_session(model, sess_options=options)
    temporary_path = output_path + ".tmp.png"
    try:
        with Image.open(input_path) as image:
            image.seek(0)
            image.thumbnail(
                (MAX_IMAGE_SIDE, MAX_IMAGE_SIDE),
                Image.Resampling.LANCZOS,
            )
            cutout = remove(image, session=session)
            cutout.save(temporary_path, format="PNG")
        os.replace(temporary_path, output_path)
    finally:
        if os.path.exists(temporary_path):
            os.remove(temporary_path)


def process_wallpaper(model: str, input_path: str, output_path: str, analysis_path: str) -> None:
    if not os.path.isfile(output_path):
        run_worker(
            [sys.executable, os.path.abspath(__file__), "--worker", model, input_path, output_path],
            timeout=300,
        )

    if not os.path.isfile(analysis_path):
        analysis_script = os.path.join(os.path.dirname(os.path.abspath(__file__)), "depth_analyse.py")
        subprocess.run(
            [sys.executable, analysis_script, output_path, analysis_path],
            timeout=30,
            check=True,
        )


def main() -> None:
    if len(sys.argv) > 1 and sys.argv[1] == "--worker":
        if len(sys.argv) != 5:
            print("Usage: depth_remove.py --worker <model> <input_image> <output_png>", file=sys.stderr)
            sys.exit(1)
        process_image(sys.argv[2], sys.argv[3], sys.argv[4])
        return

    lock_requested = "--lock" in sys.argv
    args = [arg for arg in sys.argv[1:] if arg != "--lock"]
    if len(args) != 4:
        print(
            "Usage: depth_remove.py [--lock] <model> <input_image> <output_png> <analysis_json>",
            file=sys.stderr,
        )
        sys.exit(1)

    model, input_path, output_path, analysis_path = args
    if lock_requested:
        with open(LOCK_PATH, "w") as lock_file:
            fcntl.flock(lock_file, fcntl.LOCK_EX)
            process_wallpaper(model, input_path, output_path, analysis_path)
    else:
        process_wallpaper(model, input_path, output_path, analysis_path)


if __name__ == "__main__":
    main()
