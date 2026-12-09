# Top 1000 translation batch: ranks 981–1000

This batch translates the 20 smallest previously unclaimed Rust files in
`top1000.txt`. All 20 rank numbers were announced before translation began. The
[selection manifest](top1000_tail20_selection.json) records the baseline search,
source blobs, SHA-256 hashes, production ranges, and translation-map locations.

## Source and compiler

- Zed source: [`1ee5d079e0c70319134f3579db345be210b808bb`](https://github.com/zed-industries/zed/tree/1ee5d079e0c70319134f3579db345be210b808bb).
- Translation-selection baseline: `444847317fee93d39d6af1e22a5bfbac915cea6c`.
- Validation compiler: V 0.5.3, unmodified upstream revision
  [`1eb34bd6a8e4f536f27c0c162b6bcd378daaa653`](https://github.com/vlang/v/tree/1eb34bd6a8e4f536f27c0c162b6bcd378daaa653), built with `-prod -d ownership`.
- Compiler executable: `build/toolchain/v/v`; validation enables `-ownership`.

These revisions identify the source and compiler used for this batch. Future
changes must follow the repository's current compiler policy in
[AGENTS.md](../AGENTS.md), including updating to the latest unmodified upstream V.
The ownership translation follows V's
[ownership guide](https://github.com/vlang/v/blob/master/doc/ownership.md).

## File mapping

Each module has a `docs/<module>_translation.json` provenance map and a
`docs/<module>_adapters.md` integration guide. The maps account for each production
function/declaration and original production comment token. Source-local comments
remain next to translated logic or in the module's `source_comments.v` ledger.
The source license is preserved in each translated file.

| Rank | V module | Rust source | Translated behavior |
| --- | --- | --- | --- |
| 981 | [schedulercore](../schedulercore/) | `crates/scheduler/src/scheduler.rs` | Priorities, timers, task metadata, scheduler forwarding, dedicated-thread lifecycle |
| 982 | [featureflags](../featureflags/) | `crates/feature_flags/src/feature_flags.rs` | Presence/enum flags, staff defaults, subscriptions, deferred and one-shot observers |
| 983 | [openaibatches](../openaibatches/) | `crates/open_ai/src/batches.rs` | Batch JSON/JSONL, multipart upload, batch retrieval and output parsing |
| 984 | [dbnotifications](../dbnotifications/) | `crates/collab/src/db/queries/notifications.rs` | Notification kinds, transactions, duplicate checks, read/response updates |
| 985 | [commandpalettepersistence](../commandpalettepersistence/) | `crates/command_palette/src/persistence.rs` | SQLite migration, invocation history, retention and checked row decoding |
| 986 | [commitcontextmenu](../commitcontextmenu/) | `crates/git_ui/src/commit_context_menu.rs` | Commit/tag/ref menu composition, task context and action routing through ui2 |
| 987 | [linuxpower](../linuxpower/) | `crates/gpui_linux/src/linux/power.rs` | Power-profile discovery, profile mapping, change monitoring and resource release |
| 988 | [gpuiinspector](../gpuiinspector/) | `crates/gpui/src/inspector.rs` | Element identity, selection, picking, state registries and ui2 rendering contracts |
| 989 | [uilistheader](../uilistheader/) | `crates/ui/src/components/list/list_header.rs` | Consuming list-header builders, slots, disclosure callbacks and ui2 drawing tree |
| 990 | [agenttools](../agenttools/) | `crates/agent/src/tools.rs` | Tool-name registry, metadata dispatch, stringified input decoding and feature gates |
| 991 | [gpuipublishplan](../gpuipublishplan/) | `tooling/xtask/src/tasks/gpui/publish_plan.rs` | Repository validation, crate naming and reverse-dependency publication plans |
| 992 | [collabextensionsapi](../collabextensionsapi/) | `crates/collab/src/api/extensions.rs` | Download routes, version constraints, object pagination and manifest ingestion |
| 993 | [toolschema](../toolschema/) | `crates/language_model_core/src/tool_schema.rs` | Schema normalization, local references, recursive definitions and sibling overrides |
| 994 | [collabserver](../collabserver/) | `crates/collab/src/lib.rs` | Server errors, application state and database/cloud client construction |
| 995 | [modelselectorcomponents](../modelselectorcomponents/) | `crates/language_model_selector/src/model_selector_components.rs` | ui2 model rows, headers, tooltips, actions and retained focus handles |
| 996 | [systemspecs](../systemspecs/) | `crates/system_specs/src/system_specs.rs` | System reports, GPU/PCI data, bundle precedence and Unicode whitespace handling |
| 997 | [cargolocator](../cargolocator/) | `crates/project/src/debugger/locators/cargo.rs` | Cargo debug scenarios, executable filtering and test-binary arguments |
| 998 | [zedpredictiondelegate](../zedpredictiondelegate/) | `crates/edit_prediction/src/zed_edit_prediction_delegate.rs` | Prediction eligibility, refresh ordering, collection settings, edit selection and native identities |
| 999 | [collabcli](../collabcli/) | `crates/collab/src/main.rs` | CLI/service selection, startup and shutdown, tracing, panic reporting and health handlers |
| 1000 | [releasechannel](../releasechannel/) | `crates/release_channel/src/lib.rs` | Channel metadata, strict semantic versions, commit display and documentation URLs |

## Ownership model

Rust consuming builders and owned return values become owning V values. Borrowed
reads use `&T`; exclusive updates use `mut`. Values retained beyond a call own
their data or explicitly clone a shared owner. `Owned` and `Drop` mark resource
boundaries where needed. Ownership checking stays enabled for production builds,
test programs and imported examples.

Shared entities, focus resources, callback state and service resources use real
`sync.arc` ownership. `clone()` acquires another strong owner; `Weak` does not keep
the resource alive. Native release callbacks run when the final strong owner
drops. Unique SQLite connections and temporary native handles have scoped cleanup
on success and failure. The dedicated-thread regression also verifies that the
temporary scheduler sender is released so the runnable queue can actually close.

The prediction delegate represents optional owning entities, predictions and edit
previews as zero-or-one arrays. Borrow a stable entry or consume it with `pop()`.
This avoids an observed upstream V C-generation defect when extracting an owning
`Option` field through a borrowed aggregate. The compiler remains unmodified.
The [prediction adapter guide](zedpredictiondelegate_adapters.md) documents the
contract, and regressions check cloned preview leases and exact-once release.

The publishing plan retains immutable owned snapshots of repository, crate-name
and package metadata. This preserves values and publication order, changes pointer
identity, and adds copying. The adaptation addresses a verified checker gap:
the current compiler can accept dropping an owner while a returned aggregate
still borrows it. See the [publishing-plan adapter guide](gpuipublishplan_adapters.md)
for the observed failure and the resulting snapshot contract.

## ui2 and missing external operations

UI-facing modules expose typed ui2 host interfaces and owned render descriptions.
These preserve source layout decisions, semantic colors, actions, focus, hover
states and callback captures. A connected ui2 host consumes the descriptions and
dispatches native events. The inspector, commit menu, list header, feature-flag
observers, model selector and prediction notifications use these boundaries.

Operations belonging to other Rust files or native dependencies stay behind typed
interfaces: databases and transactions, HTTP clients, cloud services, OS threads,
D-Bus streams, schema generation, task inventory and ui2 rendering. Missing
implementations return explicit adapter errors; non-fallible required callbacks
fail explicitly when invoked. Successful absence, such as no prediction or no
shortcut, remains separate from an unavailable adapter. Per-module adapter guides
specify the lifetime and scheduling obligations for real implementations.

The translated source logic can therefore compile and run focused checks while
native integrations are still pending. This batch does not by itself establish a
working graphical editor, a running collaboration service or connected cloud/OS
adapters.

## Validation and combined example

[validate_top1000_tail20.py](../scripts/validate_top1000_tail20.py) checks source
hashes and function/comment coverage, compiles each production module, directly
compiles and executes its test files, and runs imported ownership fixtures.
Expected-rejection fixtures must fail with ownership diagnostics; positive
fixtures must compile and run. Direct test compilation avoids ownership failures
in the upstream `vtest` helper without changing V source or disabling ownership.
The validator records source fingerprints so a receipt cannot silently cover
different code.

The individual module receipts cover 20 modules, 231 production functions,
284 production comment tokens, 53 behavior groups, 12 positive ownership fixtures
and 12 expected ownership rejections. All 116 recorded module checks passed,
including the expected rejections. The normal combined ownership build and its
runtime assertions also passed. Eight modules additionally passed their individual
AddressSanitizer/UndefinedBehaviorSanitizer suites.

The [aggregate validation report](top1000_tail20_validation.json) has status
`partial`: the additional combined sanitizer executable could not finish building
because the shared workspace volume ran out of space. The initial sanitizer build
failed at linking; the size-optimized retry failed while writing an object file.
Both failures were `No space left on device`, and neither is recorded as a pass.
The report preserves the failed command and diagnostics, verifies the exact
inputs of the passing checks, and distinguishes completed translations from this
remaining sanitizer limitation. Selection entries marked `completed` describe
translation completion, not a claim that every additional validation gate passed.

The [combined example](../examples/top1000_tail20/main.v) imports all 20 modules
into one executable. It exercises pure transformations, typed ui2 output, explicit
missing-adapter errors, and a shared native identity's final-release/weak-expiry
behavior. It does not open a database, start a server or thread, contact a network
service, or invoke native UI actions. Its only external output is the success
message after every assertion passes.

From the repository root, a fresh validation run is:

```sh
bash scripts/update_v.sh
export V_COMPILER="$(pwd)/build/toolchain/v/v"
python3 scripts/fetch_top1000_tail20_sources.py
python3 scripts/validate_top1000_tail20.py --sanitizers
```

`db.sqlite` requires system SQLite development headers and libraries or V's
third-party amalgamation. This batch used the upstream installer's pinned SQLite
3.53.4 amalgamation because system development headers were absent. If the system
dependency is unavailable, run the upstream installer after setting `V_COMPILER`
and before validation:

```sh
"$V_COMPILER" build/toolchain/v/vlib/db/sqlite/install_thirdparty_sqlite.vsh
```

For a focused check, add `--module <module>` and an `--output <report.json>` path.
The common flags include `-ownership -nocache -cc gcc -cflags -pipe -gc none
-no-parallel -no-skip-unused -W`. Sanitized checks add AddressSanitizer and
UndefinedBehaviorSanitizer. Leak detection is disabled in those checks; a passing
sanitizer receipt therefore does not claim a leak-free native integration.

The combined sanitizer build additionally uses `-Os`, V's C-only optimization
option, to reduce temporary object and linker disk usage after an unoptimized
sanitizer link exhausted the workspace volume. Ownership checking, assertions,
`-no-skip-unused`, AddressSanitizer, UndefinedBehaviorSanitizer and frame pointers
remain enabled. The aggregate receipt records this option and the exact command;
the individual module receipts retain their original build flags.
