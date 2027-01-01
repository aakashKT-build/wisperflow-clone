#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ $# != 1 ]]; then
    echo "Usage: bash scripts/check-macos-app.sh /path/to/LocalFlow.app" >&2
    exit 2
fi
app="$1"
codesign --verify --strict "$app"
file "$app/Contents/MacOS/LocalFlow" | grep -q 'arm64'
scratch="$(mktemp -d "${TMPDIR:-/tmp}/localflow-app-fixture.XXXXXX")"
trap 'rm -rf -- "$scratch"' EXIT
say -v Samantha -r 145 -o "$scratch/english.aiff" "The quick brown fox jumps over the lazy dog."
afconvert -f WAVE -d LEI16@16000 -c 1 "$scratch/english.aiff" "$scratch/english.wav"
python3 - "$app/Contents/MacOS/LocalFlow" "$scratch" <<'PY'
import pathlib
import re
import subprocess
import sys
import wave

binary = pathlib.Path(sys.argv[1]).resolve()
scratch = pathlib.Path(sys.argv[2])
speech = scratch / "speech.pcm"
silence = scratch / "silence.pcm"
with wave.open(str(scratch / "english.wav"), "rb") as fixture:
    assert (fixture.getnchannels(), fixture.getsampwidth(), fixture.getframerate()) == (1, 2, 16000)
    assert fixture.getnframes() > 0
    speech.write_bytes(fixture.readframes(fixture.getnframes()))
silence.write_bytes(bytes(32000))
offline = ["/usr/bin/sandbox-exec", "-p", "(version 1) (allow default) (deny network*)", str(binary)]
args = [*offline, "--transcribe-pcm", str(speech), str(silence), str(speech)]
result = subprocess.run(args, cwd=scratch, capture_output=True, text=True)
if result.returncode:
    sys.exit(result.stderr)
lines = result.stdout.splitlines()
expected = "the quick brown fox jumps over the lazy dog".split()
if (len(lines) != 3 or lines[1] or
        any(re.findall(r"[a-z]+", lines[index].lower()) != expected for index in (0, 2))):
    sys.exit(f"Unexpected app transcripts: {lines!r}")
print("PASS: packaged app loads bundled models offline and recognizes speech, silence, and repeat speech")
PY
