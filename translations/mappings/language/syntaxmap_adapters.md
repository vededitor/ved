# Syntax-map translation

`syntaxmap` translates rank **141**, `crates/language/src/syntax_map.rs`,
from Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`, blob
`70f2cfcdc2ec3d8d2ec48e94910fd4486cef786f`, under GPL-3.0-or-later.
The source map covers all **91 production functions and trait declarations**.
All **64 production comments** are preserved in the indexed comment ledger.
The two cfg(test) convenience methods are identified separately in the map.
The external Rust `syntax_map_tests` module is not part of this source file.

## Local behavior

The module implements syntax snapshots and map replacement, tree interpolation,
parse scheduling and invalidation, combined injection range maintenance,
registry-triggered retries of pending languages, capture and match merging,
custom parent predicates, syntax overrides, highlighting, range splicing,
newline insertion, summaries, cursor ordering, invariant checks and diagnostics.
None of those algorithms is replaced by a call to an external syntax-map service.

Interpolation preserves unaffected layers and resets its edit cursor at each
new depth. It copies each intersected native tree before editing it, converts
edits to layer-relative coordinates, and clears a tree when an edit starts
before the layer. Previously retained snapshots keep their original tree objects.

Reparsing orders work by depth, then start offset, descending end offset and
optional language ID. It retains unaffected prior layers, discards invalidated
children, propagates their invalidation to descendants, and reuses matching prior
trees as incremental parse inputs. Combined injections splice old included
ranges and insert or extend newline ranges. Empty combined injections still
produce a parse step with an empty included range. Multiple included ranges are
recorded as nonempty anchor subranges for callers.

A completed pass replaces layers and both version owners. A timeout leaves the
previously installed snapshot intact and releases partial layers and queued work.
Ordinary parse errors are logged and skip their layer. The update counter changes
only after the complete reparse operation, including any registry retry, succeeds.
The shared time budget is reduced only after successful parses; the progress
callback stops strictly after the budget, matching the source's `elapsed > budget`.
Byte-provider requests can start inside a UTF-8 scalar.

Injection queries expand changed ranges by a byte. The parser pre-seeds every
loaded combined language even without matches, suppresses consecutive duplicate
matches, derives language names from the last path extension, expands a step's
anchor span to include its language capture, groups by language and host range,
and sorts/deduplicates grouped included ranges. A host capture takes precedence
over the combined flag. Unresolved names remain pending until the language
registry version changes. Changed parse ranges expand to surrounding rows before
injection lookup, retaining the source comment-update reactivation policy.

Capture/match streams merge by start ascending, end descending and depth ascending.
Capture range changes keep an already selected capture whose end exceeds the new
start, then reorder the active prefix. Match advancement deliberately returns
true while any layer exists, including after all matches are exhausted; capture
advancement returns false at exhaustion. Parent predicates implement
`has-parent?` and `not-has-parent?`; unknown operators remain accepted. Overrides
select the smallest eligible captured span, retaining inclusive/exclusive endpoint
rules and the first capture for equal-size spans.

A query cursor starts with match limit 64. Its destructor resets byte range,
point range, containing byte/point ranges and maximum start depth before returning
the cursor to its pool. The reset path also runs on construction and query errors.

## External services

`Host` is the typed native/sibling boundary. Requests and replies own their
payloads; callbacks borrow their request and context only for the call duration.
An adapter must retain its own clone before keeping any owner after returning.
All unconnected parsing, querying, anchor and registry callbacks return explicit
errors naming the missing service.

| Interface | Required native or sibling work | Policy implemented in V |
| --- | --- | --- |
| Buffer operations | Resolve/create/compare CRDT anchors; convert points/offsets; supply line lengths and edits since a retained version; format native anchors. | Edit iteration, relative-coordinate conversion, invalidation, range filtering, sorting and summary/seek decisions. |
| Tree operations | Copy and edit Tree-sitter trees; return offset-adjusted nodes, included ranges and changed ranges; lease/configure a parser; format its tree. | Snapshot isolation, parser setup order, included-range updates, timeout handling and commit/rollback. |
| Parse callback | Execute Tree-sitter with the supplied parser, old tree, byte provider and progress callback. | Budget timing and decrement, UTF-8 byte slicing, success/error/timeout distinction and owning returned trees. |
| Query operations | Lease/return a cursor, configure native bounds, start a query, yield captures and matches, and expose the requested node parent kind. | Cursor lifecycle, merged ordering, custom predicates, injection grouping, override selection and retained results. |
| Registry operations | Return the current version and poll name/extension lookup without blocking. An empty list represents pending/failed resolution as in the source's `now_or_never().and_then(ok)` chain. | Retry selection, pending-layer representation, retry ranges and registry-version bookkeeping. |
| Background drop callback | Enqueue the consumed real layer owner onto the host's background worker. | Transfer the actual snapshot payload, release its foreground owner and preserve remaining shared snapshots. |
| Clock and diagnostics | Supply monotonic nanoseconds and native/app log sinks. | Deadline comparison, source trace decisions and local range/layer diagnostic composition. |

The buffer's immutable byte array, maximum point, remote ID, native snapshot and
version must describe the same native buffer state. Native IDs and anchor tokens
are opaque identities, not V pointers. `Node.native` must retain the actual native
tree or node allocation needed for every node operation. Grammar/query metadata
must correspond to its retained native grammar/query owners.

The background-drop callback consumes `Shared[Layers]`; an installed executor
must retain or release that exact owner. The default releases it synchronously
and logs that the background executor is unavailable. This fallback prevents a
resource leak, but connecting the background worker is required for the source's
nonblocking foreground destruction behavior. Tree-sitter, CRDT buffers, parser
and cursor pools, language loading and the editor executor remain external;
this module does not fabricate successful native parsing or query results.

## Ownership and representations

`Shared[T]` and `WeakShared[T]` are program-owned wrappers around the unmodified
standard library's real `sync.arc.Arc` and `Weak`. Their destructors release the
actual Arc/Weak field. Cloning increments the actual allocation's reference
count; weak upgrade cannot revive a released payload. `NativeHandle` owns a
zero-or-one resource allocation, permitting an absent native handle without
cloning a nil Arc. Its final resource destructor calls the installed native
release function.

Snapshot layers, languages, grammars, trees, cursors, callbacks, requests and
replies own their real reachable resources. Concrete destructors release stored
fields directly. `OwnedList[T]` carries ownership with query/metadata results.
Named leases and lexical `defer` clean up fallible paths and temporary owners,
including arrays of partial layers. These avoid current-compiler omissions for
some promoted borrowed aggregates and standard-library generic array elements.
The compiler is not patched and ownership checking remains enabled.

`SyntaxLayer` retains the actual immutable entry and host; `entry()` exposes a
borrow tied to that view. V currently loses a snapshot loan when an array of
borrowed records crosses a fallible return. Real retained views avoid allowing
that untracked reference to dangle. `SyntaxLayer.entry`, `Shared.get` and
`NativeHandle.resource` use apostrophe lifetimes. `OwnedSyntaxLayer` makes a
native tree copy and retains its language and host. Query streams retain owning
snapshot/buffer clones instead of storing Rust's borrowed iterator fields.
Yielded nodes retain the actual native tree, so a result can safely survive its
stream and source snapshot. These adaptations extend immutable owner lifetimes
and are covered by exact native-release tests.

The source SumTree and BinaryHeap are represented by immutable shared entry
arrays and an explicitly ordered work array. Traversal and priority selection
are linear. Temporary entry clones keep ownership explicit across fallible
operations. Source ordering, incremental reuse and invalidation decisions are
preserved; complexity and allocation counts differ. A contiguous owned byte
array replaces the rope chunk provider while preserving every byte offset,
including interior UTF-8 offsets. Public range inputs are byte offsets; callers
using another source `ToOffset` representation resolve it through the buffer
service before calling. Point conversion retains the source's u32 truncation
when converting native Tree-sitter coordinates back to editor coordinates.

## Validation

```sh
python3 scripts/audit_top200_batch_111_143.py ../zed-upstream --module syntaxmap
python3 scripts/validate_top200_batch_111_143.py --module syntaxmap --sanitizers
```

The shared driver builds every production declaration using the latest managed,
unmodified V compiler, records its exact revision and the module fingerprint,
and runs native behavior and positive ownership controls with AddressSanitizer
and UndefinedBehaviorSanitizer. Independent native allocation/release counts
verify tree, cursor, parser, grammar, query, version and context lifetimes.
General leak detection is disabled because standard-library allocations retain
V's ordinary GC semantics under `-gc none`; native owner counts are checked
separately. Marked negative fixtures require rejection of a moved snapshot,
an escaping resource borrow and an escaping borrow of a retained syntax layer.

The source debug/test layer-order invariant is checked in tests and non-production
builds (`$if test || !prod`); production builds retain the translated checker
without calling it automatically. Single parse-step priority uses included-content byte bounds; a
host-expanded anchor range can be wider, as in the Rust source.

The recorded run used unmodified **V 0.5.2** revision
`e35f54e0b45fc5cfdd5300b29e91a4e329649269`. All production declarations,
**20 native behavior groups**, **three exact-line ownership rejection fixtures**
and **one native positive control** pass. Behavior groups and the positive
control use ASan and UBSan. Independent source review covered reparse traversal,
old-layer reuse, descendant invalidation, timeout commit points, registry retry,
injection grouping, parser byte slicing and override endpoint/tie policy.
