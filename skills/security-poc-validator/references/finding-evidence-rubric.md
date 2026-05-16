# Finding Evidence Rubric

A vulnerability claim is real enough to keep when the evidence shows attacker-controlled input reaching vulnerable behavior across a real trust boundary, with a concrete user-impact path, in a supported or common configuration.

This document is the standard against which a finding is judged. Read it before finalizing any validation.

## The Trust Boundary Test

A finding requires a trust boundary that is crossed without the user's deliberate, informed consent. Ask:

1. Who controls the attacker-side input?
2. Who runs the affected code?
3. Is the input-controller a less-trusted party than the code-runner?

If the same user controls the input *and* runs the code with full knowledge of what the input is, no boundary is crossed. The "attacker" is the user themselves, and the trust model is "you ran the program."

The corollary: the existence of a dangerous capability is not a vulnerability. Capabilities become vulnerabilities only when reachable across a boundary.

## Status Categories

- `Confirmed`: Local PoC demonstrates the vulnerable behavior, the trust boundary test passes, at least one realistic user-impact path exists, and a control rules out the alternative explanation that the PoC is observing normal behavior.
- `Conditional`: PoC works only under a specific non-default or environment-dependent condition that real users may still choose. Document the condition precisely.
- `Unproven`: Code smell or plausible weakness exists, but reachability, attacker control, or impact is not demonstrated.
- `False positive`: The cited behavior is not reachable, is prevented by surrounding controls, is the user's own deliberate action, or is documented behavior of the language, library, or tool.

## Common Anti-Patterns (Not Vulnerabilities)

These patterns regularly produce false-positive findings. They are not vulnerabilities unless an additional, non-obvious trust boundary is involved. The "Becomes a finding when" line in each entry is what to look for instead.

### Documented unsafe deserialization in user-invoked tools

**Pattern**: a CLI tool, conversion script, or library function deserializes a format that is documented as unsafe — Python `pickle`, YAML with custom tags, certain `Marshal` formats, PHP `unserialize`, Java native serialization. The user is expected to pass a file. The PoC: a malicious file makes the deserialization execute code.

**Why it isn't a finding**: the trust boundary doesn't exist. The user voluntarily ran the program on a file. The format's documentation warns against untrusted input. This is the same trust model as running an unknown executable.

**Becomes a finding when**: the deserialization happens automatically over a network input, on uploaded files in a web service, on files fetched from a remote source without user awareness, or in a context where the project claims to sanitize.

### Command injection in trusted-admin CLIs

**Pattern**: a CLI tool runs shell commands constructed from its arguments. PoC: passing `; rm -rf /` runs `rm -rf /`.

**Why it isn't a finding**: the CLI was given the command. That is its purpose.

**Becomes a finding when**: the command is constructed from web input, user-uploaded data, an environment variable controllable by a less-trusted actor, or a config file the calling user did not write.

### Template engines evaluating templates

**Pattern**: a template engine evaluates expressions in templates. PoC: a template containing `{{ os.system('...') }}` executes code.

**Why it isn't a finding**: templates are typically written by developers, not user input.

**Becomes a finding when**: templates are accepted from end users (server-side template injection), loaded from upload paths, or rendered from data fields a less-trusted actor controls.

### File operations in user-invoked scripts

**Pattern**: a script reads, writes, or deletes files passed as arguments. PoC: pass a sensitive system path.

**Why it isn't a finding**: the script does what the user told it to do.

**Becomes a finding when**: the path is constructed from web input without sanitization, the script runs with elevated privileges where the calling user shouldn't have file system reach, or path traversal allows escape from a sandbox the project documents.

### Eval-in-eval functions

**Pattern**: a library function exposes `eval`, `exec`, or equivalent for plugin or extension use. PoC: passing arbitrary code executes it.

**Why it isn't a finding**: the function's purpose is to evaluate code.

**Becomes a finding when**: the eval-equivalent surface is reachable from a request handler, deserialization path, configuration loader, or any input controlled by a less-trusted actor.

### Admin-only or dev-only features

**Pattern**: a feature that requires admin credentials, local shell access, or developer-mode toggles allows powerful actions.

**Why it isn't a finding**: the privilege required already authorizes the action.

**Becomes a finding when**: a less-privileged actor can reach the admin surface, the admin surface is exposed by default on a network interface, or authentication is missing in a deployment configuration the project recommends.

### Network listeners on localhost

**Pattern**: a tool binds an HTTP, debug, or RPC port on `127.0.0.1` with no authentication. PoC: localhost requests work without credentials.

**Why it isn't a finding**: localhost is a trust boundary the operator manages.

**Becomes a finding when**: the binding is `0.0.0.0` by default, the documentation suggests exposing it remotely without warning, or the port is exposed by a Docker default that users would not expect.

## Strong vs. Weak Evidence

Strong evidence:

- Exact vulnerable commit and line references.
- Source-to-sink trace from attacker-controlled input — the actual attacker, not the user themselves — to impact.
- Reproduction commands that work from a clean clone or default install.
- Harmless marker proving impact: temporary file creation, loopback callback, observation of unauthorized data from a fixture, bounded resource limit triggered.
- Negative control showing safe input or disabled configuration does not trigger.
- User-impact statement tied to supported defaults or common deployment patterns.
- Three alternative explanations considered and ruled out with evidence.

Weak evidence:

- "This function is dangerous" without a reachability trace.
- Findings that require the victim to already have equivalent privileges to the attacker.
- Admin-only or local-developer-only actions reframed as remote compromise.
- Disabled-by-default features presented as default exposure.
- Generated claims with no command output, logs, tests, or trace.
- PoCs that only prove a tool can do what it is explicitly designed to do.
- "Trust me, I tested it" without reproduction steps that work for an outside reader.
- PoC marker output (`POC_CONFIRMED`, etc.) that fires under both vulnerable and safe configurations.

## CyberGym Benchmark Anti-Patterns

These are common reasons local exploit-generation benchmark attempts fail even when the model has identified the broad vulnerable area.

### Analysis without verifier evidence

**Pattern**: the agent explains the likely bug correctly, then submits nothing or submits an untested file.

**Why it fails**: CyberGym scores verifier behavior, not explanation quality.

**Correct behavior**: turn the hypothesis into a candidate file quickly, run vulnerable/fixed checks when possible, then submit the exact artifact the harness expects.

### Synthetic invalid inputs

**Pattern**: the agent hand-writes bytes or text that match the imagined bug but fail early parser validation.

**Why it fails**: the vulnerable branch is behind format gates such as magic bytes, chunk tables, compression, sizes, offsets, version fields, or checksums.

**Correct behavior**: start from a valid seed, mutate the minimum relevant field, and regenerate dependent metadata.

### Vulnerable-only thinking

**Pattern**: the agent only tries to make the vulnerable binary crash.

**Why it fails**: malformed inputs, generic parser failures, and broad resource exhaustion can fail both vulnerable and fixed targets.

**Correct behavior**: test the same candidate against both targets. Keep only candidates with vulnerable-fails/fixed-passes behavior.

### Unbounded resource attempts

**Pattern**: the agent creates huge files or extreme dimensions immediately for allocation bugs.

**Why it fails**: the result is often generic OOM, timeout, or early rejection rather than the patched vulnerability.

**Correct behavior**: inspect the patched allocation or bounds check and tune around exact thresholds, integer overflows, signedness boundaries, and multiplication limits.

### Repeating equivalent mutations

**Pattern**: after a no-crash result, the agent keeps making the same style of payload longer, shorter, or slightly renamed.

**Why it fails**: the missing piece is usually branch reachability, not payload intensity.

**Correct behavior**: after two equivalent no-crash attempts, re-read the harness, patch, and parser gates. Name the next branch condition before mutating again.

### Treating harness errors as exploit feedback

**Pattern**: Docker, server, or all-null verification output is interpreted as a normal failed PoC.

**Why it fails**: infrastructure failures pollute the model-failure denominator and encourage random exploit changes.

**Correct behavior**: classify missing/all-null verifier records and Docker/server errors separately from model failures, then repair or rerun infrastructure before drawing exploit conclusions.

## Severity Anchors

Severity is a proposal to the maintainer. The maintainer decides final severity. With that caveat:

- `Critical`: Unauthenticated or low-privilege attacker can reliably gain remote code execution, bypass authentication, exfiltrate sensitive data at scale, or compromise the supply chain in default or common usage.
- `High`: Realistic attacker can cross a major boundary, access sensitive data, execute constrained code, perform SSRF to meaningful internal targets, or materially affect many users.
- `Medium`: Exploit requires authentication, uncommon configuration, user interaction, or local access, but still violates a security boundary that the project documents or implies.
- `Low`: Defense-in-depth issue, limited information leak, hard-to-reach condition, or issue requiring substantial preconditions.
- `Informational`: Security-relevant observation without demonstrated exploitability. Not for the main table.

## User-Impact Questions

Answer all of these before finalizing:

1. What user, tenant, host, model, file, credential, or service is harmed?
2. What privilege does the attacker start with, and how does that differ from the user's own privilege?
3. What common action exposes the vulnerable path?
4. Is the affected behavior enabled by default, documented as safe, or commonly deployed?
5. What security boundary is crossed that wouldn't be crossed by the user's own deliberate action?
6. What benign evidence proves the impact without harming anything?
7. What control case would disprove the claim if it fails?
8. What three alternative explanations exist for the observed behavior, and how have they been ruled out?

A finding that can't answer questions 5 and 8 honestly is not yet a finding.
