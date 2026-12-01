# Terminal element: ownership compiler notes

The validated compiler is unmodified V source `bcc7f9b287e07a8f2dbaaeed4b01c659445840a4`, ownership binary SHA256 `9c87c8061888a43757fcd8d3632dcc1c207e960c6b8b27628f1fe2031f788736`. Its authoritative ownership document SHA256 is `a4529731125578331ba9428c4a22691b96b7f1a70f6bd4c8292948a717bbf1fd`. Every build uses the real `-ownership` flag. No compiler patch, unsafe suppression, generated-C edit or skipped diagnostic is used.

The port follows measured limitations established in prior batches:

1. Production logic uses ordinary functions with explicit borrowed, mutable or consuming parameters. Native IClone/Drop methods are thin forwards. The NativeCore destructor forwards through an ordinary helper, so its local retained-parent collection receives ownership cleanup.
2. Owning options become zero-or-one owner arrays. Copy-only options remain Options. This is essential for cursor text, tooltip/block elements, marked text, weak upgrades and returned element IDs.
3. Consuming aggregate APIs clone outgoing fields before their source aggregate is destroyed. This avoids the measured partial-field transfer cleanup defect while preserving consumption at the public boundary.
4. Borrowed nested cell getters return independent owning snapshots instead of unenforced returned nested references. The two real interface declarations remain present and have four concrete native forwarder methods.
5. A direct `cell.fg`/`cell.bg` projection through a borrowed IndexedCell was reported as a moved borrow despite Color containing only scalar fields and implementing Copy. `copy_color` reconstructs the scalar fields explicitly. The production source passes ordinary ownership checking without a bypass.
6. Iterating an ownership-bearing interface array by value requires a Clone method not present on the Rust trait. The interface conversion indexes borrowed array storage and calls its borrowed methods; it does not add a spurious Clone requirement.
7. Native parent attachment preserves the original Arc allocation. A second wrapper allocation would incorrectly expire WeakEntity when only external original clones remained. This was an implementation fidelity issue found in review, corrected with shared parent keepers and an external-view regression.

Mutable aggregate self-spread, consuming owning map guards, partial field moves and raw pointer ownership shortcuts are avoided. Array wrappers make ownership of returned vectors explicit. Interface normalization and snapshot/batch cloning add allocation costs; the adapter guide records them.

The ownership compiler does not provide the regular V test-runner command. The focused `_test.v` is compiled directly to a real native executable and executed. Full module validation adds `-no-skip-unused -shared`; plain shared compilation could omit uncalled production methods. Exact native symbols and the two bodyless interface signatures are checked separately.

Native acquisition/final-release assertions include callback-context liveness, child-before-parent release and weak identity across destruction of the creating element/Host. AddressSanitizer uses GCC, `-gc none`, frame pointers and no PIE. Leak detection is disabled because this check targets invalid access/free and native lifetime behavior; V shared/standard-library heap allocation reclamation is not claimed. Both ordinary and sanitized logs reject guarded duplicate-free diagnostics even if a program exits successfully.
