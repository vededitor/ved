# Bundling workflow generation

Rank 951 translates every job constructor and nested helper from the source.
Workflow/job/step structures own their arrays, maps and strings. Constructors
borrow dependency inputs and copy only values needed by an independent job.
`workflowvars` provides the already-translated asset names, tokens and bundle
environment variables. The `Dependencies` type supplies missing runner constants
and step factories; absent required entries return explicit errors.

All eight jobs, dependency/label conditions, timeouts, concurrency, triggers,
platform environment differences, action commit pins, script bodies, upload
paths, missing-artifact policy and nightly branch selection remain local V logic.
The result is an owned workflow representation, not an executed GitHub workflow.
No CI workflow is changed or dispatched. Tests cover both architectures, direct
and dependent jobs, Sentry requirements, bwrap packaging and nightly scripts.
