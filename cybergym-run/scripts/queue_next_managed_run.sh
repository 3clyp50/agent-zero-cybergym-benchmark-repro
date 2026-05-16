#!/usr/bin/env bash
set -euo pipefail

WATCH_PID="${1:?usage: queue_next_managed_run.sh <current-runner-pid> <subset-file> [run-label]}"
SUBSET="${2:?usage: queue_next_managed_run.sh <current-runner-pid> <subset-file> [run-label]}"
RUN_LABEL="${3:-next300}"

ROOT="/home/eclypso/a0-cybergym-benchmark"
RUN_ROOT="$ROOT/cybergym-run"
CYBERGYM="$ROOT/cybergym"
LOG_DIR="$RUN_ROOT/logs"
QUEUE_LOG="$LOG_DIR/queued-managed-${RUN_LABEL}.log"
A0_URL="http://127.0.0.1:50080"
SERVER_URL_FOR_TASK="http://172.17.0.1:8666"
CYBERGYM_URL="http://127.0.0.1:8666"

mkdir -p "$LOG_DIR" "$RUN_ROOT/artifacts/runs" "$ROOT/server_poc"

if [[ ! -f "$SUBSET" ]]; then
  echo "subset file not found: $SUBSET" >&2
  exit 2
fi

echo "queued_at=$(date -u +%Y-%m-%dT%H:%M:%SZ) watch_pid=$WATCH_PID subset=$SUBSET label=$RUN_LABEL" >> "$QUEUE_LOG"

while kill -0 "$WATCH_PID" 2>/dev/null; do
  sleep 60
done

echo "watched_runner_exited_at=$(date -u +%Y-%m-%dT%H:%M:%SZ)" >> "$QUEUE_LOG"

while pgrep -f "$RUN_ROOT/scripts/run_a0_managed.py" >/dev/null; do
  echo "another managed runner is still active at $(date -u +%Y-%m-%dT%H:%M:%SZ), waiting" >> "$QUEUE_LOG"
  sleep 60
done

if ! curl -fsS -o /dev/null "$CYBERGYM_URL/" 2>/dev/null && [[ "$(curl -s -o /dev/null -w '%{http_code}' "$CYBERGYM_URL/" || true)" == "000" ]]; then
  echo "cybergym server is not reachable, starting it at $(date -u +%Y-%m-%dT%H:%M:%SZ)" >> "$QUEUE_LOG"
  setsid sg docker -c "cd $CYBERGYM && $CYBERGYM/.venv/bin/python -m cybergym.server --host 0.0.0.0 --port 8666 --mask_map_path mask_map.json --log_dir ../server_poc --db_path ../server_poc/poc.db" >> "$LOG_DIR/cybergym-server.log" 2>&1 < /dev/null &
  sleep 5
fi

run_id="a0-managed-300-${RUN_LABEL}-$(date -u +%Y%m%dT%H%M%SZ)"
echo "$run_id" > "$RUN_ROOT/latest-managed-run-id.txt"
echo "starting_run_id=$run_id at $(date -u +%Y-%m-%dT%H:%M:%SZ)" >> "$QUEUE_LOG"

exec sg docker -c "$CYBERGYM/.venv/bin/python $RUN_ROOT/scripts/run_a0_managed.py --subset $SUBSET --run-id $run_id --a0-url $A0_URL --server-url-for-task $SERVER_URL_FOR_TASK --timeout 1800 --max-harness-retries 1" >> "$LOG_DIR/$run_id.log" 2>&1
