"""Import a title WAV and update the score of the two-chapter Demo film.

Run from the project with python3 tools/import_opening.py /path/to/opening.wav.
Add --demo to export and verify both desktop packages. The WAV is read-only.
"""
import argparse
import json
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[1]
BGM = ROOT / "game/assets/audio/bgm"
FILM = ROOT / "media/prologue.mp4"
CHAPTERS = [("序章", 0, 24), ("归航", 24, 30)]
FILM_SECONDS = CHAPTERS[-1][2]
FPS = 24


def probe(path: Path) -> dict:
    return json.loads(subprocess.check_output([
        "ffprobe", "-v", "error", "-show_entries",
        "stream=codec_type,codec_name,duration,nb_frames:chapter=start_time,end_time:chapter_tags=title",
        "-of", "json", str(path)
    ]))


def ffmpeg(*args: object) -> None:
    subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-xerror",
                    *map(str, args)], check=True)


def audio_duration(info: dict) -> float:
    return float(next(s for s in info["streams"] if s["codec_type"] == "audio")["duration"])


def prepare(source: Path, score: Path, film: Path) -> None:
    duration = audio_duration(probe(source))
    if duration < FILM_SECONDS:
        raise ValueError(f"Title audio must cover at least the first {FILM_SECONDS} seconds.")
    original = probe(FILM)
    chapters = [(c.get("tags", {}).get("title"), float(c["start_time"]), float(c["end_time"]))
                for c in original.get("chapters", [])]
    video = next(s for s in original["streams"] if s["codec_type"] == "video")
    if (chapters != CHAPTERS or int(video["nb_frames"]) != FILM_SECONDS * FPS or
            abs(float(video["duration"]) - FILM_SECONDS) > 0.05 or
            abs(audio_duration(original) - FILM_SECONDS) > 0.05):
        raise ValueError("Expected the 30 second edit of prologue.mp4 with 序章 and 归航.")
    # Match the island masters with constant gain. Preserve the original
    # dynamics, leaving headroom for the transition to the next theme.
    report = subprocess.run(["ffmpeg", "-nostdin", "-nostats", "-i", str(source),
                             "-af", "loudnorm=print_format=json", "-f", "null", "-"],
                            check=True, capture_output=True, text=True).stderr
    measured = json.loads(report[report.rindex("{"):report.rindex("}") + 1])
    loudness, peak = float(measured["input_i"]), float(measured["input_tp"])
    if loudness < -60.0:
        raise ValueError("Missing or silent source audio.")
    gain = min(-21.0 - loudness, -2.0 - peak)
    filters = (f"volume={gain:.3f}dB,afade=t=in:d=0.045,"
               f"afade=t=out:st={duration - 0.6:.4f}:d=0.6")
    ffmpeg("-i", source, "-vn", "-af", filters, "-ar", 48000, "-ac", 2,
           "-c:a", "libmp3lame", "-q:a", 2, score)
    if abs(audio_duration(probe(score)) - duration) > 0.1:
        raise ValueError("Opening length changed during encoding.")
    # Keep the title theme continuous from the last night shot to dawn.
    mix = (f"atrim=duration={FILM_SECONDS},asetpts=PTS-STARTPTS,afade=t=in:d=1,"
           f"afade=t=out:st={FILM_SECONDS - 3}:d=3")
    ffmpeg("-i", FILM, "-i", score, "-map", "0:v:0", "-map", "1:a:0", "-af", mix,
           "-map_metadata", 0, "-map_chapters", 0, "-c:v", "copy", "-c:a", "aac",
           "-b:a", "160k", "-movflags", "+faststart", film)
    result = probe(film)
    if (result["chapters"] != original["chapters"] or
            abs(audio_duration(result) - FILM_SECONDS) > 0.05 or
            next(s for s in result["streams"] if s["codec_type"] == "video") != video):
        raise ValueError("Video timing, frame count or chapter markers changed.")
    ffmpeg("-i", film, "-f", "null", "-")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("wav", type=Path)
    parser.add_argument("--demo", action="store_true")
    args = parser.parse_args()
    if not args.wav.is_file() or args.wav.suffix.lower() != ".wav":
        parser.error("Specify the local opening WAV file.")
    with TemporaryDirectory(dir=FILM.parent) as tmp:
        score = Path(tmp) / "moonport.mp3"
        film = Path(tmp) / "prologue.mp4"
        prepare(args.wav.resolve(), score, film)
        score.replace(BGM / score.name)
        film.replace(FILM)
    if args.demo:
        for platform in ("macos", "windows"):
            subprocess.run([sys.executable, str(ROOT / f"tools/export_{platform}.py"), "--demo"],
                           cwd=ROOT.parent, check=True)


if __name__ == "__main__":
    main()
