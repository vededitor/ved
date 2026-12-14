# Rank 40 validation

> Historical record: compiler versions, syntax, workarounds and results below
> describe the original validation. Current builds use the latest upstream V
> and apostrophe lifetimes; see the [compiler setup instructions](../README.md#compiler-bootstrap).

The rank-40 translation passes its module, behavior, ownership, and memory-safety
gates using the pinned ownership compiler. The machine-readable record in
`lsp_command_validation.json` contains the exact commands, return codes, log
hashes, compiler identity, and hashes of every V source, test, and module-specific
validation script. The source hashes must remain unchanged throughout the run.

## Source and compiler identity

The translated source is Zed's `crates/project/src/lsp_command.rs` at commit
`1ee5d079e0c70319134f3579db345be210b808bb`: 226,028 bytes, 6,376 lines, SHA-256
`2bae1786ee4feb5bc8535f755fb44e2aa3babccd8928fa307c0303095224a9b9`.
The inventory contains 319 production function bodies, 9 trait declarations,
28 command families, and 40 production comments. No inline tests are excluded
from this particular source file.

The validated compiler binary has SHA-256
`014894e54a73dad42d1d507beff88be2d8a2d2d06fb7ad1041d8b34e3ad817d7`.
Every compilation enables `-ownership -enable-globals -nocache -no-parallel`.
Temporary files use `build/tmp`. The source uses the `^a` lifetime syntax supported
by this pinned compiler; a different V revision is not implicitly validated.

## Gate results

| Gate | Result |
| --- | --- |
| Exact upstream identity and source inventory | Passed: all 328 entries mapped and all 40 comments preserved. |
| Whole-module ownership/type check | Passed with `-check -shared`. |
| Native shared-module compilation | Passed; every production file participates in the module build. |
| Native behavior suites | Passed: 49 tests in 5 suites, with runtime free warnings treated as failures. |
| Public negative ownership fixtures | Passed: all 11 reject at the expected fixture file and line, with no unrelated errors. |
| Public positive ownership fixtures | Passed: 2 compile successfully. |
| AddressSanitizer suites | Passed: the same 49 tests in 5 suites using GCC and `-gc none`. |

| Behavior suite | Test functions | Focus |
| --- | ---: | --- |
| `commands_test.v` | 11 | All command capability families, request/protobuf fields, version/anchor order, rename validation, URI encoding, UTF-16 clipping, and diagnostic routing. |
| `completion_inlay_test.v` | 10 | Edit/default precedence, shared defaults, token revalidation, inlay bias and edit merging, JSON resolve data, and version joins. |
| `ownership_test.v` | 10 | Real Arc counts and native release callbacks, nested language resources, optional location/call-item copies, repeated call-hierarchy serialization and decoding, hover capture order, continuation success/error cleanup, and rejected constructors. |
| `public_views_test.v` | 3 | Capability absence versus an empty static list, independently owned completion-default copies, and owned language/server metadata. |
| `responses_test.v` | 15 | Definition/call locations, symbols, highlights, hover, actions, folding, semantic tokens, diagnostics, links, colors, and protocol edge cases. |

The negative fixtures cover moved buffers, escaped buffer views, moving a buffer
with a live view, escaped capability views, moving or replacing capabilities with
a live view, moved executions, escaped completion-default views, moving or
releasing defaults with a live view, and moved language owners. The positive
fixtures use explicitly scoped observers and real Arc clones.

## What the resource checks establish

The release-counter tests confirm that a language nested in a buffer snapshot
survives until the final buffer owner disappears; that hover retains the original
language before a wait can replace it; and that an explicitly copied definition
origin survives its originating link. They also exercise successful and failed
local continuations, remote request/response continuations, and native leases
transferred into constructors that reject invalid IDs.

The call-hierarchy regression serializes incoming and outgoing requests twice
from the same borrowed command, checks independently cloned command/item owners,
and decodes a request back into an owning command. Returned name/detail/JSON
contents remain readable after the originating scope ends, while each native
buffer, server, host and language registration is released exactly once.

The tests use actual `sync.arc` owners. The counters observe final native release
callbacks; they do not replace ownership or simulate reference counting.
AddressSanitizer runs with
`ASAN_OPTIONS=detect_leaks=0:halt_on_error=1`, so leak-detector coverage is not
claimed. Native callback counts separately check the resource-release paths
listed above. Both test runners reject double-free warnings even if a binary
returns exit code zero.

## Compiler constraints and formatting

The canonical formatter command failed while bootstrapping `cmd/tools/vfmt.v`
because that formatter's own source reuses moved strings. It did not modify the
translation. The historical attempt is recorded in
`lsp_command_formatter_attempt.json`; it is separate from the passing module
gates. No compiler source was changed and no ownership checks were disabled to
work around it.

`lsp_command_compiler_constraints.md` documents the optional native-owner slots,
explicit whole-continuation consumption, wait-result cleanup, owned-string moves,
typed optional callback argument, scoped view loans, and test-local naming
adaptations used with the pin.

## Reproduction and scope

Set `V_COMPILER` to the validated binary and place the exact pinned Rust source at
`../upstream/lsp_command.rs` relative to this repository, then run:

```sh
python3 scripts/validate_lspcommand.py
```

The recorder regenerates the source audit, runs all gates, and refuses a compiler
whose hash differs from the documented pin. Individual native, sanitizer, and
ownership runners are available in `scripts/` for a targeted check.

These results validate the translated module and its explicit native adapter
contracts. They do not assert integration with a running Zed UI, a language
server process, collaboration transport, or a native task scheduler. Missing
other-module operations remain typed adapters with explicit missing-adapter
failures; the source-local command algorithms are implemented in this module.
