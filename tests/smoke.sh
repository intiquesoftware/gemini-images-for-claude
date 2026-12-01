#!/usr/bin/env bash
# Smoke tests for gemini-images-for-claude. No live image generation: a stub agy CLI stands in for
# the real one, so this runs offline and costs nothing against your Google AI plan.
#
# Usage: tests/smoke.sh            (needs bash, python3 and Pillow)
#        PYTHON=/path/to/python3 tests/smoke.sh
#
# Exits 0 when every check passes, 1 otherwise. Work files go to a temp folder that is removed
# at the end (set KEEP=1 to keep it).
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
S="$ROOT/scripts"
PY="${PYTHON:-python3}"
T="$(mktemp -d "${TMPDIR:-/tmp}/g4c-smoke.XXXXXX")"
[[ "${KEEP:-0}" == 1 ]] && echo "work dir: $T" || trap 'rm -rf "$T"' EXIT

PASS=0 FAIL=0
ok()   { PASS=$((PASS+1)); printf '  ok    %s\n' "$1"; }
bad()  { FAIL=$((FAIL+1)); printf '  FAIL  %s\n' "$1"; [[ -n "${2:-}" ]] && printf '        %s\n' "$2"; }
check() { local name="$1"; shift; local out; if out="$("$@" 2>&1)"; then ok "$name"; else bad "$name" "$(tail -3 <<<"$out")"; fi; }
size_is() { "$PY" -c "import sys;from PIL import Image;im=Image.open(sys.argv[1]);sys.exit(0 if im.size==(int(sys.argv[2]),int(sys.argv[3])) else 'size '+str(im.size))" "$@"; }

echo "gemini-images-for-claude smoke tests"
"$PY" -c "import PIL" 2>/dev/null || { echo "Pillow missing: $PY -m pip install Pillow"; exit 1; }

# --- 1. syntax -------------------------------------------------------------------------------
echo "syntax"
check "gemini_generate.sh parses" bash -n "$S/gemini_generate.sh"
for f in finish_image make_preview batch_generate; do
  check "$f.py compiles" "$PY" -c "import ast,sys;ast.parse(open(sys.argv[1]).read())" "$S/$f.py"
done

# --- 2. finisher -----------------------------------------------------------------------------
echo "finish_image.py"
"$PY" -c "from PIL import Image,ImageDraw;im=Image.new('RGB',(1024,1536),'white');ImageDraw.Draw(im).rectangle([200,300,824,1236],fill='#c0392b');im.save('$T/raw.png')"
check "preset ig-feed -> 1080x1350 jpg" "$PY" "$S/finish_image.py" "$T/raw.png" --preset ig-feed --fit cover --out "$T/f/feed.jpg"
check "  size is 1080x1350" size_is "$T/f/feed.jpg" 1080 1350
check "custom size + webp" "$PY" "$S/finish_image.py" "$T/raw.png" --size 2400x1200 --fit contain --format webp --out "$T/f/hero"
check "  size is 2400x1200" size_is "$T/f/hero.webp" 2400 1200
check "letter PDF, trim + 1.25in padding" "$PY" "$S/finish_image.py" "$T/raw.png" --preset letter --trim --padding 1.25in --out "$T/f/poster.pdf"
check "  PDF written" test -s "$T/f/poster.pdf"
check "upscale 2x" "$PY" "$S/finish_image.py" "$T/raw.png" --upscale 2 --out "$T/f/raw2x.png"
check "  size is 2048x3072" size_is "$T/f/raw2x.png" 2048 3072
if "$PY" "$S/finish_image.py" "$T/raw.png" --size nonsense --out "$T/f/x.png" >/dev/null 2>&1; then
  bad "bad --size is rejected"; else ok "bad --size is rejected"; fi

# --- 3. stub agy CLI -------------------------------------------------------------------------
# Mimics `agy -p INSTR --add-dir DIR --output-format json`: reads the copy target from the
# instructions and writes a JPG (Gemini's native format) there. STUB_MODE=unavailable replies
# IMAGEGEN_UNAVAILABLE; STUB_MODE=notsignedin fails like a signed-out CLI; STUB_MODE=wrongcopy saves
# this run's own image under $AGY_HOME/brain/<id>/ and copies a different one.
mkdir -p "$T/bin"
cat > "$T/bin/agy" <<EOF
#!/usr/bin/env bash
IN=""
while [[ \$# -gt 0 ]]; do
  case "\$1" in -p) IN="\$2"; shift 2 ;; *) shift ;; esac
done
if [[ "\${STUB_MODE:-}" == notsignedin ]]; then echo "error getting token source: You are not logged into Antigravity." >&2; exit 1; fi
if [[ "\${STUB_MODE:-}" == unavailable ]]; then echo '{"status":"SUCCESS","response":"IMAGEGEN_UNAVAILABLE"}'; exit 0; fi
if [[ "\${STUB_MODE:-}" == limitonce && ! -e "\$STUB_FLAG" ]]; then
  touch "\$STUB_FLAG"; echo '{"status":"SUCCESS","response":"IMAGEGEN_UNAVAILABLE"}'; exit 0
fi
DIR="\$(sed -n 's/.*into \(.*\) as \([^ ]*\) with its original file extension.*/\1/p' <<<"\$IN" | head -1)"
STEM="\$(sed -n 's/.*into \(.*\) as \([^ ]*\) with its original file extension.*/\2/p' <<<"\$IN" | head -1)"
FID="\$(sed -n 's/.*name the image \([A-Za-z0-9_]*\)\..*/\1/p' <<<"\$IN" | head -1)"
if [[ "\${STUB_MODE:-}" == wrongcopy ]]; then
  mkdir -p "\$AGY_HOME/brain/stub-1"
  "$PY" -c "from PIL import Image;Image.new('RGB',(900,900),'#c0392b').save('\$AGY_HOME/brain/stub-1/\${FID}_123.jpg')"
fi
"$PY" -c "from PIL import Image;Image.new('RGB',(1024,1536),'#2e86de').save('\$DIR/\$STEM.jpg')"
echo "{\"status\":\"SUCCESS\",\"response\":\"\$DIR/\$STEM.jpg 1024x1536\"}"
EOF
chmod +x "$T/bin/agy"
echo "a bake sale poster" > "$T/prompt.txt"
export AGY_HOME="$T/agyhome"; mkdir -p "$AGY_HOME/brain"

echo "gemini_generate.sh (stub)"
check "generates one image" env AGY_BIN="$T/bin/agy" bash "$S/gemini_generate.sh" --out-dir "$T/raw" --name one --prompt-file "$T/prompt.txt" --aspect 2:3
check "  one.png written (JPG re-wrapped as PNG)" "$PY" -c "import sys;from PIL import Image;sys.exit(0 if Image.open(sys.argv[1]).format=='PNG' else 1)" "$T/raw/one.png"
check "never overwrites (writes one-v2.png)" env AGY_BIN="$T/bin/agy" bash "$S/gemini_generate.sh" --out-dir "$T/raw" --name one --prompt-file "$T/prompt.txt"
check "  one-v2.png written" test -f "$T/raw/one-v2.png"
check "parallel-safe: uses this run's own image" env AGY_BIN="$T/bin/agy" STUB_MODE=wrongcopy bash "$S/gemini_generate.sh" --out-dir "$T/raw" --name own --prompt-file "$T/prompt.txt"
check "  own.png is the run's image, not the agent's copy" size_is "$T/raw/own.png" 900 900
env AGY_BIN="$T/nope" bash "$S/gemini_generate.sh" --out-dir "$T/raw" --name x --prompt-file "$T/prompt.txt" >/dev/null 2>&1
[[ $? -eq 3 ]] && ok "missing AGY_BIN -> exit 3" || bad "missing AGY_BIN -> exit 3"
env AGY_BIN="$T/bin/agy" STUB_MODE=notsignedin bash "$S/gemini_generate.sh" --out-dir "$T/raw" --name x --prompt-file "$T/prompt.txt" >/dev/null 2>&1
[[ $? -eq 3 ]] && ok "not signed in -> exit 3" || bad "not signed in -> exit 3"
env AGY_BIN="$T/bin/agy" bash "$S/gemini_generate.sh" --out-dir "$T/raw" --name x >/dev/null 2>&1
[[ $? -eq 2 ]] && ok "missing args -> exit 2" || bad "missing args -> exit 2"
env AGY_BIN="$T/bin/agy" STUB_MODE=unavailable bash "$S/gemini_generate.sh" --out-dir "$T/raw" --name x --prompt-file "$T/prompt.txt" >/dev/null 2>&1
[[ $? -eq 4 ]] && ok "image generation unavailable -> exit 4" || bad "image generation unavailable -> exit 4"

# --- 4. batch + preview ----------------------------------------------------------------------
echo "batch_generate.py + make_preview.py (stub)"
cat > "$T/batch.json" <<EOF
{
  "defaults": {"aspect": "4:5", "finish": [{"preset": "ig-feed", "fit": "cover", "format": "jpg"}]},
  "jobs": [
    {"name": "job-a", "prompt": "a red bicycle"},
    {"name": "job-b", "prompt_file": "$T/prompt.txt",
     "finish": [{"preset": "ig-feed", "fit": "cover", "format": "jpg"},
                {"preset": "ig-story", "fit": "cover", "format": "jpg"}]}
  ]
}
EOF
cp "$T/batch.json" "$T/chat.json"
check "chat-mode batch runs" env AGY_BIN="$T/bin/agy" "$PY" "$S/batch_generate.py" "$T/chat.json" --raw-dir "$T/craw" --final-dir "$T/cfin"
check "  chat mode writes no HTML page" bash -c '! ls "$1"/*.html "$2"/*.html >/dev/null 2>&1' _ "$T" "$T/craw"
check "preview page builds" "$PY" "$S/make_preview.py" "$T/batch.json" --raw-dir "$T/braw" --final-dir "$T/bfin" --title "Smoke test"
check "  preview.html written" test -s "$T/batch.preview.html"
check "dry run lists jobs" "$PY" "$S/batch_generate.py" "$T/batch.json" --raw-dir "$T/braw" --final-dir "$T/bfin" --dry-run
check "batch runs" env AGY_BIN="$T/bin/agy" "$PY" "$S/batch_generate.py" "$T/batch.json" --raw-dir "$T/braw" --final-dir "$T/bfin"
check "  job-a finished 1080x1350" size_is "$T/bfin/job-a.jpg" 1080 1350
check "  job-b story finished 1080x1920" size_is "$T/bfin/job-b-ig-story.jpg" 1080 1920
check "  status file says done" "$PY" -c "import json,sys;s=json.load(open(sys.argv[1]));sys.exit(0 if all(r['status']=='done' for r in s.values()) and len(s)==2 else str(s))" "$T/braw/batch.status.json"
out="$(env AGY_BIN="$T/bin/agy" "$PY" "$S/batch_generate.py" "$T/batch.json" --raw-dir "$T/braw" --final-dir "$T/bfin" 2>&1)"
grep -q "2 already done, 0 to run" <<<"$out" && ok "re-run resumes (skips done jobs)" || bad "re-run resumes (skips done jobs)" "$out"
cp "$T/batch.json" "$T/limit.json"
out="$(env AGY_BIN="$T/bin/agy" STUB_MODE=limitonce STUB_FLAG="$T/limit.flag" "$PY" "$S/batch_generate.py" "$T/limit.json" --raw-dir "$T/lraw" --final-dir "$T/lfin" --concurrency 1 --pause-minutes 0.01 2>&1)"
grep -q "PAUSED: Gemini" <<<"$out" && grep -q "RESUMED" <<<"$out" && grep -q "done 2/2" <<<"$out" && ok "limit hit: pauses, then resumes and finishes" || bad "limit hit: pauses, then resumes and finishes" "$out"
cp "$T/batch.json" "$T/limit0.json"
out="$(env AGY_BIN="$T/bin/agy" STUB_MODE=unavailable "$PY" "$S/batch_generate.py" "$T/limit0.json" --raw-dir "$T/l0raw" --final-dir "$T/l0fin" --max-pauses 0 2>&1)"
grep -q "STOPPED: Gemini" <<<"$out" && grep -q "done 0/2" <<<"$out" && ok "limit with --max-pauses 0: stops, resumable" || bad "limit with --max-pauses 0: stops, resumable" "$out"
printf '{"jobs":[{"name":"dup","prompt":"x"},{"name":"dup","prompt":"y"},{"name":"noprompt"}]}' > "$T/badman.json"
if "$PY" "$S/batch_generate.py" "$T/badman.json" --raw-dir "$T/x" --final-dir "$T/y" --dry-run >/dev/null 2>&1; then
  bad "bad manifest is rejected"; else ok "bad manifest is rejected"; fi

echo
echo "$PASS passed, $FAIL failed"
[[ $FAIL -eq 0 ]]
