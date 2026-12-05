# Editor folding translation

`editorfold` translates every production function and logic comment in
`crates/editor/src/fold.rs` at Rust revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The source manifest records the full
1–1172 production range, 47 functions, and 21 comment tokens.

## Ownership and native boundaries

`Editor` owns the buffer, display map, and task handles. `Snapshot` owns its
snapshot lease and data. Native handles use the shared `lsplogstore.Entity`
reference-counted lease; cloning a lease shares ownership, while ordinary V
arrays, strings, render plans, fingerprints, and continuations move under
`-ownership`. A custom crease toggle retains its editor entity as the Rust
`Arc` callback does. The ordinary disclosure callback holds a weak entity,
matching GPUI's `Window::listener_for`. Callbacks and UI task continuations
check their editor identity before applying an update.

Rust's application-borrowed folded-buffer set becomes an owned `FoldedBuffers`
read guard containing the display-map lease and a stable ID snapshot. Its
`ids['a]()` getter returns `&'a []u64` tied to the guard. This preserves a
read-only borrow without pretending that V can borrow through a foreign GPUI
application lifetime. The linked host must obtain the IDs atomically with its
display-map read. The rejection fixtures verify a render-data borrow and moved
placeholder/fingerprint values; the imported positive fixture exercises valid
clones and guard borrows.

`Host` describes missing GPUI, DisplayMap, buffer, selection, settings,
EditorDb, and executor operations. `Adapter` is a compileable implementation
whose unbound methods panic by name. A linked host overrides those operations;
there is no invented success path. Coordinate conversion, crease lookup,
native fold mutation, text-object discovery, and collection mutation belong to
those external modules in Rust. All decisions made by this source remain in
V: nested-level traversal, selection exclusion, range construction, folding
and unfolding rules, update/notification order, restoration guards, fingerprint
validation and relocation, asynchronous continuations, and newline rendering.
The host's `remove_buffer_selections` must change selections as one operation
and retain the pre-change selection anchors represented in its snapshot for
`invalidate_selection_goals`.

`TextRange` explicitly carries point, offset, or anchor ranges in place of
Rust's generic `Range<T: ToOffset + Clone>`. Theme-dependent newline rendering
is an owned render plan: the host resolves `status.hint_background`,
`status.hint`, and `buffer_font` when rendering, as the original closure does.

## Asynchronous work

The executor takes ownership of each `Work` and returns a cancellation handle.
Replacing an editor task handle cancels the prior task according to the host's
native task contract. Multi-buffer fold/unfold work captures a weak editor,
takes a fresh snapshot when polled, and ignores a disappeared editor. Newline
scanning moves the editor snapshot and existing fold list into `NewlineScan`;
the background executor runs its implemented `run` method, and the UI work
applies only a changed result. It preserves the distinct right/left anchor
biases and the newline placeholder's nonmerging, unconstrained behavior.

Persistence captures the database, file path, and fingerprints independently
of a live editor. `Work.poll_background` waits for the source's 200 ms
serialization throttle, then saves nonempty folds or deletes the file's folds,
waits for the native request, and logs a contextual error if it fails. It can
run after the editor is gone. The native database host must provide the same
transactional operations as the untranslated EditorDb; SQL implementation is
not present in this Rust file.

Both boundary fingerprints are computed inside each fold, clipped to valid
UTF-8 boundaries. Restoration keeps valid original offsets, otherwise searches
fingerprints in source order, preserves same-fingerprint fold length, rejects
missing/nonpositive ranges, and clips restored offsets with the original
biases. Empty selection overlap uses the source's strict range comparisons.

## Verification

The behavior tests exercise renderer ownership and callback direction,
nonrecursive versus recursive nested folds, strict overlap, display/buffer
coordinate order, buffer selection invalidation and events, pending selection
unfolding, weak task cancellation, level and indentation traversal, UTF-8
fingerprints and relocation, persistence timing/deletion/error contexts,
single-line async replacement and unchanged results, load guards, and native
wrapper/empty-range side effects. Run the batch8 validator with
`--module editorfold --sanitizers` for the source audit, ownership compilation,
behavior tests, exact-line negative fixtures, positive import, and ASAN/UBSAN.
