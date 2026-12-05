// SPDX-License-Identifier: Apache-2.0
module iostextinput

// Exact production-source comment corpus; behavioral comments also appear
// beside the corresponding implementation. Inline tests are excluded.
// Rust line 150
// UIKit can end native editing or transfer it to another view
// Rust line 151
// without changing GPUI focus. A repaint must not reclaim it.
// Rust line 184
// GPUI only reports post-edit invalidation. Defer until its
// Rust line 185
// Window borrow is released before UIKit queries the handler.
// Rust line 472
// GPUI's bounds and hit testing use the rendering view's coordinate space,
// Rust line 473
// not the hidden responder's one-point frame.
// Rust line 526
// Retaining the token in native objects prevents identity reuse, even
// Rust line 527
// after returning to a field or destroying and recreating a responder.
// Rust line 591
// Taking the handler during draw must not clear this identity: the
// Rust line 592
// replacement adapter can still represent the same focused document.
// Rust line 607
// Draw temporarily takes the handler and owns the GPUI Window borrow.
// Rust line 608
// A single deferred reconciliation observes its final state, never a
// Rust line 609
// stale queued request to become first responder after focus was lost.
// Rust line 658
// GPUI can report a zero-width insertion location; UIKit needs a visible caret.
// Rust line 687
// UIKit cannot represent an adjusted range alongside the returned string.
// Rust line 688
// Do not shift the origin or expose text across an editable-region boundary.
// Rust line 703
// NSString uses UTF-16 and keeps surrogate pairs, combining marks, and
// Rust line 704
// emoji sequences together. Check first: its API raises on an invalid index.
