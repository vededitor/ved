# Debugger session ownership compiler notes

The historical baseline used unchanged V source `bcc7f9b287e07a8f2dbaaeed4b01c659445840a4`, ownership compiler SHA256 `9c87c8061888a43757fcd8d3632dcc1c207e960c6b8b27628f1fe2031f788736` and ownership document SHA256 `a4529731125578331ba9428c4a22691b96b7f1a70f6bd4c8292948a717bbf1fd`. Its source and binary hashes are retained as historical evidence. Current compiler identity and results are recorded in `debugger_session_revalidation.json`; a rebuilt binary is identified by its actual hash instead of inheriting the historical binary hash. No compiler patch, generated-C edit, unsafe ownership bypass or diagnostic suppression is part of this translation.

The baseline formatter was the separate regular compiler at SHA256 `1870bab64cb36f32af6f21e87193dca9287953103c3a45d5f5c90dc7777bb950`. Formatting converged and passed `fmt -verify` before that baseline's native/runtime binaries and freeze hashes were recorded. The ownership binary does not supply the normal test-runner workflow, so focused `_test.v` files are compiled directly and their produced binaries are executed.

## Measured getter lowering

Owning array locals declared inside a shared-lock return branch produced an undeclared `entries` identifier in generated C. Two affected getters were restructured to obtain an independently owned `state_snapshot` and construct their return values outside the lock. This keeps the source getter values while avoiding a return cleanup reference to a branch-local variable outside its generated scope. It also makes the ownership/API difference explicit: the return is a retained snapshot, not an unchecked borrowed view into locked state.

## Measured fixture branch lowering

Fixture match branches that reused a local `Native` produced an undeclared `native` identifier in generated C. Receiver/resource construction was extracted into ordinary helper functions so each owning local has one lexical scope and one outgoing return path. This changes the fixture's construction shape without weakening the production ownership model.

An early GCC ASan run caught a further fixture use-after-free that the ordinary runtime had not detected. `fixture_planned` returned `Reply{handles: [receiver.clone()]}` from a loop/conditional branch; generated cleanup freed the temporary native-handle array before attempting to drop its elements. `fixture_pending_plan` now owns receiver construction and the pending reply return in a separate ordinary helper. The final ordinary and ASan runs both follow that correction and pass their diagnostic gates. This measured failure is why the port requires both executions.

A second fixture loop/return cleanup issue was localized by ASan during plan selection. `fixture_take_plan` now clones and removes the selected plan and produces its reply in an ordinary helper; `fixture_planned` only selects the index and forwards the call. Both extractions keep fixture behavior intact while giving each owning plan/reply a complete lexical cleanup scope.

## Measured borrowed temporary request leak

Seven production calls passed an inline owning request literal by reference, such as `call(host, &Request{handles: [sender.clone()]})`. The initialization native-lifetime fixture showed that the oneshot sender and its retained service context remained live after the scenario. This was a resource leak despite successful ordinary control flow.

`call_owned(host, request Request) !Reply` now receives a named owning parameter and borrows that parameter for the existing dispatch function. Those seven sites pass their request by value through the helper. The existing Result handling at each site is preserved, including ignored-error branches; the change only gives the temporary request's owned arrays and captures a normal cleanup boundary.

This correction removed the initialized sender/service leak. After the separate receiver-resume correction below and the owning map-removal control, the final ordinary and ASan suites each pass 14 scenarios with 126 native acquisitions and 126 final releases. Neither run contains a guarded duplicate-free diagnostic. No generated C or compiler code was changed.

## Measured receiver-resume cleanup

A delayed failed SetBreakpoints response exposed a guarded duplicate string free in production `await_request`. Read-only inspection of the compiler's retained C showed two reachable cleanup blocks for the branch-local `reply` before the receiver-resume return. The initial request path used a later owning local with the same name. `poll_awaited_request` now owns the resumed reply in a separate ordinary function: it polls once, clears saved receiver/request captures when ready, and returns an independently cloned reply. The original pending/ready/error and cancellation boundaries are preserved. Neither generated C nor the compiler was modified. The strict runtime gate stayed enabled and passed in both final runs.

The same measured return-scope family affected fixture channel/client creation, map-order replies and ready-stream results. Their resource construction and outgoing owning fields now live in ordinary helpers. Per-case native checks independently cover pending cancellation, completed retained Task clones, callback contexts and map-removal release.

## Ownership-safe source patterns

The pinned compiler recursively infers ownership for strings, arrays, maps and aggregates. `Native`, `Session`, `Task` and immutable command wrappers retain real Arc storage; their weak counterparts retain actual weak controls. Required `IClone`/`Drop` methods are thin forwards to ordinary functions so imported method cleanup metadata does not carry production algorithm state.

Owning Option storage is replaced by zero-or-one owning arrays where needed. Scalar options use `present` plus a copied value, with active-payload equality. Reads from owning maps use checked membership and independently cloned indexed values rather than escaping owning map guards. Consuming constructors and result helpers clone outgoing fields independently to avoid partial-field transfer cleanup destroying a retained destination. Conditional owning values must be consumed on every path and checked with native acquisition/release controls.

Custom Drop suppresses automatic descendant cleanup. `drop_session_core` and `drop_task_core` clear owned storage before releasing Host owners. `finish_task` clears continuation captures at completion even when the completed Task remains retained. Native final-release functions preserve their callback parents through the child callback, drain parents with retained aggregate clones, and let final parent cleanup happen outside the parent-state lock.

Parent attachment preserves the original Arc identity. It does not wrap the same native ID in a second control block, which would cause original weak references to expire prematurely. A numeric handle and callback function pointer do not replace an owner of the callback context. Native factory replies and configuration captures attach the necessary Host parents; native producers must retain any additional dependencies their children require.

Source-local callbacks and async closures are explicit ordinary helpers and unique continuation state inside reference-counted Tasks. The external scheduler holds WeakTask references for queued work, while detached work has an explicit strong registry owner. All continuations retain their pending native receiver/request and child tasks until completion or cancellation. Executor classification is part of behavior: foreground state updates cannot be executed implicitly while a background parent polls.

## Preserving source control flow during lowering

The independent continuation review caught semantic issues that compilation alone cannot detect. Optional evaluation frame IDs must stay optional. Per-path breakpoint updates remain foreground around background DAP requests. Cached fetch completion has a separate background wrapper. Initialization must await the background `try_join` of launch and configuration rather than complete when launch alone finishes. Watcher request failures must propagate before an expired Session update can produce a different error.

These corrections are ordinary V control-flow changes, not compiler exceptions. The review's source ranges and symbol evidence are in the ignored batch review report; final tests and symbol ledgers must include the corrected forms. A task reporting ready must clear its pending captures, while a pending task must not manufacture completion to satisfy a test.

## Current source review corrections

The source review located two additional control-flow differences. The Rust console-output future returns an error from `this.update(...)?` if its Session has expired, while the DAP message loop deliberately breaks and succeeds. `poll_messages` now preserves that distinction. Retained task regressions exercise both branches after the only Session owner has left scope.

The Rust unset-breakpoint task joins children and logs failures, then returns unit. The V collector formerly continued into the path-error-map adapter used by bulk source-breakpoint updates. It now completes immediately after the join/log loop. A delayed-failure regression verifies that all children finish, the error is logged, and no map-order adapter is called.

The preserved comment ledger is supplemented by translated comments at all 44 source-comment sites. The source recorder validates their exact coverage and links each comment to its implementation file and line. These changes supersede the historical source freeze; current results are reported separately rather than reusing old validation claims.

The current ordinary and GCC ASan suites each pass all 14 scenarios with 133 native acquisitions and 133 final releases. All six negative ownership fixtures and the executed four-resource positive control pass. The full native library exposes all 276 mapped V symbols. Temporary-disk exhaustion required TCC for the complete library build and GCC `-pipe` for the ASan build; no source or ownership checks were relaxed. Current command, compiler and artifact identities are recorded in `debugger_session_revalidation.json`.

## Historical validation limits

The full native library was built with `-ownership -enable-globals -nocache -no-parallel -no-skip-unused -shared` and checked for all 276 mapped concrete symbols. Bodyless interface signatures are verified as declarations separately. Debug/serde/dynamic-equality behavior is mapped explicitly; native standard/sibling leaves remain documented integration requirements.

GCC ASan uses `-gc none`, debug symbols, frame pointers, no PIE and `detect_leaks=0:halt_on_error=1`. The runner rejects guarded duplicate-free messages even if the process exits zero. Exact native acquisition/final-release and callback-liveness probes complement the memory checker; this does not claim all V internal heap allocations are leak-audited. All six negative ownership controls produced only the intended ownership diagnostic at the expected file, line and columns. The positive control compiled and executed, releasing all four acquired native resources while checking clone/borrow behavior, original weak identity, escaped callback context and Task result ownership. Exact logs and source/binary SHA256 values are recorded in `debugger_session_validation.json`, `debugger_session_ownership_validation.json` and `debugger_session_freeze.json`.
