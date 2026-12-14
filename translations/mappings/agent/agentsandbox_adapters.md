# Agent sandboxing translation

`agentsandbox` translates rank 271, `crates/agent/src/sandboxing.rs`, at Zed
revision `1ee5d079e0c70319134f3579db345be210b808bb`. All 29 production functions
and 222 original comment tokens are mapped in `agentsandbox_translation.json`.
Inline Rust tests are excluded in accordance with `top400.txt`.

## Translated behavior

The module implements worktree writable-path collection, Git metadata path
collection and deduplication, layer selection and union dispatch, protected-path
capture, persistent and thread policy construction, platform/feature/project
availability, shell selection, request escalation, authorization coverage,
canonical subtree and host-pattern pruning, database conversion, fallback
grants, and effective per-command permissions. Persistent unsandboxed settings
remove the sandboxed tool surface; an explicit command request is covered only
by the thread's corresponding approval. Fallback grants remain distinct.

Network and filesystem approvals are checked independently. Host grants are
unioned across thread and persistent settings. Writable grants compare their
approval-time canonical targets, and an unrestricted write grant does not bypass
network authorization. Effective once-only grants do not mutate thread state.
Invalid persisted hosts are logged and skipped. Failed native write-grant
reopens are logged and omitted; protected capture failures are silently omitted
as in the source. Native policy construction and enforcement remain external.

## Missing-module contracts

`Services` is the required typed placeholder for imported `sandbox`,
`http_proxy`, `util`, filesystem, shell, environment and logging operations.
Implementations must preserve the pinned sibling APIs: validated host parsing
and subsumption, native component-aware path containment and joining, verifying
reopen of approval-time identities, minimal canonical location covers, sandbox
policy union, and protected-path attachment. The interface has no production
success defaults. The behavioral fixture supplies controlled implementations;
it does not purport to enforce an OS sandbox.

`Project` and `App` are owning snapshots of the imported project/entity/settings
state. The native adapter must obtain them under the relevant GPUI read borrow.
`GrantedWritePath` preserves requested and optional canonical paths separately.
`DbSandboxGrants` mirrors the sibling database record and keeps all six persisted
fields; native serialization connects it to that database representation.
Shell selection receives an explicit platform to exercise all platform
branches, while fallback recording is available at runtime only on Linux and
Windows, matching the source's compile-time availability.

## Ownership

Requests, policies, layers, arrays and database records are owning V values.
Layer merge and protected-path attachment consume their input policies. State
mutation uses exclusive `mut` borrows; read methods borrow their receiver.
Host-pattern and canonical-path projections have explicit apostrophe lifetimes.
Rust clones become explicit V clones, while native filesystem identities use
real `sync.arc.Arc` shared owners. Their last owner calls the mandatory native
release callback through `NativeLocation.drop`; a Weak identity cannot keep the
captured location alive. The external enclosing thread/entity layer supplies
the source's shared `Rc<RefCell<ThreadSandboxGrants>>` container.

The Windows shell branch has its own helper scope. This prevents the current
upstream compiler from emitting two cleanup operations for the same owned shell
header across a nested return branch, while preserving source branch decisions
and moves. The compiler source remains unmodified.

## Validation

Run `python3 scripts/validate_top400_batch5.py --module agentsandbox` with
`V_COMPILER` set to `build/toolchain/v/v` after refreshing the toolchain through
`scripts/update_v.sh`. The gate verifies the source blob, all function mappings
and exact comments, builds every declaration with `-ownership -gc none
-no-skip-unused`, executes behavioral tests, checks intended move/lifetime
rejections and runs an imported positive ownership control. Behavior groups
cover permission unions and boundaries, all shell branches, database recovery,
once-only versus standing approvals, policy construction, fail-closed reopen,
and exact native release counts.
