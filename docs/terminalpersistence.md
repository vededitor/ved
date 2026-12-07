# Terminal persistence

Translation of rank 673, [`crates/terminal_view/src/persistence.rs`](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/terminal_view/src/persistence.rs), from Zed revision `1ee5d079e0c70319134f3579db345be210b808bb` (blob `63cf29dc78b5bbf255da1e30f2b1947f78d38483`). The function map covers all 14 production functions and all six source comments.

## Translated behavior

Serialization recursively preserves the split axis and flexes. It includes ordinary terminal items, skips task terminals and other item types, and includes the active item only when it was serialized. The pinned count is preserved as stored, even when some pinned tabs were excluded.

Restoration supports both the legacy list of item IDs and the split tree. An item batch starts every job before waiting for any result; successful results retain input order, and failures are logged after the batch completes. A split tree awaits children in order, skips children whose pane creation failed, collapses a group with one surviving child, and selects the first surviving active pane. Restored pinned counts are clamped to the actual item count. Empty restored panes attempt a shell using the default working directory; shell failures remain logged failures and do not discard the pane.

The implementation preserves tabs and panes opened during restoration. Existing active tabs take priority over the saved active item. An interim active tab whose index cannot be found does not fall back to the saved selection. Interim panes with items are appended to the right of the restored active pane; the first focused interim pane becomes active. The returned item count includes restored panes before interim panes are appended. Top-level panel update errors propagate, while the source's intentionally ignored pane update errors remain ignored.

`TerminalDb` retains all four migrations and five query plans. Its directory write binds item ID, workspace ID, lossless path bytes, and lossy path text in that order. Directory reads continue selecting the legacy BLOB column. Title writes retain the explicit `(workspace_id, item_id)` conflict target and update only `custom_title`; `None` becomes SQL NULL. Workspace moves bind the new workspace, old workspace, then item ID. Identifier bindings carry the full unsigned item ID to the native database binder without an implicit narrowing conversion.

## Ownership and native boundaries

Serialized records, trees, query plans, and task captures are owned V values. `PanelRestore` and `DbWrite` are one-shot work values. Native entity/job leases use `Arc` so clones share one native reference, and the final V clone invokes the native release exactly once. Weak handles own an actual native weak lease: upgrading asks the native adapter whether the entity remains alive. Each native lease retains the runtime needed to release it, so dropping the caller's runtime does not invalidate outstanding handles.

`Runtime.api['a]` uses the current apostrophe lifetime syntax and ties an internal borrowed interface to its owning runtime. The public `runtime` and `admit_native` constructors are explicitly unsafe admission boundaries. A native implementation must own its retained captures, destroy those captures, return a fresh native lease for each returned identifier, and avoid retaining borrowed requests. `admit_native` transfers one existing strong lease; it does not invent one from a numeric identifier.

The missing GPUI, terminal, thread-safe database, and executor APIs are described by `NativeApi`. The native executor starts jobs immediately and cooperatively drives `await_*` until they resolve. `run()` executes the translated task body in that executor context; this standalone module does not provide a GPUI event loop, a polling scheduler, or a live database connection. Dropping an unrun task releases its captures. Releasing the final lease of an unfinished native job must cancel that job in the native adapter. The adapter also implements UI update guards and retains resources passed to item insertion, view construction, and center replacement before returning.

The database adapter prepares each local `Query`, binds its typed values from index one in order, then executes it. The first prepare, bind, or execute error must resolve the native write job with that error. Read errors propagate directly. `NativePath` transports the platform's database encoding of `PathBuf` and its `to_string_lossy` spelling; it does not replace non-UTF-8 paths with their display text.

The missing derived Serde implementation is an explicit `SerdeAdapter` boundary. Its required representation is the externally tagged `Pane`/`Group` enum, an untagged array alternative for legacy item IDs, optional `active_item_id` retained for compatibility, and default zero when `pinned_count` is absent. The explicit axis encoder and decoder are implemented locally and preserve the original invalid-axis error. The module does not claim to supply a complete JSON parser or encoder.

The current compiler rejects some transfers of recursive array payloads as already moved. The restoration implementation therefore borrows returned recursive results, builds independent member trees, and explicitly clones their shared native owners. It does not add an unsafe lifetime escape or disable the ownership checker.

Completed work uses explicit owner scopes as well as cancellation cleanup. `PanelRestore.run` and `DbWrite.run` release their captured runtime and native leases on success and error; the database job lease is also released after its await. UI update guards finish before their owning panel/pane leases are released. Private `NativeOwners` and `RestoredBatch` owners drain their arrays and release the backing storage, while the panel-finishing helper borrows the recursive result for its call. Indexed traversal clones directly from the owning collections, avoiding the compiler's extra retained copies of owning foreach variables. These changes preserve the source's operation and notification order.

## Safe integration

The model API works without a native runtime:

```v
import terminalpersistence as persistence

fn main() {
    pane := persistence.SerializedPane{
        children: [u64(3), 7]
        active_item: 7
        pinned_count: 1
    }
    saved := persistence.split_panel(persistence.pane_group(pane))
    assert saved.items.group.pane.children.len == 2
    assert persistence.deserialize_axis('vertical')!.serialize() == 'vertical'
}
```

Once a native integration has supplied valid owners, ordinary restoration is safe and consumes its captures:

```v
fn restore(workspace persistence.WeakNative, project persistence.Native,
    panel persistence.WeakNative, saved persistence.SerializedTerminalPanel,
    runtime persistence.Runtime) !uint {
    task := persistence.deserialize_terminal_panel(
        workspace, project, 42, saved, panel, runtime)
    return task.run()
}
```

The previously translated `terminalpanel` sibling has native `serialize_pane_group` and `deserialize_panel` operations. A native integration can route those operations here; this translation does not modify the sibling or claim that the cross-module wiring is already installed.

## Validation

The focused validator builds every production declaration with unmodified V `0.5.3 a941386`, `-ownership`, `-gc none`, and `-no-skip-unused`. Fifteen behavior groups cover the restoration branches above, SQL binding/null/error behavior, and exact final release of runtime, strong/weak leases, and task captures. Completed-restore counters cover legacy items, multi-child split trees, focused interim panes, failed upgrades/updates, failed item restores and shell fallbacks. Completed database writes check runtime, connection and job release on both success and error. The recording adapter also releases its temporary pane clones after inspecting their IDs. Four moved-owner rejection fixtures, including both restoration and database-write tasks, and an imported positive control exercise the public APIs. Behavior tests and the positive control also run under AddressSanitizer and UndefinedBehaviorSanitizer. Leak detection is disabled by the shared validator, so the receipt is not a whole-program leak-free claim.

`terminalpersistence/sqlite_test.py` independently executes the actual migration and query literals from `database.v` against SQLite. Its checks include preserved legacy data, the removed global uniqueness constraint, path backfill, non-UTF-8 BLOB preservation, title upserts that leave paths intact, NULL titles, workspace moves, and foreign-key cascading deletion. The separate receipt includes hashes of the production SQL file and the test.

```sh
TMPDIR="$PWD/build/tmp" V_SKIP_VVMRC=1 \
V_COMPILER="$PWD/build/toolchain/v/v3_ownership" \
python3 scripts/validate_range600_batch1.py build/upstream \
  --module terminalpersistence --sanitizers \
  --output build/terminalpersistence_range600_validation.json

python3 terminalpersistence/sqlite_test.py \
  build/terminalpersistence_sqlite_validation.json
```
