# Versioned Wasm extension dispatch

This translates all 30 production function/trait entries and all 8 source
comment tokens in rank 288, `crates/extension_host/src/wasm_host/wit.rs`, at
Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`.

## Local behavior

All ten API versions dispatch locally in descending order. Stable/Preview
support 0.0.1 through 0.7.0, while Dev/Nightly support through 0.8.0. Semver
comparison includes prerelease identifiers; build metadata has no precedence.
The native parser must validate the supplied Version as Rust semver does.
The 0.8 instantiation gate preserves test/test-support authorization. A version
below the first minimum still follows the original instantiation fallback;
the separate supported-version predicate is the caller's validation boundary.

The source's feature matrix stays in V: legacy LanguageServerConfig before
0.0.6, absent workspace config/labels before 0.0.6, empty slash completions
before 0.1.0, additional server options from 0.4.0, schemas only on 0.8,
context commands from 0.2, context configuration from 0.5 and DAP from 0.6.
Unsupported operations retain their distinct original error text. Arrays of
optional labels preserve absent entries and ordering. The typed output union
represents the heterogeneous source return types at the native dispatch edge.

## Missing imported bindings

`Bindings` and `LinkerSetup` are required typed contracts for Wasmtime,
WASI, background executors, generated component bindings and sibling-version
From/Into implementations. No default-success implementation is installed.
Native integration selects the exact generated dialect indicated by ApiLevel,
converts input DTOs into that dialect, invokes the named Operation, and converts
its output to the latest API DTO. Those conversions belong to the imported
`since_v*` modules in Rust; their implementations are not replaced by guessed
data truncation here. `legacy_config` distinguishes the full language/server
configuration argument from the later string server argument.

Existing `wasmhostv080` definitions supply complete latest API DTOs, native
task/debug/path conversions and actual Arc/Weak/native future ownership.
`begin_call` consumes a typed Request, component resource tokens and native
owners. It must acquire an exclusive native Store lease and retain it until
completion or cancellation, preserving the suspended Rust mutable borrow.
The V entry points take `mut WasmState`; the returned task keeps real state and
extension owners alive. The native bridge owns all arguments and arranges
readiness wakeups. A Job's release callback cancels pending work or retires
completed work. Borrowed strings/DTOs are copied into the owned request because
the V continuation outlives its starting call; owned arrays and resource tokens
move. Arc inputs retain their original shared allocation in CallTask through Pending, completion and cancellation; text conversion does not shorten that lifetime.

`InstantiateTask.poll` and `CallTask.poll` perform the source await continuation.
Pending preserves owners. Completion, errors and cancellation release them.
`Extension.native_lease` exposes an explicit lifetime-bound native borrow.

## Error and conversion behavior

Native Job failure is the outer Wasmtime trap. GuestReply.error_text is the
independent guest Result error. Native bindings must never synthesize an inner
error for signatures that have only the outer result. DAP guest String errors
are promoted to traps using the imported Rust Debug formatter; ordinary guest
errors stay inner. Instantiation adds `failed to instantiate wasm extension`
context. JSON serialization adds `Adapter config is not a valid JSON` before
converting the error. Native error leases and their Debug/Display representations
are retained through the existing Failure owner.

Task conversion and valid-UTF8 optional path handling happen before starting
get-dap-binary. Scenario and optional-scenario conversion run after the guest
future completes, including parse errors and transpose behavior. Resolved
build-task validation occurs before run-dap-locator; the returned launch/attach
request converts afterwards. The two Rust result conversion traits use owned
ResultValue envelopes, keeping success and error payload ownership distinct.

Behavior tests cover version/feature boundaries, native pending/completion and
cancellation, legacy inputs, unsupported errors, nested result behavior, DAP
conversions and conversion failure order. Compile fixtures check moved extension
and result owners, escaped native borrows and a successful imported control.
Live Wasmtime integration still requires the native bindings described above.
