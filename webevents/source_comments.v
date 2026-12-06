// SPDX-License-Identifier: GPL-3.0-or-later
module webevents

// Rust line 19
/// A DOM event listener that is removed from its target when dropped.
// Rust line 20
///
// Rust line 21
/// Dropping the `Closure` alone would leave the listener attached to the DOM
// Rust line 22
/// pointing at a freed function; the next event would then throw "closure
// Rust line 23
/// invoked after being dropped". Keeping the target alongside the closure
// Rust line 24
/// lets `Drop` unregister the listener first.
// Rust line 48
/// Registers with `{passive: false}` so that `preventDefault()` works.
// Rust line 49
/// Needed for events like `wheel` which are passive by default in modern
// Rust line 50
/// browsers. Removal does not need to match the `passive` option, so
// Rust line 51
/// `Drop` works the same as for [`EventListenerHandle::add`].
// Rust line 226
/// Records the latest modifier state and reports whether it changed, so
// Rust line 227
/// that `ModifiersChanged` is only dispatched on actual transitions
// Rust line 228
/// rather than for every key event.
// Rust line 248
// Capture the pointer so drags that leave the canvas keep
// Rust line 249
// delivering pointermove/pointerup here; otherwise a release
// Rust line 250
// outside the canvas is never seen and `pressed_button` stays
// Rust line 251
// stuck. The capture is released implicitly on pointerup.
// Rust line 255
// Android can reopen a manually dismissed keyboard on the
// Rust line 256
// next touch even without another focus() call. Disarm the
// Rust line 257
// still-focused mirror before the browser handles that
// Rust line 258
// gesture; only an editable tap may enable its keyboard again.
// Rust line 278
// Keyboard and IME focus intentionally do not change here:
// Rust line 279
// whether this touch is a tap or a pan is only known at
// Rust line 280
// release, and only a tap may affect them (see
// Rust line 281
// `touch_tap_candidate`). The release handler still runs
// Rust line 282
// within a user gesture, as keyboard summoning requires.
// Rust line 341
// A recognized tap is dispatched synchronously inside this
// Rust line 342
// call, so the text-input check below sees the state the tap
// Rust line 343
// produced.
// Rust line 352
// A keyboard opening or closing mid-gesture reflows the
// Rust line 353
// layout, so the release position no longer refers to the
// Rust line 354
// content the user aimed at. Do not summon the keyboard
// Rust line 355
// from that stale position, or from pans and flings.
// Rust line 358
// A consumed tap may navigate to an editor under this same
// Rust line 359
// coordinate. Do not reinterpret that navigation as editing.
// Rust line 360
// Controls that intend typing can explicitly request a keyboard.
// Rust line 395
/// The visual viewport's current height in layout pixels, or zero when
// Rust line 396
/// the API is unavailable.
// Rust line 403
/// Infers that a keyboard the mirror asked for is no longer on screen.
// Rust line 404
///
// Rust line 405
/// Not authoritative: floating keyboards take no height from the page,
// Rust line 406
/// so they always read as dismissed. Makes no inference while zoomed, or
// Rust line 407
/// when the host lets the keyboard overlay the page without resizing it.
// Rust line 430
/// Arms or disarms the software keyboard for the focused mirror.
// Rust line 431
///
// Rust line 432
/// The canvas holds its height while armed, so that a keyboard covers it
// Rust line 433
/// rather than resizing it on browsers that shrink the page.
// Rust line 444
/// The browser or OS took over the pointer (native scrolling, a system
// Rust line 445
/// gesture, the pointer being removed): no pointerup will follow, so the
// Rust line 446
/// gesture must unwind rather than complete.
// Rust line 473
/// Cancels touch default handling separately because iOS does not consistently
// Rust line 474
/// transfer pointer-event cancellation to the corresponding touch event.
// Rust line 475
/// During native scrolling, touchend may be non-cancelable.
// Rust line 485
/// See [`ImeMirror::schedule_sync`].
// Rust line 490
/// Aligns the software keyboard with the text input targeted by a touch tap.
// Rust line 491
///
// Rust line 492
/// Mobile browsers show the keyboard only when an editable element is
// Rust line 493
/// focused from within a user gesture, so this runs while the tap's
// Rust line 494
/// `pointerup` is still on the stack (by which point GPUI has usually
// Rust line 495
/// painted a frame since the `MouseDown`, so the input handler reflects
// Rust line 496
/// the tap's focus change). This also handles an editable tap after manual
// Rust line 497
/// dismissal, when editability stayed true and no focus transition fires.
// Rust line 498
///
// Rust line 499
/// We don't use `navigator.virtualKeyboard` here because it's
// Rust line 500
/// Chromium-only.
// Rust line 507
// Trigger a focus event only when the keyboard actually needs
// Rust line 508
// summoning. Cycling focus on every tap would restart the IME
// Rust line 509
// connection right as the keyboard reads the tapped caret's context,
// Rust line 510
// racing its word segmentation. But a dismissed keyboard would
// Rust line 511
// otherwise never return for taps that stay within editable content:
// Rust line 512
// detect that through the visual viewport and restart input.
// Rust line 518
/// Restarts DOM input without synchronously re-entering GPUI activation.
// Rust line 521
// Elsewhere `focus()` on the focused element is a no-op, so only a
// Rust line 522
// blur/focus cycle restarts input. WebKit on iOS is the reverse: a
// Rust line 523
// same-task cycle was observed to change nothing there, but `focus()`
// Rust line 524
// on the focused element is a refocus that starts an input session
// Rust line 525
// when none is showing.
// Rust line 526
// That is the only way back to a keyboard dismissed by a browser
// Rust line 527
// that leaves the element focused, as Chrome on iOS does.
// Rust line 550
/// Dispatches a full key press for editing intents that arrive without a
// Rust line 551
/// usable key event (Android IMEs send `key: "Unidentified"` placeholders
// Rust line 552
/// and express backspace/enter through `beforeinput` instead), so they
// Rust line 553
/// run through the same keybinding path as hardware keys.
// Rust line 581
// Mirror the slop rule of gpui's tap recognizer: once the
// Rust line 582
// touch travels beyond it, its release must not affect the
// Rust line 583
// keyboard. Only gpui knows what the gesture truly resolved
// Rust line 584
// to; this platform-side shadow exists because the keyboard
// Rust line 585
// decision must be made synchronously inside the browser's
// Rust line 586
// pointerup handler.
// Rust line 692
/// Browsers only expose dropped files as `File` objects, never as
// Rust line 693
/// filesystem paths, so no `FileDrop` input can be synthesized: GPUI's
// Rust line 694
/// `ExternalPaths` consumers would try to read paths that don't exist.
// Rust line 695
/// The events are still intercepted so the browser doesn't navigate to
// Rust line 696
/// the dropped file. Delivering actual file drops would require plumbing
// Rust line 697
/// `File` contents through a web-specific channel.
// Rust line 736
// The software keyboard must edit the mirror itself: cancelling
// Rust line 737
// keydown prevents iOS from updating its autocorrect context and
// Rust line 738
// from delivering the corresponding beforeinput/input events.
// Rust line 781
// The character went into the input handler; suppress browser
// Rust line 782
// side-effects for the same keystroke (space scrolling the
// Rust line 783
// page, quick-find, etc.). Everything not handled above falls
// Rust line 784
// through so browser shortcuts keep their defaults.
// Rust line 829
/// Imports IME edits from the hidden input into the app.
// Rust line 830
///
// Rust line 831
/// Text-editing `beforeinput` events are deliberately left uncancelled,
// Rust line 832
/// so the browser applies them to the mirror element exactly as the IME
// Rust line 833
/// expects (cancelling them and echoing the edit back programmatically
// Rust line 834
/// restarts the IME connection on every keystroke, which desynchronizes
// Rust line 835
/// the keyboard's internal state — e.g. Gboard then swallows backspaces
// Rust line 836
/// against a stale private buffer). The resulting `input` event is
// Rust line 837
/// diffed against the last known mirror text; IME edits are contiguous,
// Rust line 838
/// so a common prefix/suffix diff recovers them exactly.
// Rust line 839
///
// Rust line 840
/// The diff supplies only the *shape* of the edit — how many UTF-16
// Rust line 841
/// units were removed before/after the element's pre-edit selection and
// Rust line 842
/// what text replaced them. It never supplies document coordinates:
// Rust line 843
/// mirror offsets captured at sync time go stale whenever the document
// Rust line 844
/// changes underneath (this is a live collaborative document). The
// Rust line 845
/// position comes from `selected_text_range()` queried in this same
// Rust line 846
/// synchronous callback — the editor resolves its selection through
// Rust line 847
/// anchors, so the freshly-fetched offsets are exact, and nothing can
// Rust line 848
/// run between the query and the edit below.
// Rust line 854
// Composition text is delivered through the composition events;
// Rust line 855
// the mirror is reconciled once on compositionend.
// Rust line 869
// A prefix/suffix diff is ambiguous when the inserted text
// Rust line 870
// shares characters with what follows it (inserting "pactor "
// Rust line 871
// before "pact" also reads as inserting "or pact" four units
// Rust line 872
// later). The edit's true position is not ambiguous: the browser
// Rust line 873
// leaves the caret at the end of an IME edit, so the suffix is
// Rust line 874
// anchored as "everything after the post-edit caret", and the
// Rust line 875
// prefix is capped to fit. Greedy matching is only a fallback
// Rust line 876
// for edits where the anchored suffix doesn't verify.
// Rust line 909
// The edit's shape relative to the element's pre-edit selection.
// Rust line 910
// The element is private to the IME and these syncs, so the
// Rust line 911
// stored selection is exact.
// Rust line 939
/// Imports IME-driven selection moves on the mirror element into the app.
// Rust line 940
///
// Rust line 941
/// Some IME gestures preview their effect by moving the field's
// Rust line 942
/// selection before committing an edit — Android's slide-on-backspace
// Rust line 943
/// grows a selection over the text it will delete. A native field
// Rust line 944
/// renders that selection itself; this import gives the app the same
// Rust line 945
/// chance. Like edit imports, the move is expressed relative to the
// Rust line 946
/// element's stored selection and applied to the app selection queried
// Rust line 947
/// in the same synchronous callback, never through document coordinates,
// Rust line 948
/// which go stale in a collaborative document.
// Rust line 949
///
// Rust line 950
/// Self-inflicted events are filtered by state, not by suppression
// Rust line 951
/// flags: `selectionchange` dispatches asynchronously, after the sync or
// Rust line 952
/// import that caused it has already adopted the element's selection, so
// Rust line 953
/// a stored-state match means there is nothing to import.
// Rust line 954
///
// Rust line 955
/// Registered on the document: Chrome dispatches text-control selection
// Rust line 956
/// changes there, not on the element.
// Rust line 967
// An in-flight edit owns the selection; its import adopts it.
// Rust line 986
// The app range corresponding to the stored element
// Rust line 987
// selection is exactly `selection`; a single consistent
// Rust line 988
// alignment between the two maps the moved endpoints.
// Rust line 989
// Disagreeing alignments mean the app selection changed
// Rust line 990
// underneath and the pending resync owns the element.
// Rust line 1006
// No import is coming for this move; without a forced
// Rust line 1007
// sync the mirror would keep deferring to it and show
// Rust line 1008
// the IME a selection the app never adopted.
// Rust line 1016
/// Software keyboards (IMEs) express editing through `beforeinput`
// Rust line 1017
/// rather than key events: Android IMEs emit only a placeholder key
// Rust line 1018
/// event (`key: "Unidentified"`, `keyCode` 229). This handler only
// Rust line 1019
/// intercepts the intents that must not mutate the mirror element;
// Rust line 1020
/// ordinary edits deliberately proceed to the element and are imported
// Rust line 1021
/// by `register_input`. Desktop keystrokes never reach this handler,
// Rust line 1022
/// because `register_key_down` calls `preventDefault()` for every
// Rust line 1023
/// keystroke it inserts, which cancels the corresponding `beforeinput`.
// Rust line 1029
// During composition the composition{update,end} handlers own
// Rust line 1030
// the text.
// Rust line 1036
// Enter means "submit", not "insert a newline into the
// Rust line 1037
// mirror": run it through the keybinding path instead of
// Rust line 1038
// letting it mutate the element.
// Rust line 1044
// Everything else (insertText, deleteContent*, autocorrect's
// Rust line 1045
// insertReplacementText, ...) is left to the browser's
// Rust line 1046
// default action on the mirror element; `register_input`
// Rust line 1047
// imports the resulting element diff into the editor.
// Rust line 1053
/// Paste is delivered through the DOM `paste` event rather than
// Rust line 1054
/// `Platform::read_from_clipboard`: the browser's asynchronous clipboard
// Rust line 1055
/// read API cannot fit that synchronous signature, while `ClipboardEvent`
// Rust line 1056
/// exposes `clipboardData` synchronously inside the event. It fires for
// Rust line 1057
/// any browser-initiated paste (keyboard, menu bar, context menu).
// Rust line 1058
///
// Rust line 1059
/// Text-only pastes reach the input handler synchronously. Pasted image
// Rust line 1060
/// files only expose their bytes through asynchronous blob reads, so
// Rust line 1061
/// pastes containing images are delivered once those reads resolve — to
// Rust line 1062
/// whichever input handler is focused at that point, matching how an
// Rust line 1063
/// application-level paste action would behave.
// Rust line 1076
// File handles must be collected synchronously: the browser
// Rust line 1077
// clears `clipboardData`'s item list once this handler returns,
// Rust line 1078
// while the `File`s themselves stay readable afterwards.
// Rust line 1165
// Only commit the final text when a marked range still
// Rust line 1166
// exists. When a caret move ended the composition, the
// Rust line 1167
// editor has already unmarked (keeping the composed text as
// Rust line 1168
// committed content); inserting `data` at the selection
// Rust line 1169
// would duplicate the word at the new caret position.
// Rust line 1175
// Adopt the element's post-composition state as the mirror
// Rust line 1176
// baseline without writing anything: the browser applied the
// Rust line 1177
// commit to the element itself, and a write here would restart
// Rust line 1178
// the IME mid-commit. The deferred sync reconciles any
// Rust line 1179
// app-side divergence afterwards.
// Rust line 1313
// iOS hardware keyboards also use Option for text composition.
// Rust line 1324
// navigator.platform() is deprecated but navigator.userAgentData is not widely available yet
// Rust line 1333
// iPadOS can advertise a desktop Mac user agent.
// Rust line 1355
/// Drops Shift from symbol keystrokes, as GPUI's Linux platform does.
// Rust line 1357
// Browsers report the shifted character as the key (Shift+1 arrives as `!`),
// Rust line 1358
// so keeping Shift would produce `shift-!`, which never matches a `!`
// Rust line 1359
// binding. Shift stays on letters, where it distinguishes case, and on named
// Rust line 1360
// keys such as `tab` and `enter`.
// Rust line 1374
/// Whether a keystroke with these modifiers produces text to insert.
// Rust line 1375
///
// Rust line 1376
/// On macOS, Option participates in text entry (e.g. option-n composes "~"
// Rust line 1377
/// or accented characters), so only Command and Control disqualify. Elsewhere,
// Rust line 1378
/// plain Alt is a shortcut modifier, but AltGr is reported by browsers as
// Rust line 1379
/// control+alt and `event.key()` then carries the composed character.
// Rust line 1393
// AltGr arrives as control+alt with the composed character in
// Rust line 1394
// `event.key()`; bare Command/Control combinations are not text.
// Rust line 1421
/// How far ahead of the raw pointer position predictions may reach.
// Rust line 1422
///
// Rust line 1423
/// Browsers predict much further (Chrome offers samples out to 25ms), but
// Rust line 1424
/// prediction error grows with the horizon and surfaces as jitter: the
// Rust line 1425
/// emitted pan deltas gain a term proportional to lead x change in velocity,
// Rust line 1426
/// which at long leads visibly reverses direction mid-drag. Measurements
// Rust line 1427
/// show leads up to ~10ms track at or below the raw stream's frame-to-frame
// Rust line 1428
/// variation; AOSP similarly caps touch resampling extrapolation at 8ms
// Rust line 1429
/// (`RESAMPLE_MAX_PREDICTION` in `InputTransport.cpp`).
// Rust line 1432
/// The predicted pointer position closest to [`MAX_PREDICTION_LEAD_MS`]
// Rust line 1433
/// ahead of `event`, from `getPredictedEvents()`, or `None` when the browser
// Rust line 1434
/// offers no prediction (Safari lacks the method, Firefox returns an empty
// Rust line 1435
/// array). A prediction further out than the cap is linearly scaled back to
// Rust line 1436
/// it.
// Rust line 1437
///
// Rust line 1438
/// Accessed through `Reflect` because calling a missing method through the
// Rust line 1439
/// web-sys binding would throw, and predicted events' `offsetX`/`offsetY`
// Rust line 1440
/// are unreliable across browsers (their target may be detached), so the
// Rust line 1441
/// position is derived from the client-coordinate delta against the parent
// Rust line 1442
/// event, anchored to the parent's element-relative `position`.
// Rust line 1479
// offset_x/offset_y give position relative to the target element's padding edge
