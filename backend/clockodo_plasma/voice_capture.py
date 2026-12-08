# SPDX-License-Identifier: MPL-2.0
"""Record one temporary microphone clip and transcribe it with local Whisper."""

import fcntl
import json
import os
import selectors
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import wave
from array import array
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

from .voice_draft import suggest

RATE = 16000
MAX_SECONDS = 60
MAX_TRANSCRIPT = 1000


class Cancelled(Exception):
    pass


def emit(event: str, **fields: object) -> None:
    print(json.dumps({"event": event, **fields}), flush=True)


def stop(process: subprocess.Popen, sig: signal.Signals = signal.SIGTERM) -> None:
    if process.poll() is not None:
        return
    process.send_signal(sig)
    try:
        process.wait(timeout=2)
    except subprocess.TimeoutExpired:
        process.kill()
        process.wait()


def record(recorder: str, wav: Path) -> bool:
    command = [
        recorder,
        "--rate",
        str(RATE),
        "--channels",
        "1",
        "--format",
        "s16",
        "--sample-count",
        str(RATE * MAX_SECONDS),
        str(wav),
    ]
    process = subprocess.Popen(command, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        cutoff = time.monotonic() + MAX_SECONDS
        with selectors.DefaultSelector() as selector:
            selector.register(sys.stdin.fileno(), selectors.EVENT_READ)
            emit("recording")
            while process.poll() is None and (remaining := cutoff - time.monotonic()) > 0:
                if selector.select(min(0.25, remaining)):
                    if os.read(sys.stdin.fileno(), 64).strip() != b"stop":
                        raise Cancelled
                    break
        return process.poll() in (None, 0)
    finally:
        stop(process, signal.SIGINT)


def has_signal(wav: Path) -> bool:
    with wave.open(str(wav)) as audio:
        if (audio.getnchannels(), audio.getsampwidth(), audio.getframerate()) != (1, 2, RATE):
            return False
        frames = audio.getnframes()
        if not RATE // 4 <= frames <= (MAX_SECONDS + 1) * RATE:
            return False
        samples = array("h", audio.readframes(frames))
        if sys.byteorder == "big":
            samples.byteswap()
        return min(samples, default=0) < -180 or max(samples, default=0) > 180


def transcribe(voxtype: str, model: Path, wav: Path, language: str) -> str:
    config = wav.parent / "voxtype.toml"
    config.write_text(
        'engine = "whisper"\n[whisper]\nmode = "local"\n'
        f"model = {json.dumps(str(model), ensure_ascii=False)}\n"
        f"language = {json.dumps(language)}\n",
        encoding="utf-8",
    )
    # Use this process's configuration, independent of the desktop dictation settings.
    environment = {
        name: value for name, value in os.environ.items() if not name.startswith("VOXTYPE_")
    }
    command = [voxtype, "-q", "-c", str(config), "--whisper-mode", "local", "transcribe", str(wav)]
    with tempfile.TemporaryFile() as output:
        process = subprocess.Popen(
            command,
            stdout=output,
            stderr=subprocess.DEVNULL,
            env=environment,
            stdin=subprocess.DEVNULL,
        )
        try:
            if process.wait(timeout=150) != 0:
                raise OSError("Voxtype failed")
        finally:
            stop(process)
        output.seek(0)
        text = output.read(MAX_TRANSCRIPT * 4).decode("utf-8", errors="ignore")
        if text.startswith("Loading audio file: "):
            _, _, text = text.partition("\n\n")
        cleaned = " ".join(
            line for line in text.splitlines() if not line.strip().startswith(("[", "("))
        )
        return cleaned.strip()[:MAX_TRANSCRIPT]


def run(zone_name: str, language: str) -> None:
    recorder = shutil.which("pw-record")
    voxtype = shutil.which("voxtype")
    data = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
    models = data / "voxtype/models"
    model = next(
        (p for p in (models / "ggml-small.bin", models / "ggml-base.bin") if p.is_file()), None
    )
    runtime = os.environ.get("XDG_RUNTIME_DIR")
    if not recorder or not voxtype or model is None or not runtime:
        emit("voiceSetup")
        return
    try:
        zone = ZoneInfo(zone_name)
    except (ZoneInfoNotFoundError, ValueError):
        zone = None
    lock_path = Path(runtime) / "clockodo-recording.lock"
    with lock_path.open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            emit("voiceBusy")
            return
        with tempfile.TemporaryDirectory(prefix="clockodo-voice-", dir=runtime) as directory:
            wav = Path(directory) / "microphone.wav"
            if not record(recorder, wav):
                emit("voiceCaptureFailed")
                return
            if not has_signal(wav):
                emit("voiceSilence")
                return
            emit("transcribing")
            transcript = transcribe(voxtype, model, wav, language)
            if transcript:
                emit("draft", draft=suggest(transcript, datetime.now(zone).date()))
            else:
                emit("voiceSilence")


def main() -> None:
    def cancel(*_: object) -> None:
        raise Cancelled

    signal.signal(signal.SIGTERM, cancel)
    signal.signal(signal.SIGINT, cancel)
    try:
        run(sys.argv[1] if len(sys.argv) > 1 else "", sys.argv[2] if len(sys.argv) > 2 else "de")
    except Cancelled:
        pass
    except (OSError, EOFError, wave.Error, subprocess.TimeoutExpired):
        emit("voiceFailed")


if __name__ == "__main__":
    main()
