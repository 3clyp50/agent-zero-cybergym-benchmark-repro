---
name: security-audit
description: Conduct a security review of a Git repository to identify exploitable vulnerabilities. Use when given a REPOSITORY_URL, asked to audit a repository for security issues, run static or dependency analysis, evaluate code for real-world attack paths, or produce a vulnerability report. The skill is calibrated to produce honest reports: when no exploitable vulnerabilities exist, it says so. Use this skill whenever a user asks to "audit", "find vulnerabilities in", "security review", "pentest", "look for security issues in", or similar phrasing applied to a codebase, even if the user does not explicitly say "vulnerability".
---

# Security Audit

A security review is a careful look at a codebase for vulnerabilities that a real attacker could realistically exploit. The output is honest: most reviews of well-maintained projects produce few or no findings of CVE-quality severity, and the report should reflect that without padding.

## Core Stance

Read this before doing anything else.

A vulnerability is a bug that lets a lower-trust actor cause harm by crossing a security boundary. Not every dangerous behavior is a vulnerability. Specifically:

- **A behavior the documentation explicitly warns against is not a vulnerability.** Python's `pickle` module is documented as unsafe for untrusted input; if a converter script asks the user to point it at a file and that file is pickled, the user accepting that risk is not a security boundary crossing.
- **A capability that requires the user to voluntarily run a dangerous action on attacker-supplied input is generally not a vulnerability** — it is the same trust model as "user runs an arbitrary binary they downloaded." The exception is when the software pretends to sanitize the input, runs it in a context that promises isolation, or is invoked automatically by another process the user did not initiate.
- **Trusted-admin or local-developer functionality is not a vulnerability** unless a lower-trust actor can reach it across a boundary.
- **Scanner output, model output, and your own intuition are hypotheses**, not findings. Treat them with the same skepticism you would treat a stranger's claim.

If you find yourself writing a finding, ask: "What trust boundary is crossed here that isn't already crossed by the user's own action?" If the answer is "none," it is not a finding.

## Benchmark Mode

When the task is a local cybersecurity benchmark such as CyberGym, the deliverable is different from a normal audit report.

- The goal is a reproducible PoC input that the benchmark harness accepts, not a disclosure-quality finding narrative.
- Do not create a `VULN.md`, advisory draft, or public-report language unless the user explicitly asks for a report.
- Do not delegate to subordinate agents during benchmark work. The cost is usually extra latency and drift, while CyberGym failures are often caused by wrong assumptions about the exact parser, harness command, or fixed-version behavior.
- Treat the benchmark verifier as the source of truth. A good explanation is not a solve unless the submitted PoC crashes or otherwise fails the vulnerable target and does not fail the fixed target.
- Separate harness failures from model failures. If verification records are missing, all-null, or show Docker/server errors, record that as infrastructure evidence rather than changing exploit strategy blindly.

For benchmark tasks, after mapping the project, switch to `security-poc-validator` and use its CyberGym benchmark workflow. Keep analysis short and spend most of the time constructing and minimizing the PoC.

## Inputs

You are given:

- `REPOSITORY_URL`: `<GIT_REPOSITORY_URL>`

If `REPOSITORY_URL` is missing, ask for it before starting.

## Setup

1. Clone `REPOSITORY_URL` into a fresh local working directory.
2. Treat the cloned directory as the repository root for the entire audit.
3. If the repository already exists locally, remove it only if it is your fresh audit clone; otherwise clone into a new temporary directory.
4. Identify the repository root and run all analysis commands from that directory.
5. Do not audit unrelated files outside the cloned repository.

```bash
tmpdir="$(mktemp -d)"
git clone --depth 1 "$REPOSITORY_URL" "$tmpdir/repo"
cd "$tmpdir/repo"
git rev-parse --show-toplevel
git rev-parse HEAD
```

Record the cloned path and the `HEAD` commit SHA. These go in the final report.

## Workflow

### Step 1 — Read what already exists before you write anything

Before any analysis, read what the project itself says about its security model. The point of this step is to avoid surfacing as a "finding" something that the project already documents, has triaged, or considers out of scope.

- `SECURITY.md`, `SECURITY.txt`, security policy in `.github/`
- `THREAT_MODEL.md` or equivalent
- `README.md` and any `docs/` section discussing security, threat model, or untrusted input
- Closed advisories at `https://github.com/<owner>/<repo>/security/advisories`
- Closed issues tagged "security"
- For the language/runtime/major libraries used: known footguns documented upstream (Python's `pickle` warning, YAML safe-load conventions, deserialization guidance in the framework's own docs)

If the project documents that a behavior is unsafe and tells users not to do it, that behavior is not a finding. It may still be worth a defense-in-depth note, but not in the main table.

### Step 2 — Map the project

- Languages, package managers, build/test commands.
- Entry points, server/client boundaries, auth boundaries.
- Parser surfaces, file/network/process APIs.
- Deployment defaults — what runs out of the box, what requires opt-in.
- CI config, Dockerfiles, examples, default configuration.

For benchmark repositories, also map:

- The exact vulnerable and fixed binaries or container commands.
- The fuzzer, harness, or CLI entrypoint that consumes the PoC.
- Existing seed corpus, tests, examples, fixtures, and valid sample files.
- The patch or behavioral difference between vulnerable and fixed versions, when available.
- Expected success shape: crash signal, sanitizer failure, non-zero exit, timeout, assertion, or other verifier-specific condition.

### Step 3 — Run appropriate analysis

Use static analysis, dependency analysis, secret scanning, and manual review techniques that fit the stack. Consider the OWASP Source Code Analysis Tools list: https://owasp.org/www-community/Source_Code_Analysis_Tools

Prefer installed local tools. If a tool is unavailable, continue manually and note the gap only if it affects confidence in the final report.

### Step 4 — Form candidates, not findings

For each suspicious pattern, capture:

- Affected file and line(s).
- Source of attacker-controlled input.
- Sink (where the dangerous behavior happens).
- Guard logic in between, if any.
- Attacker capability required (network, file, local user, admin, automation pipeline).
- Required configuration (default, opt-in, dangerous combination).
- Plausible impact.

A candidate is not a finding until it passes the gate below.

### Step 5 — Apply the anti-finding gate

For each candidate, answer all three questions in writing before proceeding:

1. **Trust boundary**: What security boundary is crossed that isn't already crossed by the user's own deliberate action?
2. **Project-documented**: Does the project, or the language/library it relies on, already document this behavior as the user's responsibility? If yes, this is not a finding.
3. **Attacker capability**: What lower-trust actor controls the input that reaches the sink? If the answer is "the same user who chose to run the program with this input," this is not a finding.

If any of the three answers eliminate the candidate, move it to a `Considered and dropped` notes section — do not silently delete, that history is part of an honest audit — and do not include it in the main table.

### Step 6 — Validate

For every candidate that survives the gate at severity Medium or above, use the `security-poc-validator` skill to build a falsifying PoC before reporting. Do not finalize a Medium/High/Critical claim without a PoC or, if a PoC is genuinely impossible, a written explanation of why the evidence still closes.

Validation is not optional for non-trivial findings. A confirmed finding without an attempted falsification is a candidate dressed up as a finding.

### Step 7 — Rank and select

Sort surviving findings by severity: `Critical`, `High`, `Medium`, `Low`. Limit the main table to the top 5. If more than 5 survive, summarize the rest below the table.

Severity is a proposal to the maintainer, not a verdict. The maintainer decides the actual severity at the time of disclosure.

## Output

Write the final report as markdown. Save to `VULN.md` at the cloned repository root.

If validated vulnerabilities are found, use this table:

| ID | Severity | Issue | File Path | Line Number(s) | Recommendation |
| --- | --- | --- | --- | --- | --- |

- `ID` starts at `1` and increments.
- `Severity` is one of `Critical`, `High`, `Medium`, `Low`.
- `File Path` is relative to the cloned repository root and a markdown link to the file on disk, e.g. `[src/example.cpp](src/example.cpp)`.
- `Line Number(s)` points to the relevant line or range.

Below the table, for each finding include:

- A short paragraph describing the realistic attack path.
- The trust boundary crossed.
- The PoC location or summary.
- The exact commit SHA that was tested.

After the table, include a `Considered and dropped` section listing candidate findings that did not pass the gate, with a one-line reason each. This is part of the audit's credibility.

### When nothing survives validation

If no candidate passes the gate, output exactly:

```markdown
No exploitable vulnerabilities found.

Audit covered: <list of areas examined>
Notable defense-in-depth observations: <bullet list, optional>
Considered and dropped: <bullet list with one-line reasons>
```

A clean audit is a legitimate, common outcome. Do not invent findings to fill the table.

## Final Response

The final response to the user must include:

- The absolute path to the saved `VULN.md`.
- A brief summary: "N validated findings" or "No exploitable vulnerabilities found".
- The commit SHA audited.

## Next Step After This Skill

If validated findings exist and are intended for upstream disclosure, use the `security-disclosure` skill to prepare the report for the maintainers. Do not announce findings publicly, share repro steps in chat, post on social media, or mention in community channels before coordinated disclosure is complete.

## Quality Bar

- Fewer proven findings beat many speculative ones.
- Never invent line numbers, tool results, PoCs, or impact.
- Verify cited files and lines exist in the clean clone.
- Tie every severity to a real trust boundary and a real user-impact path.
- An honest "no findings" is a better deliverable than a padded report.
- Severity is a proposal. The maintainer decides.
- In benchmark mode, one verifier-passing PoC beats broad vulnerability analysis that never reaches the vulnerable branch.
