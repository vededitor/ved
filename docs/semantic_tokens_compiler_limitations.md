# Semantic-token ownership compiler notes

The measurements and compiler hashes below describe the original translation baseline. They remain historical evidence; current source and binary checks are recorded separately in `semantic_tokens_revalidation.json`.

Compiler source: `bcc7f9b287e07a8f2dbaaeed4b01c659445840a4`. Compiler binary SHA256: `9c87c8061888a43757fcd8d3632dcc1c207e960c6b8b27628f1fe2031f788736`. Authoritative `doc/ownership.md` SHA256: `a4529731125578331ba9428c4a22691b96b7f1a70f6bd4c8292948a717bbf1fd`. The compiler, generated C and ownership diagnostics are unmodified. No unsafe bypass or diagnostic suppression is used.

## Measured whole-receiver assignment defect

A COW refresh test failed when `make_unique(mut value HighlightMap)` assigned a newly cloned whole aggregate to its receiver: `value = replacement.clone()`. The generated C assigned through `*value` and then emitted `semantictokens__HighlightMap__drop(&(value))`, even though `value` was already a pointer. The subsequent map lock accessed corrupted storage. This was reproduced by the ordinary runtime and GCC AddressSanitizer.

The source-level correction makes `HighlightMap.core` mutable and assigns `value.core = replacement.core.clone()`. Field replacement receives normal ownership cleanup and does not schedule a custom Drop on the receiver pointer. `clear_highlights` uses the same field replacement for its shared-map branch. `copied_highlight_map` creates an independent destination with `new_highlight_map`, clones entries and mutation metadata, then returns a retained Arc. The final behavior suite exercises COW removal, shared clear, retained old snapshots and native interner releases. Generated C was inspected read-only in the ignored build directory; it was never changed.

## Measured branch-local native-owner cleanup

The first GCC ASan run caught a separate use-after-free in the fixture's `mock_request` match arm for `new_interner`. A branch-local `Native` was cloned into a returned owning `Reply`, then generated branch/return cleanup attempted to drop the local owner twice. Extracting `mock_new_interner()` as an ordinary helper gives the owner one lexical scope and preserves the consumed/retained contract. This is a fixture lowering change, not a change in interner semantics. The final runtime checks every acquired native resource is released exactly once while its service context remains live.

## Other applied source-level lowerings

Production state changes are ordinary functions with explicit receiver parameters. Required `IClone` and `Drop` methods are thin forwards. Owning optional values use zero-or-one owner arrays rather than owning Option storage; style/anchor options are copy-only tagged wrappers. Outgoing fields from consumed aggregate configurations or native replies are independently cloned, preserving the public consuming API while avoiding partial-move cleanup hazards.

Custom Drop implementations explicitly release descendants: editor tasks precede its Host, task receivers/captures precede its Host, map entries release their sets, and sets release interner owners. Parent callback owners live in the original native Arc's shared state, so adding a service parent does not change weak-reference identity. Retained aggregate wrappers keep parent/entry clones alive until after shared locks have been released. Nested V locks are not supported; COW copies first read the source and then lock the independent destination.

The ownership compiler accepts borrowed array receivers but treats iteration over `&[]string` elements differently from direct owned-field borrows. `named_style` borrows its containing Rule instead. Stylizer rule indexing also borrows through the owning aggregate directly rather than taking an address through a separately borrowed array pointer. These are safe borrow-shape changes.

The source's lifetime-generic iterator has one immediate consumer. An ordinary function borrows the five source inputs during the exact ordered conversion loop and returns an owned aggregate of copied highlights. The source async closures become unique typed task/fetch state. No pointer-to-ID or static closure-context substitution is used.

## Verification boundaries

Historical baseline evidence is in `semantic_tokens_validation.json` and `semantic_tokens_freeze.json`. Current verification is in `semantic_tokens_revalidation.json`, with the latest ownership fixtures in `semantic_tokens_ownership_validation.json`. The complete library build includes `-no-skip-unused -shared`; `nm` must contain every recursively mapped production, closure, macro and native-ownership symbol. The direct `_test.v` executable is used because the ownership compiler's normal test runner command is unavailable.

ASan runs GCC with `-gc none`, debug symbols, frame pointers and no PIE. `detect_leaks=0:halt_on_error=1` checks invalid access/free behavior; exact native resource counts independently check finalization and context lifetime. There is no claim that all V internal heap allocations are leak-audited. Native sibling leaves remain real integration requirements, documented in `semantic_tokens_adapters.md`.
