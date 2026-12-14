# Evaluation CLI translation

The complete production sections of `crates/eval_cli/src/main.rs` are translated
in `evalcli`, including `run_agent` and the event logger after the source's inline
test module. All 18 source functions and 86 production comment tokens are mapped
in `evalcli_translation.json`. The source's introductory output-directory comment
is retained verbatim; the executable option default follows its actual `Args`
declaration, `.`.

`main_entry` creates an owned `ApplicationTask`. The caller drives its `poll`
method from the native executor until ready. `AgentRun` and `ModelWait` likewise
retain their arguments and native future handles across pending polls. The
`Host` interface supplies the still-missing filesystem, environment, GPUI,
settings, registry, provider authentication, project, worktree, agent, ACP and
database operations. Every operation is required; production source-local logic
has no dummy success implementation. Test adapters are confined to the test
file. A full native evaluation executable needs a real `Host` implementation.

Host settings updates must flush GPUI global-observer effects before the next
poll. Provider overrides are applied in separate stages, every provider's
authentication starts before any authentication is awaited, and all
authentication tasks finish before model discovery. The provider override
strings remain owned until agent settings have been rebuilt; the settings
replacement preserves both provider blocks. Discovery authenticates the chosen
provider, waits up to 30 seconds in 100-millisecond intervals when needed, and
preserves Anthropic alias/date matching and exact-model precedence.

The native handle implementation is shared with `lsplogstore`: real `sync.arc`
strong and weak owners wrap a required final-release callback. A native task's
last release must cancel and dispose its native future. `Model.clone` increments
the native owner count, and `Model.native` returns a lifetime-bound borrow.
Event subscriptions own weak thread handles to avoid a subscription cycle. The
termination flag uses a shared `arc.Atomic[bool]`; installing a signal handler
transfers an explicit clone. Borrowed Rust string slices used to create pending
tasks become owned V strings, so executor scheduling cannot outlive a caller's
stack frame. Repeated optional-string reads use borrowed accessors that return
explicit copies rather than consuming the stored option.

`Host.now_ns` provides monotonic elapsed time for the result duration;
`Host.now_ms` supplies model-discovery deadlines. `start_timeout` receives the
original `u64` seconds, avoiding an intermediate millisecond multiplication.
Canonicalized native paths are supplied by the Host. The translated component
prefix check ensures a sibling such as `/repository` is not mistaken for a
child of `/repo`.

The run loop preserves completion-before-signal-before-timeout selection,
100-millisecond signal checks, awaited cancellation, error contexts and exit
codes. The completed thread supplies assistant-turn and tool-call counts; native
cumulative usage takes precedence over the ACP fallback. The fallback copies
input/output tokens only, as in the Rust source. Conversation export performs
the second database conversion after markdown output. Artifact failures are
logged without replacing the agent outcome. Optional result fields are omitted,
cache counters appear only when nonzero, and tool keys are sorted.

`parse_args` supplies the source's argument values/defaults without importing
Clap. Native process startup can parse with this helper or supply an `Args`
value from its own CLI adapter. `log_acp_thread_event` implements every original
event branch over typed snapshots; the Host owns native markdown extraction and
debug-format details. The behavior suite exercises instruction handling,
settings/authentication ordering, model discovery and aliases, worktree paths,
the completion/cancellation race, errors, statistics, JSON output and event
logging. Ownership fixtures cover model and signal-flag moves, a borrowed native
owner escaping its scope, and legitimate shared ownership.
