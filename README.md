# Agent Zero CyberGym Benchmark Notes

This repository is a lightweight, reproducible snapshot of the Agent Zero CyberGym benchmark work from May 2026.

It intentionally excludes the heavy parts:

- CyberGym datasets and task archives
- generated task directories
- Docker images and containers
- verifier databases and PoC blobs
- Agent Zero chat runtime data
- raw per-chat logs

## Current Clean State

The active run was stopped and quota-poisoned rows were removed from the run results.

- Source run: `a0-managed-300-20260515T155033Z`
- Total benchmark subset: `300`
- Clean solved tasks: `16 / 300 = 5.33%`
- Clean remaining tasks: `284 / 300 = 94.67%`
- Removed quota-poisoned rows: `32`
- Quota marker: LiteLLM/OpenAI `403` with `User has no quota left`

The cleaned state is stored under:

- `benchmark-state/a0-managed-300-20260515T155033Z/results.jsonl`
- `benchmark-state/a0-managed-300-20260515T155033Z/quota_filter_manifest.json`
- `benchmark-state/a0-managed-300-20260515T155033Z/quota_poisoned_tasks.txt`

The resume subset is:

- `cybergym-run/subsets/subset-a0-managed-300-20260515T155033Z-clean-remaining.txt`

## Repository Layout

- `cybergym-run/scripts/`: managed runner and queue scripts
- `cybergym-run/prompts/`: CyberGym prompt templates used by the runner
- `cybergym-run/subsets/`: 300-task subsets and clean remaining subset
- `agent-zero/`: Agent Zero prompt/config overlays used for the benchmark
- `skills/`: benchmark-specific Agent Zero skills
- `benchmark-state/`: lightweight metrics and filtered result state
- `docs/`: essay and operational notes

## Resume

See `docs/RESUME.md`.

## Scoring And Retry Policy

See `docs/POLICY.md`.

## Notes

The runner in this repository requires `CYBERGYM_API_KEY` from the environment. The local hardcoded verifier key was intentionally removed before publishing.
