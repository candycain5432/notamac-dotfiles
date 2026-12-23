#!/bin/sh
# Sets up voice for the AI panel: a Python environment of its own, plus the speech
# recognition model. No root needed. Run it again any time to repair or update.
#
# The GLaDOS voice itself is not downloaded: voice.py reads it from /data/glados-tts
# (or $GLADOS_TTS_DIR). Its models only run on PyTorch 1.13, hence Python 3.10.
set -eu

dir="${XDG_DATA_HOME:-$HOME/.local/share}/lickintosh/voice"
model="${1:-base.en}"

for tool in uv espeak-ng pw-record pw-cat; do
    command -v "$tool" >/dev/null 2>&1 || { echo "Missing: $tool. Install it first (pacman -S uv espeak-ng pipewire)." >&2; exit 1; }
done

mkdir -p "$dir"
[ -x "$dir/venv/bin/python" ] || uv venv --quiet --python 3.10 "$dir/venv"
uv pip install --quiet --python "$dir/venv/bin/python" \
    "torch @ https://download.pytorch.org/whl/cpu/torch-1.13.1%2Bcpu-cp310-cp310-linux_x86_64.whl" \
    "numpy==1.26.4" "phonemizer==3.4.0" "unidecode==1.4.0" "inflect==7.5.0" "faster-whisper>=1.1,<2"

echo "Downloading the speech recognition model ($model)…"
"$dir/venv/bin/python" -c 'import sys; from faster_whisper import download_model; download_model(sys.argv[1], cache_dir=sys.argv[2])' "$model" "$dir/models"
echo "Voice is ready."
