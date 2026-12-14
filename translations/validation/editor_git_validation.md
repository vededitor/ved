# Editor Git validation

This document, `editor_git_validation.json`, and `editor_git_freeze.json` describe the original validation baseline before the follow-up source-fidelity changes. The current follow-up checks and exact changed-source hashes are recorded separately in `editor_git_revalidation.json`. The historical binary hashes and resource totals below are not evidence for a later source revision.

The complete translated module compiles with actual V `-ownership`, including all otherwise-unused production bodies. Source records cover117 function bodies, one renderer interface declaration, 146 comments, 20 macros, 181 production closure sites, two excluded test closure sites and eight derives. Only the two explicit conditional test helpers are excluded; the production suffix remains compiled.

## Behavior and lifetime regressions

Twelve behavior groups run with thirteen lifetime cleanup checkpoints. Each cleanup checkpoint requires no live native resources and exact cumulative acquisition/final-release equality. The final totals are 162 native acquisitions and 162 final releases. The separate positive ownership executable acquires and releases two native resources.

| Group | Concrete risk checked |
|---|---|
| Native identity and lifetime | Real Arc clone counts, original Weak identity, final expiry and service retention. |
| Resolution and restore | Consecutive groups, first exact base match, capability asymmetry, unstage-before-transaction, retained complete selection snapshot, distinct single-hunk dispatch, ordered addon-status short-circuit and project fallback. |
| Hunk boundaries/display | Deleted adjacency, deduplication, excerpt short-circuit, both input BiasLeft conversions, folded output and strict navigation wrapping. |
| Review state/rendering | Overlay reuse, Unicode trim, clear-editor dispatch, resolved-key grouping, blank confirmation, subscriptions, edit/display UI branches, line ranges, orphan cleanup and missing-ID refresh fallback. |
| Stage continuation/save boundaries | Save starts before task dispatch, navigation is immediate, save remains pending, fresh snapshot after completion, failure propagation, nonempty-selection suppression and distinct Editor::save. |
| Restore sentinel/read-only | Exact whole-file created sentinel, remaining empty ranges and source read-only guards. |
| Expired action target | Weak target failure logs and returns without self fallback. |
| Blame scheduling/cancellation | Static blame, scheduled ignore-timeout display, existing popover state, hide cancellation, timer pending/resume, inline disable and historical singleton guard. |
| Blame observers/actions | Delayed generated-entry observation, observer removal, pixel/bounds position, active entry and revision/commit actions. |
| Permalinks | Explicit newest reversed selection distinct from all-selection order, first excerpt, both base-point conversions, clipboard and logged type-specific failure toast. |
| Joined tasks | All native child tasks are created before polling, out-of-order readiness preserves result order, completed Task releases strong editor while its wrapper remains alive. |
| Owning controls/derives | UI callback strong captures, focus ownership, pending alpha, disabled restore, active-variant equality and native-assisted exact Debug composition. |

The source and adapter guides explain full native selection metadata, snapshot ownership, disabled-event behavior and callback/executor cancellation obligations. Test adapters exercise those boundaries deterministically; they do not run real Git commands, contact repositories or create GUI windows.

## Required gates

- Full all-body native shared build plus mapped-symbol presence.
- Directly compiled behavior executable with guarded-diagnostic rejection.
- GCC AddressSanitizer behavior executable, with invalid-access/free checks and independent 162/162 native balance.
- Eight exact-location negative ownership fixtures: native, weak, editor, callback, task and comments moves; live whole-owner borrow; reassignment while borrowed.
- A compiled and executed positive clone/borrow/consume/parent-retention/weak-expiry control with 2/2 native balance.
- Formatting verification, executable example and exact-source record regeneration.

`editor_git_validation.json` records the final logs, exact tested binary hashes, compiler pin, counts and gate results. `editor_git_freeze.json` hashes every module/example source, ownership fixture and per-module script. No source changes occur after that freeze without rerunning the relevant gates and updating the record.
