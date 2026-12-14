# Ten selected ownership translations: validation

All ten selected sources are translated and published on `main`. They were
untranslated at selection commit `f830033321023dd8dd4247c8743593815d832ced` and
come from Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`.
The [machine-readable report](validation.json) records actual commands,
compiler identity, exact source fingerprints, results and publication commits.

## Executed results

All ten production modules pass native compilation with **every declaration
enabled**. All **80 focused behavior groups across 11 executables pass**.
All **18 ownership rejection fixtures** produce the intended diagnostic at the
marked line; **14 positive compile controls** pass. A separate API guard rejects
both direct accesses to private `SkillResult` payloads, preventing a known
unsafe option-projection pattern in the current compiler.

| Rank | Module | Functions | Comment entries | Behavior groups | Ownership rejections | Positive controls |
| ---: | --- | ---: | ---: | ---: | ---: | ---: |
| 114 | [`anthropiccompletion`](../anthropiccompletion_adapters.md) | 12 | 50 | 9 | 2 | 2 |
| 122 | [`agentskills`](../agentskills_adapters.md) | 39 | 267 | 19 | 3 | 4 |
| 135 | [`tabmap`](../tabmap_adapters.md) | 40 | 60 | 8 | 2 | 1 |
| 136 | [`agentsettings`](../agentsettings_adapters.md) | 38 | 70 | 7 | 2 | 1 |
| 137 | [`toolpermissions`](../toolpermissions_adapters.md) | 13 | 116 | 7 | 1 | 1 |
| 144 | [`readfiletool`](../readfiletool_adapters.md) | 11 | 92 | 7 | 1 | 1 |
| 147 | [`keydispatch`](../keydispatch_adapters.md) | 36 | 76 | 5 | 2 | 1 |
| 148 | [`languagesettings`](../languagesettings_adapters.md) | 22 | 246 | 6 | 2 | 1 |
| 150 | [`settingsjson`](../settingsjson_adapters.md) | 13 | 31 | 7 | 2 | 1 |
| 163 | [`devcontainerjson`](../devcontainerjson_adapters.md) | 27 | 15 | 5 | 1 | 1 |

The [source audit](source_audit.json) verifies the pinned Git blobs, ranking
sizes and line counts, production/test boundaries, all **251 function mappings**
and all **1,023 production comment entries**. Original inline Rust tests are
excluded according to `top 200.txt`; focused V tests are additional validation.
An audit establishes source identity and coverage, while the behavior tests
check the translated branches and external adapter contracts.

The [combined executable](../../examples/top200_batch_114_163/main.v) imports
all ten modules and compiles every imported production declaration. It runs
successfully under both AddressSanitizer and UndefinedBehaviorSanitizer. It
checks moved streams, protocol clones, retained tab/settings/profile owners,
regex owners, permission decisions, explicit unavailable-service errors,
dispatch-tree resource release, JSON edits and dev-container decoding. The
combined report's module fingerprints match every final module fingerprint.

## Compiler and sanitizer scope

Validation uses unmodified upstream **V 0.5.2**, revision
`23a9611d80cba890032708cc9743e115eca3b13e`, on Linux x86_64 with GCC 14.2.0.
The [toolchain record](toolchain.json) includes the exact ownership-document
blob and PCRE2 version. This is validation provenance, not a compiler pin;
refresh upstream V for new work. No compiler patch or downgrade was applied.

Production builds use:

```text
-ownership -W -gc none -no-parallel -cc gcc -no-skip-unused -shared
```

Ownership fixtures use the same ownership, warning, GC and compiler options
with `-check`. Sanitized behavior builds add:

```text
-cflags '-fsanitize=address,undefined -fno-omit-frame-pointer'
-ldflags '-fsanitize=address,undefined'
```

All 80 behavior groups have passing **AddressSanitizer** runs. **64 groups** also
have UndefinedBehaviorSanitizer instrumentation; the standalone Anthropic and
read-file suites used ASan only. The final combined executable uses both
sanitizers. The standalone agent-settings sanitizer binary validates the
completed implementation before final V formatting; no semantic edits followed
that build. Its current source separately passes the all-declaration native
build and the combined ASan/UBSan executable. Binary identities and this
provenance distinction are explicit in the JSON record.

Runtime settings are `ASAN_OPTIONS=detect_leaks=0:abort_on_error=1` and
`UBSAN_OPTIONS=halt_on_error=1:print_stacktrace=1`. Leak detection is disabled;
these results do not certify global leak freedom. Focused tests additionally
check actual retained-owner identity, reference counts and destruction.
Windows path behavior is checked through platform-selectable fixtures on
Linux; a native Windows build was not run.

## Ownership decisions and review corrections

Owned requests, tasks, arrays, maps and results move through V APIs. Readers
borrow their inputs, and direct borrowed views use named lifetimes tied to
real owners. Shared profiles, settings, provider state, services and callbacks
use `sync.arc.Arc`. Custom `Drop` implementations release their actual storage
or native resource; `Text` explicitly destroys its string, and dispatch trees
release collections and retained service owners.

The current compiler accepts some references nested inside returned aggregates
without enforcing their source lifetime. Parsed skill bodies and tab iterators
therefore retain owned backing storage; permission diagnostics return owned
entries. Direct borrowed accessors are checked by negative fixtures. These
adaptations preserve valid lifetimes, with documented extra copies where V's
representation differs from Rust's.

Optional owning projections also exposed duplicate cleanup in focused tests.
Anthropic payload/state wrappers retain each shared owner exactly once. Skill
results keep their payload fields private and expose borrowed-receiver
`skill_clone()`/`failure_clone()` methods returning independent owners. Tests
read them repeatedly, retain them beyond the result array's scope, and check
reference-count recovery. The guide documents the unsupported projection and
its safe replacement. No raw-pointer or no-op destructor workaround is used.

Independent review also corrected duplicate-key JSON syntax selection,
Unicode whitespace and unsigned array-index parsing, Rust component-based
path ordering/equality/joins, Windows absolute-path rules, share-URL whitespace
and port parsing, and lossy UTF-8 lifecycle logs. JSON edits select the first
syntactic duplicate; value deserialization retains the last decoded value.
A tool-permissions regression was renamed from `fixture_` to `test_`, so its
raw/normalized-path and repeated-borrow checks are now executed.

A V module cache sometimes emitted an incomplete generic `Arc.get` header
when reused across compilation modes. The validation driver uses a fresh
temporary directory for **each compiler invocation**, preserving ownership
checking while isolating that cache. The combined example uses a helper
function for the dispatch lifetime boundary because an explicit nested block
with a custom destructor produced out-of-scope C cleanup in this compiler.
These are source/driver adaptations; the compiler itself remains unmodified.

## Missing-module boundaries

Typed adapters cover missing filesystem/project/GPUI services, callback and
async scheduling, provider/model protocol helpers, YAML codecs, native command
execution and parser integrations. Unconnected required operations fail
explicitly. Local policy, transformation, dispatch, parsing orchestration and
state transitions are implemented in production V code.

The YAML adapter requires a real full-stream YAML implementation; its small
test decoder is explicitly a fixture. Settings JSON supplies a valid-JSONC
syntax adapter, while complete tree-sitter recovery for arbitrarily damaged
input remains an integration boundary. Regex/glob support uses PCRE2
(development headers and `libpcre2-8`, tested version 10.46); exact Rust-regex
and native globset dialect/platform matching remain documented adapter work.
Full native editor integration is outside these standalone module gates.

## Reproduction and coverage

From the repository root:

```sh
bash scripts/update_v.sh
export V_COMPILER="$PWD/build/toolchain/v/v"
python3 scripts/audit_top200_batch_114_163.py /path/to/pinned/zed
python3 scripts/validate_top200_batch_114_163.py --sanitizers
```

The driver runs production builds, all focused suites, expected diagnostics,
positive compile controls and the combined executable. Use repeatable
`--module NAME` arguments for selected modules or `--combined-only` for the
combined executable. Outputs are written under `build/top200_batch_114_163/`.

The [coverage ledger](coverage.json) records **142 of 200 unique ranked Rust
sources (71.0%)**. It reconciles the historical 128-source ledger, four
separately published sources, this ten-source batch, and the concurrent
141-source snapshot that preceded language settings. Rank 200's overlapping V
ports count once. This is a source-translation count, not a percentage of a
fully integrated editor. Concurrent commits on `main` were preserved during
publication.
