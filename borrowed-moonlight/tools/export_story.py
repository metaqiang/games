"""Repaint the story film and storyboard from the game's animated illustrations.

Requires Godot 4.8, Node with @napi-rs/canvas, ffmpeg and ffprobe. The existing
30-second film supplies only its authorised audio stream and chapter markers.
"""
import hashlib
import os
from pathlib import Path
import shutil
import subprocess as sp
from tempfile import TemporaryDirectory

from import_opening import CHAPTERS, FILM, FILM_SECONDS, FPS, ROOT, audio_duration, probe

TOOLS = Path(__file__).resolve().with_name("story")
STILLS = ROOT / "docs/screens/prologue.png"


def capture(work: Path) -> None:
    game = work / "game"
    shutil.copytree(ROOT / "game", game, ignore=shutil.ignore_patterns(
        ".godot", "addons", "screenshots", "export_credentials.cfg", ".DS_Store"))
    env = dict(os.environ, HOME=str(work), XDG_CACHE_HOME=str(work / "cache"),
               XDG_CONFIG_HOME=str(work / "config"), XDG_DATA_HOME=str(work / "data"))
    # Replace only the drawing sinks in a disposable copy, never in the game.
    # Keep the timing, page controller and actual measured caption positions.
    ui = game / "scripts/ui"
    ink = (ui / "keeper_story.gd").read_text()
    for original, target in (("draw_rect(", "film_rect("), ("draw_string(", "film_string("),
                             ("draw_set_transform(", "film_set_transform(")):
        ink = ink.replace(original, target)
    before, footer = ink.split("func _footer(", 1)
    button = "\tvar button := skip_rect()"
    if button not in footer:
        raise RuntimeError("Check the footer controls before rendering a new cut.")
    footer = footer.replace(button, "\tfilm_controls = true\n" + button, 1)
    (ui / "film_ink.gd").write_text(before + "func _footer(" + footer + (TOOLS / "ink.inc").read_text())

    def run(*args: str) -> str:
        proc = sp.run(["godot", "--path", game, "--headless", "--audio-driver", "Dummy", *args],
                      cwd=work, env=env, stdout=sp.PIPE, stderr=sp.STDOUT, text=True, timeout=180)
        # Offline macOS runners can lack access to the system certificate store.
        errors = [line for line in proc.stdout.splitlines()
                  if ("ERROR:" in line or "SCRIPT ERROR" in line) and 'Condition "ret != noErr"' not in line]
        if proc.returncode or errors:
            raise RuntimeError(proc.stdout[-4000:])
        return proc.stdout

    run("--import")
    driver = str(TOOLS / "capture.gd")
    run("--check-only", "--script", driver)
    if f"CAPTURED {FPS * FILM_SECONDS}" not in run("--quit-after", "10", "--script", driver):
        raise RuntimeError("Incomplete story capture")


def audio_hash(path: Path) -> bytes:
    return sp.check_output(["ffmpeg", "-v", "error", "-i", path, "-map", "0:a:0",
                            "-c:a", "copy", "-f", "hash", "-hash", "sha256", "-"])


def render(work: Path, result: Path) -> None:
    bundled = Path.home() / ".cache/codex-runtimes/codex-primary-runtime/dependencies/node/bin/node"
    node = os.environ.get("NODE") or (bundled if bundled.is_file() else "node")
    with sp.Popen([node, TOOLS / "paint.cjs", "movie"], cwd=work, stdout=sp.PIPE) as painter:
        sp.run(["ffmpeg", "-v", "error", "-xerror", "-f", "rawvideo", "-pix_fmt", "rgba", "-s:v", "1280x720",
                "-r", str(FPS), "-i", "-", "-i", FILM, "-map", "0:v:0", "-map", "1:a:0", "-map_metadata", "1",
                "-map_chapters", "1", "-c:a", "copy", "-c:v", "libx264", "-threads", "3", "-pix_fmt", "yuv420p",
                "-crf", "14", "-preset", "veryfast", "-movflags", "+faststart", result], stdin=painter.stdout, check=True)
        if painter.wait():
            raise RuntimeError("Story painter failed")
    info = probe(result)
    chapters = [(c["tags"]["title"], float(c["start_time"]), float(c["end_time"])) for c in info["chapters"]]
    video = next(s for s in info["streams"] if s["codec_type"] == "video")
    if (chapters != CHAPTERS or int(video["nb_frames"]) != FILM_SECONDS * FPS
            or float(video["duration"]) != FILM_SECONDS or abs(audio_duration(info) - FILM_SECONDS) > 0.05
            or audio_hash(FILM) != audio_hash(result)):
        raise RuntimeError("Movie timing or score changed")


if __name__ == "__main__":
    if not FILM.is_file():
        raise SystemExit(f"Restore the existing two-chapter soundtrack master at {FILM} first.")
    with TemporaryDirectory(dir=FILM.parent) as temp:
        folder = Path(temp)
        capture(folder)
        render(folder, folder / FILM.name)
        (folder / STILLS.name).replace(STILLS)
        (folder / FILM.name).replace(FILM)
    print(f"Verified {FPS * FILM_SECONDS} frames and original audio. {hashlib.sha256(FILM.read_bytes()).hexdigest()}")
