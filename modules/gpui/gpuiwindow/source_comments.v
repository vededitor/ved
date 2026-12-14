// SPDX-License-Identifier: Apache-2.0
// Modified V translation of the pinned Zed GPUI source; see docs/window_upstream.json.
module gpuiwindow

// Complete production-prefix source comment ledger. Adapted ownership and
// callback explanations also accompany the executable V translation.

// window.rs:L88:C0001
// /// Default window size used when no explicit size is provided.

// window.rs:L91:C0002
// /// A 6:5 aspect ratio minimum window size to be used for functional,

// window.rs:L92:C0003
// /// additional-to-main-Zed windows, like the settings and rules library windows.

// window.rs:L98:C0004
// /// Represents the two different phases when dispatching events.

// window.rs:L101:C0005
// /// After the capture phase comes the bubble phase, in which mouse event listeners are

// window.rs:L102:C0006
// /// invoked front to back and keyboard event listeners are invoked from the focused element

// window.rs:L103:C0007
// /// to the root of the element tree. This is the phase you'll most commonly want to use when

// window.rs:L104:C0008
// /// registering event listeners.

// window.rs:L107:C0009
// /// During the initial capture phase, mouse event listeners are invoked back to front, and keyboard

// window.rs:L108:C0010
// /// listeners are invoked from the root of the tree downward toward the focused element. This phase

// window.rs:L109:C0011
// /// is used for special purposes such as clearing the "pressed" state for click events. If

// window.rs:L110:C0012
// /// you stop event propagation during this phase, you need to know what you're doing. Handlers

// window.rs:L111:C0013
// /// outside of the immediate region may rely on detecting non-local events during this phase.

// window.rs:L116:C0014
// /// Returns true if this represents the "bubble" phase.

// window.rs:L122:C0015
// /// Returns true if this represents the "capture" phase.

// window.rs:L141:C0016
// /// Per-frame invalidation bookkeeping, drained at draw time and emitted to the

// window.rs:L142:C0017
// /// frame profiler. Tracks when the current frame first became dirty and how

// window.rs:L143:C0018
// /// many invalidations were coalesced into it, whenever the profiler is

// window.rs:L144:C0019
// /// compiled in. Retention of the resulting per-frame records is what

// window.rs:L145:C0020
// /// `profiler::trace_enabled()` controls, not this measurement.

// window.rs:L238:C0021
// /// Wakes the platform's frame-request source so a frame request is

// window.rs:L239:C0022
// /// delivered even if the platform stops requesting frames for idle

// window.rs:L240:C0023
// /// windows. No-op on platforms without a frame waker.

// window.rs:L328:C0024
// /// This is provided when subscribing for `Context::on_focus_out` events.

// window.rs:L330:C0025
// /// A weak focus handle representing what was blurred.

// window.rs:L335:C0026
// /// A globally unique identifier for a focusable element.

// window.rs:L340:C0027
// /// Fallback arena used when no app-specific arena is active.

// window.rs:L341:C0028
// /// In production, each window draw sets CURRENT_ELEMENT_ARENA to the app's arena.

// window.rs:L344:C0029
// /// Points to the current App's element arena during draw operations.

// window.rs:L345:C0030
// /// This allows multiple test Apps to have isolated arenas, preventing

// window.rs:L346:C0031
// /// cross-session corruption when the scheduler interleaves their tasks.

// window.rs:L350:C0032
// /// Whether a window draw is currently in progress on this thread.

// window.rs:L351:C0033
// ///

// window.rs:L352:C0034
// /// This holds exactly while an `ElementArenaScope` is active: nested scopes

// window.rs:L353:C0035
// /// restore the previous (still set) arena pointer, so `CURRENT_ELEMENT_ARENA`

// window.rs:L354:C0036
// /// is `Some` from the outermost draw's start to its end.

// window.rs:L355:C0037
// ///

// window.rs:L356:C0038
// /// The `on_request_frame` callback uses this to defer draw requests that

// window.rs:L357:C0039
// /// arrive re-entrantly while a draw is already on the stack (e.g. via nested

// window.rs:L358:C0040
// /// message pumping in the Windows window procedure), instead of running a

// window.rs:L359:C0041
// /// nested draw or panicking on the already-borrowed App.

// window.rs:L364:C0042
// /// Allocates an element in the current arena. Uses the app-specific arena if one

// window.rs:L365:C0043
// /// is active (during draw), otherwise falls back to the thread-local ELEMENT_ARENA.

// window.rs:L378:C0044
// /// Scope guard that sets CURRENT_ELEMENT_ARENA for the duration of a draw

// window.rs:L379:C0045
// /// operation and tracks the arena's scope depth, so that a nested draw's

// window.rs:L380:C0046
// /// `ArenaClearNeeded::clear` is deferred rather than freeing memory the outer

// window.rs:L381:C0047
// /// draw still references (see `Arena::clear`).

// window.rs:L382:C0048
// ///

// window.rs:L383:C0049
// /// Call [`ElementArenaScope::exit`] with the same arena that was entered to

// window.rs:L384:C0050
// /// obtain the [`ArenaClearNeeded`] token the draw now owes; requiring `exit`

// window.rs:L385:C0051
// /// makes it impossible to request a clear before the scope has ended. The

// window.rs:L386:C0052
// /// scope's teardown — restoring the thread-local and balancing `begin_scope`

// window.rs:L387:C0053
// /// with `end_scope` — happens in `Drop`, so the arena's scope depth stays

// window.rs:L388:C0054
// /// balanced on every path, including when a panic unwinds a draw before `exit`

// window.rs:L389:C0055
// /// is reached. (If teardown lived only in `exit`, such a panic would leave the

// window.rs:L390:C0056
// /// scope depth permanently elevated and defer every future clear, leaking

// window.rs:L391:C0057
// /// memory unboundedly.)

// window.rs:L393:C0058
// /// The entered arena: compared against the argument in `exit`, and

// window.rs:L394:C0059
// /// dereferenced in `Drop` to end its scope (see the SAFETY note there).

// window.rs:L401:C0060
// /// Enter a scope where element allocations use the given arena.

// window.rs:L416:C0061
// /// End the scope: restores the previously-current arena and ends the

// window.rs:L417:C0062
// /// arena's clear-deferral scope. Returns the token for the arena clear the

// window.rs:L418:C0063
// /// draw now owes; producing it here makes it impossible to request a clear

// window.rs:L419:C0064
// /// before the scope has ended (which would be silently deferred forever).

// window.rs:L420:C0065
// ///

// window.rs:L421:C0066
// /// Panics if passed a different arena than was entered: ending the scope

// window.rs:L422:C0067
// /// of the wrong arena would unbalance two arenas' scope depths, allowing

// window.rs:L423:C0068
// /// one of them to clear while a draw still references its memory.

// window.rs:L430:C0069
// // Teardown (restoring the thread-local and ending the arena's

// window.rs:L431:C0070
// // clear-deferral scope) runs in `Drop`, which fires both here — `self`

// window.rs:L432:C0071
// // is dropped as `exit` returns, before the token reaches the caller —

// window.rs:L433:C0072
// // and when a panic unwinds the draw before `exit` is reached.

// window.rs:L440:C0073
// // Teardown lives here (rather than in `exit`) so it runs exactly once on

// window.rs:L441:C0074
// // every path: `exit` consumes and drops the guard on the normal path,

// window.rs:L442:C0075
// // and unwinding drops it on the panic path. Balancing `begin_scope` here

// window.rs:L443:C0076
// // keeps the arena's scope depth correct even when a draw panics; if this

// window.rs:L444:C0077
// // only happened in `exit`, a panic between `enter` and `exit` would leave

// window.rs:L445:C0078
// // the depth elevated and defer every future clear.

// window.rs:L449:C0079
// // SAFETY: `entered` came from a `&RefCell<Arena>` in `enter`, and the

// window.rs:L450:C0080
// // arena (owned by the `App` being drawn) outlives this guard on both the

// window.rs:L451:C0081
// // normal and unwinding paths, since the guard is a local of the draw.

// window.rs:L463:C0082
// /// Returned when the element arena has been used and so must be cleared before the next draw.

// window.rs:L466:C0083
// /// Identity of the arena that was drawn into. Only ever compared against

// window.rs:L467:C0084
// /// another pointer in `clear`; never dereferenced.

// window.rs:L472:C0085
// /// Create a new ArenaClearNeeded token for the App whose arena was drawn

// window.rs:L473:C0086
// /// into. Private: the only way to obtain one is [`ElementArenaScope::exit`].

// window.rs:L480:C0087
// /// Clear the element arena of the App the draw ran against. If an enclosing

// window.rs:L481:C0088
// /// draw is still in progress (this draw was nested inside it), the clear is

// window.rs:L482:C0089
// /// deferred to the enclosing draw's own `ArenaClearNeeded` so that its live

// window.rs:L483:C0090
// /// allocations aren't freed.

// window.rs:L484:C0091
// ///

// window.rs:L485:C0092
// /// Panics if passed a different App than the draw ran against, since

// window.rs:L486:C0093
// /// clearing another App's arena could free memory its draws still

// window.rs:L487:C0094
// /// reference.

// window.rs:L510:C0095
// /// Obtains whether the element associated with this handle is currently focused.

// window.rs:L515:C0096
// /// Obtains whether the element associated with this handle contains the focused

// window.rs:L516:C0097
// /// element or is itself focused.

// window.rs:L523:C0098
// /// Obtains whether the element associated with this handle is contained within the

// window.rs:L524:C0099
// /// focused element or is itself focused.

// window.rs:L530:C0100
// /// Obtains whether this handle contains the given handle in the most recently rendered frame.

// window.rs:L539:C0101
// /// A handle which can be used to track and manipulate the focused element in a window.

// window.rs:L543:C0102
// /// The index of this element in the tab order.

// window.rs:L545:C0103
// /// Whether this element can be focused by tab navigation.

// window.rs:L585:C0104
// /// Sets the tab index of the element associated with this handle.

// window.rs:L594:C0105
// /// Sets whether the element associated with this handle is a tab stop.

// window.rs:L595:C0106
// ///

// window.rs:L596:C0107
// /// When `false`, the element will not be included in the tab order.

// window.rs:L605:C0108
// /// Converts this focus handle into a weak variant, which does not prevent it from being released.

// window.rs:L613:C0109
// /// Moves the focus to the element associated with this handle.

// window.rs:L618:C0110
// /// Obtains whether the element associated with this handle is currently focused.

// window.rs:L623:C0111
// /// Obtains whether the element associated with this handle contains the focused

// window.rs:L624:C0112
// /// element or is itself focused.

// window.rs:L629:C0113
// /// Obtains whether the element associated with this handle is contained within the

// window.rs:L630:C0114
// /// focused element or is itself focused.

// window.rs:L635:C0115
// /// Obtains whether this handle contains the given handle in the most recently rendered frame.

// window.rs:L640:C0116
// /// Obtains whether the element associated with this handle is part of the most recently rendered frame.

// window.rs:L649:C0117
// /// Dispatch an action on the element that rendered this focus handle

// window.rs:L689:C0118
// /// A weak reference to a focus handle.

// window.rs:L697:C0119
// /// Attempts to upgrade the [WeakFocusHandle] to a [FocusHandle].

// window.rs:L724:C0120
// /// Focusable allows users of your view to easily

// window.rs:L725:C0121
// /// focus it (using window.focus_view(cx, view))

// window.rs:L727:C0122
// /// Returns the focus handle associated with this view.

// window.rs:L737:C0123
// /// ManagedView is a view (like a Modal, Popover, Menu, etc.)

// window.rs:L738:C0124
// /// where the lifecycle of the view is handled by another view.

// window.rs:L743:C0125
// /// Emitted by implementers of [`ManagedView`] to indicate the view should be dismissed, such as when a view is presented as a modal.

// window.rs:L763:C0126
// /// A type of window control area that corresponds to the platform window.

// window.rs:L766:C0127
// /// An area that allows dragging of the platform window.

// window.rs:L768:C0128
// /// An area that allows closing of the platform window.

// window.rs:L770:C0129
// /// An area that allows maximizing of the platform window.

// window.rs:L772:C0130
// /// An area that allows minimizing of the platform window.

// window.rs:L776:C0131
// /// An identifier for a [Hitbox] which also includes [HitboxBehavior].

// window.rs:L782:C0132
// /// A placeholder HitboxId exclusively for integration testing API's that

// window.rs:L783:C0133
// /// need a hitbox but where the value of the hitbox does not matter. The

// window.rs:L784:C0134
// /// alternative is to make the Hitbox optional but that complicates the

// window.rs:L785:C0135
// /// implementation.

// window.rs:L792:C0136
// /// Checks if the hitbox with this ID is currently hovered. Returns `false` during keyboard

// window.rs:L793:C0137
// /// input modality so that keyboard navigation suppresses hover highlights. Except when handling

// window.rs:L794:C0138
// /// `ScrollEvent`, this is typically what you want when determining whether to handle mouse

// window.rs:L795:C0139
// /// events or paint hover styles.

// window.rs:L796:C0140
// ///

// window.rs:L797:C0141
// /// See [`Hitbox::is_hovered`] for details.

// window.rs:L799:C0142
// // If this hitbox has captured the pointer, it's always considered hovered

// window.rs:L809:C0143
// /// Checks if the hitbox with this ID is currently hovered, regardless of the last

// window.rs:L810:C0144
// /// input modality used.

// window.rs:L811:C0145
// ///

// window.rs:L812:C0146
// /// See [`HitboxId::is_hovered`] for more details.

// window.rs:L814:C0147
// // If this hitbox has captured the pointer, it's always considered hovered

// window.rs:L831:C0148
// /// Checks if the hitbox with this ID contains the mouse and should handle scroll events.

// window.rs:L832:C0149
// /// Typically this should only be used when handling `ScrollEvent`, and otherwise

// window.rs:L833:C0150
// /// `is_hovered` should be used. See the documentation of `Hitbox::is_hovered` for details about

// window.rs:L834:C0151
// /// this distinction.

// window.rs:L844:C0152
// /// A rectangular region that potentially blocks hitboxes inserted prior.

// window.rs:L845:C0153
// /// See [Window::insert_hitbox] for more details.

// window.rs:L848:C0154
// /// A unique identifier for the hitbox.

// window.rs:L850:C0155
// /// The bounds of the hitbox.

// window.rs:L853:C0156
// /// The content mask when the hitbox was inserted.

// window.rs:L855:C0157
// /// Flags that specify hitbox behavior.

// window.rs:L860:C0158
// /// Checks if the hitbox is currently hovered. Returns `false` during keyboard input modality

// window.rs:L861:C0159
// /// so that keyboard navigation suppresses hover highlights. Except when handling

// window.rs:L862:C0160
// /// `ScrollEvent`, this is typically what you want when determining whether to handle mouse

// window.rs:L863:C0161
// /// events or paint hover styles.

// window.rs:L864:C0162
// ///

// window.rs:L865:C0163
// /// This can return `false` even when the hitbox contains the mouse, if a hitbox in front of

// window.rs:L866:C0164
// /// this sets `HitboxBehavior::BlockMouse` (`InteractiveElement::occlude`) or

// window.rs:L867:C0165
// /// `HitboxBehavior::BlockMouseExceptScroll` (`InteractiveElement::block_mouse_except_scroll`),

// window.rs:L868:C0166
// /// or if the current input modality is keyboard (see [`Window::last_input_was_keyboard`]).

// window.rs:L869:C0167
// ///

// window.rs:L870:C0168
// /// Handling of `ScrollEvent` should typically use `should_handle_scroll` instead.

// window.rs:L871:C0169
// /// Concretely, this is due to use-cases like overlays that cause the elements under to be

// window.rs:L872:C0170
// /// non-interactive while still allowing scrolling. More abstractly, this is because

// window.rs:L873:C0171
// /// `is_hovered` is about element interactions directly under the mouse - mouse moves, clicks,

// window.rs:L874:C0172
// /// hover styling, etc. In contrast, scrolling is about finding the current outer scrollable

// window.rs:L875:C0173
// /// container.

// window.rs:L880:C0174
// /// Checks whether this hitbox would be hovered at `position`, regardless of the current input

// window.rs:L881:C0175
// /// modality or mouse position.

// window.rs:L891:C0176
// /// Checks if the hitbox contains the mouse and should handle scroll events. Typically this

// window.rs:L892:C0177
// /// should only be used when handling `ScrollEvent`, and otherwise `is_hovered` should be

// window.rs:L893:C0178
// /// used. See the documentation of `Hitbox::is_hovered` for details about this distinction.

// window.rs:L894:C0179
// ///

// window.rs:L895:C0180
// /// This can return `false` even when the hitbox contains the mouse, if a hitbox in front of

// window.rs:L896:C0181
// /// this sets `HitboxBehavior::BlockMouse` (`InteractiveElement::occlude`).

// window.rs:L902:C0182
// /// How the hitbox affects mouse behavior.

// window.rs:L905:C0183
// /// Normal hitbox mouse behavior, doesn't affect mouse handling for other hitboxes.

// window.rs:L909:C0184
// /// All hitboxes behind this hitbox will be ignored and so will have `hitbox.is_hovered() ==

// window.rs:L910:C0185
// /// false` and `hitbox.should_handle_scroll() == false`. Typically for elements this causes

// window.rs:L911:C0186
// /// skipping of all mouse events, hover styles, and tooltips. This flag is set by

// window.rs:L912:C0187
// /// [`InteractiveElement::occlude`].

// window.rs:L913:C0188
// ///

// window.rs:L914:C0189
// /// For mouse handlers that check those hitboxes, this behaves the same as registering a

// window.rs:L915:C0190
// /// bubble-phase handler for every mouse event type:

// window.rs:L916:C0191
// ///

// window.rs:L917:C0192
// /// ```ignore

// window.rs:L918:C0193
// /// window.on_mouse_event(move |_: &EveryMouseEventTypeHere, phase, window, cx| {

// window.rs:L919:C0194
// ///     if phase == DispatchPhase::Capture && hitbox.is_hovered(window) {

// window.rs:L920:C0195
// ///         cx.stop_propagation();

// window.rs:L921:C0196
// ///     }

// window.rs:L922:C0197
// /// })

// window.rs:L923:C0198
// /// ```

// window.rs:L924:C0199
// ///

// window.rs:L925:C0200
// /// This has effects beyond event handling - any use of hitbox checking, such as hover

// window.rs:L926:C0201
// /// styles and tooltips. These other behaviors are the main point of this mechanism. An

// window.rs:L927:C0202
// /// alternative might be to not affect mouse event handling - but this would allow

// window.rs:L928:C0203
// /// inconsistent UI where clicks and moves interact with elements that are not considered to

// window.rs:L929:C0204
// /// be hovered.

// window.rs:L932:C0205
// /// All hitboxes behind this hitbox will have `hitbox.is_hovered() == false`, even when

// window.rs:L933:C0206
// /// `hitbox.should_handle_scroll() == true`. Typically for elements this causes all mouse

// window.rs:L934:C0207
// /// interaction except scroll events to be ignored - see the documentation of

// window.rs:L935:C0208
// /// [`Hitbox::is_hovered`] for details. This flag is set by

// window.rs:L936:C0209
// /// [`InteractiveElement::block_mouse_except_scroll`].

// window.rs:L937:C0210
// ///

// window.rs:L938:C0211
// /// For mouse handlers that check those hitboxes, this behaves the same as registering a

// window.rs:L939:C0212
// /// bubble-phase handler for every mouse event type **except** `ScrollEvent`:

// window.rs:L940:C0213
// ///

// window.rs:L941:C0214
// /// ```ignore

// window.rs:L942:C0215
// /// window.on_mouse_event(move |_: &EveryMouseEventTypeExceptScroll, phase, window, cx| {

// window.rs:L943:C0216
// ///     if phase == DispatchPhase::Bubble && hitbox.should_handle_scroll(window) {

// window.rs:L944:C0217
// ///         cx.stop_propagation();

// window.rs:L945:C0218
// ///     }

// window.rs:L946:C0219
// /// })

// window.rs:L947:C0220
// /// ```

// window.rs:L948:C0221
// ///

// window.rs:L949:C0222
// /// See the documentation of [`Hitbox::is_hovered`] for details of why `ScrollEvent` is

// window.rs:L950:C0223
// /// handled differently than other mouse events. If also blocking these scroll events is

// window.rs:L951:C0224
// /// desired, then a `cx.stop_propagation()` handler like the one above can be used.

// window.rs:L952:C0225
// ///

// window.rs:L953:C0226
// /// This has effects beyond event handling - this affects any use of `is_hovered`, such as

// window.rs:L954:C0227
// /// hover styles and tooltips. These other behaviors are the main point of this mechanism.

// window.rs:L955:C0228
// /// An alternative might be to not affect mouse event handling - but this would allow

// window.rs:L956:C0229
// /// inconsistent UI where clicks and moves interact with elements that are not considered to

// window.rs:L957:C0230
// /// be hovered.

// window.rs:L961:C0231
// /// An identifier for a tooltip.

// window.rs:L966:C0232
// /// Checks if the tooltip is currently hovered.

// window.rs:L989:C0233
// /// The ids of the elements being drawn, root first, with the hash of every

// window.rs:L990:C0234
// /// prefix alongside: a [`GlobalElementId`] for the current element is then

// window.rs:L991:C0235
// /// the ids cloned out and the hash on top of the stack, without walking the

// window.rs:L992:C0236
// /// path — the ids of every ancestor, string names byte by byte — for each

// window.rs:L993:C0237
// /// element on every frame.

// window.rs:L1016:C0238
// /// The hash of the whole path on the stack.

// window.rs:L1046:C0239
// /// The entities the deferred element accessed while it was last drawn, in

// window.rs:L1047:C0240
// /// any phase, restored when its prepaint is reused.

// window.rs:L1229:C0241
// /// Holds the state for a specific window.

// window.rs:L1244:C0242
// /// The stack of override values for the window's rem size.

// window.rs:L1245:C0243
// ///

// window.rs:L1246:C0244
// /// This is used by `with_rem_size` to allow rendering an element tree with

// window.rs:L1247:C0245
// /// a given rem size.

// window.rs:L1259:C0246
// /// The [`TextInputConfiguration`] most recently forwarded to the platform

// window.rs:L1260:C0247
// /// window, so that only actual changes are forwarded (reconfiguring a live

// window.rs:L1261:C0248
// /// input session can restart the IME connection).

// window.rs:L1293:C0249
// /// The rendered scene's [`Scene::animation_frame_interval`]. While it is

// window.rs:L1294:C0250
// /// `Some`, the scene must keep being presented even when nothing is redrawn.

// window.rs:L1296:C0251
// /// Tracks recent input event timestamps to determine if input is arriving at a high rate.

// window.rs:L1297:C0252
// /// Used to selectively enable VRR optimization only when input rate exceeds 60fps.

// window.rs:L1310:C0253
// /// Incremented every time focus moves. Used to invalidate a

// window.rs:L1311:C0254
// /// pending keyboard activation state when focus changes.

// window.rs:L1318:C0255
// /// The hitbox that has captured the pointer, if any.

// window.rs:L1319:C0256
// /// While captured, mouse events route to this hitbox regardless of hit testing.

// window.rs:L1334:C0257
// /// Tracks input event timestamps to determine if input is arriving at a high rate.

// window.rs:L1335:C0258
// /// Used for selective VRR (Variable Refresh Rate) optimization.

// window.rs:L1347:C0259
// /// Keeps throttled frames on a stable cadence despite callback delivery jitter.

// window.rs:L1362:C0260
// // Correct small dispatch delays without shifting subsequent deadlines,

// window.rs:L1363:C0261
// // but bound the correction to a quarter interval. Larger delays restart

// window.rs:L1364:C0262
// // the cadence so recovery cannot produce closely spaced catch-up frames.

// window.rs:L1449:C0263
// /// Pending input for a potential multi-stroke key binding.

// window.rs:L1456:C0264
// /// Returns the keystrokes entered so far.

// window.rs:L1461:C0265
// /// Returns the timeout state for flushing this input, if it needs a timeout.

// window.rs:L1467:C0266
// /// The timeout state for pending input.

// window.rs:L1477:C0267
// /// Returns the full timeout duration.

// window.rs:L1482:C0268
// /// Returns the duration remaining before pending input is flushed.

// window.rs:L1492:C0269
// /// Returns whether the timeout is paused.

// window.rs:L1596:C0270
// // Use visible_bounds to exclude taskbar/dock areas

// window.rs:L1682:C0271
// // Explicit bounds only make sense on the display they were computed for.

// window.rs:L1826:C0272
// // A11y can be activated at any time, and so we cannot compute a

// window.rs:L1827:C0273
// // correct `TreeUpdate` on-demand. When this happens, we return a

// window.rs:L1828:C0274
// // default empty `TreeUpdate`.

// window.rs:L1829:C0275
// //

// window.rs:L1830:C0276
// // So we force a new frame, which will then send a correct `TreeUpdate`.

// window.rs:L1889:C0277
// // Native destruction can re-enter while the app is borrowed.

// window.rs:L1890:C0278
// // Schedule both operations without borrowing the app here.

// window.rs:L1893:C0279
// // App-driven closure may already have removed the window.

// window.rs:L1929:C0280
// // This must be checked before accessing App: if this request

// window.rs:L1930:C0281
// // arrived re-entrantly while a draw is on this thread's stack

// window.rs:L1931:C0282
// // (e.g. via a nested message pump in the Windows window

// window.rs:L1932:C0283
// // procedure), drawing would nest draws, and even touching the

// window.rs:L1933:C0284
// // App would panic on its already-mutable borrow. Skip instead;

// window.rs:L1934:C0285
// // the platform leaves the window invalidated (or re-invalidates

// window.rs:L1935:C0286
// // it), so a fresh request arrives once the in-progress draw

// window.rs:L1936:C0287
// // unwinds. Remember force_render so the deferred frame still

// window.rs:L1937:C0288
// // bypasses the view cache.

// window.rs:L1938:C0289
// //

// window.rs:L1939:C0290
// // Returning here skips `complete_frame`, which on Wayland would

// window.rs:L1940:C0291
// // stall the window's frame callbacks (no `surface.commit()`) —

// window.rs:L1941:C0292
// // but calling it would hit the App borrow panic above, and this

// window.rs:L1942:C0293
// // branch is unreachable there in practice: only Windows pumps

// window.rs:L1943:C0294
// // platform events (and thus requests frames) mid-draw.

// window.rs:L1951:C0295
// // Take the deferred flag first: `||` short-circuits, and leaving

// window.rs:L1952:C0296
// // the flag set when this request already forces a render would

// window.rs:L1953:C0297
// // force a second, redundant render on the next frame.

// window.rs:L1967:C0298
// // Keep presenting briefly after high-rate input to prevent display

// window.rs:L1968:C0299
// // underclocking, but subject to the same power limits as redraws.

// window.rs:L2000:C0300
// // Idle display-link ticks must neither consume a frame slot nor

// window.rs:L2001:C0301
// // wake a demand-driven frame source.

// window.rs:L2003:C0302
// // Don't lose a pending forced render to throttling.

// window.rs:L2005:C0303
// // Deferred by throttling: ask demand-driven platforms to retry.

// window.rs:L2008:C0304
// // Animation limits only apply without other demand,

// window.rs:L2009:C0305
// // so no input or invalidation waits on them.

// window.rs:L2025:C0306
// // The demand is still unserved; platforms that stop

// window.rs:L2026:C0307
// // requesting frames for idle windows need a wakeup to retry.

// window.rs:L2082:C0308
// // Bypass cached view reuse so we don't replay stale

// window.rs:L2083:C0309
// // atlas tile references after a GPU device recovery.

// window.rs:L2128:C0310
// // Platforms that stop requesting frames for idle windows only

// window.rs:L2129:C0311
// // deliver another request after a wakeup. If demand remains

// window.rs:L2130:C0312
// // after this frame (the window was re-invalidated mid-draw, or

// window.rs:L2131:C0313
// // animations scheduled next-frame callbacks), re-arm the frame

// window.rs:L2132:C0314
// // source explicitly.

// window.rs:L2202:C0315
// // Defer the update because changing the AppKit appearance may

// window.rs:L2203:C0316
// // synchronously invoke this callback while App is already borrowed.

// window.rs:L2330:C0317
// // The platform can ask while this window is already being

// window.rs:L2331:C0318
// // updated, in which case the event stays with GPUI.

// window.rs:L2543:C0319
// /// Indicates which region of the window is visible. Content falling outside of this mask will not be

// window.rs:L2544:C0320
// /// rendered. Currently, only rectangular content masks are supported, but we give the mask its own type

// window.rs:L2545:C0321
// /// to leave room to support more complex shapes in the future.

// window.rs:L2549:C0322
// /// The bounds

// window.rs:L2554:C0323
// /// Scale the content mask's pixel units by the given scaling factor.

// window.rs:L2561:C0324
// /// Intersect the content mask with the given content mask.

// window.rs:L2570:C0325
// // Mark ancestor views as dirty. If already in the `dirty_views` set, then all its ancestors

// window.rs:L2571:C0326
// // should already be dirty.

// window.rs:L2599:C0327
// /// This window's part of [`App::debug_state`].

// window.rs:L2600:C0328
// ///

// window.rs:L2601:C0329
// /// Values GPUI caches are reported next to what the platform reports now,

// window.rs:L2602:C0330
// /// so a stale cache shows up as a mismatch.

// window.rs:L2658:C0331
// /// Whether the platform is presenting this window's frames (see

// window.rs:L2659:C0332
// /// [`WindowVisibility`]).

// window.rs:L2664:C0333
// /// Whether frames drawn for this window will be shown.

// window.rs:L2665:C0334
// ///

// window.rs:L2666:C0335
// /// This is not the window's shown/hidden state: a shown window that is

// window.rs:L2667:C0336
// /// fully behind another window, minimized, or on a sleeping display is not

// window.rs:L2668:C0337
// /// visible here.

// window.rs:L2673:C0338
// /// Registers a callback to be invoked when the window's visibility changes.

// window.rs:L2685:C0339
// /// Registers a callback to be invoked when the window appearance changes.

// window.rs:L2697:C0340
// /// Registers a callback to be invoked when the window button layout changes.

// window.rs:L2709:C0341
// /// Replaces the root entity of the window with a new one.

// window.rs:L2724:C0342
// /// Returns the root entity of the window, if it has one.

// window.rs:L2734:C0343
// /// Obtain a handle to the window that belongs to this context.

// window.rs:L2739:C0344
// /// Mark the window as dirty, scheduling it to be redrawn on the next frame.

// window.rs:L2747:C0345
// /// Close this window.

// window.rs:L2752:C0346
// /// Obtain the currently focused [`FocusHandle`]. If no elements are focused, returns `None`.

// window.rs:L2758:C0347
// /// While focus-lost listeners are being dispatched, returns the closest ancestor of the

// window.rs:L2759:C0348
// /// previously focused element that can still receive focus, making it a suitable target

// window.rs:L2760:C0349
// /// for focus restoration. Returns `None` at all other times, or when no such ancestor exists.

// window.rs:L2769:C0350
// /// Move focus to the element associated with the given [`FocusHandle`].

// window.rs:L2784:C0351
// /// Remove focus from all elements within this context's window.

// window.rs:L2800:C0352
// /// Blur the window and don't allow anything in it to be focused again.

// window.rs:L2806:C0353
// /// Move focus to next tab stop.

// window.rs:L2817:C0354
// /// Move focus to previous tab stop.

// window.rs:L2828:C0355
// /// Accessor for the text system.

// window.rs:L2833:C0356
// /// The current text style. Which is composed of all the style refinements provided to `with_text_style`.

// window.rs:L2842:C0357
// /// Check if the platform window is maximized.

// window.rs:L2843:C0358
// ///

// window.rs:L2844:C0359
// /// On some platforms (namely Windows) this is different than the bounds being the size of the display

// window.rs:L2849:C0360
// /// request a certain window decoration (Wayland)

// window.rs:L2854:C0361
// /// Set the exclusive zone for a layer-shell surface: how much screen space it

// window.rs:L2855:C0362
// /// reserves so other surfaces avoid occluding it (e.g. a panel reserving space).

// window.rs:L2856:C0363
// /// Positive values reserve that distance from the anchored edge, 0 lets the

// window.rs:L2857:C0364
// /// surface be moved out of others' exclusive zones, and -1 ignores reserved

// window.rs:L2858:C0365
// /// space and may extend under other surfaces. (Wayland layer-shell windows only)

// window.rs:L2863:C0366
// /// Set which anchored edge a layer-shell surface's exclusive zone applies to.

// window.rs:L2864:C0367
// /// This is only needed to disambiguate a corner-anchored surface; otherwise the

// window.rs:L2865:C0368
// /// edge is deduced from the anchor. The edge must be a single edge the surface

// window.rs:L2866:C0369
// /// is anchored to, or it is ignored. (Wayland layer-shell windows only)

// window.rs:L2872:C0370
// /// Start an interactive window resize operation if this window is resizable.

// window.rs:L2879:C0371
// /// Linux (wayland) only: Set the window's input region, the area that receives pointer

// window.rs:L2880:C0372
// /// and touch input. Events outside it pass through to whatever is below the window.

// window.rs:L2881:C0373
// ///

// window.rs:L2882:C0374
// /// - `Some(rects)` restricts input to the union of `rects`, in window coordinates.

// window.rs:L2883:C0375
// /// - `Some(&[])` is an empty region, so the window receives no pointer or touch input.

// window.rs:L2884:C0376
// /// - `None` resets the region to the default, so the whole window receives input again.

// window.rs:L2889:C0377
// /// Return the `WindowBounds` to indicate that how a window should be opened

// window.rs:L2890:C0378
// /// after it has been closed

// window.rs:L2903:C0379
// /// Return the `WindowBounds` excluding insets (Wayland and X11)

// window.rs:L2908:C0380
// /// Encode the window's native restorable state into an opaque blob.

// window.rs:L2909:C0381
// /// Returns `None` on platforms without native state restoration or if encoding fails.

// window.rs:L2914:C0382
// /// Restore the window's native state from a blob previously produced

// window.rs:L2915:C0383
// /// by [`Window::native_window_state`]. A no-op on platforms without native state restoration.

// window.rs:L2920:C0384
// /// Dispatch the given action on the currently focused element.

// window.rs:L2979:C0385
// /// Schedules the given function to be run at the end of the current effect cycle, allowing entities

// window.rs:L2980:C0386
// /// that are currently on the stack to be returned to the app.

// window.rs:L2988:C0387
// /// Subscribe to events emitted by a entity.

// window.rs:L2989:C0388
// /// The entity to which you're subscribing must implement the [`EventEmitter`] trait.

// window.rs:L2990:C0389
// /// The callback will be invoked a handle to the emitting entity, the event, and a window context for the current window.

// window.rs:L3017:C0390
// /// Subscribe to events emitted by a entity.

// window.rs:L3018:C0391
// /// The entity to which you're subscribing must implement the [`EventEmitter`] trait.

// window.rs:L3019:C0392
// /// The callback will be invoked a handle to the emitting entity, the event, and a window context for the current window.

// window.rs:L3054:C0393
// /// Register a callback to be invoked when the given `Entity` is released.

// window.rs:L3075:C0394
// /// Creates an [`AsyncWindowContext`], which has a static lifetime and can be held across

// window.rs:L3076:C0395
// /// await points in async code.

// window.rs:L3081:C0396
// /// Schedule the given closure to be run directly after the current frame is rendered.

// window.rs:L3085:C0397
// // Next-frame callbacks create frame demand without dirtying the

// window.rs:L3086:C0398
// // window, so the platform's frame source must be woken explicitly.

// window.rs:L3090:C0399
// /// Schedule a frame to be drawn on the next animation frame.

// window.rs:L3091:C0400
// ///

// window.rs:L3092:C0401
// /// This is useful for elements that need to animate continuously, such as a video player or an animated GIF.

// window.rs:L3093:C0402
// /// It will cause the window to redraw on the next frame, even if no other changes have occurred.

// window.rs:L3094:C0403
// ///

// window.rs:L3095:C0404
// /// If called from within a view, it will notify that view on the next frame. Otherwise, it will refresh the entire window.

// window.rs:L3096:C0405
// ///

// window.rs:L3097:C0406
// /// Callers driving purely decorative animations (spinners, pulses, and the

// window.rs:L3098:C0407
// /// like) should prefer [`AnimationExt::with_animation`](crate::AnimationExt::with_animation),

// window.rs:L3099:C0408
// /// which automatically respects [`App::reduce_motion`]. When using this

// window.rs:L3100:C0409
// /// method directly for decorative motion, check [`App::reduce_motion`]

// window.rs:L3101:C0410
// /// and skip the frame request when it is set.

// window.rs:L3112:C0411
// /// Runs all callbacks scheduled via [`Self::on_next_frame`], returning how many ran.

// window.rs:L3113:C0412
// ///

// window.rs:L3114:C0413
// /// Tests have no platform frame loop, so this simulates the delivery of the

// window.rs:L3115:C0414
// /// next frame.

// window.rs:L3126:C0415
// /// Spawn the future returned by the given closure on the application thread pool.

// window.rs:L3127:C0416
// /// The closure is provided a handle to the current window and an `AsyncWindowContext` for

// window.rs:L3128:C0417
// /// use within your future.

// window.rs:L3142:C0418
// /// Spawn the future returned by the given closure on the application thread

// window.rs:L3143:C0419
// /// pool, with the given priority. The closure is provided a handle to the

// window.rs:L3144:C0420
// /// current window and an `AsyncWindowContext` for use within your future.

// window.rs:L3163:C0421
// /// Notify the window that its bounds have changed.

// window.rs:L3164:C0422
// ///

// window.rs:L3165:C0423
// /// This updates internal state like `viewport_size` and `scale_factor` from

// window.rs:L3166:C0424
// /// the platform window, then notifies observers. Normally called automatically

// window.rs:L3167:C0425
// /// by the platform's resize callback, but exposed publicly for test infrastructure.

// window.rs:L3207:C0426
// // The platform's notifications about the window and about displays

// window.rs:L3208:C0427
// // arrive in no guaranteed order, so make sure App knows the display

// window.rs:L3209:C0428
// // before the window's observers read its state.

// window.rs:L3232:C0429
// /// The time between refreshes of the display the window is on, as of the

// window.rs:L3233:C0430
// /// platform's last display change notification. Variable refresh rate

// window.rs:L3234:C0431
// /// displays report their maximum rate. Returns `None` when the platform

// window.rs:L3235:C0432
// /// doesn't report it.

// window.rs:L3240:C0433
// /// Registers a callback invoked when the window moves to another display

// window.rs:L3241:C0434
// /// or its display's properties change, for example its refresh

// window.rs:L3242:C0435
// /// interval. [`Self::refresh_interval`] already returns the new value

// window.rs:L3243:C0436
// /// when the callback runs.

// window.rs:L3254:C0437
// /// Returns the bounds of the current window in the global coordinate space, which could span across multiple displays.

// window.rs:L3259:C0438
// /// Returns the regions of this window obscured by system UI and the keyboard.

// window.rs:L3264:C0439
// /// Renders the current frame's scene to a texture and returns the pixel data as an RGBA image.

// window.rs:L3265:C0440
// /// This does not present the frame to screen - useful for visual testing where we want

// window.rs:L3266:C0441
// /// to capture what would be rendered without displaying it or requiring the window to be visible.

// window.rs:L3273:C0442
// /// Borrows the most recently rendered frame's scene, so benchmarks can validate their

// window.rs:L3274:C0443
// /// output and report batch counts without cloning it.

// window.rs:L3280:C0444
// /// Returns the quads in the most recently rendered frame's scene, so tests can assert on

// window.rs:L3281:C0445
// /// painted output without rasterizing the frame. Quad bounds are in scaled pixels and are

// window.rs:L3282:C0446
// /// not clipped; each quad carries the content mask it will be clipped to when drawn. Quads

// window.rs:L3283:C0447
// /// whose bounds don't intersect their content mask are culled at paint time and won't appear.

// window.rs:L3289:C0448
// /// Returns the underlines in the most recently rendered frame's scene.

// window.rs:L3295:C0449
// /// Set the content size of the window.

// window.rs:L3300:C0450
// /// Returns whether or not the window is currently fullscreen

// window.rs:L3305:C0451
// /// Returns whether the window is currently in simple (borderless) fullscreen,

// window.rs:L3306:C0452
// /// where it covers the entire screen including the menu bar and notch area.

// window.rs:L3307:C0453
// /// Always `false` on platforms other than macOS.

// window.rs:L3326:C0454
// /// Returns the appearance of the current window.

// window.rs:L3331:C0455
// /// Returns the size of the drawable area within the window.

// window.rs:L3336:C0456
// /// Returns the platform's visible viewport in window-local logical pixels.

// window.rs:L3337:C0457
// ///

// window.rs:L3338:C0458
// /// Unlike `viewport_size`, this can shrink or move when the keyboard opens.

// window.rs:L3339:C0459
// /// During drawing this is a consistent frame snapshot. Outside drawing it

// window.rs:L3340:C0460
// /// reflects the latest platform sample, not a synchronous geometry query.

// window.rs:L3345:C0461
// /// Returns a conservative rectangle avoiding platform-known obscured content.

// window.rs:L3346:C0462
// ///

// window.rs:L3347:C0463
// /// Intersects the visual viewport with the full layout area inset by system

// window.rs:L3348:C0464
// /// safe areas and keyboard occlusion. Unknown overlays cannot be excluded.

// window.rs:L3363:C0465
// /// Requests the virtual keyboard for the currently focused text input.

// window.rs:L3364:C0466
// ///

// window.rs:L3365:C0467
// /// Call from a user gesture on platforms that require one. The platform may

// window.rs:L3366:C0468
// /// decline the request; this does not change focus or the layout viewport.

// window.rs:L3371:C0469
// /// Requests dismissal of the virtual keyboard without changing GPUI focus.

// window.rs:L3376:C0470
// /// Returns whether this window is focused by the operating system (receiving key events).

// window.rs:L3381:C0471
// /// Returns whether this window is considered to be the window

// window.rs:L3382:C0472
// /// that currently owns the mouse cursor.

// window.rs:L3383:C0473
// /// On mac, this is equivalent to `is_window_active`.

// window.rs:L3396:C0474
// /// Toggle zoom on the window.

// window.rs:L3401:C0475
// /// Opens the native title bar context menu, useful when implementing client side decorations (Wayland and X11)

// window.rs:L3406:C0476
// /// Handle window movement for Linux and macOS.

// window.rs:L3407:C0477
// /// Tells the compositor to take control of window movement (Wayland and X11)

// window.rs:L3408:C0478
// ///

// window.rs:L3409:C0479
// /// Events may not be received during a move operation.

// window.rs:L3414:C0480
// /// When using client side decorations, set this to the width of the invisible decorations (Wayland and X11)

// window.rs:L3420:C0481
// /// Sets the client-drawn corner radii so platform effects can match the window's shape.

// window.rs:L3425:C0482
// /// Returns the client_inset value by [`Self::set_client_inset`].

// window.rs:L3430:C0483
// /// Returns whether the title bar window controls need to be rendered by the application (Wayland and X11)

// window.rs:L3435:C0484
// /// Returns whether this window is resizable.

// window.rs:L3440:C0485
// /// Returns whether this window is minimizable.

// window.rs:L3445:C0486
// /// Returns the controls supported by the platform.

// window.rs:L3450:C0487
// /// Updates the window's title at the platform level.

// window.rs:L3456:C0488
// /// Sets the position of the macOS traffic light buttons.

// window.rs:L3462:C0489
// /// Shows or hides the native macOS titlebar, including the traffic light buttons.

// window.rs:L3468:C0490
// /// Sets the application identifier.

// window.rs:L3473:C0491
// /// Sets the window background appearance.

// window.rs:L3479:C0492
// /// Mark the window as dirty at the platform level.

// window.rs:L3484:C0493
// /// Set the path of the file this window represents.

// window.rs:L3485:C0494
// /// On macOS, this sets the window's accessibility document property (AXDocument).

// window.rs:L3490:C0495
// /// Determine the display on which the window is visible.

// window.rs:L3498:C0496
// /// Show the platform character palette.

// window.rs:L3503:C0497
// /// The scale factor of the display associated with the window. For example, it could

// window.rs:L3504:C0498
// /// return 2.0 for a "retina" display, indicating that each logical pixel should actually

// window.rs:L3505:C0499
// /// be rendered as two pixels on screen.

// window.rs:L3510:C0500
// /// Overrides the display scale factor for tests.

// window.rs:L3522:C0501
// /// The size of an em for the base font of the application. Adjusting this value allows the

// window.rs:L3523:C0502
// /// UI to scale, just like zooming a web page.

// window.rs:L3531:C0503
// /// Sets the size of an em for the base font of the application. Adjusting this value allows the

// window.rs:L3532:C0504
// /// UI to scale, just like zooming a web page.

// window.rs:L3537:C0505
// /// Acquire a globally unique identifier for the given ElementId.

// window.rs:L3538:C0506
// /// Only valid for the duration of the provided closure.

// window.rs:L3551:C0507
// /// Calls the provided closure with the element ID pushed on the stack.

// window.rs:L3564:C0508
// /// Executes the provided function with the specified rem size.

// window.rs:L3565:C0509
// ///

// window.rs:L3566:C0510
// /// This method must only be called as part of element drawing.

// window.rs:L3567:C0511
// // This function is called in a highly recursive manner in editor

// window.rs:L3568:C0512
// // prepainting, make sure its inlined to reduce the stack burden

// window.rs:L3586:C0513
// /// The line height associated with the current text style.

// window.rs:L3591:C0514
// /// Rounds a logical value to the nearest device pixel.

// window.rs:L3597:C0515
// /// f64 variant of [`Self::pixel_snap`].

// window.rs:L3604:C0516
// /// Snaps a bounds' origin and size to the nearest device pixel.

// window.rs:L3610:C0517
// /// Snaps a point's coordinates to the nearest device pixel.

// window.rs:L3616:C0518
// /// Returns the snapped device-space bounds used to paint an underline.

// window.rs:L3636:C0519
// /// Paints an underline excluding absolute device-space horizontal spans.

// window.rs:L3721:C0520
// /// Rounds half-to-zero but clamps any non-zero input up to 1 dp so thin strokes do not disappear.

// window.rs:L3732:C0521
// /// Floors the near edge and ceils the far edge, producing a strict superset of the raw region.

// window.rs:L3738:C0522
// // Rounding outward would turn an empty region into a 1px strip at

// window.rs:L3739:C0523
// // fractional positions, so return a zero size instead. Negative

// window.rs:L3740:C0524
// // sizes become zero too, because the blurred shadow shader draws a

// window.rs:L3741:C0525
// // negative-size hole the same as a positive one.

// window.rs:L3763:C0526
// /// Call to prevent the default action of an event. Currently only used to prevent

// window.rs:L3764:C0527
// /// parent elements from becoming focused on mouse down.

// window.rs:L3769:C0528
// /// Obtain whether default has been prevented for the event currently being dispatched.

// window.rs:L3774:C0529
// /// Determine whether the given action is available along the dispatch path to the currently focused element.

// window.rs:L3783:C0530
// /// Determine whether the given action is available along the dispatch path to the given focus_handle.

// window.rs:L3791:C0531
// /// The position of the mouse relative to the window.

// window.rs:L3796:C0532
// /// Captures the pointer for the given hitbox. While captured, all mouse move and mouse up

// window.rs:L3797:C0533
// /// events will be routed to listeners that check this hitbox's `is_hovered` status,

// window.rs:L3798:C0534
// /// regardless of actual hit testing. This enables drag operations that continue

// window.rs:L3799:C0535
// /// even when the pointer moves outside the element's bounds.

// window.rs:L3800:C0536
// ///

// window.rs:L3801:C0537
// /// The capture is automatically released on mouse up.

// window.rs:L3806:C0538
// /// Releases any active pointer capture.

// window.rs:L3811:C0539
// /// Returns the hitbox that has captured the pointer, if any.

// window.rs:L3816:C0540
// /// Captures the current long press for the given entity.

// window.rs:L3817:C0541
// ///

// window.rs:L3818:C0542
// /// The capture is released when the gesture ends or is cancelled, or when

// window.rs:L3819:C0543
// /// a replacement touch begins. A listener must also call

// window.rs:L3820:C0544
// /// [`Self::prevent_default`] on the started event to claim the gesture.

// window.rs:L3825:C0545
// /// Returns whether the given entity has captured the current long press.

// window.rs:L3830:C0546
// /// The current state of the keyboard's modifiers

// window.rs:L3835:C0547
// /// Returns true if the last input event was keyboard-based (key press, tab navigation, etc.)

// window.rs:L3836:C0548
// /// This is used for focus-visible styling to show focus indicators only for keyboard navigation.

// window.rs:L3841:C0549
// /// Returns whether the last input event came from a touch screen.

// window.rs:L3846:C0550
// /// The current state of the keyboard's capslock

// window.rs:L3851:C0551
// /// Produces a new frame and assigns it to `rendered_frame`. To actually show

// window.rs:L3852:C0552
// /// the contents of the new [`Scene`], use [`Self::present`].

// window.rs:L3855:C0553
// // Drain every draw in profiler builds so a previous frame's

// window.rs:L3856:C0554
// // first-invalidation timestamp can't be attributed to this one.

// window.rs:L3862:C0555
// // Set up the per-App arena for element allocation during this draw.

// window.rs:L3863:C0556
// // This ensures that multiple test Apps have isolated arenas.

// window.rs:L3875:C0557
// // Restore the previously-used input handler.

// window.rs:L3876:C0558
// // Place it back into a None slot (left by a previous .take()) so that

// window.rs:L3877:C0559
// // cached paint_range indices in reuse_paint find the handler at the

// window.rs:L3878:C0560
// // expected position.

// window.rs:L3912:C0561
// // Register requested input handler with the platform window.

// window.rs:L3913:C0562
// // Use .take() instead of .pop() to preserve Vec length, so that cached

// window.rs:L3914:C0563
// // paint_range indices remain valid for reuse_paint on the next frame.

// window.rs:L3915:C0564
// // Search backwards to find the last Some entry, since reuse_paint may

// window.rs:L3916:C0565
// // have copied None slots from the previous frame. (Fixes #50456)

// window.rs:L3965:C0566
// // The focus-lost fallback (e.g. a workspace refocusing itself) may target

// window.rs:L3966:C0567
// // an element that isn't part of the element tree, in which case scheduling

// window.rs:L3967:C0568
// // a redraw below would dispatch focus-lost again, looping forever. Only

// window.rs:L3968:C0569
// // track focus movement caused by the focus listeners.

// window.rs:L3994:C0570
// // Focus listeners may move focus (e.g. a dock forwarding focus to its active

// window.rs:L3995:C0571
// // panel). `Window::focus` suppresses `refresh` while a draw is in progress, so

// window.rs:L3996:C0572
// // schedule another frame here to render the new focus state and dispatch the

// window.rs:L3997:C0573
// // resulting focus events.

// window.rs:L4013:C0574
// // Exit the scope to obtain the arena-clear token this draw owes; the

// window.rs:L4014:C0575
// // scope's teardown itself happens in `ElementArenaScope::drop`.

// window.rs:L4023:C0576
// // Try moving window invalidator into the Window

// window.rs:L4058:C0577
// /// Presents the most recently drawn frame if it hasn't been presented yet.

// window.rs:L4066:C0578
// /// Returns a snapshot of the current input-latency histograms.

// window.rs:L4072:C0579
// /// Returns a snapshot of the current frame-duration histograms.

// window.rs:L4078:C0580
// /// Returns the current mode of the debug frame overlay.

// window.rs:L4084:C0581
// /// Sets the mode of the debug frame overlay and schedules a redraw.

// window.rs:L4091:C0582
// /// Advances the debug frame overlay through its hidden, frame-time-only,

// window.rs:L4092:C0583
// /// and detailed modes.

// window.rs:L4098:C0584
// /// Clears the debug frame overlay's frame-time statistics, except for the

// window.rs:L4099:C0585
// /// total frame count, and schedules a redraw.

// window.rs:L4133:C0586
// // Layout all root elements. Like the root element on the web, which

// window.rs:L4134:C0587
// // stretches to fill the viewport unless explicitly sized, window roots

// window.rs:L4135:C0588
// // fill the window when their size is `auto`.

// window.rs:L4179:C0589
// // Now actually paint the elements.

// window.rs:L4209:C0590
// // a11y may have been activated/deactivated halfway through the frame

// window.rs:L4217:C0591
// // Harvest frame metadata for the debug dump while the live window

// window.rs:L4218:C0592
// // and frame are still in scope.

// window.rs:L4224:C0593
// // clear the builder state regardless

// window.rs:L4238:C0594
// // Use indexing instead of iteration to avoid borrowing self for the duration of the loop.

// window.rs:L4284:C0595
// // It's possible for an element to have an active tooltip while not being painted (e.g.

// window.rs:L4285:C0596
// // via the `visible_on_hover` method). Since mouse listeners are not active in this

// window.rs:L4286:C0597
// // case, instead update the tooltip's visibility here.

// window.rs:L4309:C0598
// // Process deferred draws in multiple rounds to support nesting.

// window.rs:L4310:C0599
// // Each round processes all current deferred draws, which may push new ones.

// window.rs:L4311:C0600
// //

// window.rs:L4312:C0601
// // The draws are processed in place rather than being moved out of

// window.rs:L4313:C0602
// // `next_frame.deferred_draws`: `prepaint_index` snapshots that vector's

// window.rs:L4314:C0603
// // length, so any prepaint range recorded during a round (view caches,

// window.rs:L4315:C0604
// // nested deferred draws) must index the same vector `reuse_prepaint`

// window.rs:L4316:C0605
// // slices on the next frame. Moving the draws out and re-appending them

// window.rs:L4317:C0606
// // shifts the indices of nested draws, causing reused subtrees to graft

// window.rs:L4318:C0607
// // the wrong deferred draws and panic in the dispatch tree.

// window.rs:L4326:C0608
// // Limit maximum nesting depth to prevent infinite loops.

// window.rs:L4330:C0609
// // Sort this round by priority.

// window.rs:L4393:C0610
// // Paint all deferred draws in priority order.

// window.rs:L4394:C0611
// // Since prepaint has already processed nested deferreds, we just paint them all.

// window.rs:L4517:C0612
// // Cached elements still exist in the frame even when their paint methods don't run.

// window.rs:L4562:C0613
// /// Push a text style onto the stack, and call a function with that style active.

// window.rs:L4563:C0614
// /// Use [`Window::text_style`] to get the current, combined text style. This method

// window.rs:L4564:C0615
// /// should only be called as part of element drawing.

// window.rs:L4580:C0616
// /// Updates the cursor style at the platform level. This method should only be called

// window.rs:L4581:C0617
// /// during the paint phase of element drawing.

// window.rs:L4590:C0618
// /// Updates the cursor style for the entire window at the platform level. A cursor

// window.rs:L4591:C0619
// /// style using this method will have precedence over any cursor style set using

// window.rs:L4592:C0620
// /// `set_cursor_style`. This method should only be called during the paint

// window.rs:L4593:C0621
// /// phase of element drawing.

// window.rs:L4602:C0622
// /// Sets a tooltip to be rendered for the upcoming frame. This method should only be called

// window.rs:L4603:C0623
// /// during the paint phase of element drawing.

// window.rs:L4613:C0624
// /// Invoke the given function with the given content mask after intersecting it

// window.rs:L4614:C0625
// /// with the current mask. This method should only be called during element drawing.

// window.rs:L4615:C0626
// // This function is called in a highly recursive manner in editor

// window.rs:L4616:C0627
// // prepainting, make sure its inlined to reduce the stack burden

// window.rs:L4635:C0628
// /// Updates the global element offset relative to the current offset. This is used to implement

// window.rs:L4636:C0629
// /// scrolling. This method should only be called during the prepaint phase of element drawing.

// window.rs:L4652:C0630
// /// Updates the global element offset based on the given offset. This is used to implement

// window.rs:L4653:C0631
// /// drag handles and other manual painting of elements. This method should only be called during

// window.rs:L4654:C0632
// /// the prepaint phase of element drawing.

// window.rs:L4685:C0633
// /// Perform prepaint on child elements in a "retryable" manner, so that any side effects

// window.rs:L4686:C0634
// /// of prepaints can be discarded before prepainting again. This is used to support autoscroll

// window.rs:L4687:C0635
// /// where we need to prepaint children to detect the autoscroll bounds, then adjust the

// window.rs:L4688:C0636
// /// element offset and prepaint again. See [`crate::List`] for an example. This method should only be

// window.rs:L4689:C0637
// /// called during the prepaint phase of element drawing.

// window.rs:L4713:C0638
// /// When you call this method during [`Element::prepaint`], containing elements will attempt to

// window.rs:L4714:C0639
// /// scroll to cause the specified bounds to become visible. When they decide to autoscroll, they will call

// window.rs:L4715:C0640
// /// [`Element::prepaint`] again with a new set of bounds. See [`crate::List`] for an example of an element

// window.rs:L4716:C0641
// /// that supports this method being called on the elements it contains. This method should only be

// window.rs:L4717:C0642
// /// called during the prepaint phase of element drawing.

// window.rs:L4723:C0643
// /// This method can be called from a containing element such as [`crate::List`] to support the autoscroll behavior

// window.rs:L4724:C0644
// /// described in [`Self::request_autoscroll`].

// window.rs:L4730:C0645
// /// Asynchronously load an asset, if the asset hasn't finished loading this will return None.

// window.rs:L4731:C0646
// /// Your view will be re-drawn once the asset has finished loading.

// window.rs:L4732:C0647
// ///

// window.rs:L4733:C0648
// /// Note that the multiple calls to this method will only result in one `Asset::load` call at a

// window.rs:L4734:C0649
// /// time.

// window.rs:L4739:C0650
// /// Asynchronously load an asset, if the asset hasn't finished loading or doesn't exist this will return None.

// window.rs:L4740:C0651
// /// Your view will not be re-drawn once the asset has finished loading.

// window.rs:L4741:C0652
// ///

// window.rs:L4742:C0653
// /// Note that the multiple calls to this method will only result in one `Asset::load` call at a

// window.rs:L4743:C0654
// /// time.

// window.rs:L4747:C0655
// /// Obtain the current element offset. This method should only be called during the

// window.rs:L4748:C0656
// /// prepaint phase of element drawing.

// window.rs:L4757:C0657
// /// Obtain the current element opacity. This method should only be called during the

// window.rs:L4758:C0658
// /// prepaint phase of element drawing.

// window.rs:L4765:C0659
// /// Obtain the current content mask. This method should only be called during element drawing.

// window.rs:L4779:C0660
// /// Provide elements in the called function with a new namespace in which their identifiers must be unique.

// window.rs:L4780:C0661
// /// This can be used within a custom element to distinguish multiple sets of child elements.

// window.rs:L4792:C0662
// /// Use a piece of state that exists as long this element is being rendered in consecutive frames.

// window.rs:L4813:C0663
// /// Use a piece of state that exists as long this element is being rendered in consecutive frames, without needing to specify a key

// window.rs:L4814:C0664
// ///

// window.rs:L4815:C0665
// /// NOTE: This method uses the location of the caller to generate an ID for this state.

// window.rs:L4816:C0666
// ///       If this is not sufficient to identify your state (e.g. you're rendering a list item),

// window.rs:L4817:C0667
// ///       you can provide a custom ElementID using the `use_keyed_state` method.

// window.rs:L4831:C0668
// /// Updates or initializes state for an element with the given id that lives across multiple

// window.rs:L4832:C0669
// /// frames. If an element with this ID existed in the rendered frame, its state will be passed

// window.rs:L4833:C0670
// /// to the given closure. The state returned by the closure will be stored so it can be referenced

// window.rs:L4834:C0671
// /// when drawing the next frame. This method should only be called as part of element drawing.

// window.rs:L4854:C0672
// // Using the extra inner option to avoid needing to reallocate a new box.

// window.rs:L4905:C0673
// /// A variant of `with_element_state` that allows the element's id to be optional. This is a convenience

// window.rs:L4906:C0674
// /// method for elements where the element id may or may not be assigned. Prefer using `with_element_state`

// window.rs:L4907:C0675
// /// when the element is guaranteed to have an id.

// window.rs:L4908:C0676
// ///

// window.rs:L4909:C0677
// /// The first option means 'no ID provided'

// window.rs:L4910:C0678
// /// The second option means 'not yet initialized'

// window.rs:L4938:C0679
// /// Executes the given closure within the context of a tab group.

// window.rs:L4951:C0680
// /// Defers the drawing of the given element, scheduling it to be painted on top of the currently-drawn tree

// window.rs:L4952:C0681
// /// at a later time. The `priority` parameter determines the drawing order relative to other deferred elements,

// window.rs:L4953:C0682
// /// with higher values being drawn on top.

// window.rs:L4954:C0683
// ///

// window.rs:L4955:C0684
// /// When `content_mask` is provided, the deferred element will be clipped to that region during

// window.rs:L4956:C0685
// /// both prepaint and paint. When `None`, no additional clipping is applied.

// window.rs:L4957:C0686
// ///

// window.rs:L4958:C0687
// /// This method should only be called as part of the prepaint phase of element drawing.

// window.rs:L4984:C0688
// /// Creates a new painting layer. A "layer" is a batch of geometry that are

// window.rs:L4985:C0689
// /// non-overlapping and have the same draw order. This is typically used

// window.rs:L4986:C0690
// /// for performance reasons.

// window.rs:L4987:C0691
// ///

// window.rs:L4988:C0692
// /// Layers painted inside `f` are drawn above this layer, including above

// window.rs:L4989:C0693
// /// what `f` paints after them.

// window.rs:L4990:C0694
// ///

// window.rs:L4991:C0695
// /// This method should only be called as part of the paint phase of element drawing.

// window.rs:L5001:C0696
// /// Paint the drop (non-inset) shadows from `shadows` into the scene at the current

// window.rs:L5002:C0697
// /// z-index. Inset shadows are skipped; paint those with [`Self::paint_inset_shadows`]

// window.rs:L5003:C0698
// /// after the element's background so they layer on top of the fill.

// window.rs:L5004:C0699
// ///

// window.rs:L5005:C0700
// /// This method should only be called as part of the paint phase of element drawing.

// window.rs:L5030:C0701
// // Leave room for the tail of the blur.

// window.rs:L5043:C0702
// /// Paint the inset shadows from `shadows` into the scene at the current z-index. Should

// window.rs:L5044:C0703
// /// be called after the element's background so the shadow layers on top of the fill.

// window.rs:L5045:C0704
// /// Drop shadows are skipped; paint those with [`Self::paint_drop_shadows`] before the background.

// window.rs:L5064:C0705
// // Clamp at zero so a large spread can't produce negative radii, which would

// window.rs:L5065:C0706
// // break the SDF in the shader.

// window.rs:L5094:C0707
// // The interior's corners sit on the corner arcs. Taking the angle along

// window.rs:L5095:C0708
// // the arc whose tangent is the quad's aspect ratio stays within 1% of

// window.rs:L5096:C0709
// // the largest interior.

// window.rs:L5100:C0710
// // A corner's inner border edge is a quarter ellipse around the

// window.rs:L5101:C0711
// // corner's center, with the border widths taken off its radius.

// window.rs:L5130:C0712
// /// Paint one or more quads into the scene for the next frame at the current stacking context.

// window.rs:L5131:C0713
// /// Quads are colored rectangular regions with an optional background, border, and corner radius.

// window.rs:L5132:C0714
// /// see [`fill`], [`outline`], and [`quad`] to construct this type.

// window.rs:L5133:C0715
// ///

// window.rs:L5134:C0716
// /// This method should only be called as part of the paint phase of element drawing.

// window.rs:L5135:C0717
// ///

// window.rs:L5136:C0718
// /// Note that the `quad.corner_radii` are allowed to exceed the bounds, creating sharp corners

// window.rs:L5137:C0719
// /// where the circular arcs meet. This will not display well when combined with dashed borders.

// window.rs:L5138:C0720
// /// Use `Corners::clamp_radii_for_quad_size` if the radii should fit within the bounds.

// window.rs:L5177:C0721
// // Splitting off the interior leaves only the strips around it for the

// window.rs:L5178:C0722
// // border and corner shading.

// window.rs:L5186:C0723
// // A plain border's strips can be plain rectangles of the border color.

// window.rs:L5187:C0724
// // Otherwise, each strip is the whole quad masked to the strip, so the

// window.rs:L5188:C0725
// // border, corners and gradients are still shaded relative to the full quad.

// window.rs:L5216:C0726
// // Top

// window.rs:L5221:C0727
// // Bottom

// window.rs:L5226:C0728
// // Left

// window.rs:L5231:C0729
// // Right

// window.rs:L5248:C0730
// /// Paint the given `Path` into the scene for the next frame at the current z-index.

// window.rs:L5249:C0731
// ///

// window.rs:L5250:C0732
// /// This method should only be called as part of the paint phase of element drawing.

// window.rs:L5266:C0733
// /// Paint an underline into the scene for the next frame at the current z-index.

// window.rs:L5267:C0734
// ///

// window.rs:L5268:C0735
// /// This method should only be called as part of the paint phase of element drawing.

// window.rs:L5280:C0736
// /// Paint a strikethrough into the scene for the next frame at the current z-index.

// window.rs:L5281:C0737
// ///

// window.rs:L5282:C0738
// /// This method should only be called as part of the paint phase of element drawing.

// window.rs:L5310:C0739
// /// Paints a monochrome (non-emoji) glyph into the scene for the next frame at the current z-index.

// window.rs:L5311:C0740
// ///

// window.rs:L5312:C0741
// /// The y component of the origin is the baseline of the glyph.

// window.rs:L5313:C0742
// /// You should generally prefer to use the [`ShapedLine::paint`](crate::ShapedLine::paint) or

// window.rs:L5314:C0743
// /// [`WrappedLine::paint`](crate::WrappedLine::paint) methods in the [`TextSystem`](crate::TextSystem).

// window.rs:L5315:C0744
// /// This method is only useful if you need to paint a single glyph that has already been shaped.

// window.rs:L5316:C0745
// ///

// window.rs:L5317:C0746
// /// This method should only be called as part of the paint phase of element drawing.

// window.rs:L5397:C0747
// // Checked first because it's cheap, while some platforms lock the window to read its

// window.rs:L5398:C0748
// // background appearance, and this runs for every glyph.

// window.rs:L5417:C0749
// /// Paints an emoji glyph into the scene for the next frame at the current z-index.

// window.rs:L5418:C0750
// ///

// window.rs:L5419:C0751
// /// The y component of the origin is the baseline of the glyph.

// window.rs:L5420:C0752
// /// You should generally prefer to use the [`ShapedLine::paint`](crate::ShapedLine::paint) or

// window.rs:L5421:C0753
// /// [`WrappedLine::paint`](crate::WrappedLine::paint) methods in the [`TextSystem`](crate::TextSystem).

// window.rs:L5422:C0754
// /// This method is only useful if you need to paint a single emoji that has already been shaped.

// window.rs:L5423:C0755
// ///

// window.rs:L5424:C0756
// /// This method should only be called as part of the paint phase of element drawing.

// window.rs:L5479:C0757
// /// Paint a monochrome SVG into the scene for the next frame at the current stacking context.

// window.rs:L5480:C0758
// ///

// window.rs:L5481:C0759
// /// This method should only be called as part of the paint phase of element drawing.

// window.rs:L5494:C0760
// /// Like [`Self::paint_svg`], with an `animation` the window applies before every

// window.rs:L5495:C0761
// /// present, so the view isn't re-rendered to advance it.

// window.rs:L5566:C0762
// /// Paint an image into the scene for the next frame at the current z-index.

// window.rs:L5567:C0763
// /// This method will panic if the frame_index is not valid

// window.rs:L5568:C0764
// ///

// window.rs:L5569:C0765
// /// This method should only be called as part of the paint phase of element drawing.

// window.rs:L5570:C0766
// /// Paint an image into `bounds`, positioning and scaling it according to `image_bounds`.

// window.rs:L5571:C0767
// ///

// window.rs:L5572:C0768
// /// The visible region rendered is `bounds.intersect(&image_bounds)`, with `corner_radii`

// window.rs:L5573:C0769
// /// applied to `bounds`.

// window.rs:L5672:C0770
// /// Paint a surface into the scene for the next frame at the current z-index.

// window.rs:L5673:C0771
// ///

// window.rs:L5674:C0772
// /// This method should only be called as part of the paint phase of element drawing.

// window.rs:L5695:C0773
// /// Removes an image from the sprite atlas.

// window.rs:L5709:C0774
// /// Returns whether every frame of an image is present in the sprite atlas.

// window.rs:L5724:C0775
// /// Add a node to the layout tree for the current frame. Takes the `Style` of the element for which

// window.rs:L5725:C0776
// /// layout is being requested, along with the layout ids of any children. This method is called during

// window.rs:L5726:C0777
// /// calls to the [`Element::request_layout`] trait method and enables any element to participate in layout.

// window.rs:L5727:C0778
// ///

// window.rs:L5728:C0779
// /// This method should only be called as part of the request_layout or prepaint phase of element drawing.

// window.rs:L5753:C0780
// /// Add a node to the layout tree for the current frame. Instead of taking a `Style` and children,

// window.rs:L5754:C0781
// /// this variant takes a function that is invoked during layout so you can use arbitrary logic to

// window.rs:L5755:C0782
// /// determine the element's size.

// window.rs:L5756:C0783
// ///

// window.rs:L5757:C0784
// /// The given closure is invoked at layout time with the known dimensions and available space and

// window.rs:L5758:C0785
// /// returns a `Size`. It is invoked every frame; see [`Self::request_keyed_measured_layout`] to

// window.rs:L5759:C0786
// /// keep the measured sizes while what they depend on is unchanged.

// window.rs:L5760:C0787
// ///

// window.rs:L5761:C0788
// /// This method should only be called as part of the request_layout or prepaint phase of element drawing.

// window.rs:L5777:C0789
// /// Like [`Self::request_measured_layout`], but `key` must describe everything the size depends

// window.rs:L5778:C0790
// /// on besides the known dimensions and available space: while it equals the key the element's

// window.rs:L5779:C0791
// /// node was last measured with, the sizes measured then can be used without calling `measure`

// window.rs:L5780:C0792
// /// again, and the node doesn't need to be laid out again.

// window.rs:L5781:C0793
// ///

// window.rs:L5782:C0794
// /// Do not pass a constant key such as `()` unless the measure function's result truly never

// window.rs:L5783:C0795
// /// changes for a given available space; use [`Self::request_measured_layout`] instead.

// window.rs:L5784:C0796
// ///

// window.rs:L5785:C0797
// /// This method should only be called as part of the request_layout or prepaint phase of element drawing.

// window.rs:L5807:C0798
// /// Like [`Self::request_keyed_measured_layout`], but `reuse` decides whether a key measures

// window.rs:L5808:C0799
// /// the same as the previous one, and `measure` is given the key and whether this is

// window.rs:L5809:C0800
// /// the node's final measurement rather than a sizing probe.

// window.rs:L5845:C0801
// /// Drops the layout nodes kept from earlier frames, so the next frame builds its

// window.rs:L5846:C0802
// /// layout tree from scratch.

// window.rs:L5857:C0803
// /// Compute the layout for the given id within the given available space.

// window.rs:L5858:C0804
// /// This method is called for its side effect, typically by the framework prior to painting.

// window.rs:L5859:C0805
// /// After calling it, you can request the bounds of the given layout node id or any descendant.

// window.rs:L5860:C0806
// ///

// window.rs:L5861:C0807
// /// This method should only be called as part of the prepaint phase of element drawing.

// window.rs:L5875:C0808
// /// Obtain the bounds computed for the given LayoutId relative to the window. This method will usually be invoked by

// window.rs:L5876:C0809
// /// GPUI itself automatically in order to pass your element its `Bounds` automatically.

// window.rs:L5877:C0810
// ///

// window.rs:L5878:C0811
// /// This method should only be called as part of element drawing.

// window.rs:L5894:C0812
// /// This method should be called during `prepaint`. You can use

// window.rs:L5895:C0813
// /// the returned [Hitbox] during `paint` or in an event handler

// window.rs:L5896:C0814
// /// to determine whether the inserted hitbox was the topmost.

// window.rs:L5897:C0815
// ///

// window.rs:L5898:C0816
// /// This method should only be called as part of the prepaint phase of element drawing.

// window.rs:L5915:C0817
// /// Set a hitbox which will act as a control area of the platform window.

// window.rs:L5916:C0818
// ///

// window.rs:L5917:C0819
// /// This method should only be called as part of the paint phase of element drawing.

// window.rs:L5923:C0820
// /// Sets the key context for the current element. This context will be used to translate

// window.rs:L5924:C0821
// /// keybindings into actions.

// window.rs:L5925:C0822
// ///

// window.rs:L5926:C0823
// /// This method should only be called as part of the paint phase of element drawing.

// window.rs:L5932:C0824
// /// Sets the focus handle for the current element. This handle will be used to manage focus state

// window.rs:L5933:C0825
// /// and keyboard event dispatch for the element.

// window.rs:L5934:C0826
// ///

// window.rs:L5935:C0827
// /// This method should only be called as part of the prepaint phase of element drawing.

// window.rs:L5944:C0828
// /// Sets the view id for the current element, which will be used to manage view caching.

// window.rs:L5945:C0829
// ///

// window.rs:L5946:C0830
// /// This method should only be called as part of element prepaint. We plan on removing this

// window.rs:L5947:C0831
// /// method eventually when we solve some issues that require us to construct editor elements

// window.rs:L5948:C0832
// /// directly instead of always using editors via views.

// window.rs:L5954:C0833
// /// Get the entity ID for the currently rendering view

// window.rs:L5972:C0834
// /// Executes the provided function with the specified image cache.

// window.rs:L5987:C0835
// /// Sets an input handler, such as [`ElementInputHandler`][element_input_handler], which interfaces with the

// window.rs:L5988:C0836
// /// platform to receive textual input with proper integration with concerns such

// window.rs:L5989:C0837
// /// as IME interactions. This handler will be active for the upcoming frame until the following frame is

// window.rs:L5990:C0838
// /// rendered.

// window.rs:L5991:C0839
// ///

// window.rs:L5992:C0840
// /// This method should only be called as part of the paint phase of element drawing.

// window.rs:L5993:C0841
// ///

// window.rs:L5994:C0842
// /// [element_input_handler]: crate::ElementInputHandler

// window.rs:L6011:C0843
// /// Notifies native text services that the focused component's text changed.

// window.rs:L6012:C0844
// ///

// window.rs:L6013:C0845
// /// Text components should call this after application-driven edits, in addition

// window.rs:L6014:C0846
// /// to notifying GPUI to redraw. Unfocused or unregistered components are ignored.

// window.rs:L6022:C0847
// /// Notifies native text services that the focused component's selection changed.

// window.rs:L6023:C0848
// ///

// window.rs:L6024:C0849
// /// Text components should call this after application-driven selection changes,

// window.rs:L6025:C0850
// /// in addition to notifying GPUI to redraw.

// window.rs:L6033:C0851
// /// Forwards the focused input handler's [`TextInputConfiguration`] to the

// window.rs:L6034:C0852
// /// platform window when it differs from the last forwarded value. With no

// window.rs:L6035:C0853
// /// input handler the default configuration applies, so a field's

// window.rs:L6036:C0854
// /// preferences don't outlive its focus.

// window.rs:L6053:C0855
// /// Register a mouse event listener on the window for the next frame. The type of event

// window.rs:L6054:C0856
// /// is determined by the first parameter of the given listener. When the next frame is rendered

// window.rs:L6055:C0857
// /// the listener will be cleared.

// window.rs:L6056:C0858
// ///

// window.rs:L6057:C0859
// /// This method should only be called as part of the paint phase of element drawing.

// window.rs:L6073:C0860
// /// Register a key event listener on this node for the next frame. The type of event

// window.rs:L6074:C0861
// /// is determined by the first parameter of the given listener. When the next frame is rendered

// window.rs:L6075:C0862
// /// the listener will be cleared.

// window.rs:L6076:C0863
// ///

// window.rs:L6077:C0864
// /// This is a fairly low-level method, so prefer using event handlers on elements unless you have

// window.rs:L6078:C0865
// /// a specific need to register a listener yourself.

// window.rs:L6079:C0866
// ///

// window.rs:L6080:C0867
// /// This method should only be called as part of the paint phase of element drawing.

// window.rs:L6096:C0868
// /// Register a modifiers changed event listener on the window for the next frame.

// window.rs:L6097:C0869
// ///

// window.rs:L6098:C0870
// /// This is a fairly low-level method, so prefer using event handlers on elements unless you have

// window.rs:L6099:C0871
// /// a specific need to register a global listener.

// window.rs:L6100:C0872
// ///

// window.rs:L6101:C0873
// /// This method should only be called as part of the paint phase of element drawing.

// window.rs:L6115:C0874
// /// Register a listener to be called when the given focus handle or one of its descendants receives focus.

// window.rs:L6116:C0875
// /// This does not fire if the given focus handle - or one of its descendants - was previously focused.

// window.rs:L6117:C0876
// /// Returns a subscription and persists until the subscription is dropped.

// window.rs:L6136:C0877
// /// Register a listener to be called when the given focus handle or one of its descendants loses focus.

// window.rs:L6137:C0878
// /// Returns a subscription and persists until the subscription is dropped.

// window.rs:L6165:C0879
// // Set the cursor only if we're the active window.

// window.rs:L6167:C0880
// // A drag can start before the next paint records its cursor in the frame.

// window.rs:L6176:C0881
// /// Dispatch a given keystroke as though the user had typed it.

// window.rs:L6177:C0882
// /// You can create a keystroke with Keystroke::parse("").

// window.rs:L6203:C0883
// /// Return a key binding string for an action, to display in the UI. Uses the highest precedence

// window.rs:L6204:C0884
// /// binding for the action (last binding added to the keymap).

// window.rs:L6218:C0885
// /// Dispatch a mouse, keyboard, or touch event on the window.

// window.rs:L6224:C0886
// // Track input modality for focus-visible styling and hover suppression.

// window.rs:L6225:C0887
// // Hover is suppressed during keyboard modality so that keyboard navigation

// window.rs:L6226:C0888
// // doesn't show hover highlights on the item under the mouse cursor.

// window.rs:L6238:C0889
// // Handlers may set this to false by calling `stop_propagation`.

// window.rs:L6240:C0890
// // Handlers may set this to true by calling `prevent_default`.

// window.rs:L6244:C0891
// // Track the mouse position with our own state, since accessing the platform

// window.rs:L6245:C0892
// // API for the mouse position can only occur on the main thread.

// window.rs:L6283:C0893
// // Translate dragging and dropping of external files from the operating system

// window.rs:L6284:C0894
// // to internal drag and drop events.

// window.rs:L6377:C0895
// // Must run after the move is dispatched: the platform owns the gesture afterwards, so this

// window.rs:L6378:C0896
// // is the last chance for drag listeners to see the pointer leave and reset their state.

// window.rs:L6424:C0897
// /// Whether recognized touch pans may use the platform's predicted touch

// window.rs:L6425:C0898
// /// positions ([`TouchEvent::predicted_position`]) to compensate for input

// window.rs:L6426:C0899
// /// latency. Defaults to true.

// window.rs:L6431:C0900
// /// Sets whether recognized touch pans may use the platform's predicted

// window.rs:L6432:C0901
// /// touch positions. Disabling drops [`TouchEvent::predicted_position`]

// window.rs:L6433:C0902
// /// before gesture recognition, so pans track only raw touch positions.

// window.rs:L6438:C0903
// /// Runs the portable gesture recognizer over a raw touch event and

// window.rs:L6439:C0904
// /// dispatches whatever it resolves (scroll steps, synthesized taps)

// window.rs:L6440:C0905
// /// through the ordinary mouse-event path.

// window.rs:L6467:C0906
// // The platform's touch-release handler may inspect the input handler

// window.rs:L6468:C0907
// // as soon as this dispatch returns (the web platform decides virtual

// window.rs:L6469:C0908
// // keyboard visibility there, inside the user gesture). Input handlers

// window.rs:L6470:C0909
// // are registered during draw, so draw now to make them reflect any

// window.rs:L6471:C0910
// // focus change the tap just caused.

// window.rs:L6574:C0911
// // When inspector is picking, all other mouse handling is skipped.

// window.rs:L6580:C0912
// // Capture phase, events bubble from back to front. Handlers for this phase are used for

// window.rs:L6581:C0913
// // special purposes, such as detecting events outside of a given Bounds.

// window.rs:L6590:C0914
// // Bubble phase, where most normal handlers do their work.

// window.rs:L6605:C0915
// // If this was a mouse move event, redraw the window so that the

// window.rs:L6606:C0916
// // active drag can follow the mouse cursor.

// window.rs:L6609:C0917
// // If this was a mouse up event, cancel the active drag and redraw

// window.rs:L6610:C0918
// // the window.

// window.rs:L6616:C0919
// // Auto-release pointer capture on mouse up

// window.rs:L6621:C0920
// // Runs after the listeners so that a drag they start takes effect in this event. Resolving

// window.rs:L6622:C0921
// // the cursor any earlier would briefly select whatever is under the pointer instead.

// window.rs:L6626:C0922
// // If modifiers are not excessive (e.g. AltGr), and the input handler is accepting text input,

// window.rs:L6627:C0923
// // we prefer the text input over bindings.

// window.rs:L6789:C0924
// // Interceptors or replayed actions may have changed whether the input handler accepts text.

// window.rs:L6844:C0925
// /// Ends a pending multi-key binding as its timeout does, dispatching what

// window.rs:L6845:C0926
// /// the keys pressed so far are bound to on their own.

// window.rs:L6898:C0927
// // Avoid re-entrant entity updates by deferring observer notifications to the end of the

// window.rs:L6899:C0928
// // current effect cycle, and only for this window.

// window.rs:L6916:C0929
// // Capture phase

// window.rs:L6928:C0930
// // Bubble phase

// window.rs:L6930:C0931
// // Handle low level key events

// window.rs:L6961:C0932
// /// Determine whether a potential multi-stroke key binding is in progress on this window.

// window.rs:L6977:C0933
// /// Returns pending input that can still complete a multi-stroke key binding. Input left over

// window.rs:L6978:C0934
// /// from a previous focus can never complete one.

// window.rs:L6992:C0935
// /// Pauses or resumes the current pending input timeout on behalf of `owner`.

// window.rs:L6993:C0936
// ///

// window.rs:L6994:C0937
// /// A paused timeout resumes automatically if `owner` is released. Returns whether the timeout

// window.rs:L6995:C0938
// /// state changed. A timeout paused by one owner cannot be resumed by another.

// window.rs:L7068:C0939
// /// Returns the currently pending input keystrokes that might result in a multi-stroke key binding.

// window.rs:L7147:C0940
// // Capture phase for global actions.

// window.rs:L7178:C0941
// // Capture phase for window actions.

// window.rs:L7201:C0942
// // Bubble phase for window actions.

// window.rs:L7211:C0943
// // Actions stop propagation by default during the bubble phase

// window.rs:L7225:C0944
// // Bubble phase for global actions.

// window.rs:L7231:C0945
// // Actions stop propagation by default during the bubble phase

// window.rs:L7254:C0946
// /// Register the given handler to be invoked whenever the global of the given type

// window.rs:L7255:C0947
// /// is updated.

// window.rs:L7274:C0948
// /// Focus the current window and bring it to the foreground at the platform level.

// window.rs:L7279:C0949
// /// Requests that the operating system draw attention to this window.

// window.rs:L7284:C0950
// /// Minimize the current window at the platform level.

// window.rs:L7289:C0951
// /// Toggle full screen status on the current window at the platform level.

// window.rs:L7294:C0952
// /// Toggle simple (borderless) fullscreen, where the window covers the entire

// window.rs:L7295:C0953
// /// screen including the menu bar and, on notched displays, the area around the

// window.rs:L7296:C0954
// /// notch. Unlike [`Window::toggle_fullscreen`], this does not move the window

// window.rs:L7297:C0955
// /// into its own Mission Control space. Only has an effect on macOS.

// window.rs:L7302:C0956
// /// Updates the IME panel position suggestions for languages like japanese, chinese.

// window.rs:L7314:C0957
// /// Present a platform dialog.

// window.rs:L7315:C0958
// /// The provided message will be presented, along with buttons for each answer.

// window.rs:L7316:C0959
// /// When a button is clicked, the returned Receiver will receive the index of the clicked button.

// window.rs:L7371:C0960
// /// Returns whether a prompt rendered by GPUI is currently active in this window.

// window.rs:L7372:C0961
// ///

// window.rs:L7373:C0962
// /// This is only true for prompts rendered in the window (see

// window.rs:L7374:C0963
// /// [`App::set_prompt_builder`]), not for platform-native prompt dialogs.

// window.rs:L7379:C0964
// /// Returns the current context stack.

// window.rs:L7390:C0965
// /// Returns all available actions for the focused element.

// window.rs:L7405:C0966
// /// Returns key bindings that invoke an action on the currently focused element. Bindings are

// window.rs:L7406:C0967
// /// returned in the order they were added. For display, the last binding should take precedence.

// window.rs:L7413:C0968
// /// Returns the highest precedence key binding that invokes an action on the currently focused

// window.rs:L7414:C0969
// /// element. This is more efficient than getting the last result of `bindings_for_action`.

// window.rs:L7424:C0970
// /// Returns the key bindings for an action in a context.

// window.rs:L7434:C0971
// /// Returns the highest precedence key binding for an action in a context. This is more

// window.rs:L7435:C0972
// /// efficient than getting the last result of `bindings_for_action_in_context`.

// window.rs:L7445:C0973
// /// Returns any bindings that would invoke an action on the given focus handle if it were

// window.rs:L7446:C0974
// /// focused. Bindings are returned in the order they were added. For display, the last binding

// window.rs:L7447:C0975
// /// should take precedence.

// window.rs:L7460:C0976
// /// Returns the highest precedence key binding that would invoke an action on the given focus

// window.rs:L7461:C0977
// /// handle if it were focused. This is more efficient than getting the last result of

// window.rs:L7462:C0978
// /// `bindings_for_action_in`.

// window.rs:L7473:C0979
// /// Find the bindings that can follow the current input sequence for the current context stack.

// window.rs:L7494:C0980
// /// Returns a generic event listener that invokes the given listener with the view and context associated with the given view handle.

// window.rs:L7506:C0981
// /// Returns a generic handler that invokes the given handler with the view and context associated with the given view handle.

// window.rs:L7518:C0982
// /// Register a callback that can interrupt the closing of the current window based the returned boolean.

// window.rs:L7519:C0983
// /// If the callback returns false, the window won't be closed.

// window.rs:L7531:C0984
// /// Register an action listener on this node for the next frame. The type of action

// window.rs:L7532:C0985
// /// is determined by the first parameter of the given listener. When the next frame is rendered

// window.rs:L7533:C0986
// /// the listener will be cleared.

// window.rs:L7534:C0987
// ///

// window.rs:L7535:C0988
// /// This is a fairly low-level method, so prefer using action handlers on elements unless you have

// window.rs:L7536:C0989
// /// a specific need to register a listener yourself.

// window.rs:L7537:C0990
// ///

// window.rs:L7538:C0991
// /// This method should only be called as part of the paint phase of element drawing.

// window.rs:L7551:C0992
// /// Register a capturing action listener on this node for the next frame if the condition is true.

// window.rs:L7552:C0993
// /// The type of action is determined by the first parameter of the given listener. When the next

// window.rs:L7553:C0994
// /// frame is rendered the listener will be cleared.

// window.rs:L7554:C0995
// ///

// window.rs:L7555:C0996
// /// This is a fairly low-level method, so prefer using action handlers on elements unless you have

// window.rs:L7556:C0997
// /// a specific need to register a listener yourself.

// window.rs:L7557:C0998
// ///

// window.rs:L7558:C0999
// /// This method should only be called as part of the paint phase of element drawing.

// window.rs:L7574:C1000
// /// Read information about the GPU backing this window.

// window.rs:L7575:C1001
// /// Currently returns None on Mac and Windows.

// window.rs:L7580:C1002
// /// Perform titlebar double-click action.

// window.rs:L7581:C1003
// /// This is macOS specific.

// window.rs:L7587:C1004
// /// Gets the window's title at the platform level.

// window.rs:L7588:C1005
// /// This is macOS specific.

// window.rs:L7593:C1006
// /// Returns a list of all tabbed windows and their titles.

// window.rs:L7594:C1007
// /// This is macOS specific.

// window.rs:L7599:C1008
// /// Returns the tab bar visibility.

// window.rs:L7600:C1009
// /// This is macOS specific.

// window.rs:L7605:C1010
// /// Merges all open windows into a single tabbed window.

// window.rs:L7606:C1011
// /// This is macOS specific.

// window.rs:L7611:C1012
// /// Moves the tab to a new containing window.

// window.rs:L7612:C1013
// /// This is macOS specific.

// window.rs:L7617:C1014
// /// Shows or hides the window tab overview.

// window.rs:L7618:C1015
// /// This is macOS specific.

// window.rs:L7623:C1016
// /// Sets the tabbing identifier for the window.

// window.rs:L7624:C1017
// /// This is macOS specific.

// window.rs:L7630:C1018
// /// Request the OS to play an alert sound. On some platforms this is associated

// window.rs:L7631:C1019
// /// with the window, for others it's just a simple global function call.

// window.rs:L7636:C1020
// /// Returns whether accessibility support is enabled for this window.

// window.rs:L7637:C1021
// ///

// window.rs:L7638:C1022
// /// This is false when the app was created with [`crate::Application::new_inaccessible`].

// window.rs:L7639:C1023
// /// Unlike [`Self::is_a11y_active`], this does not depend on whether assistive

// window.rs:L7640:C1024
// /// technology is currently connected, so it can be used to gate subscriptions

// window.rs:L7641:C1025
// /// that are only needed for accessibility.

// window.rs:L7646:C1026
// /// Returns whether accessibility features are active for this frame,

// window.rs:L7647:C1027
// /// i.e. whether assistive technology (such as a screen reader) is

// window.rs:L7648:C1028
// /// connected and an accessibility tree is being built.

// window.rs:L7649:C1029
// ///

// window.rs:L7650:C1030
// /// Use this to skip computing data during rendering that is only

// window.rs:L7651:C1031
// /// observable through the accessibility tree. When accessibility is

// window.rs:L7652:C1032
// /// activated, a redraw is forced, so gated work is recomputed before the

// window.rs:L7653:C1033
// /// next tree update is sent to the platform.

// window.rs:L7654:C1034
// ///

// window.rs:L7655:C1035
// /// See the [accessibility guide](crate::_accessibility) for an overview.

// window.rs:L7660:C1036
// /// Debug representation of the last frame's accessibility information.

// window.rs:L7665:C1037
// /// Register a listener for an accessibility action on a specific node.

// window.rs:L7666:C1038
// /// The listener will be called when a screen reader requests the given

// window.rs:L7667:C1039
// /// action on the node identified by `node_id`.

// window.rs:L7668:C1040
// ///

// window.rs:L7669:C1041
// /// See the [accessibility guide](crate::_accessibility) for an overview.

// window.rs:L7685:C1042
// // Take listeners out temporarily so the closures can borrow Window

// window.rs:L7686:C1043
// // mutably, then restore them afterward.

// window.rs:L7704:C1044
// // Fall back to built-in action handling.

// window.rs:L7746:C1045
// /// Toggles the inspector mode on this window.

// window.rs:L7762:C1046
// /// Returns true if the window is in inspector mode.

// window.rs:L7773:C1047
// /// Executes the provided function with mutable access to an inspector state.

// window.rs:L7838:C1048
// /// Registers a hitbox that can be used for inspector picking mode, allowing users to select and

// window.rs:L7839:C1049
// /// inspect UI elements by clicking on them.

// window.rs:L7896:C1050
// // This should be kept in sync with SCROLL_LINES in x11 platform.

// window.rs:L7941:C1051
// /// For testing: set the current modifier keys state.

// window.rs:L7942:C1052
// /// This does not generate any events.

// window.rs:L7948:C1053
// /// For testing: simulate a mouse move event to the given position.

// window.rs:L7949:C1054
// /// This dispatches the event through the normal event handling path,

// window.rs:L7950:C1055
// /// which will trigger hover states and tooltips.

// window.rs:L7995:C1056
// // #[derive(Clone, Copy, Eq, PartialEq, Hash)]

// window.rs:L7997:C1057
// /// A unique identifier for a window.

// window.rs:L8002:C1058
// /// Converts this window ID to a `u64`.

// window.rs:L8014:C1059
// /// A handle to a window with a specific root view type.

// window.rs:L8015:C1060
// /// Note that this does not keep the window alive on its own.

// window.rs:L8033:C1061
// /// Creates a new handle from a window ID.

// window.rs:L8034:C1062
// /// This does not check if the root type of the window is `V`.

// window.rs:L8046:C1063
// /// Get the root view out of this window.

// window.rs:L8047:C1064
// ///

// window.rs:L8048:C1065
// /// This will fail if the window is closed or if the root view's type does not match `V`.

// window.rs:L8061:C1066
// /// Updates the root view of this window.

// window.rs:L8062:C1067
// ///

// window.rs:L8063:C1068
// /// This will fail if the window has been closed or if the root view's type does not match

// window.rs:L8082:C1069
// /// Read the root view out of this window.

// window.rs:L8083:C1070
// ///

// window.rs:L8084:C1071
// /// This will fail if the window is closed or if the root view's type does not match `V`.

// window.rs:L8101:C1072
// /// Read the root view out of this window, with a callback

// window.rs:L8102:C1073
// ///

// window.rs:L8103:C1074
// /// This will fail if the window is closed or if the root view's type does not match `V`.

// window.rs:L8111:C1075
// /// Read the root view pointer off of this window.

// window.rs:L8112:C1076
// ///

// window.rs:L8113:C1077
// /// This will fail if the window is closed or if the root view's type does not match `V`.

// window.rs:L8121:C1078
// /// Check if this window is 'active'.

// window.rs:L8122:C1079
// ///

// window.rs:L8123:C1080
// /// Will return `None` if the window is closed or currently

// window.rs:L8124:C1081
// /// borrowed.

// window.rs:L8159:C1082
// /// A handle to a window with any root view type, which can be downcast to a window with a specific root view type.

// window.rs:L8168:C1083
// /// Get the ID of this window.

// window.rs:L8173:C1084
// /// Returns the name of the window's declared root entity type.

// window.rs:L8178:C1085
// /// Attempt to convert this handle to a window handle with a specific root view type.

// window.rs:L8179:C1086
// /// If the types do not match, this will return `None`.

// window.rs:L8191:C1087
// /// Updates the state of the root view of this window.

// window.rs:L8192:C1088
// ///

// window.rs:L8193:C1089
// /// This will fail if the window has been closed.

// window.rs:L8206:C1090
// /// Read the state of the root view of this window.

// window.rs:L8207:C1091
// ///

// window.rs:L8208:C1092
// /// This will fail if the window has been closed.

// window.rs:L8236:C1093
// /// An identifier for an [`Element`].

// window.rs:L8237:C1094
// ///

// window.rs:L8238:C1095
// /// Can be constructed with a string, a number, or both, as well

// window.rs:L8239:C1096
// /// as other internal representations.

// window.rs:L8242:C1097
// /// The ID of a View element

// window.rs:L8244:C1098
// /// An integer ID.

// window.rs:L8246:C1099
// /// A string based ID.

// window.rs:L8248:C1100
// /// A UUID.

// window.rs:L8250:C1101
// /// An ID that's equated with a focus handle.

// window.rs:L8252:C1102
// /// A combination of a name and an integer.

// window.rs:L8254:C1103
// /// A path.

// window.rs:L8256:C1104
// /// A code location.

// window.rs:L8258:C1105
// /// A labeled child of an element.

// window.rs:L8260:C1106
// /// A byte array ID (used for text-anchors)

// window.rs:L8265:C1107
// /// Constructs an `ElementId::NamedInteger` from a name and `usize`.

// window.rs:L8410:C1108
// /// A rectangle to be rendered in the window at the given position and size.

// window.rs:L8411:C1109
// /// Passed as an argument [`Window::paint_quad`].

// window.rs:L8414:C1110
// /// The bounds of the quad within the window.

// window.rs:L8416:C1111
// /// The radii of the quad's corners.

// window.rs:L8418:C1112
// /// The background color of the quad.

// window.rs:L8420:C1113
// /// The widths of the quad's borders.

// window.rs:L8422:C1114
// /// The color of the quad's borders.

// window.rs:L8424:C1115
// /// The style of the quad's borders.

// window.rs:L8429:C1116
// /// Sets the corner radii of the quad.

// window.rs:L8437:C1117
// /// Sets the border widths of the quad.

// window.rs:L8445:C1118
// /// Sets the border color of the quad.

// window.rs:L8453:C1119
// /// Sets the background color of the quad.

// window.rs:L8462:C1120
// /// Creates a quad with the given parameters.

// window.rs:L8481:C1121
// /// Creates a filled quad with the given bounds and background color.

// window.rs:L8493:C1122
// /// Creates a rectangle outline with the given bounds, border color, and a 1px border width

// window.rs:L8512:C1123
// // SAFETY: The pointer is valid for the duration of the draw operation

// window.rs:L8513:C1124
// // that set it, and we're being called during that same draw.
