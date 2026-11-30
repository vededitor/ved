# Rank 53: migrator

This module translates all production logic in
`crates/migrator/src/migrator.rs` at Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb`: lines 1–390, four function
bodies, 19 source comments and 31 production macro invocations. The complete
upstream file has 5,423 lines; the remaining lines belong to its inline test
module, excluded by the ranking scope. The translation is GPL-3.0-or-later,
matching the upstream crate.

`migrator_source_inventory.json`, `migrator_translation_map.json`,
`migrator_comment_preservation.json` and `migrator_upstream.json` record the
exact source identity, production boundaries and executable V mappings.
`migrator/source_comments.v` preserves every production comment in source
order with an individual marker. The Rust macro definition and its 26
top-level query invocations are recorded explicitly, in addition to the three
`vec!` invocations and one `log::error!` invocation inside function bodies.

## Executable behavior

`core.v` implements matching dispatch, sorting, adjacent deduplication, text
replacement, migration sequencing, early returns and final result filtering.
`catalog.v` contains the exact seven keymap stages, 39 settings stages and 26
query definitions. It preserves the source order, including entries whose
dates are out of chronological order. A separate source-versus-V registry
audit verifies the complete ordered lists.

Tree edits sort by ascending start and descending end. Adjacent deduplication
uses the source's half-open predicate: the preceding retained range contains
the candidate start **or** candidate end. This includes its behavior for
zero-width ranges. Retained tree edits apply in reverse order. Settings JSON
edits apply in the order supplied by the settings JSON adapter; later edit
coordinates may refer to the result of an earlier edit. The adapter's scratch
text is separate from the stage text to which the resulting edits apply.

The runner infers indentation once, before the first stage. It recognizes
Unicode whitespace before a JSON stage and returns no migration immediately,
even if a previous tree stage changed the text to whitespace. A final value
equal to the original input also returns no migration. Tree edits that leave
the input unchanged call the logging adapter before returning no migration.

`MigrationResult` is the owning representation of Rust's `Option<String>`:
`changed == false` represents `None`, and `changed == true` carries an owned
`text`. Fallible operations use V's `!MigrationResult` result. Text offsets are
UTF-8 byte offsets; `replace_range` checks bounds and character boundaries.
Invalid edits return an adapter-contract error instead of Rust's range panic.

## Ownership and native lifetimes

Compile with V `-ownership`. Inputs and prepared plans are explicit shared
borrows. `EditBatch`, migration results, catalog data, pattern tables and JSON
documents are owning values. Passing a batch into `apply_tree_edits` consumes
it; cloning it first keeps an independent caller-owned batch. Replacement
results own their strings and leave borrowed input text unchanged.

Rust's process-wide `LazyLock<Query>` storage becomes an explicit
`Migrator`-scoped cache. Reusing an engine compiles each named query once.
Separate engines have separate cache lifetimes. `PreparedPlan` retains its
own strong query references and remains usable after its engine is dropped.
Callers normally retain one engine for the application lifetime to match the
source's cache duration. This explicit ownership avoids leaking process-wide
native allocations and does not require unsafe code or disabling ownership
checking.

Public `migrate_keymap` and `migrate_settings` prepare every referenced query
before calling the runner. This matches the source's coercion from
`&LazyLock<Query>` to `&Query` while constructing its migration array: even an
empty public input forces query initialization. Calling `run_migrations`
with an already prepared plan and empty input performs neither indentation
inference nor parsing. Pattern query strings concatenate with **no
separator**. An invalid compiled static query panics, matching the source
initializer's `Query::new(...).unwrap()`.

`NativeHandle` owns a `sync.arc.Arc` resource. Cloning retains the same native
resource; the final strong release calls its registered destructor exactly
once. Parser, syntax tree, query and query cursor are distinct resource kinds.
`ParsedTree` and `MatchBatch` are explicit owning wrappers so contained handles
are released on normal return and error propagation. A match batch owns its
cursor and copies capture indexes/ranges into ordinary V values. Query, tree
and text borrows remain live during the callback traversal.

## Missing-module contracts

The ranked source imports dated migration implementations, Tree-sitter and
settings JSON utilities from other modules. Their typed integration boundary
is `Host` in `adapters.v`:

| Callback | Required implementation |
| --- | --- |
| `patterns` | Resolve a catalog descriptor to its sibling module's ordered query-source/callback table. |
| `compile_query` | Compile the concatenated query for the JSON grammar and return one owning query handle. |
| `new_parser`, `set_json_language`, `parse_tree` | Allocate/configure a parser and return zero or one owning parsed tree; an absent tree becomes `failed to parse settings`. |
| `query_matches` | Return matches in Tree-sitter traversal order and an owning cursor. |
| `pattern_edit` | Run the named sibling callback and return an owning batch containing zero or one edit. |
| `infer_indent` | Implement `settings_json::infer_json_indent_size`. |
| `parse_json` | Implement comment-aware lenient parsing and conversion to a serde-equivalent JSON value. |
| `apply_json` | Execute the identified sibling JSON migration against the exclusive mutable new value. |
| `update_json` | Produce ordered edits using the supplied scratch text, empty initial path, fixed indent, old value and new value. |
| `log_unchanged` | Record the no-change diagnostic with its computed edits. |

Missing fallible adapters return explicit unavailable errors; the missing
infallible indentation callback panics. They do not report successful
migrations. The source-local algorithms and registry execute in V; the dated
sibling migration rules and native parsers are not claimed to be implemented
by these placeholders.

`JsonDocument` is an owning typed node arena. The parser and sibling callbacks
must preserve valid acyclic child indexes and unique object keys aligned with
their child indexes. Number variants must be normalized as serde JSON's
positive integer, negative integer or finite floating value. `json_values_equal`
compares reachable semantic values, ignores object insertion order and unused
arena nodes, preserves array order, and distinguishes number variants. Deep
cloning preserves the old document while a callback mutates the new document.

## Verification

The ten native scenarios cover query initialization and cache reuse, exact
catalog order, query-string joining, edit dispatch/order/deduplication,
zero-width and UTF-8 boundaries, unchanged logging, ordered JSON updates,
single indentation inference, Unicode whitespace, final original-value
filtering, retained plans after cache destruction, error cleanup, missing
adapters, JSON semantic equality and independent deep cloning. They use
deterministic adapter fixtures that perform actual text migrations.

Each scenario checks that all native acquisitions have reached their final
release. A unique-ID ledger rejects duplicate destruction. The current suite
accounts for 74 acquisitions and 74 releases, including query ownership after
the cache is destroyed and parser/tree/cursor cleanup on errors.

`scripts/check_migrator_ownership.py` also checks a valid cloning/borrowing
control and six rejected public API uses: a moved edit batch, moved native
query owner, moved result, moving borrowed input text, moving a borrowed
prepared plan and a moved engine. Each rejection must name the expected
fixture file, exact source line and ownership diagnostic; unrelated compiler
errors do not count as success. Its complete results are recorded in
`migrator_ownership_validation.json`.

Run the focused suite with `V_COMPILER=/path/to/v_ownership bash
scripts/test_migrator.sh`. Build the entire module with `-ownership
-enable-globals -nocache -no-parallel -no-skip-unused -shared`. The batch
integration additionally runs the shared source coverage and ownership
checks; no compiler ownership checks are disabled for this module.
