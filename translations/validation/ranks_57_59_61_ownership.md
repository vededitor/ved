# Ownership in ranks 57, 59 and 61

These ports use the unmodified V compiler at
[`bcc7f9b287e07a8f2dbaaeed4b01c659445840a4`](https://github.com/vlang/v/commit/bcc7f9b287e07a8f2dbaaeed4b01c659445840a4)
with `-ownership -enable-globals -nocache -no-parallel`. The
[toolchain record](ranks_57_59_61_toolchain.json) pins the executable and documentation hashes.
The ownership rules are the compiler's
[pinned reference](https://github.com/vlang/v/blob/bcc7f9b287e07a8f2dbaaeed4b01c659445840a4/doc/ownership.md).
The normal `v` launcher selects its ownership-enabled compiler for `-ownership` builds.

## Source scope

The source revision is Zed `1ee5d079e0c70319134f3579db345be210b808bb`.
The existing `top50.txt` convention excludes inline Rust tests and test-only helpers.
Production functions gated for other features remain in the inventory.

| Rank | Rust source | V module | Bodies | Interface declarations | Comments |
| --- | --- | --- | ---: | ---: | ---: |
| 57 | `crates/gpui/src/app.rs` | `gpuiapp` | 266 | 0 | 585 |
| 59 | `crates/collab/src/rpc.rs` | `collabrpc` | 134 | 2 | 112 |
| 61 | `crates/gpui/src/platform.rs` | `gpuiplatform` | 261 | 136 | 897 |

The app prefix ends at line 3,836. The RPC source has no inline test module.
The platform source's production prefix ends at line 3,687; subsequent production
sections are separating blank lines between four excluded inline test modules.
Its nested `format_side` helper inherits the containing test-only `format` function's guard.
The batch excludes nine individually guarded helpers across the three files.

The exact-source audit also checks 144 production macro invocations, 269 closure sites,
73 derive sites and 15 async blocks. It checks source locations as well as mapped V symbols.
Every retained source comment has an indexed V comment entry and a preservation record.
Source coverage is separate from behavior: a complete ledger does not establish semantic
equivalence on its own.

## Ownership translation

| Rust boundary | V representation |
| --- | --- |
| Owned strings, arrays, maps and containing structures | Inferred owning values and consuming parameters |
| `&self`, slices and other read access | Borrowed parameters, direct borrows of owning values, scoped inspectors and explicitly named owned copies |
| `&mut self` and exclusive updates | `mut` parameters or a scoped mutable callback |
| Retained independent values | Explicit deep clones of owned data |
| `Rc`/`Arc` shared native objects | `sync.arc` owners that retain the same allocation |
| `Weak` native targets | Weak handles whose upgrades fail after final strong release |
| Unique guards and one-shot operations | Owning values with destruction at scope exit |
| Callbacks and asynchronous operations | Owned captures, response state and pending operation records |
| Owned stream responses | A stream owner with incremental reads, item errors and final release |

The translations use explicit `Owned` markers for unique scalar-only tokens where inference
would otherwise leave them copyable. `Drop` preserves release, cancellation or counter updates.
Cloning a shared handle retains the same object; it does not copy the object's mutable state.
Borrowing is used for read access and cloning is reserved for an additional retained owner.

The existing [compiler behavior guide](ranks_44_46_48_ownership.md) explains why these ports
check native resource release and compile-negative public API probes as well as clean builds.
In particular, supported ordinary-function implementations are used where imported-method
ownership metadata would otherwise omit cleanup. The compiler and its ownership checks are
not patched or disabled for this batch.

### Compiler limitations and API adaptations

Returned interior references and lifetime-annotated view structures do not reliably prevent
moving or mutating their root in the pinned compiler. Direct interior-field escape checks also have gaps.
These ports use direct borrows of owning values,
synchronous inspectors and named copy helpers at those boundaries. Scoped generic queries accept
known owned or scalar result types; arbitrary borrowed results cannot leave the callback.

The app's `AppRef` and `AppRefMut` are owning guards. They retain the same Arc allocation and
enforce the RefCell reader/writer counts. The original `AppCell` may move or leave scope while
such a guard remains alive. This is an intentional lifetime extension, with access through the
retained allocation rather than a pointer to the original wrapper.

Retained callback environments use closed owning payloads. Arbitrary interface values and raw
capturing closures would erase lifetime information in this compiler. A private-field static
dispatch wrapper therefore identifies the noncapturing function pointer; its narrow `unsafe`
conversion asserts that it has no hidden closure environment. Capture construction, moves and
safe callback construction happen outside that block and remain ownership checked. The native
release function uses the same explicit contract. See the
[callback ownership guide](gpui_app_callback_ownership.md) for construction and cancellation rules.

Runtime checks also cover cleanup that type checking alone cannot establish: final shared-owner
release, weak upgrades, callback replacement and cancellation, and one-time task-result transfer.
Owned temporary slots and ordinary helper functions make destruction explicit where the pinned
compiler's imported methods, partial moves or conditional cleanup would otherwise omit it.

## External boundaries

Missing sibling modules and native services have explicit typed contracts. Their inputs retain
the relevant owned values, borrowed inputs and return/error behavior. The module guides identify
the particular native work that must be supplied by a host:

- [GPUI app adapters](gpui_app_adapters.md)
- [Collaboration RPC adapters](collab_rpc_adapters.md)
- [GPUI platform adapters](gpui_platform_adapters.md)

The RPC registration catalogue preserves all 176 ordered source registrations: 141 request
handlers, 33 message handlers and two stream handlers. The audit compares the concrete protocol
name, local handler and handler kind, including read-only, mutating and disallowed-guest policies.
Native database and transport implementations do not replace those local policy decisions.

The platform port retains local default bodies in addition to native interface declarations.
Its duration representation preserves Rust's seconds and subsecond nanoseconds, including
intervals that do not fit in a single 64-bit nanosecond counter. Image and clipboard helpers
retain their source hash contracts, metadata and content conversion decisions.

## Building and auditing

From the repository root, with the recorded compiler available:

```sh
export V_COMPILER=/absolute/path/to/v
./scripts/build_ranks_57_59_61.sh
./scripts/test_ranks_57_59_61.sh
python3 scripts/check_gpuiapp_ownership.py
python3 scripts/check_gpuiapp_callback_ownership.py
python3 scripts/check_collabrpc_ownership.py
python3 scripts/check_gpuiplatform_ownership.py
./scripts/sanitize_ranks_57_59_61.sh
python3 scripts/check_translation.py
python3 scripts/audit_ranks_57_59_61.py /path/to/pinned/zed
```

The build script runs ownership type checks and native shared-library compilation with
`-no-skip-unused -shared` for each production module. It then builds and runs one executable
that imports all three ports. This checks the production declarations beyond the subset
reached by the combined example.

The [validation record](ranks_57_59_61_validation.json) lists executed commands, results and
the exact tested source hashes. Per-module behavior and ownership runners provide more detailed
diagnostics. Move/borrow cases must fail for the intended ownership reason; unrelated parser or
type errors do not count as a successful misuse rejection. Closed-type and static-dispatch
API gates are recorded separately. The pinned compiler reports unsafe-call violations as
warnings, so those gates use its `-W` flag. Scoped generic-result restrictions are tested by
native compilation because `-check` alone does not instantiate their compile-time guards.
Positive controls must compile, and owning-guard lifetime controls also execute natively.

Validation is scoped to the requested modules and their dependencies. Earlier translations
retain their separately recorded compiler versions and validation histories. Native GUI,
database, networking and operating-system adapters remain the integration boundary described
in each module's adapter guide.
