# Visual test runner: native boundaries and ownership

This module translates `crates/zed/src/visual_test_runner.rs` at
`1ee5d079e0c70319134f3579db345be210b808bb` (rank 85). All 3,601 lines are production
scope: these visual scenarios are the runner's behavior, not excluded unit tests.
The inventories map 30 functions, 352 comments, 101 macro invocations, 225 closures
and the `Clone` derive. Original comments have an exact ledger; adapted comments
accompany their V implementations. Rust strings embedded as sample source files
remain unchanged because they are screenshot fixture data.

## What executes in V

V controls initialization order, temporary fixture creation, Git argv invocation,
workspace/window construction callbacks, every scenario transition, deterministic
clock advances, screenshot names, image comparison, baseline selection and writes,
summary accounting, early errors, and cleanup ordering. It also builds all three
render-description trees, including every callout and thread item.

The runner has twelve scenario groups and twenty-four screenshot captures. The
source's diff-review body has eight captures despite its introductory comment
listing three states. The tool-permissions case deliberately captures only: it
ignores `UPDATE_BASELINE`, ignores capture failure, logs image-save failure, and
returns `Passed`. Other cases propagate image-comparison failures. Duplicate-name
sidebar cases close their window before propagating a screenshot failure; the
other cases preserve their source's early-return behavior.

## Native integration contract

`NativeApi` provides capture-free function pointers. The actual Metal/GPUI context,
Zed sibling entities, image codec, and deterministic executor are external
integration points. The default callbacks explicitly report missing primitives;
there is no synthetic renderer or fabricated successful screenshot.

| Contract | Required native behavior |
| --- | --- |
| `create_context` | Construct `VisualTestAppContext` with `current_platform(false)`, real `Assets`, and the deterministic dispatcher. |
| `configure_logging` | Initialize the source's Info-level logger. |
| `perform` | Execute exactly the selected `Operation`; borrow the request only during the call. Native creation operations return one owned native reference. Lists and lookups return borrowed IDs; V calls `retain_handle` before keeping such an entity. |
| `open_window` | Receive owned `OpenWindow`, create the native window with origin `(0,0)`, focus/show false, consume `request.build_root(window_id)` once, and install its returned root. Its private builder remains borrowed inside the consumed envelope until construction completes. |
| `start` / `wait` | Start one requested external future and run it through foreground `block_test`. Copy native argument values before returning; the V `Task` retains actual strong and weak capture payloads until completion. |
| `cancel_task` / `release_task` | Cancel unfinished native work and release its ticket exactly once. A failed wait still completes the task and releases its ticket. |
| `retain` / `release` | Retain/release real native strong references. Newly created resources start with one reference. |
| `downgrade` / `upgrade` / `release_weak` | Manage real native `WeakEntity` leases; successful upgrade returns one strong reference and fails after native entity death. Weak references do not retain the entity. |
| `open_external_thread` | Own the supplied shared `StubAgentServer` reference for the sibling AgentPanel; its connection and server identity remain live through real Arc leases. |
| `install_prompt` | Own `PromptAction` in `StubAgentConnection`; consume it once on the next prompt, calling its V `run` method to upsert the actual captured tool call. |

`Request` is typed by `Operation`; these are sibling API primitives, never
"run this scenario" requests. Rendering primitives consume `RenderView`, whose
labels, styles, values and children were already chosen in V. `new_workspace`
receives a real native window ID from `WindowBuilder`; it is not invoked before
the window exists. The special multi-workspace case builds both workspaces before
constructing the root to preserve the source's protection against reentrant reads.

Panel loading first resolves the actual root workspace using `window_workspace`,
then creates a native weak workspace lease. The load request also carries the window
ID for the native `AsyncWindowContext`; it must not retain a strong workspace.
The ordinary caller's window remains live during the synchronous `block_test`.

The source's `PaneSearchBarCallbacks` global requires the sibling constructor,
toolbar attachment and action wrapper. `install_pane_search_callbacks` installs
those named primitive callbacks. `init_subsystem` initializes only the named sibling
subsystem; it does not perform the V runner's ordering or branching.

## Ownership

Build with unmodified V `-ownership`. `Host`, `Handle` and `AppState` use real
`sync.arc.Arc` owners. Strong handle clones share their allocation; the final owner
releases the native reference and then its host lease. `WeakHandle` shares an
Arc-backed native weak lease without retaining a strong entity. Its upgrade follows
the native entity's lifetime, rather than the lifetime of a temporary V wrapper.

`Task` is unique `Owned + Drop`; it retains the complete `Request`, cancels only
unfinished work, and releases the ticket on both success and failure. `WindowBuilder`
and `PromptAction` are `Owned` without `IClone` and are consumed by their callbacks.
`OpenWindow` consumes its entire envelope before borrowing the private construction
payload. This avoids partial-field cleanup in the pinned compiler. Shared handle
arrays clone each Handle explicitly. The prompt request receives an independent
ToolCall clone while the consumed action remains its sole original owner.
Image buffers, render trees, tool content, saved thread fixtures and request snapshots
own independent storage. Read-only algorithms use explicit `&` parameters. No unsafe
blocks, raw-pointer ownership substitutes, or ownership-checker exemptions are used.

The image asset is an external fixture dependency, provided as the original bytes
from `crates/zed/resources/app-icon.png`. An empty asset causes an explicit error
before running the image scenario. ACP content remains losslessly encoded data from
the sibling protocol; V validates the content variant and preserves all locations.
`SavedThread` represents the source's empty/default database fixture fields; the
native adapter constructs the sibling schema's corresponding empty/default values.

## Running and checking

`runner_main(api, embedded_image)` is the native launcher's entry point and returns
an exit code. On macOS it sets `ZED_STATELESS` before initializing logging, creating
fixture files or constructing the context. On other platforms it prints the
source's unsupported-platform message and returns 1. `VISUAL_TEST_OUTPUT_DIR`,
`CARGO_MANIFEST_DIR`, and the presence of `UPDATE_BASELINE` have source semantics.
The native launcher should use the returned exit code. V panics terminate execution;
V has no Rust `catch_unwind`, so the source's panic-specific log trampoline is not
recreated. Ordinary result errors retain contextual messages and return failure.

```sh
V_COMPILER=/path/to/v/v_ownership scripts/test_visual_test_runner.sh
V_COMPILER=/path/to/v/v_ownership python3 scripts/check_visual_test_runner_ownership.py
python3 scripts/record_visual_test_runner_translation.py /path/to/visual_test_runner.rs
python3 scripts/audit_ranks_81_83_85.py /path/to/pinned/zed --module visualtestrunner
```

The behavior tests use an explicit mock native backend and assert all capture names,
scenario accounting, image tolerance/alpha/dimension rules, baseline failure behavior,
render fixture contents, cleanup order, and resource/task destruction. They do not
establish actual Metal rendering or upstream PNG baseline equivalence. Those require
a macOS native adapter, the original image asset, and the pinned baseline fixtures.

The mock uses direct cloned map lookups rather than clones of temporary optional
array expressions: the latter caused premature array cleanup in the pinned ownership
compiler. These syntax accommodations preserve the actual resource-release assertions;
no compiler checks or sanitizer diagnostics are suppressed. Git executable lookup
uses a direct owned PATH walk before spawning, avoiding a separate stdlib shared
suffix-array cleanup defect while preserving argv execution.
