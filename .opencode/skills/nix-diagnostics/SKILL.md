---
name: nix-diagnostics
description: Diagnose NixOS or Home Manager rebuild warnings, evaluation or build failures, unexpected effective options, and upstream module migrations. Use for Nix configuration provenance and generated configuration; use diagnosing-bugs for hard runtime or performance cases.
---

# Nix diagnostics

## Boundaries

Start by restating the target, exact symptom, and preservation invariants. Ask only
when those are ambiguous. Classify the symptom before investigating:

- **Warning:** evaluation may exit zero; identify the warning-producing evaluated output.
- **Evaluation failure:** the module graph or an asserted value cannot evaluate.
- **Build failure:** evaluation succeeded, but a derivation cannot build.
- **Runtime failure:** a built configuration behaves incorrectly; use
  `diagnosing-bugs` for hard or performance-sensitive cases.

Successful evaluation proves neither a successful build nor correct runtime behavior.

Never read, traverse, edit, or invoke tools for secrets, SOPS, Age keys,
or credentials. Use redacted artifacts; stop and ask the user for private-input or
credential handling. Do not deploy or activate configurations (`switch`, `build`, `boot`,
`test`, or deployment wrappers), update locks, stage, commit, or change unrelated
files. Prefer minimal scalar assertions over dumping derived environments or full
configurations.

## 1. Establish the baseline

Choose the exact target and smallest command that reaches the reported symptom in
its real evaluation context. Capture its exit status and only the bounded stderr
needed to identify the diagnostic. Warnings can coexist with exit zero. If Nix
laziness hides the warning, force the evaluated output that produces it rather
than treating a shallow attribute lookup as a baseline.

Separate diagnostics caused by the target from unrelated diagnostics, and record
which category each belongs to. Private flake inputs may block evaluation; report
that boundary rather than substituting, fetching, or exposing their contents.

**Complete when:** the target, command context, exit result, exact symptom, and
preservation invariants are recorded, or the blocking private input is explicit.

## 2. Trace provenance, not error text

Treat literal error messages as evidence, not a repair recipe. Trace the value
from local declaration through imports, generators, and pinned upstream modules to
the effective configuration. Distinguish declarations from effective values; when
relevant, inspect module definitions, merge priority, and the winning source.
Every claimed cause needs exact `file:line` provenance.

For independent questions, send exactly two read-only briefs in parallel:

1. `argus` owns local declarations, imports, effective graph, pinned-module
   provenance, definitions, and priority.
2. `zephyr` owns version-matched official documentation only.

Each self-contained brief carries the target, version, exact symptom, known checks,
invariants, applicable safety restrictions, and required `file:line` or source-URL
evidence. Load a product-specific skill (for example, `opencode`) before delegating
documentation when required. The orchestrator challenges each answer against the
baseline and source evidence; an answer without provenance is a candidate, not a
finding. If delegation is unavailable, perform read-only work yourself when
permitted. Public-doc lookup must not include repository or private-input data.

**Complete when:** local and upstream paths explain the effective value, or the
remaining unknown is named with the evidence needed to resolve it.

## 3. Test a falsifiable candidate

State the candidate cause and predicted observable effect: “If X produces Y, then
changing Z in this evaluation context will make Y disappear while A remains.”
Prefer an in-memory override or the smallest non-mutating check before editing.
Compare baseline and candidate actual behavior, including every preservation
invariant.

Do not apply `lib.mkForce { }` as a generic warning fix: an empty forced attrset
can remove generated artifacts. Likewise, disabling a generator can remove desired
output. Justify merge priority and blast radius from the effective graph.

**Complete when:** a candidate is falsified, or observed behavior confirms its
prediction without violating the stated invariants.

## 4. Change only with authority

For advice-only requests, provide a read-only recommendation. Explicit
implement/fix authorization permits the smallest edit; do not request redundant
approval. Ask before architectural, destructive, or scope-expanding changes.
Preserve pre-existing diffs.

If implementing, one `heracles` agent owns the change. Verification and review
follow in the next step.

**Complete when:** the diff is minimal, scoped, authorized, and pre-existing work
is intact.

## 5. Verify the failure stage

Re-run the exact baseline and candidate checks. For an evaluation failure or
warning, force the same warning-producing output. For a build failure, run a
non-activating build matching the failed derivation; evaluation alone is
insufficient. For runtime claims, use a non-activating, target-specific check or
state that runtime remains unverified. Format only task-modified files and inspect
the relevant tracked and untracked diff while preserving pre-existing changes.

After the scoped verification passes, request an independent `cerberus` blocker
review of the finished verified diff. Never review an unfinished diff in parallel.
If an independent review cannot run, disclose that limitation.

**Complete when:** checks demonstrate the symptom result, preservation invariants,
and any unverified stage is explicit.

## Report

Report the concrete cause with `file:line` path, exact checks and results, changed
files (if authorized), preservation results, and limits. Never paraphrase an
unrun check or invent completed work.

For a warning from a local setting already migrated but still injected by an
upstream integration or theme generator, read
[the OpenCode/Stylix historical example](references/opencode-stylix.md). It is
version-specific provenance, not a copyable override.
