# Twelfth ownership batch beyond rank 400

## Completed scope

This batch translates **20 previously untranslated Rust sources** from `top800.txt`,
at ranks **516–698**. Ranks 1–400 are excluded. The immutable selection baseline is
`0a296079bb9f7d5ec0fc276e29bea9023ce74de7`. The [selection proof](top800_after400_batch12_selection_proof.json)
checks prior primary maps, source identities, completed claims, reservations, and
module directories at that commit; no selected source had an earlier translation
or reservation. Concurrent main-branch work was preserved through lease-checked,
non-forced updates.

The pinned Rust revision is `1ee5d079e0c70319134f3579db345be210b808bb`.
The [source audit](top800_after400_batch12_source_audit.json) covers **524
production function records**, **940 original production comment tokens**,
and **12,434 production-section Rust lines**. Complete production ranges include
code after inline test sections. Each map identifies the Rust source blob,
function-to-V declarations, and original comments retained in the translated files.
The production inventory excludes test-only Rust functions; focused V behavior
tests exercise the translated algorithms and ownership transfers.

| Rank | V module and source map | Rust source | Functions | Comments | Behavior groups |
|---:|---|---|---:|---:|---:|
| 516 | [htmlminifier](htmlminifier_translation.json) | `crates/markdown/src/html/html_minifier.rs` | 30 | 27 | 9 |
| 526 | [contextservertypes](contextservertypes_translation.json) | `crates/context_server/src/types.rs` | 3 | 18 | 10 |
| 537 | [languagemodelsettings](languagemodelsettings_translation.json) | `crates/settings_content/src/language_model.rs` | 8 | 70 | 9 |
| 538 | [redistributablecolumns](redistributablecolumns_translation.json) | `crates/ui/src/components/redistributable_columns.rs` | 30 | 39 | 6 |
| 541 | [platformkeystroke](platformkeystroke_translation.json) | `crates/gpui/src/platform/keystroke.rs` | 51 | 98 | 7 |
| 562 | [compliancegit](compliancegit_translation.json) | `tooling/compliance/src/git.rs` | 36 | 4 | 6 |
| 563 | [gitstatus](gitstatus_translation.json) | `crates/git/src/status.rs` | 37 | 17 | 10 |
| 579 | [pickershape](pickershape_translation.json) | `crates/picker/src/shape.rs` | 52 | 68 | 7 |
| 580 | [extensionapi](extensionapi_translation.json) | `crates/extension_api/src/extension_api.rs` | 57 | 81 | 4 |
| 581 | [terminalsettings](terminalsettings_translation.json) | `crates/settings_content/src/terminal.rs` | 4 | 247 | 8 |
| 583 | [godap](godap_translation.json) | `crates/dap_adapters/src/go.rs` | 8 | 7 | 5 |
| 587 | [zedpaths](zedpaths_translation.json) | `crates/paths/src/paths.rs` | 51 | 126 | 8 |
| 589 | [htmlrendering](htmlrendering_translation.json) | `crates/markdown/src/html/html_rendering.rs` | 13 | 0 | 7 |
| 590 | [mermaidcss](mermaidcss_translation.json) | `crates/mermaid_render/src/postprocess/inject_css.rs` | 13 | 15 | 8 |
| 602 | [telemetrylog](telemetrylog_translation.json) | `crates/zed/src/zed/telemetry_log.rs` | 22 | 0 | 6 |
| 618 | [workspacepathlink](workspacepathlink_translation.json) | `crates/workspace/src/path_link.rs` | 10 | 6 | 6 |
| 623 | [inputlatencyui](inputlatencyui_translation.json) | `crates/input_latency_ui/src/input_latency_ui.rs` | 10 | 61 | 6 |
| 629 | [diffbufferlist](diffbufferlist_translation.json) | `crates/project/src/git_store/diff_buffer_list.rs` | 21 | 10 | 6 |
| 662 | [calldiagnostics](calldiagnostics_translation.json) | `crates/call/src/call_impl/diagnostics.rs` | 17 | 2 | 9 |
| 698 | [asynccontext](asynccontext_translation.json) | `crates/gpui/src/app/async_context.rs` | 51 | 44 | 9 |
| **Total** | **20 sources** | | **524** | **940** | **146** |

## Compiler and validation

All module gates use unmodified **V 0.5.3 572b19c**, source revision
`572b19c8c86a7cdea3bbc14466c45541123ada20`, and the explicit upstream `v_ownership` executable.
Its SHA-256 is `fa5885b8b1635913e43cda81d947344f3b5b3eb9589617b338431362e9f7b293`.
Validation checks the launcher version, embedded compiler revision, clean compiler
source tree, and executable identity. The compiler was refreshed and built from
upstream; no ownership compiler patches were applied.

Production and behavioral flags are:

```text
-ownership -nocache -b c -cc gcc -cflags -pipe -gc none -no-parallel -W -no-skip-unused
```

All **20 production modules** compile with unused declarations included. All
**146 behavior groups** pass normally and under AddressSanitizer and
UndefinedBehaviorSanitizer. **23 negative ownership fixtures** are rejected
at their annotated source line with the expected diagnostic. **20 imported
positive ownership controls** compile and execute both normally and under
sanitizers.

The [combined example](../examples/top800_after400_batch12/main.v) imports all twenty
modules and invokes each module's positive control once. Its fresh normal and
ASan/UBSan compile/run results are recorded in the
[aggregate receipt](top800_after400_batch12_validation.json).

That receipt records `verified_module_gates_and_fresh_combined_execution`:
module gates were executed against their own final sources, then the collector
verified every module/dependency file set, source and validation-input hash,
compiler identity, flag, test, fixture, and source inventory before executing the
combined example. It checks those inputs again afterwards. Collection is not
represented as a fresh execution of every individual module test. Each module's
committed receipt is linked from the [completed selection](top800_after400_batch12_selection.json).

Sanitizers run with `ASAN_OPTIONS=detect_leaks=0`; global leak scanning is disabled.
Targeted lifetime regressions additionally check actual Arc strong counts, weak
expiry, cancellation, callback capture ownership, and native release counts.
These checks do not establish that every possible allocation leak is absent.

## Ownership and behavioral fidelity

Owned strings, arrays, maps, requests, iterators, and tasks move through consuming
APIs. Borrowed projections use references and named apostrophe lifetimes.
`IClone` provides explicit deep-copy behavior where required; `sync.arc.Arc` and
`Weak` represent real shared owners and weak relationships. Native resources have
typed release/cancellation contracts. Several source-level regressions were found
and corrected during independent review:

- HTML minification follows Rust's ASCII whitespace set, excluding vertical tab.
  Rendering preserves pixel/rem/relative image dimensions, fractional font
  weights, and theme border tokens on table containers and cells.
- SVG CSS injection preserves the full upstream stylesheet and selector-scoping
  rules. Its color helpers use the pinned GPUI f32 operation order, including the
  quarter-hue rounding case that must produce `#80ff00`.
- Column resizing preserves the original order of floating-point summation.
  Git status parsing preserves LF/CRLF versus lone CR, Unicode trimming, and
  component-aware path ordering. Compliance git metadata preserves numeric and
  nonnumeric semver build ordering, empty build metadata, and UTF-8 boundaries.
- Language-model and terminal settings retain typed nested codecs, recursive
  merge behavior, required/default field distinctions, aliases and wire tags.
  Input-latency reporting preserves subsecond elapsed times and the full Rust
  duration range using 128-bit intermediate work arithmetic.
- Telemetry history, queued and live events preserve ordering, filtering and
  eviction. Markdown caches and toolbar callbacks retain shared owners across
  rendering; stream close and cancellation are exercised.
- Workspace path resolution retains project/worktree captures through deferred
  work, consumes its task exactly once, and releases those captures on completion.
  Tests cover exact/heuristic resolution, positions, worktree proximity, remote
  path styles, filesystem precedence, weak expiry, and moved-task rejection.
- Async contexts retain weak App/entity relationships and model application
  borrow guards, exactly-once window fallbacks, prompt cancellation, suspended
  futures, and task cancellation. Owned interface payloads retain callback and
  factory captures through their complete lifetime.
- Call diagnostics releases temporary room upgrades, pending/completed requests,
  snapshots, and prior counters at the Rust ownership boundaries. Tests verify
  exact snapshot strong counts, weak expiry while a request is pending, completion
  and cancellation, one-second scheduling, no-stats replies, and participant-name
  redaction. Diff-buffer reload/load errors likewise release requests exactly once.

## Current upstream ownership limitations

The port retains the correct lifetime signatures, but the current upstream checker
still accepts some escaped returned-borrow/aggregate lifetimes. Compile-only
probes are retained under `platformkeystroke/compiler_gaps` and
`compliancegit/compiler_gaps`. They are not executed and are not counted among
successful negative rejection fixtures. Callers must retain the referenced owner
for the full borrow lifetime.

The current backend also omits some automatic cleanup for escaped or conditionally
moved owners, captured raw-function fields, and some bare array locals. The
translated task boundaries use explicit upstream `drop_owned` or idempotent
resource release where needed, with lifetime regressions. Async user callbacks
and factories use owned interfaces instead of raw captured-function fields.
External native function hooks should be backed by stable service handles/IDs.
Call-diagnostics history returns retained Arc handles, and a returned bare Arc
array needs explicit consumption on this compiler when automatic cleanup is
omitted. These are recorded limitations; the validation does not claim complete
borrow-checker or cleanup soundness.

## Native integration contracts

Missing dependencies use typed placeholders/adapters while the selected source
algorithms and state transitions remain implemented in V. These boundaries cover
GPUI rendering, entity/platform services and executors; filesystem/project
snapshots and path resolution; process, network and debugger installation;
telemetry streams; settings schema services; and generated WIT/WASM ABI attachment.
The Mermaid contrast helper requires the explicit sibling color adapter.
Context-server URL canonicalization beyond local absolute-URL validation remains
an external URL-library responsibility. Path caches are explicitly owned by an
application service; cross-thread synchronization belongs to its host.

Call-diagnostics monotonic clock/duration adapters currently use u64 nanoseconds;
accepting wider native Duration values requires a wider adapter. Other module
contracts and intentional ownership adaptations are recorded in their source maps.

The production gates and combined example validate these twenty translated
modules and their typed boundaries. They do not build or run a complete native
Zed editor application.

## Reproduction

Refresh the unmodified upstream V toolchain with `scripts/update_v.sh`, then build
its explicit ownership entry point from the compiler checkout:

```sh
./v -d ownership -cc gcc -cflags -pipe -o v_ownership vlib/v/v.v
```

With the pinned Rust source materialized, run all module and combined gates:

```sh
V_COMPILER=/path/to/v/v_ownership \
  python3 scripts/validate_top800_after400_batch12.py /path/to/zed-source \
  --sanitizers --output build/top800_after400_batch12_fresh_validation.json
```

The receipt above identifies the exact compiler used for this publication.
Re-running on newer upstream V records its actual identity and diagnostics.
For parallel work, run focused gates with repeated `--module` arguments and
separate output paths. `scripts/collect_top800_after400_batch12.py` accepts those
gates with repeated `--report` arguments, verifies their current inputs, and
performs the combined execution. Changed sources or incomplete gates are rejected.

`verify_top800_after400_batch12_publication.py` verifies complete file sets and
SHA-256 fingerprints against an immutable published commit. The publication and
coverage proofs are recorded after the completed source/evidence commit.

## Immutable publication verification

The completed source and validation commit is
[`6b040f8471ce7d464ec977406fb3a195aa045099`](https://github.com/vlang/zed.v/commit/6b040f8471ce7d464ec977406fb3a195aa045099).
The [publication proof](top800_after400_batch12_publication.json) passes for
**171 validated files across 22 module/dependency scopes**. Complete file sets and
every recorded source/validation-input SHA-256 match the committed Git blobs.
The [committed coverage inventory](top800_after400_batch12_coverage.json) recognizes
**20 of 20 selected sources** as published primary translations. All selected
source-map completion labels agree with the completed manifest and fresh gates.
