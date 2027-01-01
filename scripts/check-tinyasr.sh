#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

blood_bin="${BLOOD_BIN:-$(command -v blood || true)}"
if [[ -z "$blood_bin" ]]; then
    blood_bin="$HOME/.blood/bin/blood"
fi
if [[ ! -x "$blood_bin" ]]; then
    echo "Install Blood 0.0.26, or set BLOOD_BIN to its executable." >&2
    exit 1
fi
blood_bin="$(cd "$(dirname "$blood_bin")" && pwd)/$(basename "$blood_bin")"
for asset in lib/libtinyasr.a models/en-ru-uk.tzf models/silero_vad.onnx; do
    if [[ ! -s ".localflow/$asset" ]]; then
        echo "Missing .localflow/$asset. Run bash scripts/setup-tinyasr.sh." >&2
        exit 1
    fi
done

export BLOOD_OFFLINE=1
"$blood_bin" --db "$PWD/.localflow/blood-db" build -o .localflow/tinyasr-smoke

scratch="$(mktemp -d "$PWD/.localflow/fixture.XXXXXX")"
trap 'rm -rf -- "$scratch"' EXIT

# The smoke package has its own loader. Build the app's loader in a separate fixture package.
loader_check="$scratch/loader-check"
mkdir -p "$loader_check/src" "$loader_check/.localflow/lib"
cp tests/transcription-loader/package.blood "$loader_check/"
cp tests/transcription-loader/main.blood src/transcription.blood "$loader_check/src/"
cp .localflow/lib/libtinyasr.a "$loader_check/.localflow/lib/"
(
    cd "$loader_check"
    "$blood_bin" --db "$PWD/blood-db" build -o verify-loader
)
/usr/bin/sandbox-exec -p '(version 1) (allow default) (deny network*)' "$loader_check/verify-loader"

say -v Samantha -r 145 -o "$scratch/english.aiff" "The quick brown fox jumps over the lazy dog."
afconvert -f WAVE -d LEI16@16000 -c 1 "$scratch/english.aiff" "$scratch/english.wav"

python3 - "$scratch" <<'PY'
import pathlib
import re
import subprocess
import sys
import wave

scratch = pathlib.Path(sys.argv[1])
speech = scratch / "english.pcm"
silence = scratch / "silence.pcm"
with wave.open(str(scratch / "english.wav"), "rb") as fixture:
    if (fixture.getnchannels(), fixture.getsampwidth(), fixture.getframerate()) != (1, 2, 16000):
        sys.exit("Expected mono 16 kHz s16le PCM.")
    if fixture.getnframes() == 0:
        sys.exit("The Samantha voice did not generate audio.")
    speech.write_bytes(fixture.readframes(fixture.getnframes()))
silence.write_bytes(bytes(16000 * 2))

# Deny network access for the complete fixture executable, including the linked library.
binary = pathlib.Path(".localflow/tinyasr-smoke").resolve()
offline = ["/usr/bin/sandbox-exec", "-p", "(version 1) (allow default) (deny network*)", str(binary)]
result = subprocess.run([*offline, str(speech), str(silence), str(speech)],
                        capture_output=True, text=True)
if result.returncode != 0:
    sys.exit(f"TinyASR fixture exited {result.returncode}: {result.stderr.strip()}")
lines = result.stdout.splitlines()
expected = "the quick brown fox jumps over the lazy dog".split()
if (len(lines) != 3 or lines[1] or
        any(re.findall(r"[a-z]+", lines[index].lower()) != expected for index in (0, 2))):
    sys.exit(f"Unexpected TinyASR results: {lines!r}")
print(f"PASS with network denied: {lines[0]} | silence | {lines[2]}")

missing_assets = subprocess.run([*offline, str(speech)], cwd=scratch,
                                capture_output=True, text=True)
if missing_assets.returncode != 1 or not missing_assets.stderr.strip() or missing_assets.stdout:
    sys.exit(f"Unexpected missing-model response: {missing_assets!r}")
print("PASS: missing model produces a diagnostic and exit status 1")
PY
