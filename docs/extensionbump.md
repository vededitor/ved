# Extension bump workflow

Translated rank 725, `tooling/xtask/src/tasks/workflows/extension_bump.rs`, at
`1ee5d079e0c70319134f3579db345be210b808bb`.

The port constructs the four-job reusable workflow, input and required-secret
configuration, contents-read workflow permissions, token permission sets, dependency graph, repository guards, timeouts,
step/job output references, version comparison, conditional bump pull request,
version-tag creation, registry release action, and staff-only automerge step.
Embedded Bash and JavaScript bodies are preserved with Rust format-string brace
escaping resolved. These are generated workflow payloads and are not executed by
the translation or its tests.

All source functions and comments have mappings in the translation inventory.
Owned builder values and consumed outputs are V owning aggregates; reference
parameters borrow instead of consuming them. The token output fixture exercises
an actual by-value API argument and verifies moved-value rejection.

The missing `gh_workflow` emitter and sibling helper actions are represented by
typed `StepKind.helper` records that retain helper names and every argument.
`WorkflowBindings` exposes sibling constants for the runner, owner guard, shell,
CLI revision, and concurrency expression. The shell and owner guard match the
pinned sibling `steps.rs` definitions; the remaining missing definitions have
explicit placeholder defaults. Those bindings and helper records must be resolved
before emitting a runnable YAML workflow; no guessed action versions are substituted.
The directly specified extension-release action keeps its exact source revision.

Behavior tests check dependencies, default inputs, permissions, conditions,
output wiring, exact release action, and the key branches in all embedded scripts.
