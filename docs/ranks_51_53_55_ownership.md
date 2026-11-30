# Ownership in ranks 51, 53 and 55

The `keymapeditor`, `migrator` and `collabpanel` ports use
`-ownership -enable-globals -nocache -no-parallel`. The exact compiler artifacts
and their hashes are recorded in [the toolchain record](ranks_51_53_55_toolchain.json).
They match the ownership compiler used for ranks 45/47/49 and its pinned
[V ownership documentation](https://github.com/vlang/v/blob/bcc7f9b287e07a8f2dbaaeed4b01c659445840a4/doc/ownership.md).

## Ownership contracts

| Rust boundary | V representation and validation |
| --- | --- |
| Owned state, strings, collections and results | Owning V values, explicit transfers and independent copies when another owner is retained |
| Read-only receiver or text input | Explicit borrowed parameters; retained outputs acquire their own storage |
| Exclusive state mutation | `mut` parameters, retaining the caller's owner after the call |
| Strong and weak native entities | Actual strong/weak ownership and final native-release callbacks, with IDs used for routing |
| Asynchronous tasks and captured callbacks | Owning request/continuation records retaining the required captures until completion or cancellation |
| Collections carrying native owners | Explicit owning containers where needed; positive and negative probes exercise populated public API inputs |
| Retained snapshots and render records | Clones preserve the source's strong or weak capture semantics and release at scope exit |

The modules follow the compiler-specific representations documented in the
[previous batch's ownership guide](ranks_45_47_49_ownership.md). In particular,
returned raw views cannot be assumed safe merely because they have a named
lifetime, and raw arrays do not automatically establish every intended
consuming boundary. The public API ownership probes check the actual supported
forms. Ordinary functions carry ownership-sensitive implementations where
imported-method inference would omit cleanup. Ownership diagnostics remain
enabled, and no compiler source changes are applied.

Keymap mutation requests own their binding, mapping, filesystem and keyboard
mapper captures. Request execution completes the write independently of the
dialog; a separate completion updates the UI only while its weak target is
alive. Catalog, backing-directory and argument-editor initialization likewise
have V executors for their source-local sequencing. Native callbacks supply
the individual registry, worktree, filesystem and editor operations.

Collaboration work moves into the scheduler with the source's strong and weak
captures. Attached tasks carry cancellation guards, while detached operations
keep their completion and error policies after the panel closes. Deferred
actions receive the state required at execution time. Screen-capture sources
carry native owners through selection and sharing.

The migration engine gives query storage an explicit `Migrator` owner in place
of Rust's process-wide `LazyLock` allocation. Reusing that owner reuses compiled
queries; prepared plans retain their own query references and remain valid
after the cache owner drops. The adapter guide records this lifetime choice.

## Source scope and host dependencies

The selected sources are pinned to Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb`:

| Rank | Production scope | Function bodies | Comments | Macro sites |
| --- | --- | ---: | ---: | ---: |
| 51 — keymap editor | Lines 1–4054 | 146 | 57 | 61 |
| 53 — migration engine | Lines 1–390 | 4 | 19 | 31 |
| 55 — collaboration panel | Lines 1–4346, excluding one guarded helper | 118 | 27 | 37 |

The keymap-editor and migration-engine inline Rust tests are excluded according
to `top50.txt`. The collaboration-panel source has no trailing test module; its
guarded `entries_as_strings` helper and eleven macro invocations within that
helper are excluded. New V regressions validate the translated behavior.

Source-local logic belongs to the translated modules. Missing sibling/native
services have explicit typed contracts:

- [Keymap editor adapters](keymap_editor_adapters.md)
- [Migration engine adapters](migrator_adapters.md)
- [Collaboration panel adapters](collab_panel_adapters.md)

For the migration engine, the selected file contains orchestration, query
construction, the ordered migration registries, and edit handling. The dated
migration callbacks and pattern tables are sibling modules. The host supplies
those callbacks and the Tree-sitter/JSON text-editing services. Their absence
must remain visible through the adapter contracts.

## Independent audits

The batch audit checks the exact source bytes and hashes, every function
inventory entry, comment contents and preservation markers, production macro
locations, and test exclusions. It also compares the keymap-editor migration
and SQL queries with Rust and executes the schema against SQLite. The SQL
checks cover global item-ID uniqueness, workspace lookup, replacement,
strict column types, foreign keys and cascading deletion.

The migration-registry audit checks exact stage order and all lazy-query
definitions. Source order includes dates that are not chronological; sorting
those stages would change behavior. Source coverage is separate from runtime
evidence and does not by itself establish behavioral equivalence.

## Repeating validation

The recorded run passed all three complete-module native builds and their
combined example, exact-source audits, formatting checks and the following
focused suites:

| Module | Behavior scenarios | Rejected ownership misuse cases | Native handle acquisitions / final releases |
| --- | ---: | ---: | ---: |
| `keymapeditor` | 16 | 10 | 283 / 283 |
| `migrator` | 10 | 6 | 74 / 74 |
| `collabpanel` | 12 | 7 | 445 / 445 |

Each ownership suite also passed a valid cloning/borrowing control. The same
38 behavior scenarios passed under AddressSanitizer. Resource accounting
checks each scenario as well as the complete suite; these fixtures exercise
the owning native handles and their final-release callbacks.

```sh
export V_COMPILER=/absolute/path/to/v_ownership
./scripts/build_ranks_51_53_55.sh
python3 scripts/check_translation.py
python3 scripts/audit_ranks_51_53_55.py /path/to/pinned/zed
for module in keymapeditor migrator collabpanel; do
  ./scripts/test_${module}.sh
  python3 scripts/check_${module}_ownership.py
done
./scripts/sanitize_ranks_51_53_55.sh
```

Full-module native builds use `-no-skip-unused -shared`, compiling production
declarations beyond those reached by the combined example. Regression suites
check behavior and actual native-resource release; compile-negative fixtures
must fail at the intended file and source location with the intended ownership
diagnostic. Unrelated compiler errors do not satisfy a rejection gate.

The sanitizer runner builds the focused suites with `-gc none` and GCC
AddressSanitizer. It checks invalid accesses and frees. Allocator leak detection
is disabled because standard-library allocation policy remains distinct from
native-resource ownership; native final-release checks are separate.

The [validation record](ranks_51_53_55_validation.json) records the commands,
results and hashes of the tested V sources. Validation covers these three
complete modules and their combined example. Earlier modules retain their
recorded toolchains, and native GUI services remain host integration work.
