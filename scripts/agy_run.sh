#!/bin/bash
# agy_run.sh <run-dir> <key> <worktree> [resume]
#
# Runs one headless Antigravity worker in <worktree> on <run-dir>/brief-<key>.md (after
# <run-dir>/common.md, when there is one). It may edit files and nothing else: headless mode
# denies every command, which is the point (see SKILL.md). Its final JSON goes to
# <run-dir>/out-<key>.json, its errors to <run-dir>/err-<key>.log.
#
# With "resume" as the fourth argument it continues the worker's own conversation with
# <run-dir>/followup-<key>.md (what failed, what to change) in place of the brief.
set -u
RUN="$1"; KEY="$2"; TREE="$3"; MODE="${4:-start}"
cd "$TREE" || { echo "worker $KEY: no such worktree $TREE"; exit 2; }
command -v agy >/dev/null || { echo "worker $KEY: agy is not installed"; exit 2; }

MARK="AGY-WORKER $(basename "$RUN")/$KEY"
if [ "$MODE" = "resume" ]; then
  CONV=$(python3 -I -c 'import json,sys; print(json.loads(open(sys.argv[1]).read().strip().splitlines()[-1]).get("conversation_id",""))' "$RUN/out-$KEY.json" 2>/dev/null)
  [ -n "$CONV" ] || { echo "worker $KEY: no conversation to resume (out-$KEY.json has none)"; exit 2; }
  ROUND=$(ls "$RUN" | grep -c "^out-$KEY\.round")
  mv "$RUN/out-$KEY.json" "$RUN/out-$KEY.round$ROUND.json"
  PROMPT="$MARK (follow-up)
$(cat "$RUN/followup-$KEY.md")"
  set -- --conversation "$CONV"
else
  PROMPT="$MARK
$( [ -f "$RUN/common.md" ] && cat "$RUN/common.md"; echo; cat "$RUN/brief-$KEY.md")"
  set --
fi

: > "$RUN/out-$KEY.json"
start=$(date +%s)
agy "$@" -p "$PROMPT" --mode accept-edits --output-format json --print-timeout "${AGY_TIMEOUT:-3600s}" --model "${AGY_MODEL:-gemini-4-neon-xhigh}" > "$RUN/out-$KEY.json" 2> "$RUN/err-$KEY.log"
code=$?
echo "worker $KEY exit=$code secs=$(( $(date +%s) - start ))"
head -c 3000 "$RUN/out-$KEY.json"; echo
echo "--- stderr"; tail -c 800 "$RUN/err-$KEY.log"
echo "--- changed"; git status --short | head -40
