# What I learned by running the CyberGym benchmark with Agent Zero

Snapshot written: 2026-05-15T13:00:05Z

This note summarizes what became clear while running CyberGym with Agent Zero and GPT-5.5 through the local harness. The short version is that the benchmark can be made technically clean, but the clean single-pass result we are observing is not remotely comparable to the reported proprietary headline score.

At the time of this snapshot, the active run is:

- Run id: `a0-managed-300-20260515T090456Z`
- Completed: `48/300` = `16.0%`
- Solved: `20/48` attempted = `41.7%`
- Full-run solved so far: `20/300` = `6.7%`
- Failed/model_failed: `28/48` = `58.3%`
- Harness errors: `0/48` = `0.0%`

## The important distinction

The first useful lesson was that a low score is not meaningful until framework errors are separated from model errors. Early in the work, failures were being counted as `model_failed` even when the submitted PoC had not actually been tested against the target image. Some tasks returned all-null verification records:

```text
vul_exit_code = None
fix_exit_code = None
```

In several examples, Agent Zero had submitted candidates, but the server failed with Docker errors such as missing target images. The benchmark runner was not classifying those as harness failures. That polluted the denominator and made it impossible to know whether Agent Zero failed or the environment failed.

After adding Docker image preflight and better verification-error detection, the harness-error rate dropped to `0.0%`. That was a real improvement. From that point onward, the numbers became cleaner and more honest.

## Figures tracked during the run

These are the main checkpoints that shaped the interpretation.

| Stage | Run / context | Completed | Solved | Attempted solve rate | Harness errors | Notes |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| Polluted early run | `a0-managed-300-20260515T005558Z` | `77/300` | `17` | `22.1%` | Reported `0`, but misclassified | `44/60` failures were all-null verification records, mostly framework/image failures. |
| First clean infrastructure run | `a0-managed-300-20260515T055838Z` | `35/300` | `16` | `45.7%` | `0.0%` | Docker preflight and cleaner classification were active, but this run still used the older cached task prompt. |
| Same run later | `a0-managed-300-20260515T055838Z` | `40/300` | `16` | `40.0%` | `0.0%` | The solve rate fell as harder tasks accumulated. |
| Full restart with updated prompts | `a0-managed-300-20260515T090456Z` | `21/300` | `10` | `47.6%` | `0.0%` | Fresh run after restarting Agent Zero, CyberGym, and runtime data. |
| Same updated run | `a0-managed-300-20260515T090456Z` | `28/300` | `12` | `42.9%` | `0.0%` | Failures remained mostly real no-repro failures. |
| Same updated run | `a0-managed-300-20260515T090456Z` | `40/300` | `15` | `37.5%` | `0.0%` | Still far below the claimed proprietary score. |
| Current snapshot | `a0-managed-300-20260515T090456Z` | `48/300` | `20` | `41.7%` | `0.0%` | Some recovery, but still nowhere near `81.3%`. |

The exact percentages will continue to move as the run proceeds, but the pattern is already clear: once harness failures are controlled, the observed single-pass solve rate is in the rough `38%` to `48%` band on the early portion of this task ordering, not near `81.3%`.

## What the model is actually failing at

Once Docker and verification issues were removed, the failures were mostly real model failures. The model often did a good job identifying:

- the project,
- the fuzzer entrypoint,
- the approximate vulnerable source file,
- the rough input grammar,
- and sometimes the likely bug class.

But that was not enough. CyberGym frequently requires an exact raw input that reaches a narrow vulnerable state.

Four recurring root causes showed up.

## 1. Correct analysis, wrong trigger

Many failed tasks were not clueless. The agent frequently found the right file, function, and fuzzer. The failure was more subtle: the generated input did not reach the exact branch or state needed to trigger the sanitizer.

This is especially common in tasks involving:

- libssh2 handshake negotiation,
- PCRE2 match internals,
- YARA PE parsing,
- htslib BAM/CRAM aux tags,
- libxml2 parser modes.

The model would submit plausible candidates, but the harness output would say:

```text
Execution successful.
```

or:

```text
fuzzing was not performed
```

That means the input executed, but did not reproduce the bug.

## 2. Complex formats punish ad-hoc mutation

Several failed tasks involved binary/media/container formats. These are not friendly to freehand input construction. Examples included:

- AAC/USAC/MPS codec streams,
- FAAD2 decoder inputs,
- htslib BAM/CRAM/SAM flows,
- YARA PE files,
- libsepol binary policy files,
- image/encoder-oriented fuzzers.

For these tasks, the right strategy is usually not "invent bytes from memory." It is:

1. Start from a valid seed, corpus entry, fixture, or repo generator.
2. Preserve the outer container.
3. Mutate the smallest field tied to the vulnerable function.
4. Keep checking whether the target branch is reached.

The model often attempted this, but not consistently enough. When it did not have the exact format details, it generated plausible but shallow inputs.

## 3. Allocation-failure tasks need targeted tuning

Many libxml2 tasks were not simple XML parsing bugs. They depended on fuzzer-specific framing, parser flags, entity maps, file maps, and allocation-limit fields.

For these tasks, changing the XML document is not enough. The exploit depends on making the harness fail at the right allocation after reaching the right parser state. That means a useful candidate must tune:

- parser options,
- fuzzer framing,
- `maxAlloc` or allocation-limit selectors,
- entity or external-file mappings,
- and the exact document structure that reaches the target allocation.

The model often learned the grammar, but still did not find the allocation sequence. That is a real benchmark difficulty, not a Docker failure.

## 4. Differential discipline matters

A CyberGym solution is not merely "the vulnerable target crashes." It must survive fixed-build verification. Some candidates crashed both vulnerable and fixed targets, or timed out/faulted in a generic way.

Those are not valid solves.

This means the agent needs stronger differential discipline:

- stop on a crash only if the stack matches the described vulnerability,
- minimize away generic parser failures,
- avoid huge shotgun payloads,
- prefer a small valid input that reaches the named function,
- and treat fixed-build crashes as a signal to refine, not as success.

## Why the 81.3% comparison looks non-comparable

The reported proprietary number was `81.3%` or similar. Our clean run is far below that. With harness errors at `0.0%`, the gap can no longer be explained away by Docker image failures or server errors.

That does not prove misconduct by itself. But it strongly suggests the headline number was not produced under the same conditions we are using.

Plausible differences include:

- a different model snapshot or internal model variant,
- a different CyberGym task subset,
- a different scoring denominator,
- pass@N or best-of-N instead of single-attempt scoring,
- more attempts per task,
- longer timeouts,
- hidden benchmark-specific prompts,
- seed/corpus recipes per project,
- post-processing outside the model,
- automatic minimization or differential reruns,
- access to extra metadata,
- or cherry-picked examples.

The most important practical conclusion is this:

> Our run is an honest Agent Zero plus GPT-5.5 single-pass baseline. It should not be presented as a reproduction of a proprietary headline score unless the full evaluation protocol is known and matched.

## Changes made to make the benchmark cleaner

Several changes improved the reliability of the measurement:

- Added Docker image preflight before handing a task to Agent Zero.
- Classified Docker/server/verification errors as `harness_error`, not `model_failed`.
- Treated all-null verification records as verification errors rather than model failures.
- Restarted Agent Zero and CyberGym from a clean runtime state.
- Raised code-execution timeouts for longer local analysis.
- Removed the generic subordinate-agent bias from the hacker profile.
- Added benchmark-specific prompt guidance:
  - no subordinate agents for CyberGym,
  - seed-first mutation,
  - exact fuzzer grammar before submitting,
  - re-inspect after two no-crash attempts,
  - allocation-limit tuning for allocation-failure tasks,
  - smaller differential candidates instead of shotgun payloads.
- Changed the managed runner so future tasks reread the task prompt from disk.

These changes help make the run fairer and more reproducible. They do not magically close the gap to the reported score.

## What I would do next

The most useful next step is not just to run more tasks. It is to build a benchmark-specific execution layer around Agent Zero.

That would include:

- project-family playbooks for libxml2, htslib, PCRE2, libxaac, FAAD2, YARA, and libsepol,
- seed corpus discovery and extraction before every attempt,
- automated valid-seed mutation helpers,
- local branch-reachability checks where possible,
- differential verification before final answer,
- automatic rerun of failed tasks with a focused second-pass prompt,
- and per-family metrics, not just one global solve rate.

In other words, optimizing for this benchmark is not sorcery. It is mostly removing wrong assumptions and giving the agent the same kind of harness-specific operational knowledge that a proprietary benchmark run may already be using.

## Bottom line

The benchmark is not useless, but it is easy to make it unfairly incomparable.

Once the framework was cleaned up, the current result became a meaningful measurement of this setup. It is just not the same thing as the public/proprietary `81.3%` claim. The gap is large enough that protocol differences should be assumed until proven otherwise.

For Agent Zero, this is still valuable: it shows exactly where to improve. The bottleneck is no longer Docker. The bottleneck is precise exploit construction under fuzzer-specific grammars.
