// Original production comments from crates/gpui_web/src/ime_mirror.rs.
module webimemirror

// Rust source line 1
// //! The hidden `<textarea>` that connects browser IMEs to GPUI.

// Rust source line 2
// //!

// Rust source line 3
// //! IMEs (software keyboards, composition engines) decide what backspace,

// Rust source line 4
// //! autocorrect, and suggestions mean by inspecting the focused editable

// Rust source line 5
// //! element's value and selection. This module owns that element and keeps a

// Rust source line 6
// //! window of the document's text mirrored into it, so IME edits arrive as

// Rust source line 7
// //! interpretable events instead of operations against an empty field.

// Rust source line 8
// //!

// Rust source line 9
// //! The element's value and selection are only ever written by [`sync`],

// Rust source line 10
// //! reached through [`ImeMirror::schedule_sync`]: every write is observed by

// Rust source line 11
// //! the IME and makes the browser restart the IME's input connection, so

// Rust source line 12
// //! writes must be coalesced to at most one per browser event-loop turn,

// Rust source line 13
// //! landing only after the current gesture's events have all dispatched.

// Rust source line 14
// //! Keeping the element and its write path private to this module makes that

// Rust source line 15
// //! discipline a compile-time guarantee rather than a convention.

// Rust source line 25
// /// UTF-16 code units of document text mirrored on each side of the

// Rust source line 26
// /// selection.

// Rust source line 27
// ///

// Rust source line 28
// /// There is no demand-driven protocol to size this against: an IME's

// Rust source line 29
// /// context requests (e.g. Android's `getTextBeforeCursor`) are answered by

// Rust source line 30
// /// the browser from the element's current state, invisibly to the page, so

// Rust source line 31
// /// the window must be provisioned ahead of time. The lower bound is what

// Rust source line 32
// /// IMEs actually read — sentence-scale context, on the order of a hundred

// Rust source line 33
// /// units. The upper bound is that the window size is a per-keystroke cost,

// Rust source line 34
// /// not a one-time cost: every imported edit diffs the element's full value

// Rust source line 35
// /// against the stored mirror, and every rebuild writes the full window into

// Rust source line 36
// /// the element and re-snapshots it across the browser–IME boundary, all on

// Rust source line 37
// /// the main thread between frames. An IME that would read further than the

// Rust source line 38
// /// window simply sees text truncated at the window's edge — the same thing

// Rust source line 39
// /// it sees near the start of any short field — so oversizing buys nothing.

// Rust source line 42
// /// The element is left alone until the selection gets this close to the

// Rust source line 43
// /// mirrored window's edge (unless it desynchronizes outright). Must exceed

// Rust source line 44
// /// the span an IME plausibly reads or edits around the caret within a

// Rust source line 45
// /// single gesture (a long word plus autocorrect lookback); beyond that,

// Rust source line 46
// /// recentering lazily is strictly better, because every recenter is an

// Rust source line 47
// /// element write and therefore an IME restart.

// Rust source line 50
// /// The hidden `<textarea>` IMEs edit, plus the bookkeeping that relates it

// Rust source line 51
// /// to the document.

// Rust source line 52
// ///

// Rust source line 53
// /// The element and every value/selection write on it are private to this

// Rust source line 54
// /// module; other code interacts through read accessors, focus and

// Rust source line 55
// /// virtual-keyboard control, and [`ImeMirror::schedule_sync`].

// Rust source line 58
// /// The mirror text most recently synced to (or observed in) the hidden

// Rust source line 59
// /// element. `input` events diff the element's new value against this to

// Rust source line 60
// /// recover what edit the IME performed.

// Rust source line 62
// /// The element's selection (in element-local UTF-16 offsets) as of the

// Rust source line 63
// /// last sync or imported edit. Gives IME edits their position relative

// Rust source line 64
// /// to the caret; deliberately element-local, never document

// Rust source line 65
// /// coordinates, which go stale in a collaborative document.

// Rust source line 67
// /// Document offset where the mirror window starts — as a *hint only*.

// Rust source line 68
// /// It is never trusted for edits: every use first re-verifies the

// Rust source line 69
// /// stored window text against the document at this alignment, so a

// Rust source line 70
// /// stale hint costs a window rebuild instead of a misplaced edit.

// Rust source line 72
// /// Whether a coalesced sync is already scheduled for the next task.

// Rust source line 73
// /// Multiple sync requests within one gesture must collapse into a

// Rust source line 74
// /// single element write after the gesture: keyboards sample the field

// Rust source line 75
// /// between writes, and a mid-gesture barrage desynchronizes their word

// Rust source line 76
// /// model.

// Rust source line 78
// /// Whether the `selectionchange` import saw an element selection move

// Rust source line 79
// /// it could not apply (the app selection changed underneath). Sync

// Rust source line 80
// /// normally defers to a pending import when the element's live

// Rust source line 81
// /// selection has moved; a rejected import means no import is coming,

// Rust source line 82
// /// so the next sync must reassert the app's state instead of waiting.

// Rust source line 92
// // A textarea rather than an input: single-line inputs silently strip

// Rust source line 93
// // newlines from assigned values, which would make the mirror text

// Rust source line 94
// // disagree with what was written into it.

// Rust source line 107
// // Android Chrome zooms the visual viewport onto a focused text input

// Rust source line 108
// // whose font is smaller than 16px; with page zoom disabled the user

// Rust source line 109
// // can never zoom back out, so keep the hidden IME input at 16px.

// Rust source line 114
// // The element must stay focused to receive hardware-key and IME

// Rust source line 115
// // events, but on touch-first devices a focused *editable* element

// Rust source line 116
// // invites the browser to summon the virtual keyboard on the next

// Rust source line 117
// // user gesture — including a scroll. Suppress the virtual keyboard

// Rust source line 118
// // until an editable tap, without disabling hardware IME composition.

// Rust source line 133
// // Until an input handler asks otherwise, the element is an IME

// Rust source line 134
// // conduit, not a form field: browser-side text assistance would

// Rust source line 135
// // mutate it behind the app's back.

// Rust source line 140
// /// Maps a [`TextInputConfiguration`] onto the element's text-assistance

// Rust source line 141
// /// attributes. Callers must only invoke this on actual configuration

// Rust source line 142
// /// changes (GPUI diffs before forwarding): mutating the focused element

// Rust source line 143
// /// can restart the IME's input connection.

// Rust source line 190
// // The hidden mirror is not a scroll target: revealing its caret can

// Rust source line 191
// // pan Android Chrome's visual viewport when the keyboard opens.

// Rust source line 253
// /// Adopts the element's current value and selection as the mirror

// Rust source line 254
// /// baseline without writing to the element. Used when the browser

// Rust source line 255
// /// itself applied an edit (an imported IME edit, a composition commit):

// Rust source line 256
// /// the element is already what the IME expects, and echoing a write

// Rust source line 257
// /// back would restart the IME mid-gesture.

// Rust source line 270
// /// Records that an element selection move could not be imported, so

// Rust source line 271
// /// the next sync reasserts the app's state rather than deferring to an

// Rust source line 272
// /// import that is no longer coming.

// Rust source line 277
// /// Schedules a coalesced sync of the mirror for the next task.

// Rust source line 278
// ///

// Rust source line 279
// /// Event handlers must not write to the mirror element mid-gesture:

// Rust source line 280
// /// every write (value, selection) is observed by the IME, and a

// Rust source line 281
// /// sequence of writes inside one gesture desynchronizes its model of

// Rust source line 282
// /// the field (every native-behaving reference — a plain textarea —

// Rust source line 283
// /// performs at most one such change per gesture). Deferring to a

// Rust source line 284
// /// zero-delay timeout coalesces all sync requests from one gesture into

// Rust source line 285
// /// a single write that lands after the browser has finished processing

// Rust source line 286
// /// the gesture's events.

// Rust source line 287
// ///

// Rust source line 288
// /// `sync` is deliberately nested here so that scheduling is the only

// Rust source line 289
// /// way to reach it: a direct synchronous call would reintroduce the

// Rust source line 290
// /// mid-gesture writes this indirection exists to prevent.

// Rust source line 307
// /// Mirrors the text surrounding the selection into the hidden

// Rust source line 308
// /// element.

// Rust source line 309
// ///

// Rust source line 310
// /// With an empty element, Gboard deletes against its private buffer

// Rust source line 311
// /// (the keypress reaches the page only as an `"Unidentified"`

// Rust source line 312
// /// placeholder) and its suggestion strip has no context. Mirroring

// Rust source line 313
// /// a window of real text makes those operations arrive as

// Rust source line 314
// /// interpretable `beforeinput` events.

// Rust source line 315
// ///

// Rust source line 316
// /// All offsets are UTF-16 code units on both sides: GPUI's

// Rust source line 317
// /// input-handler protocol and JavaScript string indexing agree by

// Rust source line 318
// /// construction.

// Rust source line 319
// ///

// Rust source line 320
// /// Writing to the element is a last resort: any rewrite of its

// Rust source line 321
// /// value or selection makes the browser restart the IME's input

// Rust source line 322
// /// connection, which resets the keyboard's state — fatal in the

// Rust source line 323
// /// middle of a keyboard's multi-step edit sequence (suggestion

// Rust source line 324
// /// picks arrive as delete-then-insert pairs). After an imported

// Rust source line 325
// /// edit, the element already *is* a faithful — if off-center —

// Rust source line 326
// /// window of the document, so this first verifies the element

// Rust source line 327
// /// against the document at its current alignment and skips every

// Rust source line 328
// /// write while that holds. The window is rebuilt only when the app

// Rust source line 329
// /// changed independently (caret moved by tap or keybinding, remote

// Rust source line 330
// /// edit inside the window) or the selection drifted too close to

// Rust source line 331
// /// the window's edge to give the IME context.

// Rust source line 337
// // A live element selection that differs from the stored baseline

// Rust source line 338
// // while the value still matches is an IME-driven selection move

// Rust source line 339
// // whose `selectionchange` import hasn't dispatched yet (the event

// Rust source line 340
// // is asynchronous, and this sync may run first). The element owns

// Rust source line 341
// // the selection until that import runs: writing now would clobber

// Rust source line 342
// // an in-progress gesture, e.g. Android's slide-on-backspace

// Rust source line 343
// // growing its selection. The import reconciles the two sides and

// Rust source line 344
// // schedules a fresh sync when it cannot adopt the move.

// Rust source line 365
// // The mirrored window never crosses the handler's editable

// Rust source line 366
// // range: everything in the element is reachable by multi-step

// Rust source line 367
// // IME edit gestures (word deletion, autocorrect rewrites), so

// Rust source line 368
// // text outside the range must not be mirrored at all. The IME

// Rust source line 369
// // sees the range's edges as the field's edges.

// Rust source line 383
// // A caret move within the existing window (a tap into nearby

// Rust source line 384
// // text) must update only the element's selection, like a native

// Rust source line 385
// // tap in a plain textarea. Rewriting the value restarts the IME

// Rust source line 386
// // connection, which desynchronizes the keyboard's word model

// Rust source line 387
// // right when it is about to act on the tapped word.

// Rust source line 431
// // Read the selection back rather than trusting the computed

// Rust source line 432
// // values: the browser clamps out-of-bounds positions, and a

// Rust source line 433
// // stored selection the element doesn't actually have would

// Rust source line 434
// // corrupt the next diff.

// Rust source line 445
// /// Attempts to represent a changed app selection as a pure element

// Rust source line 446
// /// selection move within the existing mirror window.

// Rust source line 447
// ///

// Rust source line 448
// /// The stored window-start hint is re-verified textually against the

// Rust source line 449
// /// document before use, so a stale hint (remote edit, any drift) fails

// Rust source line 450
// /// verification and falls through to a full window rebuild rather than

// Rust source line 451
// /// mispositioning the selection.

// Rust source line 466
// // The new selection must sit inside the window with enough context

// Rust source line 467
// // on both sides — except where the window is pinned to a boundary (of

// Rust source line 468
// // the document or of the editable range), where less context is all

// Rust source line 469
// // the context there is. This is the common case: a chat thread's

// Rust source line 470
// // caret usually sits at the end of the document, where the window has

// Rust source line 471
// // no right margin at all.

// Rust source line 472
// // A window that leaks outside the editable range mirrors text the IME

// Rust source line 473
// // must not reach, however consistent it is.

// Rust source line 491
// // Verify the hint: the stored window text must still equal the

// Rust source line 492
// // document at this alignment. Asking for one unit extra also

// Rust source line 493
// // determines whether the window reaches the document's end, which

// Rust source line 494
// // excuses a missing right margin, as does reaching the editable

// Rust source line 495
// // range's end.

// Rust source line 532
// /// Whether the hidden element, at its current window alignment, is still

// Rust source line 533
// /// an accurate mirror of the document around the app selection with

// Rust source line 534
// /// enough context on both sides. When this holds, a sync must not touch

// Rust source line 535
// /// the element (see [`sync`] on why writes are harmful).

// Rust source line 552
// // The element's real selection must match what we believe it is.

// Rust source line 558
// // Enough context on both sides of the selection, unless the window

// Rust source line 559
// // is pinned to a boundary of the document or of the editable range

// Rust source line 560
// // (start of window at the left boundary, or window end at the right

// Rust source line 561
// // boundary — the document's approximated by the stored window being

// Rust source line 562
// // shorter than requested on that side).

// Rust source line 567
// // A window that leaks outside the editable range mirrors text the IME

// Rust source line 568
// // must not reach, however consistent it is.

// Rust source line 582
// // Verify the window genuinely reaches the end of the document

// Rust source line 583
// // by asking for one unit past the stored window.

// Rust source line 597
// // The stored window must still equal the document at this alignment

// Rust source line 598
// // (a remote edit inside the window invalidates it), and the element

// Rust source line 599
// // must still hold exactly the stored text.

// Rust source line 616
// // The element selection corresponds to the app selection end too?

