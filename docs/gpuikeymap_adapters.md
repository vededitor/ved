# GPUI keymap translation

Rank 327 translates all 13 production functions of `crates/gpui/src/keymap.rs` at Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`. GPUI's Apache-2.0 license is retained. The inline Rust tests are outside the production selection. All 49 exact production comment tokens appear beside their corresponding declarations and logic in `keymap.v`; `source_comments.v` also retains the earlier provenance ledger.

The keymap implements action indexing, version changes, null/Unbind display filtering, context depth and reverse insertion precedence, metadata-based source priority, pending chord cancellation, and possible-next dispatch simulation. It retains the originally typed keys when completing candidate chords; using only a binding's own prefix would change physical/logical matching.

Bindings and indices are owned. Immutable methods borrow the map; public binding views use explicit apostrophe lifetimes. Returned `OwnedBindings` collections expose `len` and a lifetime-bound `binding(index)` reference. Their explicit destructor releases all binding owners and vector storage. Each returned binding clones action and keystroke values while sharing the predicate and optional `action_input` via `sync.arc`, translating Rust's immutable `Rc` without deep-copying the predicate. Internal completed inputs borrow keystrokes rather than cloning their strings. Optional shared fields are read directly through smart casts, preserving their owners; regression assertions check shared allocation identity and exact strong counts. The map explicitly drops its entries and indices, and borrowed binding views cannot escape that owner.

Missing sibling services are four typed callbacks on `KeymapAdapters`: key equivalence, action equality, predicate depth, and predicate superset. Their defaults panic with a precise missing-adapter message. A native bridge must supply canonical identity/payload carriers and callbacks; no successful native dispatch is simulated by a placeholder. Core keymap logic is implemented here.

Those four function hooks are stateless, noncapturing external entry points. Captured native resources must have explicit owning carriers; ordinary raw V function values do not provide the captured-owner destruction required by this port on the recorded compiler revision.

Action queries materialize scalar indices instead of exposing a lazy Rust iterator. The referenced bindings remain borrowed and ordered. Pending structural keystroke sequences use a collision-free length-prefixed hash key. `Keystroke.native_id` must be a stable canonical value for any additional platform-specific equality fields, not a transient object address; identical native binding keystrokes must receive identical carriers. `add_bindings` takes an owned batch and moves its elements in insertion order without cloning their Arc owners.

Sixteen focused behavior groups cover ordering, versions, null source metadata, targeted Unbind, context depth, shared predicate ownership, pending cancellation, typed-prefix preservation, final predicate release, shared action-input metadata through every returned-binding route, repeated context filtering without consuming the predicate, context-superset and action-payload filtering, minimum null metadata, re-enabled chords, add/clear ownership transfer, and returned clone lifetime. Three exact-line rejection fixtures cover a moved keymap, replacing a borrowed keymap, and escaping borrowed bindings; an imported positive control checks borrowed reuse.

The current unmodified compiler accepted a plain returned binding array but did not emit its scope cleanup, retaining its final native predicate/input owners. `OwnedBindings` provides an explicit destruction boundary; Weak-expiry regressions verify the result after the keymap is cleared and after the final returned collection leaves scope. No unsafe code or compiler changes are used.

Validation passes with unmodified upstream V `4399ee9ac51b7d200bcb90e54b2765259e325021`: exact source/function/comment audit; every production declaration compiled with `-ownership -no-parallel -cc gcc -gc none -nocache -no-skip-unused -shared`; all sixteen behavior groups; three exact-line ownership rejections; and the imported positive compile/run control. Behavior groups also run under AddressSanitizer and UndefinedBehaviorSanitizer, with leak detection disabled; actual Arc/Weak expiry is checked independently.

```sh
V_COMPILER="$PWD/build/toolchain/v/v_ownership" \
  python3 scripts/validate_top400_after300_batch9.py ../zed-source \
  --module gpuikeymap --sanitizers --output build/gpuikeymap_validation.json
```

Native integration still requires the four external callbacks described above.
