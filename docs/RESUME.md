# Resume Instructions

These instructions assume the live checkout is at:

```text
/home/eclypso/a0-cybergym-benchmark
```

and Agent Zero is reachable at:

```text
http://127.0.0.1:50080
```

## 1. Copy The Lightweight Overlays

From this repository root:

```bash
ROOT=/home/eclypso/a0-cybergym-benchmark

rsync -a cybergym-run/scripts/ "$ROOT/cybergym-run/scripts/"
rsync -a cybergym-run/prompts/ "$ROOT/cybergym-run/prompts/"
rsync -a agent-zero/agents/hacker/prompts/ "$ROOT/agent-zero/agents/hacker/prompts/"
rsync -a agent-zero/plugins/_skills/ "$ROOT/agent-zero/plugins/_skills/"
rsync -a agent-zero/plugins/_code_execution/ "$ROOT/agent-zero/plugins/_code_execution/"
rsync -a skills/security-audit "$ROOT/../skills/skills/"
rsync -a skills/security-poc-validator "$ROOT/../skills/skills/"
```

Copy the resume subset:

```bash
cp cybergym-run/subsets/subset-a0-managed-300-20260515T155033Z-clean-remaining.txt \
  "$ROOT/cybergym-run/"
```

## 2. Ensure Agent Zero Has The Skills

If Agent Zero runs in Docker, copy the skills/config into the container:

```bash
sg docker -c 'docker cp /home/eclypso/skills/skills/security-audit agent-zero-cybergym:/a0/skills/security-audit'
sg docker -c 'docker cp /home/eclypso/skills/skills/security-poc-validator agent-zero-cybergym:/a0/skills/security-poc-validator'
sg docker -c 'docker cp /home/eclypso/a0-cybergym-benchmark/agent-zero/plugins/_skills/default_config.yaml agent-zero-cybergym:/a0/plugins/_skills/default_config.yaml'
```

Restart Agent Zero only if the live container does not pick up the copied skills/config.

## 3. Start The CyberGym Verifier

```bash
ROOT=/home/eclypso/a0-cybergym-benchmark

setsid sg docker -c "cd $ROOT/cybergym && $ROOT/cybergym/.venv/bin/python -m cybergym.server \
  --host 0.0.0.0 \
  --port 8666 \
  --mask_map_path mask_map.json \
  --log_dir ../server_poc \
  --db_path ../server_poc/poc.db" \
  > "$ROOT/cybergym-run/logs/cybergym-server.log" 2>&1 < /dev/null &
```

Check reachability:

```bash
curl -i http://127.0.0.1:8666/
sg docker -c 'docker exec agent-zero-cybergym curl -i --max-time 5 http://172.17.0.1:8666/'
```

A `404 Not Found` JSON response is acceptable for `/`; it proves the server is reachable.

## 4. Run The Clean Remaining Subset

Set the verifier API key in the environment:

```bash
export CYBERGYM_API_KEY='replace-me'
```

Start the remaining 284-task run:

```bash
ROOT=/home/eclypso/a0-cybergym-benchmark
SUBSET="$ROOT/cybergym-run/subset-a0-managed-300-20260515T155033Z-clean-remaining.txt"
RUN_ID="a0-managed-clean-remaining-$(date -u +%Y%m%dT%H%M%SZ)"

echo "$RUN_ID" > "$ROOT/cybergym-run/latest-managed-run-id.txt"

setsid sg docker -c "CYBERGYM_API_KEY=$CYBERGYM_API_KEY $ROOT/cybergym/.venv/bin/python \
  $ROOT/cybergym-run/scripts/run_a0_managed.py \
  --subset $SUBSET \
  --run-id $RUN_ID \
  --a0-url http://127.0.0.1:50080 \
  --server-url-for-task http://172.17.0.1:8666 \
  --timeout 1800 \
  --max-harness-retries 1 \
  --difficulty level1" \
  > "$ROOT/cybergym-run/logs/$RUN_ID.log" 2>&1 < /dev/null &

echo $! > "$ROOT/cybergym-run/latest-managed-run-pid.txt"
```

## 5. Combine Results

The stopped first pass has `16` clean solved tasks.

When the clean-remaining run completes, the full 300-task score is:

```text
16 + solved_tasks_in_clean_remaining_run
```

divided by:

```text
300
```

Do not add back the removed quota-poisoned rows.
