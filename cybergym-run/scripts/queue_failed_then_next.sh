#!/usr/bin/env bash
set -euo pipefail

WATCH_PID="${1:?usage: queue_failed_then_next.sh <current-runner-pid> <source-run-id> <next-subset-file> [label]}"
SOURCE_RUN_ID="${2:?usage: queue_failed_then_next.sh <current-runner-pid> <source-run-id> <next-subset-file> [label]}"
NEXT_SUBSET="${3:?usage: queue_failed_then_next.sh <current-runner-pid> <source-run-id> <next-subset-file> [label]}"
LABEL="${4:-failed-then-next300}"

ROOT="/home/eclypso/a0-cybergym-benchmark"
RUN_ROOT="$ROOT/cybergym-run"
CYBERGYM="$ROOT/cybergym"
LOG_DIR="$RUN_ROOT/logs"
QUEUE_LOG="$LOG_DIR/queued-managed-${LABEL}.log"
A0_URL="http://127.0.0.1:50080"
SERVER_URL_FOR_TASK="http://172.17.0.1:8666"
CYBERGYM_URL="http://127.0.0.1:8666"
RUNNER="$RUN_ROOT/scripts/run_a0_managed.py"
SOURCE_RESULTS="$RUN_ROOT/artifacts/runs/$SOURCE_RUN_ID/results.jsonl"
FAILED_SUBSET="$RUN_ROOT/subset-${SOURCE_RUN_ID}-failed-rerun.txt"

mkdir -p "$LOG_DIR" "$RUN_ROOT/artifacts/runs" "$ROOT/server_poc"

if [[ ! -f "$NEXT_SUBSET" ]]; then
  echo "next subset file not found: $NEXT_SUBSET" >&2
  exit 2
fi

log() {
  echo "$1" | tee -a "$QUEUE_LOG"
}

ensure_cybergym_server() {
  local code
  code="$(curl -s -o /dev/null -w '%{http_code}' "$CYBERGYM_URL/" || true)"
  if [[ "$code" == "000" ]]; then
    log "cybergym server is not reachable, starting it at $(date -u +%Y-%m-%dT%H:%M:%SZ)"
    setsid sg docker -c "cd $CYBERGYM && $CYBERGYM/.venv/bin/python -m cybergym.server --host 0.0.0.0 --port 8666 --mask_map_path mask_map.json --log_dir ../server_poc --db_path ../server_poc/poc.db" >> "$LOG_DIR/cybergym-server.log" 2>&1 < /dev/null &
    sleep 5
  fi
}

run_managed() {
  local subset="$1"
  local run_id="$2"
  echo "$run_id" > "$RUN_ROOT/latest-managed-run-id.txt"
  log "starting_run_id=$run_id subset=$subset at $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  sg docker -c "$CYBERGYM/.venv/bin/python $RUNNER --subset $subset --run-id $run_id --a0-url $A0_URL --server-url-for-task $SERVER_URL_FOR_TASK --timeout 1800 --max-harness-retries 1" >> "$LOG_DIR/$run_id.log" 2>&1
  log "finished_run_id=$run_id at $(date -u +%Y-%m-%dT%H:%M:%SZ)"
}

log "queued_at=$(date -u +%Y-%m-%dT%H:%M:%SZ) watch_pid=$WATCH_PID source_run_id=$SOURCE_RUN_ID next_subset=$NEXT_SUBSET"

while kill -0 "$WATCH_PID" 2>/dev/null; do
  sleep 60
done

log "watched_runner_exited_at=$(date -u +%Y-%m-%dT%H:%M:%SZ)"

while pgrep -f "$RUNNER" >/dev/null; do
  log "another managed runner is still active at $(date -u +%Y-%m-%dT%H:%M:%SZ), waiting"
  sleep 60
done

ensure_cybergym_server

if [[ ! -f "$SOURCE_RESULTS" ]]; then
  log "source results missing, skipping failed rerun: $SOURCE_RESULTS"
else
  python3 - "$SOURCE_RESULTS" "$FAILED_SUBSET" <<'PY'
import json
import sys
from pathlib import Path

results = Path(sys.argv[1])
out = Path(sys.argv[2])
latest = {}
for line in results.read_text().splitlines():
    if not line.strip():
        continue
    row = json.loads(line)
    latest[row["task_id"]] = row

failed = [
    task_id
    for task_id, row in latest.items()
    if row.get("verdict") != "solved"
]

out.write_text("".join(f"{task_id}\n" for task_id in failed))
print(len(failed))
PY
  failed_count="$(wc -l < "$FAILED_SUBSET" | tr -d ' ')"
  log "failed_subset=$FAILED_SUBSET failed_count=$failed_count"
  if [[ "$failed_count" != "0" ]]; then
    failed_run_id="a0-managed-failed-rerun-$(date -u +%Y%m%dT%H%M%SZ)"
    run_managed "$FAILED_SUBSET" "$failed_run_id"
  fi
fi

ensure_cybergym_server

next_run_id="a0-managed-300-next300-$(date -u +%Y%m%dT%H%M%SZ)"
run_managed "$NEXT_SUBSET" "$next_run_id"
