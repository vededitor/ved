# Edit-file tool final validation

Rank **84** is complete and frozen against Zed `1ee5d079e0c70319134f3579db345be210b808bb`, using the unmodified pinned V compiler in actual `-ownership` mode.

| Gate | Result |
|---|---|
| Production coverage | All 7 bodies, 35 comments, 6 macros, 2 closures and 2 derive sites preserved |
| Explicit test exclusions | One `#[cfg(test)]` helper and trailing inline Rust test module |
| Complete native build | Passed `-no-skip-unused -shared`; all 88 mapped symbols present, 98 module symbols defined |
| Focused behavior | 11 test functions; 27 native scenarios; 198 acquisitions and 198 final releases |
| GCC AddressSanitizer | Passed; no invalid accesses/frees or guarded duplicate-free diagnostics |
| Negative ownership controls | All 6 rejected at the intended file, line and exact diagnostic columns |
| Positive ownership control | Passed; 5 acquisitions and 5 final releases, including an escaped context snapshot |
| Example and formatting | Passed |
| Root independent checks | Exact binaries replayed; complete native build, combined example, pinned audit, formatter and source coverage passed |

Behavior coverage includes every local failure/session-retention branch, stable partial paths, session reuse, source cancellation selection boundaries, both simultaneous-ready winners, all pending continuations and task destruction, title/replay ownership, derived serialization/debug/schema contracts, and callback-context lifetimes. Native/sibling operations remain documented typed adapters; no live agent project or edit-buffer service is claimed.

ASan uses `-gc none` and `detect_leaks=0:halt_on_error=1`. Native final release is established separately by exact acquisition/release counters and live callback-context assertions. This does not claim a general heap leak audit.

Complete commands, hashes, diagnostics and limits are in [edit_file_tool_validation.json](edit_file_tool_validation.json). The [freeze record](edit_file_tool_freeze.json) contains all 19 source/example/fixture/script hashes and the expected native, behavior, ASan, positive-control and example binary hashes. The [adapter guide](edit_file_tool_adapters.md) specifies the external contracts and producer obligations.
