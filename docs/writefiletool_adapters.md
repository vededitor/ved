# Streaming whole-file writes

This module translates every production function of rank 250, `crates/agent/src/tools/write_file_tool.rs`, from Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. The source and translation are GPL-3.0-or-later; inline Rust tests are outside the ranked production scope. The exact original comment ledger and function map accompany the implementation.

## Behavior and ownership

The streaming loop waits for the same partial path in two successfully decoded partial inputs before creating a session. Invalid partial JSON is ignored. A missing path resets stability. Once created, the session persists even if later partial/full inputs contain a different path, matching the source. Partial content, including absent content, is sent to the current session. Full input creates any missing session and finalizes it. Input failures, terminal invalid JSON, processing/finalization failures and user cancellation retain any current session for the finish operation.

`sync.arc.Arc` and `sync.arc.Weak` preserve shared project/action-log/registry/context ownership and the weak thread handle. `EditSession implements Drop` owns the native session, releasing it once; inactive represents the source's absent optional session. `SessionResult` owns this session until transferred into the finisher or dropped. Callbacks borrow transient arguments. `run` consumes its task Arc, input receiver and event stream.

## Missing-module adapters

`SessionServices` names the missing edit-session create, process, finalize, run-session, replay, initial-title, native-release and logging operations. The default effectful operations return explicit errors. `InputSource.select_next` must await the first ready input or user-cancellation signal and return transport errors separately. A host may spawn `run` on its executor. This boundary must keep cancellation live while input is pending; buffering the complete input first is not equivalent.

The helper for partial titles is translated from the sibling `edit_session.rs`: it trims a successfully parsed, nonempty partial path before forwarding it to the title callback; full paths remain untrimmed.

## Validation

Use the latest unmodified V compiler with ownership enabled:

```sh
v -ownership -enable-globals -no-parallel -cc gcc -gc none -no-skip-unused -shared writefiletool
v -ownership -enable-globals -no-parallel -cc gcc -gc none test writefiletool
```

Behavioral checks cover path stabilization/reset, invalid partial JSON, changed paths, missing partial content, native creation/processing/finalization failures, input failure, invalid JSON, cancellation, title handling, replay, and exact native release count. The negative ownership fixture rejects reusing moved input; the positive fixture checks borrows, Arc identity and Weak upgrade. All production declarations, 5 behavior test functions, the negative ownership fixture and the positive control passed with unmodified V 0.5.2 d2f35cf, source revision `d2f35cf92381fa807eb2fb89546d975ba4397d34`. Source/function/comment audit also passed. The callback for optional borrowed write content uses a presence bool plus `&string`; it preserves `None` versus `Some("")` while avoiding an upstream optional-reference callback C-codegen limitation. JSON decoding uses the current `json2` module.

