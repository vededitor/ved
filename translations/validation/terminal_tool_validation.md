# Rank 63 validation

Run with `V_COMPILER` pointing to the unmodified V `bcc7f9b287e07a8f2dbaaeed4b01c659445840a4` ownership compiler:

```sh
python3 scripts/record_terminal_tool_translation.py /path/to/pinned/zed/crates/agent/src/tools/terminal_tool.rs
python3 scripts/audit_ranks_63_65_67.py /path/to/pinned/zed
./scripts/test_terminal_tool.sh
./scripts/check_terminal_tool_ownership.sh
./scripts/sanitize_ranks_63_65_67.sh terminaltool
```

The independent coverage audit checks the pinned source hash and all 23 production bodies, 206 comments, 32 macros, 32 closures, four derives and two async blocks. It validates declaration existence and source locations; it does not establish behavioral equivalence alone.

All production code compiles with `-ownership -enable-globals -nocache -no-parallel -no-skip-unused -shared`. Ten focused test functions cover output/line semantics; Unix/Windows worktree and grant paths; pending terminal ordering; cancellation/timeout/native-stop precedence; permission denials and standing-grant narrowing; malformed/unsupported host requests; escalation reasons; existing-directory and canonical checks; probe retry/fallback/deny and fail-closed branches; complete failure metadata; missing wait completion adapters; and Serde defaults, alias, sequences, duplicates and numeric bounds. Native counters verify exactly-once release and callback-parent lifetimes.

Five negative imported-module fixtures reject native/input/task moves, consuming a live borrowed owner and reassigning a borrowed input at their intended source lines. A positive imported-module control checks clone/borrow/Arc/Weak behavior and an escaped pending task: seven native acquisitions and seven final releases. `terminal_tool_ownership_validation.json` records exact diagnostic columns and compiler/fixture/binary/log hashes.

AddressSanitizer uses `-ownership -gc none -cc gcc -g`, address instrumentation, frame pointers and non-PIE linking. The gate rejects invalid-access/free reports and V double-free diagnostics. Leak detection is disabled because non-builtin standard-library code follows V's documented GC policy; native lifetime has exact counters. Final output contains neither sanitizer failures nor runtime double-free diagnostics.

These are focused V regressions and typed-boundary checks. They do not run the upstream Rust test module or a complete editor/native sandbox integration. Final source and binary hashes are recorded in `terminal_tool_validation.json`.
