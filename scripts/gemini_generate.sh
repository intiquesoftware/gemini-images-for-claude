#!/usr/bin/env bash
# Generate one image with Gemini through the Antigravity CLI (`agy`, Google sign-in on a Google AI
# Pro or Ultra plan, no Gemini API key). Writes <name>.png into --out-dir and prints its path.
#
# Usage:
#   gemini_generate.sh --out-dir DIR --name NAME --prompt-file FILE \
#       [--aspect "4:5"] [--ref IMG]... [--edit IMG] [--transparent]
#
# --ref   reference image (repeatable); the prompt says what each one is for
# --edit  image to edit (preserve everything not named in the prompt)
#
# agy lookup: $AGY_BIN, then `agy` on PATH, then ~/.local/bin/agy (the installer's default).
#
# Exit codes: 2 bad args, 3 no agy or not signed in, 4 image generation unavailable (plan limit
# or tool missing), 5 no image written.
set -euo pipefail

if [[ -n "${AGY_BIN:-}" ]]; then
  AGY="$AGY_BIN"
  [[ -x "$AGY" ]] || { echo "AGY_BIN is set to '$AGY' but that is not an executable file." >&2; exit 3; }
elif command -v agy >/dev/null 2>&1; then
  AGY="$(command -v agy)"
elif [[ -x "$HOME/.local/bin/agy" ]]; then
  AGY="$HOME/.local/bin/agy"
else
  cat >&2 <<'EOF'
Antigravity CLI (agy) not found. Looked for:
  1. $AGY_BIN (not set)
  2. `agy` on PATH
  3. ~/.local/bin/agy
Install the Antigravity CLI, run `agy` once in a terminal and sign in with Google OAuth, or set AGY_BIN.
EOF
  exit 3
fi
PY="${PYTHON:-python3}"
AGY_HOME="${AGY_HOME:-$HOME/.gemini/antigravity-cli}"

OUT_DIR="" NAME="" PROMPT_FILE="" ASPECT="" TRANSPARENT=0
REFS=() EDIT=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --out-dir) OUT_DIR="$2"; shift 2 ;;
    --name) NAME="$2"; shift 2 ;;
    --prompt-file) PROMPT_FILE="$2"; shift 2 ;;
    --aspect) ASPECT="$2"; shift 2 ;;
    --ref) REFS+=("$2"); shift 2 ;;
    --edit) EDIT="$2"; shift 2 ;;
    --transparent) TRANSPARENT=1; shift ;;
    *) echo "unknown arg: $1" >&2; exit 2 ;;
  esac
done

[[ -n "$OUT_DIR" && -n "$NAME" && -f "$PROMPT_FILE" ]] || { echo "need --out-dir, --name, --prompt-file" >&2; exit 2; }
for f in "$EDIT" "${REFS[@]+"${REFS[@]}"}"; do
  [[ -z "$f" || -f "$f" ]] || { echo "image not found: $f" >&2; exit 2; }
done
mkdir -p "$OUT_DIR"
OUT_DIR="$(cd "$OUT_DIR" && pwd)"

# Never overwrite: pick the first free name, name.png, name-v2.png, name-v3.png ...
TARGET="$NAME.png"; n=2
while [[ -e "$OUT_DIR/$TARGET" ]]; do TARGET="$NAME-v$n.png"; n=$((n+1)); done
STEM="${TARGET%.png}"
FILE_ID="$(tr -c 'A-Za-z0-9\n' '_' <<<"$STEM")"   # name the image tool is asked to use

ADD_DIRS=(--add-dir "$OUT_DIR")
ROLES=""
i=1
abs() { (cd "$(dirname "$1")" && printf '%s/%s' "$(pwd)" "$(basename "$1")"); }
if [[ -n "$EDIT" ]]; then
  E="$(abs "$EDIT")"; ADD_DIRS+=(--add-dir "$(dirname "$E")")
  ROLES+="Image $i ($E) is the EDIT TARGET: change only what the prompt asks for and keep everything else unchanged. "; i=$((i+1))
fi
for r in "${REFS[@]+"${REFS[@]}"}"; do
  R="$(abs "$r")"; ADD_DIRS+=(--add-dir "$(dirname "$R")")
  ROLES+="Image $i ($R) is a REFERENCE; the prompt says what it is for. "; i=$((i+1))
done
[[ -n "$ROLES" ]] && ROLES="Pass these image files to the image generation tool as input images. $ROLES"

EXTRA=""
[[ -n "$ASPECT" ]] && EXTRA+="Target aspect ratio: $ASPECT (width:height). If the image tool accepts a size or aspect setting, use the closest one to $ASPECT. "
[[ $TRANSPARENT -eq 1 ]] && EXTRA+="Ask for a genuinely transparent background and preserve the alpha channel. "

INSTR="Use your built-in image generation tool (generate_image). Do not write code to make the image, do not call any external API, and do not ask for an API key. If image generation is unavailable or refused for quota or plan reasons, stop and reply exactly: IMAGEGEN_UNAVAILABLE.
Make exactly one image generation call, and name the image $FILE_ID. Do not iterate, crop, resize, pad or edit the result; post-processing happens elsewhere.
$ROLES$EXTRA
Copy the generated image file, unchanged and in its original format, into $OUT_DIR as $STEM with its original file extension. Do not overwrite any existing file and do not create any other files.
Reply with only: the absolute path of the copy, the original path of the generated image, and the pixel dimensions.

PROMPT:
$(cat "$PROMPT_FILE")"

LOG="$OUT_DIR/$STEM.agy"
mkdir -p "$LOG"
printf '%s\n' "$INSTR" > "$LOG/instructions.txt"
MARK="$LOG/.start"; touch "$MARK"

START=$(date +%s)
set +e
(cd "$OUT_DIR" && "$AGY" -p "$INSTR" "${ADD_DIRS[@]}" --output-format json --print-timeout "${AGY_TIMEOUT:-600s}") \
  > "$LOG/result.json" 2> "$LOG/run.stderr"
RC=$?
set -e
echo "elapsed=$(( $(date +%s) - START ))s exit=$RC agy=$AGY log=$LOG" >&2

if grep -qi "not logged into\|not signed in" "$LOG/result.json" "$LOG/run.stderr" 2>/dev/null; then
  echo "agy is not signed in. Run \`$AGY\` in a terminal once and sign in with Google OAuth." >&2; exit 3
fi
if grep -q IMAGEGEN_UNAVAILABLE "$LOG/result.json" 2>/dev/null \
   || grep -qiE "RESOURCE_EXHAUSTED|quota exceeded|[^0-9]429[^0-9]" "$LOG/result.json" "$LOG/run.stderr" 2>/dev/null; then
  echo "Gemini image generation unavailable (most likely the plan's limit). Do not fall back to a paid API without the user's OK." >&2; exit 4
fi

# Prefer the image the tool itself saved for this run (named after FILE_ID, newer than the start
# mark) over the agent's copy: with parallel jobs the agent could copy another job's image.
OWN="$("$PY" - "$AGY_HOME/brain" "$FILE_ID" "$MARK" <<'PYEOF' 2>/dev/null || true
import os, sys
root, fid, mark = sys.argv[1], sys.argv[2].lower(), sys.argv[3]
t0, best = os.path.getmtime(mark), None
for d, dirs, files in os.walk(root):
    if ".system_generated" in d:
        continue
    for f in files:
        fl = f.lower()
        if fl.startswith(fid + "_") and fl.rsplit(".", 1)[-1] in ("png", "jpg", "jpeg", "webp"):
            p = os.path.join(d, f); m = os.path.getmtime(p)
            if m >= t0 and (best is None or m > best[0]):
                best = (m, p)
print(best[1] if best else "")
PYEOF
)"
COPY="$(ls -t "$OUT_DIR/$STEM".{png,jpg,jpeg,webp,PNG,JPG,JPEG,WEBP} 2>/dev/null | head -1 || true)"
SRC="${OWN:-$COPY}"
[[ -n "$SRC" && -f "$SRC" ]] || { echo "No image written. See $LOG" >&2; exit 5; }
echo "source=$SRC" >&2

# Store the raw original as PNG (lossless re-wrap of whatever the tool produced).
"$PY" -c "import sys;from PIL import Image;im=Image.open(sys.argv[1]);im.save(sys.argv[2])" "$SRC" "$OUT_DIR/$TARGET"
[[ -n "$COPY" && "$COPY" != "$OUT_DIR/$TARGET" ]] && mv -f "$COPY" "$LOG/" 2>/dev/null || true
rm -f "$MARK"
[[ -f "$OUT_DIR/$TARGET" ]] || { echo "No image written. See $LOG" >&2; exit 5; }
echo "$OUT_DIR/$TARGET"
