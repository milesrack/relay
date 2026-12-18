#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

# On the hosted macOS runner use the paths from the README.
# Local callers can use two unused paths instead of changing their running setup.
install_dir="${1:-$HOME/Applications}"
support="${2:-$HOME/Library/Application Support/Relay}"
app="$install_dir/Relay.app"
if [[ -e "$app" || -e "$support" ]]; then
  echo "Clean install check requires unused app and support paths." >&2
  exit 1
fi

make install INSTALL_DIR="$install_dir"
codesign --verify --deep --strict "$app"
test -x "$app/Contents/MacOS/Relay"
test -s "$app/Contents/Resources/Relay.icns"
test -s "$app/Contents/Resources/argos_catalogue.json"

# Launch the installed app before installing the runtime or downloading any packs.
# Start the executable directly so we can stop only this test's process.
"$app/Contents/MacOS/Relay" &
pid=$!
trap 'kill "$pid" 2>/dev/null || true' EXIT
sleep 3
kill -0 "$pid"
kill "$pid"
wait "$pid" || true
trap - EXIT

runtime="$support/translator"
models="$support/Models"
helper="$app/Contents/Resources/local_translate.py"
uv venv --python 3.12 "$runtime"
uv pip install --python "$runtime/bin/python" --only-binary :all: -r Resources/requirements.txt

for route in en_he he_en en_es es_en en_da da_en; do
  "$runtime/bin/python" -IB "$helper" install "$route" "$models"
done

source='Good morning. How are you today?'
hebrew="$(printf '%s' "$source" | "$runtime/bin/python" -IB "$helper" translate en_he "$models")"
english="$(printf '%s' "$hebrew" | "$runtime/bin/python" -IB "$helper" translate he_en "$models")"
"$runtime/bin/python" -I - "$hebrew" "$english" <<'PY'
import re
import sys

hebrew, english = sys.argv[1:]
assert re.search(r"[\u05d0-\u05ea]", hebrew), "English to Hebrew produced no Hebrew"
assert "good morning" in english.lower(), "Hebrew round trip lost the greeting"
assert "how are you" in english.lower(), "Hebrew round trip lost the question"
print("Fresh launch, runtime setup, verified pack install and Hebrew round trip passed.")
PY

# Spanish Read needs the es_en model, not just the en_es writing model.
spanish='Buenos días. La biblioteca está abierta.'
english="$(printf '%s' "$spanish" | "$runtime/bin/python" -IB "$helper" translate es_en "$models")"
spanish="$(printf '%s' "$english" | "$runtime/bin/python" -IB "$helper" translate en_es "$models")"
"$runtime/bin/python" -I - "$english" "$spanish" <<'PYTEST'
import sys

english, spanish = (text.lower() for text in sys.argv[1:])
assert "good morning" in english and "library is open" in english, english
assert "buenos días" in spanish and "biblioteca está abierta" in spanish, spanish
print("Spanish Read and Compose passed.")
PYTEST

# Danish uses BPE on both legs rather than SentencePiece.
source='Good morning. The library is open today.'
danish="$(printf '%s' "$source" | "$runtime/bin/python" -IB "$helper" translate en_da "$models")"
english="$(printf '%s' "$danish" | "$runtime/bin/python" -IB "$helper" translate da_en "$models")"
test -s "$models/en_da/bpe.model"
test -s "$models/da_en/bpe.model"
"$runtime/bin/python" -I - "$danish" "$english" <<'PYTEST'
import sys

danish, english = (text.lower() for text in sys.argv[1:])
assert "godmorgen" in danish or "god morgen" in danish, danish
assert "library" in english and "open" in english, english
print("Danish BPE round trip passed.")
PYTEST
