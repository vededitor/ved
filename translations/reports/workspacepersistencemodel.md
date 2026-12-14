# Workspace persistence model

Translation of rank 693, [`crates/workspace/src/persistence/model.rs`](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/workspace/src/persistence/model.rs), from Zed revision `1ee5d079e0c70319134f3579db345be210b808bb` (blob `bce7d4341cbd6ce887ed0bd31d2b7ec120fce133`). The map accounts for all 20 production functions and 16 comments. Two Rust `cfg(test)` defaults are excluded from production; the tests construct their equivalent values explicitly.

## Behavior preserved

Project-group conversion invokes the sibling path serializer/deserializer, clones an optional remote host, and preserves the expanded flag. The default expanded flag is true. Remote connection kinds serialize as `ssh`, `wsl`, or `docker`; all other spellings fail optional decoding. Multi-workspace defaults, the `project_group_keys` compatibility alias, and the optional sidebar state are represented explicitly. The complete workspace record retains the distinction between authoritative reopen paths and historical identity paths.

Dock SQL columns and bindings use left, right, then bottom order. Each dock reads/writes visible, optional active panel, then zoom. NULL visible/zoom values default to false. Each operation uses the actual next index returned by the native statement adapter and propagates its first failure. Serialized items use four columns in kind, item ID, active, preview order, preserving the full unsigned ID.

Merging panes opened during restoration collects every newly opened item ID and whether any newly opened pane is active. If the new tree contains no items, the saved tree is returned unchanged. Otherwise, duplicates are removed from saved panes, only removed items within the original pinned prefix reduce the pinned count, and saved active flags are cleared when an opened pane is active. The resulting root is a horizontal split containing the filtered saved tree and opened tree. Mutable pane traversal remains depth-first in child order.

`add_saved_rows` preserves sorted path traversal and each saved vector's order. Existing rows win when their callback-provided row number matches. Rows newly inserted from the same saved vector participate in later duplicate checks. The implementation does not add a `Clone` requirement to the generic row type: accepted rows move, and rejected rows are destroyed. `Rows[T]` is an ordered-vector representation of the source BTreeMap, with `Arc` path owners. Insertion and merging receive the platform `Path::Ord` adapter synchronously; the same comparator must be used consistently. Native path component equality is not replaced with display-string equality.

Restoration starts every item task before waiting, retains a `None` position for each failed task, and logs failures after all started tasks resolve. The last active and preview markers win even when that last marked item fails; there is no fallback to an earlier marked item. The pinned count is the number of successful items within the saved pinned prefix, and is set before adding any tab so the native maximum-tab policy cannot close pinned tabs. Successful items are added with both activation and focus flags true; explicit activation uses the original false/false flags.

Split children restore sequentially. The first surviving active pane wins, empty groups disappear, and single-child groups collapse. A pane with no restored items is force-removed. Creation, item start, item wait, pane update/read, and removal failures retain the source's propagation or logging behavior, including its exact `Could not deserialize pane)` context spelling. `GroupRestore.run()` returns an owned array of length zero or one to represent the source's optional tuple; each restored item similarly contains zero or one native owner.

## Ownership

Item-kind strings use `SharedText`, an `Arc[string]` owner with explicit destruction, value equality, and explicit cloning. Native entity/job handles retain a runtime owner and release the native lease exactly once when the final shared V owner is destroyed. Native weak handles own native weak leases and ask the adapter to upgrade them; they do not extend an entity's strong lifetime.

`PaneRestore['a]` borrows the serialized pane for the original source lifetime. Its constructor accepts `&'a SerializedPane`, and the compiler rejects returning such a future from a local serialized pane. Internal API borrows and public `SharedText.view['a]()` / `SharedPath.view['a]()` use the current apostrophe lifetime syntax. Native entity captures are cloned owners. This safely extends those entity captures while preserving the source record's borrow.

Group and pane work values are consumed by `run()`. Deferred `drop_owned(task)` releases captures on both success and failure, after evaluating the result. Dropping an unrun task also destroys its captures. Recursive group/member trees are rebuilt through borrows and shared-owner clones where the current compiler rejects recursive aggregate transfers. Indexed clone calls borrow the source element directly; they avoid extra owning foreach temporaries that the current compiler can retain when a clone result escapes. Generic duplicate rows and temporary native outcomes are explicitly disposed of.

Current upstream V deprecates `usize` in favor of `uint`. The compiler emits native C `size_t` for the pinned counts and indices used here, preserving the platform-width source type.

## External boundaries

`NativeApi` is the missing GPUI entity/update, item registry, and executor interface. The runtime admission constructor is explicitly unsafe: implementations must own all retained captures, release them correctly, return a retained native lease for every returned identifier, and never retain borrowed requests. `admit_native` transfers an already valid strong native lease. The adapter must retain items inserted into panes, keep workspace-owned panes alive, honor weak upgrades, and cancel unfinished jobs when their final lease is released.

Native `start_item` begins work immediately. `await_item` cooperatively drives the native executor until the already-started job completes. The standalone module executes the source's task bodies through that boundary; it does not provide a GPUI event loop or polling scheduler. It does not claim that the existing workspace module has already been wired to these functions.

`Statement` supplies native sqlez conversions and errors. `PathListCodec` supplies the missing sibling PathList serialization calls. `SerdeAdapter` supplies the derived codec and its alias/default rules. Remote options, window bounds, bookmarks, breakpoints, toolchains, and scopes are distinct lossless owned payload types because this source never inspects their internals. Their supplier preserves native encoding, scope ordering, and toolchain insertion-order uniqueness. These boundaries are typed placeholders, with no invented success fallback.

## Safe model integration

```v
import workspacepersistencemodel as model

fn main() {
    item := model.new_item('Terminal', 7, true, false)
    saved := model.pane_group(model.new_pane([item], true, 1))
    retained := saved.clone()
    drop_owned(saved)
    assert *retained.pane.children[0].kind.view() == 'Terminal'

    opened := model.pane_group(model.new_pane(
        [model.new_item('Editor', 8, true, false)], true, 0))
    merged := retained.with_panes_opened_while_restoring(opened)
    assert merged.children.len == 2
    assert !merged.children[0].pane.active
}
```

## Validation

The source audit maps all production declarations and comments. The focused suite covers conversion/default rules, dock/item SQL ordering and error stops, pane traversal/merge, move-only generic row deduplication, restoration ordering and pinned failure accounting, active/preview selection, empty-pane removal, and native task cleanup. Release counters test discarded rows, canceled jobs, completed task results, and runtime captures. Imported ownership controls cover moved groups/tasks and escaped source-local borrows.

The full validator uses unmodified upstream V `0.5.3 a941386` with `-ownership`, `-gc none`, and `-no-skip-unused`. All behavior groups and imported positive controls also run with AddressSanitizer and UndefinedBehaviorSanitizer. Leak detection is disabled by the shared validator; exact resource counters cover the identified owner-release risks without claiming a complete native application leak audit.

```sh
TMPDIR="$PWD/build/tmp" V_SKIP_VVMRC=1 \
V_COMPILER="$PWD/build/toolchain/v/v3_ownership" \
python3 scripts/validate_range600_batch1.py build/upstream \
  --module workspacepersistencemodel --sanitizers \
  --output build/workspacepersistencemodel_range600_validation.json
```
