// SPDX-License-Identifier: Apache-2.0
module gpuidiv

// Exact production comment ledger; executable adaptations live beside the code.
// div.rs:L1:C001
// //! Div is the central, reusable element that most GPUI trees will be built from.

// div.rs:L2:C002
// //! It functions as a container for other elements, and provides a number of

// div.rs:L3:C003
// //! useful features for laying out and styling its children as well as binding

// div.rs:L4:C004
// //! mouse events and action handlers. It is meant to be similar to the HTML `<div>`

// div.rs:L5:C005
// //! element, but for GPUI.

// div.rs:L6:C006
// //!

// div.rs:L7:C007
// //! # Build your own div

// div.rs:L8:C008
// //!

// div.rs:L9:C009
// //! GPUI does not directly provide APIs for stateful, multi step events like `click`

// div.rs:L10:C010
// //! and `drag`. We want GPUI users to be able to build their own abstractions for

// div.rs:L11:C011
// //! their own needs. However, as a UI framework, we're also obliged to provide some

// div.rs:L12:C012
// //! building blocks to make the process of building your own elements easier.

// div.rs:L13:C013
// //! For this we have the [`Interactivity`] and the [`StyleRefinement`] structs, as well

// div.rs:L14:C014
// //! as several associated traits. Together, these provide the full suite of Dom-like events

// div.rs:L15:C015
// //! and Tailwind-like styling that you can use to build your own custom elements. Div is

// div.rs:L16:C016
// //! constructed by combining these two systems into an all-in-one element.

// div.rs:L56:C017
// /// The styling information for a given group.

// div.rs:L58:C018
// /// The identifier for this group.

// div.rs:L61:C019
// /// The specific style refinement that this group would apply

// div.rs:L62:C020
// /// to its children.

// div.rs:L66:C021
// /// An event for when a drag is moving over this element, with the given state type.

// div.rs:L68:C022
// /// The mouse move event that triggered this drag move event.

// div.rs:L71:C023
// /// The bounds of this element.

// div.rs:L78:C024
// /// Returns the drag state for this event.

// div.rs:L86:C025
// /// An item that is about to be dropped.

// div.rs:L93:C026
// /// Create an `Interactivity`, capturing the caller location in debug mode.

// div.rs:L103:C027
// /// Create an `Interactivity`, capturing the caller location in debug mode.

// div.rs:L109:C028
// /// Gets the source location of construction. Returns `None` when not in debug mode.

// div.rs:L122:C029
// /// Bind the given callback to the mouse down event for the given mouse button, during the bubble phase.

// div.rs:L123:C030
// /// The imperative API equivalent of [`InteractiveElement::on_mouse_down`].

// div.rs:L124:C031
// ///

// div.rs:L125:C032
// /// See [`Context::listener`](crate::Context::listener) to get access to the view state from this callback.

// div.rs:L142:C033
// /// Bind the given callback to the mouse down event for any button, during the capture phase.

// div.rs:L143:C034
// /// The imperative API equivalent of [`InteractiveElement::capture_any_mouse_down`].

// div.rs:L144:C035
// ///

// div.rs:L145:C036
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L158:C037
// /// Bind the given callback to the mouse down event for any button, during the bubble phase.

// div.rs:L159:C038
// /// The imperative API equivalent to [`InteractiveElement::on_any_mouse_down`].

// div.rs:L160:C039
// ///

// div.rs:L161:C040
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L174:C041
// /// Bind the given callback to the mouse pressure event, during the bubble phase

// div.rs:L175:C042
// /// the imperative API equivalent to [`InteractiveElement::on_mouse_pressure`].

// div.rs:L176:C043
// ///

// div.rs:L177:C044
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L190:C045
// /// Bind the given callback to the mouse pressure event, during the capture phase

// div.rs:L191:C046
// /// the imperative API equivalent to [`InteractiveElement::on_mouse_pressure`].

// div.rs:L192:C047
// ///

// div.rs:L193:C048
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L206:C049
// /// Bind the given callback to the mouse up event for the given button, during the bubble phase.

// div.rs:L207:C050
// /// The imperative API equivalent to [`InteractiveElement::on_mouse_up`].

// div.rs:L208:C051
// ///

// div.rs:L209:C052
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L226:C053
// /// Bind the given callback to the mouse up event for any button, during the capture phase.

// div.rs:L227:C054
// /// The imperative API equivalent to [`InteractiveElement::capture_any_mouse_up`].

// div.rs:L228:C055
// ///

// div.rs:L229:C056
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L242:C057
// /// Bind the given callback to the mouse up event for any button, during the bubble phase.

// div.rs:L243:C058
// /// The imperative API equivalent to [`Interactivity::on_any_mouse_up`].

// div.rs:L244:C059
// ///

// div.rs:L245:C060
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L258:C061
// /// Bind the given callback to the mouse down event, on any button, during the capture phase,

// div.rs:L259:C062
// /// when the mouse is outside of the bounds of this element.

// div.rs:L260:C063
// /// The imperative API equivalent to [`InteractiveElement::on_mouse_down_out`].

// div.rs:L261:C064
// ///

// div.rs:L262:C065
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L278:C066
// /// Bind the given callback to the mouse up event, for the given button, during the capture phase,

// div.rs:L279:C067
// /// when the mouse is outside of the bounds of this element.

// div.rs:L280:C068
// /// The imperative API equivalent to [`InteractiveElement::on_mouse_up_out`].

// div.rs:L281:C069
// ///

// div.rs:L282:C070
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L299:C071
// /// Bind the given callback to the mouse move event, during the bubble phase.

// div.rs:L300:C072
// /// The imperative API equivalent to [`InteractiveElement::on_mouse_move`].

// div.rs:L301:C073
// ///

// div.rs:L302:C074
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L315:C075
// /// Bind the given callback to the mouse exit event, during the bubble phase.

// div.rs:L316:C076
// /// The imperative API equivalent to [`InteractiveElement::on_mouse_exit`].

// div.rs:L317:C077
// ///

// div.rs:L318:C078
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L331:C079
// /// Bind the given callback to [`FileDropEvent::Exited`] when a platform file drag

// div.rs:L332:C080
// /// leaves this element's window while the element is hovered.

// div.rs:L333:C081
// ///

// div.rs:L334:C082
// /// This is a window-local exit event, not notification that the platform drag session ended.

// div.rs:L335:C083
// /// The imperative API equivalent to [`InteractiveElement::on_file_drop_exit`].

// div.rs:L336:C084
// ///

// div.rs:L337:C085
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L353:C086
// /// Bind the given callback to the mouse drag event of the given type. Note that this

// div.rs:L354:C087
// /// will be called for all move events, inside or outside of this element, as long as the

// div.rs:L355:C088
// /// drag was started with this element under the mouse. Useful for implementing draggable

// div.rs:L356:C089
// /// UIs that don't conform to a drag and drop style interaction, like resizing.

// div.rs:L357:C090
// /// The imperative API equivalent to [`InteractiveElement::on_drag_move`].

// div.rs:L358:C091
// ///

// div.rs:L359:C092
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L386:C093
// /// Bind the given callback to scroll events during the bubble phase.

// div.rs:L387:C094
// /// The imperative API equivalent to [`InteractiveElement::on_scroll`].

// div.rs:L388:C095
// ///

// div.rs:L389:C096
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L399:C097
// /// The former name of [`Interactivity::on_scroll`].

// div.rs:L408:C098
// /// Bind the given callback to pinch gesture events during the bubble phase.

// div.rs:L409:C099
// ///

// div.rs:L410:C100
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L420:C101
// /// Bind the given callback to back-navigation gestures that start over this element.

// div.rs:L421:C102
// /// The imperative API equivalent to [`InteractiveElement::on_back_gesture`].

// div.rs:L422:C103
// ///

// div.rs:L423:C104
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L438:C105
// /// Bind the given callback to pinch gesture events during the capture phase.

// div.rs:L439:C106
// ///

// div.rs:L440:C107
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L455:C108
// /// Bind the given callback to an action dispatch during the capture phase.

// div.rs:L456:C109
// /// The imperative API equivalent to [`InteractiveElement::capture_action`].

// div.rs:L457:C110
// ///

// div.rs:L458:C111
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L476:C112
// /// Bind the given callback to an action dispatch during the bubble phase.

// div.rs:L477:C113
// /// The imperative API equivalent to [`InteractiveElement::on_action`].

// div.rs:L478:C114
// ///

// div.rs:L479:C115
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L494:C116
// /// Bind the given callback to an action dispatch, based on a dynamic action parameter

// div.rs:L495:C117
// /// instead of a type parameter. Useful for component libraries that want to expose

// div.rs:L496:C118
// /// action bindings to their users.

// div.rs:L497:C119
// /// The imperative API equivalent to [`InteractiveElement::on_boxed_action`].

// div.rs:L498:C120
// ///

// div.rs:L499:C121
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L516:C122
// /// Bind the given callback to key down events during the bubble phase.

// div.rs:L517:C123
// /// The imperative API equivalent to [`InteractiveElement::on_key_down`].

// div.rs:L518:C124
// ///

// div.rs:L519:C125
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L532:C126
// /// Bind the given callback to key down events during the capture phase.

// div.rs:L533:C127
// /// The imperative API equivalent to [`InteractiveElement::capture_key_down`].

// div.rs:L534:C128
// ///

// div.rs:L535:C129
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L548:C130
// /// Bind the given callback to key up events during the bubble phase.

// div.rs:L549:C131
// /// The imperative API equivalent to [`InteractiveElement::on_key_up`].

// div.rs:L550:C132
// ///

// div.rs:L551:C133
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L561:C134
// /// Bind the given callback to key up events during the capture phase.

// div.rs:L562:C135
// /// The imperative API equivalent to [`InteractiveElement::on_key_up`].

// div.rs:L563:C136
// ///

// div.rs:L564:C137
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L577:C138
// /// Bind the given callback to modifiers changing events.

// div.rs:L578:C139
// /// The imperative API equivalent to [`InteractiveElement::on_modifiers_changed`].

// div.rs:L579:C140
// ///

// div.rs:L580:C141
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L588:C142
// /// Bind the given callback to drop events of the given type, whether or not the drag started on this element.

// div.rs:L589:C143
// /// The imperative API equivalent to [`InteractiveElement::on_drop`].

// div.rs:L590:C144
// ///

// div.rs:L591:C145
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L601:C146
// /// Use the given predicate to determine whether or not a drop event should be dispatched to this element.

// div.rs:L602:C147
// /// The imperative API equivalent to [`InteractiveElement::can_drop`].

// div.rs:L610:C148
// /// Bind the given callback to click events of this element.

// div.rs:L611:C149
// /// The imperative API equivalent to [`StatefulInteractiveElement::on_click`].

// div.rs:L612:C150
// ///

// div.rs:L613:C151
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L622:C152
// /// Bind the given callback to non-primary click events of this element.

// div.rs:L623:C153
// /// The imperative API equivalent to [`StatefulInteractiveElement::on_aux_click`].

// div.rs:L624:C154
// ///

// div.rs:L625:C155
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L633:C156
// /// On drag initiation, this callback will be used to create a new view to render the dragged value for a

// div.rs:L634:C157
// /// drag and drop operation. This API should also be used as the equivalent of 'on drag start' with

// div.rs:L635:C158
// /// the [`Self::on_drag_move`] API.

// div.rs:L636:C159
// /// The imperative API equivalent to [`StatefulInteractiveElement::on_drag`].

// div.rs:L637:C160
// ///

// div.rs:L638:C161
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L661:C162
// /// Registers a callback resolving a payload to offer the platform if a drag started by this

// div.rs:L662:C163
// /// element leaves the window. It is invoked at most once per drag gesture, when the pointer

// div.rs:L663:C164
// /// exits the viewport. Must be called after [`Self::on_drag`], with the same dragged value

// div.rs:L664:C165
// /// type `T`.

// div.rs:L689:C166
// /// Bind the given callback on the hover start and end events of this element. Note that the boolean

// div.rs:L690:C167
// /// passed to the callback is true when the hover starts and false when it ends.

// div.rs:L691:C168
// /// Transitions caused by layout changes under a stationary mouse also invoke the callback.

// div.rs:L692:C169
// ///

// div.rs:L693:C170
// /// By default, keyboard input suppresses hover until the next mouse move, mouse down, or touch. Set

// div.rs:L694:C171
// /// [`HoverListenerMode::InputModalityIndependent`] with [`Self::hover_listener_mode`] to

// div.rs:L695:C172
// /// continue hit-testing hover after keyboard input.

// div.rs:L696:C173
// /// The imperative API equivalent to [`StatefulInteractiveElement::on_hover`].

// div.rs:L697:C174
// ///

// div.rs:L698:C175
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L710:C176
// /// Sets how [`Self::on_hover`] responds to key presses while the mouse is stationary.

// div.rs:L711:C177
// /// This affects only the hover listener, not hover styles or tooltips. The imperative API

// div.rs:L712:C178
// /// equivalent to [`StatefulInteractiveElement::hover_listener_mode`].

// div.rs:L720:C179
// /// Constructs a tooltip when the element is hovered or long-pressed.

// div.rs:L721:C180
// /// The imperative API equivalent to [`StatefulInteractiveElement::tooltip`].

// div.rs:L736:C181
// /// Constructs a tooltip when the element is hovered or long-pressed.

// div.rs:L737:C182
// /// The tooltip itself is also hoverable and won't disappear when the user moves the mouse into

// div.rs:L738:C183
// /// the tooltip. The imperative API equivalent to [`StatefulInteractiveElement::hoverable_tooltip`].

// div.rs:L755:C184
// /// Sets the delay before this element's tooltip is shown on hover.

// div.rs:L756:C185
// ///

// div.rs:L757:C186
// /// Touch long presses show the tooltip immediately once the gesture is recognized.

// div.rs:L758:C187
// /// The imperative API equivalent to [`StatefulInteractiveElement::tooltip_show_delay`].

// div.rs:L763:C188
// /// Block the mouse from all interactions with elements behind this element's hitbox. Typically

// div.rs:L764:C189
// /// `block_mouse_except_scroll` should be preferred.

// div.rs:L765:C190
// ///

// div.rs:L766:C191
// /// The imperative API equivalent to [`InteractiveElement::occlude`]

// div.rs:L771:C192
// /// Set the bounds of this element as a window control area for the platform window.

// div.rs:L772:C193
// /// The imperative API equivalent to [`InteractiveElement::window_control_area`]

// div.rs:L777:C194
// /// Block non-scroll mouse interactions with elements behind this element's hitbox.

// div.rs:L778:C195
// /// The imperative API equivalent to [`InteractiveElement::block_mouse_except_scroll`].

// div.rs:L779:C196
// ///

// div.rs:L780:C197
// /// See [`Hitbox::is_hovered`] for details.

// div.rs:L790:C198
// /// A trait for elements that want to use the standard GPUI event handlers that don't

// div.rs:L791:C199
// /// require any state.

// div.rs:L793:C200
// /// Retrieve the interactivity state associated with this element

// div.rs:L796:C201
// /// Assign this element to a group of elements that can be styled together

// div.rs:L802:C202
// /// Assign this element an ID, so that it can be used with interactivity

// div.rs:L809:C203
// /// Track the focus state of the given focus handle on this element.

// div.rs:L810:C204
// /// If the focus handle is focused by the application, this element will

// div.rs:L811:C205
// /// apply its focused styles.

// div.rs:L818:C206
// /// Set whether this element is a tab stop.

// div.rs:L819:C207
// ///

// div.rs:L820:C208
// /// When false, the element remains in tab-index order but cannot be reached via keyboard navigation.

// div.rs:L821:C209
// /// Useful for container elements: focus the container, then call `window.focus_next(cx)` to focus

// div.rs:L822:C210
// /// the first tab stop inside it while having the container element itself be unreachable via the keyboard.

// div.rs:L823:C211
// /// Should only be used with `tab_index`.

// div.rs:L829:C212
// /// Set index of the tab stop order, and set this node as a tab stop.

// div.rs:L830:C213
// /// This will default the element to being a tab stop. See [`Self::tab_stop`] for more information.

// div.rs:L831:C214
// /// This should only be used in conjunction with `tab_group`

// div.rs:L832:C215
// /// in order to not interfere with the tab index of other elements.

// div.rs:L840:C216
// /// Designate this div as a "tab group". Tab groups have their own location in the tab-index order,

// div.rs:L841:C217
// /// but for children of the tab group, the tab index is reset to 0. This can be useful for swapping

// div.rs:L842:C218
// /// the order of tab stops within the group, without having to renumber all the tab stops in the whole

// div.rs:L843:C219
// /// application.

// div.rs:L852:C220
// /// Set the keymap context for this element. This will be used to determine

// div.rs:L853:C221
// /// which action to dispatch from the keymap.

// div.rs:L865:C222
// /// Apply the given style to this element when the mouse hovers over it

// div.rs:L875:C223
// /// Apply the given style to this element when the mouse hovers over a group member

// div.rs:L888:C224
// /// Bind the given callback to the mouse down event for the given mouse button.

// div.rs:L889:C225
// /// The fluent API equivalent to [`Interactivity::on_mouse_down`].

// div.rs:L890:C226
// ///

// div.rs:L891:C227
// /// See [`Context::listener`](crate::Context::listener) to get access to the view state from this callback.

// div.rs:L902:C228
// /// Set a key that can be used to look up this element's bounds

// div.rs:L903:C229
// /// in the [`crate::VisualTestContext::debug_bounds`] map.

// div.rs:L904:C230
// ///

// div.rs:L905:C231
// /// Selectors are only recorded in debug builds with the `test-support`

// div.rs:L906:C232
// /// feature. Elsewhere this is a no-op, so `test-support` can stay enabled

// div.rs:L907:C233
// /// in release builds without the per-frame cost.

// div.rs:L914:C234
// /// Set a key that can be used to look up this element's bounds

// div.rs:L915:C235
// /// in the [`crate::VisualTestContext::debug_bounds`] map.

// div.rs:L916:C236
// ///

// div.rs:L917:C237
// /// Selectors are only recorded in debug builds with the `test-support`

// div.rs:L918:C238
// /// feature. Elsewhere this is a no-op, so `test-support` can stay enabled

// div.rs:L919:C239
// /// in release builds without the per-frame cost.

// div.rs:L926:C240
// /// Bind the given callback to the mouse down event for any button, during the capture phase.

// div.rs:L927:C241
// /// The fluent API equivalent to [`Interactivity::capture_any_mouse_down`].

// div.rs:L928:C242
// ///

// div.rs:L929:C243
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L938:C244
// /// Bind the given callback to the mouse down event for any button, during the capture phase.

// div.rs:L939:C245
// /// The fluent API equivalent to [`Interactivity::on_any_mouse_down`].

// div.rs:L940:C246
// ///

// div.rs:L941:C247
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L950:C248
// /// Bind the given callback to the mouse up event for the given button, during the bubble phase.

// div.rs:L951:C249
// /// The fluent API equivalent to [`Interactivity::on_mouse_up`].

// div.rs:L952:C250
// ///

// div.rs:L953:C251
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L963:C252
// /// Bind the given callback to the mouse up event for any button, during the capture phase.

// div.rs:L964:C253
// /// The fluent API equivalent to [`Interactivity::capture_any_mouse_up`].

// div.rs:L965:C254
// ///

// div.rs:L966:C255
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L975:C256
// /// Bind the given callback to the mouse pressure event, during the bubble phase

// div.rs:L976:C257
// /// the fluent API equivalent to [`Interactivity::on_mouse_pressure`]

// div.rs:L977:C258
// ///

// div.rs:L978:C259
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L987:C260
// /// Bind the given callback to the mouse pressure event, during the capture phase

// div.rs:L988:C261
// /// the fluent API equivalent to [`Interactivity::on_mouse_pressure`]

// div.rs:L989:C262
// ///

// div.rs:L990:C263
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L999:C264
// /// Bind the given callback to the mouse down event, on any button, during the capture phase,

// div.rs:L1000:C265
// /// when the mouse is outside of the bounds of this element.

// div.rs:L1001:C266
// /// The fluent API equivalent to [`Interactivity::on_mouse_down_out`].

// div.rs:L1002:C267
// ///

// div.rs:L1003:C268
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L1012:C269
// /// Bind the given callback to the mouse up event, for the given button, during the capture phase,

// div.rs:L1013:C270
// /// when the mouse is outside of the bounds of this element.

// div.rs:L1014:C271
// /// The fluent API equivalent to [`Interactivity::on_mouse_up_out`].

// div.rs:L1015:C272
// ///

// div.rs:L1016:C273
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L1026:C274
// /// Bind the given callback to the mouse move event, during the bubble phase.

// div.rs:L1027:C275
// /// The fluent API equivalent to [`Interactivity::on_mouse_move`].

// div.rs:L1028:C276
// ///

// div.rs:L1029:C277
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L1038:C278
// /// Bind the given callback to the mouse exit event, during the bubble phase.

// div.rs:L1039:C279
// /// The fluent API equivalent to [`Interactivity::on_mouse_exit`].

// div.rs:L1040:C280
// ///

// div.rs:L1041:C281
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L1050:C282
// /// Bind the given callback to [`FileDropEvent::Exited`] when a platform file drag

// div.rs:L1051:C283
// /// leaves this element's window while the element is hovered.

// div.rs:L1052:C284
// ///

// div.rs:L1053:C285
// /// This is a window-local exit event, not notification that the platform drag session ended.

// div.rs:L1054:C286
// /// The fluent API equivalent to [`Interactivity::on_file_drop_exit`].

// div.rs:L1055:C287
// ///

// div.rs:L1056:C288
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L1065:C289
// /// Bind the given callback to the mouse drag event of the given type. Note that this

// div.rs:L1066:C290
// /// will be called for all move events, inside or outside of this element, as long as the

// div.rs:L1067:C291
// /// drag was started with this element under the mouse. Useful for implementing draggable

// div.rs:L1068:C292
// /// UIs that don't conform to a drag and drop style interaction, like resizing.

// div.rs:L1069:C293
// /// The fluent API equivalent to [`Interactivity::on_drag_move`].

// div.rs:L1070:C294
// ///

// div.rs:L1071:C295
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L1080:C296
// /// Bind the given callback to scroll events during the bubble phase.

// div.rs:L1081:C297
// /// The fluent API equivalent to [`Interactivity::on_scroll`].

// div.rs:L1082:C298
// ///

// div.rs:L1083:C299
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L1092:C300
// /// The former name of [`InteractiveElement::on_scroll`].

// div.rs:L1101:C301
// /// Bind the given callback to pinch gesture events during the bubble phase.

// div.rs:L1102:C302
// /// The fluent API equivalent to [`Interactivity::on_pinch`].

// div.rs:L1103:C303
// ///

// div.rs:L1104:C304
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L1110:C305
// /// Bind the given callback to back-navigation gestures that start over this

// div.rs:L1111:C306
// /// element, such as the iOS swipe from the leading screen edge. The innermost

// div.rs:L1112:C307
// /// element with a back listener claims the gesture and receives every phase.

// div.rs:L1113:C308
// /// The fluent API equivalent to [`Interactivity::on_back_gesture`].

// div.rs:L1114:C309
// ///

// div.rs:L1115:C310
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L1124:C311
// /// Bind the given callback to pinch gesture events during the capture phase.

// div.rs:L1125:C312
// /// The fluent API equivalent to [`Interactivity::capture_pinch`].

// div.rs:L1126:C313
// ///

// div.rs:L1127:C314
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L1135:C315
// /// Capture the given action, before normal action dispatch can fire.

// div.rs:L1136:C316
// /// The fluent API equivalent to [`Interactivity::capture_action`].

// div.rs:L1137:C317
// ///

// div.rs:L1138:C318
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L1147:C319
// /// Bind the given callback to an action dispatch during the bubble phase.

// div.rs:L1148:C320
// /// The fluent API equivalent to [`Interactivity::on_action`].

// div.rs:L1149:C321
// ///

// div.rs:L1150:C322
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L1161:C323
// /// Bind the given callback to an action dispatch, based on a dynamic action parameter

// div.rs:L1162:C324
// /// instead of a type parameter. Useful for component libraries that want to expose

// div.rs:L1163:C325
// /// action bindings to their users.

// div.rs:L1164:C326
// /// The fluent API equivalent to [`Interactivity::on_boxed_action`].

// div.rs:L1165:C327
// ///

// div.rs:L1166:C328
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L1176:C329
// /// Bind the given callback to key down events during the bubble phase.

// div.rs:L1177:C330
// /// The fluent API equivalent to [`Interactivity::on_key_down`].

// div.rs:L1178:C331
// ///

// div.rs:L1179:C332
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L1188:C333
// /// Bind the given callback to key down events during the capture phase.

// div.rs:L1189:C334
// /// The fluent API equivalent to [`Interactivity::capture_key_down`].

// div.rs:L1190:C335
// ///

// div.rs:L1191:C336
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L1200:C337
// /// Bind the given callback to key up events during the bubble phase.

// div.rs:L1201:C338
// /// The fluent API equivalent to [`Interactivity::on_key_up`].

// div.rs:L1202:C339
// ///

// div.rs:L1203:C340
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L1212:C341
// /// Bind the given callback to key up events during the capture phase.

// div.rs:L1213:C342
// /// The fluent API equivalent to [`Interactivity::capture_key_up`].

// div.rs:L1214:C343
// ///

// div.rs:L1215:C344
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L1224:C345
// /// Bind the given callback to modifiers changing events.

// div.rs:L1225:C346
// /// The fluent API equivalent to [`Interactivity::on_modifiers_changed`].

// div.rs:L1226:C347
// ///

// div.rs:L1227:C348
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L1237:C349
// /// Apply the given style when the given data type is dragged over this element

// div.rs:L1256:C350
// /// Apply the given style when the given data type is dragged over this element's group

// div.rs:L1272:C351
// /// Bind the given callback to drop events of the given type, whether or not the drag started on this element.

// div.rs:L1273:C352
// /// The fluent API equivalent to [`Interactivity::on_drop`].

// div.rs:L1274:C353
// ///

// div.rs:L1275:C354
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L1284:C355
// /// Use the given predicate to determine whether or not a drop event should be dispatched to this element.

// div.rs:L1285:C356
// /// The fluent API equivalent to [`Interactivity::can_drop`].

// div.rs:L1294:C357
// /// Block the mouse from all interactions with elements behind this element's hitbox. Typically

// div.rs:L1295:C358
// /// `block_mouse_except_scroll` should be preferred.

// div.rs:L1296:C359
// /// The fluent API equivalent to [`Interactivity::occlude_mouse`].

// div.rs:L1302:C360
// /// Set the bounds of this element as a window control area for the platform window.

// div.rs:L1303:C361
// /// The fluent API equivalent to [`Interactivity::window_control_area`].

// div.rs:L1309:C362
// /// Block non-scroll mouse interactions with elements behind this element's hitbox.

// div.rs:L1310:C363
// /// The fluent API equivalent to [`Interactivity::block_mouse_except_scroll`].

// div.rs:L1311:C364
// ///

// div.rs:L1312:C365
// /// See [`Hitbox::is_hovered`] for details.

// div.rs:L1318:C366
// /// Set the given styles to be applied when this element, specifically, is focused.

// div.rs:L1319:C367
// /// Requires that the element is focusable. Elements can be made focusable using [`InteractiveElement::track_focus`].

// div.rs:L1328:C368
// /// Set the given styles to be applied when this element is inside another element that is focused.

// div.rs:L1329:C369
// /// Requires that the element is focusable. Elements can be made focusable using [`InteractiveElement::track_focus`].

// div.rs:L1338:C370
// /// Set the given styles to be applied when this element is focused via keyboard navigation.

// div.rs:L1339:C371
// /// This is similar to CSS's `:focus-visible` pseudo-class - it only applies when the element

// div.rs:L1340:C372
// /// is focused AND the user is navigating via keyboard (not mouse clicks).

// div.rs:L1341:C373
// /// Requires that the element is focusable. Elements can be made focusable using [`InteractiveElement::track_focus`].

// div.rs:L1351:C374
// /// A trait for elements that want to use the standard GPUI interactivity features

// div.rs:L1352:C375
// /// that require state.

// div.rs:L1354:C376
// /// Set the accessible role for this element.

// div.rs:L1355:C377
// ///

// div.rs:L1356:C378
// /// See the [accessibility guide](crate::_accessibility) for an overview.

// div.rs:L1366:C379
// /// Set the author-provided identifier exposed to accessibility clients.

// div.rs:L1367:C380
// ///

// div.rs:L1368:C381
// /// Unlike the GPUI element ID, this value is visible outside the process.

// div.rs:L1369:C382
// /// Keep it stable and unique within its accessibility tree.

// div.rs:L1370:C383
// /// AccessKit maps it to platform identifiers where supported, including

// div.rs:L1371:C384
// /// UIA `AutomationId` on Windows, `AXIdentifier` on macOS, and AT-SPI

// div.rs:L1372:C385
// /// `AccessibleId` on Linux stacks whose deployed adapter exposes it.

// div.rs:L1378:C386
// /// Set the accessible label for this element.

// div.rs:L1384:C387
// /// Set the accessible description for this element. Unlike the label (which

// div.rs:L1385:C388
// /// names the element), the description provides supplementary information

// div.rs:L1386:C389
// /// that assistive technology announces after the name, role, and value -

// div.rs:L1387:C390
// /// for example a settings subtitle or a hint.

// div.rs:L1393:C391
// /// Set the keyboard shortcut(s) that activate this element, announced by

// div.rs:L1394:C392
// /// assistive technology (maps to AccessKit's `keyboard_shortcut`).

// div.rs:L1395:C393
// ///

// div.rs:L1396:C394
// /// Note that this does not create a keymap. It simply instructs assistive

// div.rs:L1397:C395
// /// technology what the keymap is.

// div.rs:L1403:C396
// /// Report this element as the focused node in the accessibility tree,

// div.rs:L1404:C397
// /// overriding the element that holds real keyboard focus — but only while

// div.rs:L1405:C398
// /// one of its ancestors actually holds focus.

// div.rs:L1406:C399
// ///

// div.rs:L1407:C400
// /// This implements the `aria-activedescendant` pattern for composite

// div.rs:L1408:C401
// /// widgets that keep keyboard focus on a container (e.g. a menu or

// div.rs:L1409:C402
// /// listbox) while a child is "selected": set this on the selected child so

// div.rs:L1410:C403
// /// assistive technology announces and highlights it as focused.

// div.rs:L1411:C404
// ///

// div.rs:L1412:C405
// /// The element must also have a [`role`][Self::role] (and an id) so it

// div.rs:L1413:C406
// /// produces an accessibility node. Unlike the web's container-side

// div.rs:L1414:C407
// /// `aria-activedescendant`, this is set on the descendant; GPUI honors it

// div.rs:L1415:C408
// /// only when a focused ancestor is present in the tree, so it is safe to

// div.rs:L1416:C409
// /// set unconditionally on the selected child — if the container isn't

// div.rs:L1417:C410
// /// focused, the claim is ignored.

// div.rs:L1423:C411
// /// Contribute synthetic accessibility nodes — nodes that don't correspond

// div.rs:L1424:C412
// /// to any element — as children of this element's a11y node. For example,

// div.rs:L1425:C413
// /// text runs describing an editor's text content.

// div.rs:L1426:C414
// ///

// div.rs:L1427:C415
// /// The closure is called after this element is prepainted, and only if it

// div.rs:L1428:C416
// /// contributed a node to the accessibility tree (i.e. it has an id and a

// div.rs:L1429:C417
// /// [`role`][StatefulInteractiveElement::role]).

// div.rs:L1430:C418
// ///

// div.rs:L1431:C419
// /// See [`Element::a11y_synthetic_children`] for details.

// div.rs:L1440:C420
// /// Set the selected state for this element.

// div.rs:L1446:C421
// /// Set the expanded state for this element.

// div.rs:L1452:C422
// /// Set the toggled state for this element.

// div.rs:L1458:C423
// /// Set the numeric value for this element.

// div.rs:L1464:C424
// /// Set the step by which assistive technology should expect the numeric

// div.rs:L1465:C425
// /// value of this element to change (e.g. when incrementing a spin button).

// div.rs:L1471:C426
// /// Set the string value of this element, e.g. the text content of a simple

// div.rs:L1472:C427
// /// text input.

// div.rs:L1478:C428
// /// Set the placeholder text reported to assistive technology for this

// div.rs:L1479:C429
// /// element, shown when a text input is empty.

// div.rs:L1485:C430
// /// Set the minimum numeric value for this element.

// div.rs:L1491:C431
// /// Set the maximum numeric value for this element.

// div.rs:L1497:C432
// /// Set the orientation of this element.

// div.rs:L1503:C433
// /// Set the heading level of this element.

// div.rs:L1509:C434
// /// Set the position in set of this element.

// div.rs:L1515:C435
// /// Set the size of set for this element.

// div.rs:L1521:C436
// /// Set the row index for this element.

// div.rs:L1527:C437
// /// Set the column index for this element.

// div.rs:L1533:C438
// /// Set the row count for this element.

// div.rs:L1539:C439
// /// Set the column count for this element.

// div.rs:L1545:C440
// /// Register a handler for an accessibility action on this element.

// div.rs:L1546:C441
// /// The handler is called when a screen reader requests the given action.

// div.rs:L1547:C442
// ///

// div.rs:L1548:C443
// /// See the [accessibility guide](crate::_accessibility) for an overview.

// div.rs:L1562:C444
// /// Set this element to focusable.

// div.rs:L1568:C445
// /// Set the overflow x and y to scroll.

// div.rs:L1575:C446
// /// Set the overflow x to scroll.

// div.rs:L1581:C447
// /// Set the overflow y to scroll.

// div.rs:L1587:C448
// /// Restrict scrolling of this element to the axis of the input gesture.

// div.rs:L1588:C449
// ///

// div.rs:L1589:C450
// /// See [`Style::restrict_scroll_to_axis`](crate::Style::restrict_scroll_to_axis) for details.

// div.rs:L1595:C451
// /// Track the scroll state of this element with the given handle.

// div.rs:L1601:C452
// /// Track the scroll state of this element with the given handle.

// div.rs:L1607:C453
// /// Set the given styles to be applied when this element is active.

// div.rs:L1616:C454
// /// Set the given styles to be applied when this element's group is active.

// div.rs:L1632:C455
// /// Bind the given callback to click events of this element.

// div.rs:L1633:C456
// /// The fluent API equivalent to [`Interactivity::on_click`].

// div.rs:L1634:C457
// ///

// div.rs:L1635:C458
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L1645:C459
// /// Bind the given callback to non-primary click events of this element.

// div.rs:L1646:C460
// /// The fluent API equivalent to [`Interactivity::on_aux_click`].

// div.rs:L1647:C461
// ///

// div.rs:L1648:C462
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L1660:C463
// /// On drag initiation, this callback will be used to create a new view to render the dragged value for a

// div.rs:L1661:C464
// /// drag and drop operation. This API should also be used as the equivalent of 'on drag start' with

// div.rs:L1662:C465
// /// the [`InteractiveElement::on_drag_move`] API.

// div.rs:L1663:C466
// /// The callback also has access to the offset of triggering click from the origin of parent element.

// div.rs:L1664:C467
// /// The fluent API equivalent to [`Interactivity::on_drag`].

// div.rs:L1665:C468
// ///

// div.rs:L1666:C469
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L1681:C470
// /// Registers a callback resolving a payload to offer the platform if a drag started by this

// div.rs:L1682:C471
// /// element leaves the window. It is invoked at most once per drag gesture, when the pointer

// div.rs:L1683:C472
// /// exits the viewport. Must be called after [`Self::on_drag`], with the same dragged value

// div.rs:L1684:C473
// /// type `T`.

// div.rs:L1685:C474
// /// The fluent API equivalent to [`Interactivity::external_drag_payload`].

// div.rs:L1698:C475
// /// Bind the given callback on the hover start and end events of this element. Note that the boolean

// div.rs:L1699:C476
// /// passed to the callback is true when the hover starts and false when it ends.

// div.rs:L1700:C477
// /// Transitions caused by layout changes under a stationary mouse also invoke the callback.

// div.rs:L1701:C478
// ///

// div.rs:L1702:C479
// /// By default, keyboard input suppresses hover until the next mouse move, mouse down, or touch. Set

// div.rs:L1703:C480
// /// [`HoverListenerMode::InputModalityIndependent`] with [`Self::hover_listener_mode`] to

// div.rs:L1704:C481
// /// continue hit-testing hover after keyboard input.

// div.rs:L1705:C482
// /// The fluent API equivalent to [`Interactivity::on_hover`].

// div.rs:L1706:C483
// ///

// div.rs:L1707:C484
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// div.rs:L1716:C485
// /// Sets how [`Self::on_hover`] responds to key presses while the mouse is stationary.

// div.rs:L1717:C486
// /// This affects only the hover listener, not hover styles or tooltips. The fluent API

// div.rs:L1718:C487
// /// equivalent to [`Interactivity::hover_listener_mode`].

// div.rs:L1727:C488
// /// Constructs a tooltip when the element is hovered or long-pressed.

// div.rs:L1728:C489
// /// The fluent API equivalent to [`Interactivity::tooltip`].

// div.rs:L1737:C490
// /// Constructs a tooltip when the element is hovered or long-pressed.

// div.rs:L1738:C491
// /// The tooltip itself is also hoverable and won't disappear when the user moves the mouse into

// div.rs:L1739:C492
// /// the tooltip. The fluent API equivalent to [`Interactivity::hoverable_tooltip`].

// div.rs:L1751:C493
// /// Sets the delay before this element's tooltip is shown on hover.

// div.rs:L1752:C494
// ///

// div.rs:L1753:C495
// /// Touch long presses show the tooltip immediately once the gesture is recognized.

// div.rs:L1754:C496
// /// The fluent API equivalent to [`Interactivity::tooltip_show_delay`].

// div.rs:L1789:C497
// /// Controls how [`StatefulInteractiveElement::on_hover`] responds to key presses while the mouse

// div.rs:L1790:C498
// /// is stationary.

// div.rs:L1793:C499
// /// Use input-modality-aware hit testing. Keyboard input suppresses hover until the mouse moves

// div.rs:L1794:C500
// /// again, unless pointer capture or an active mouse-down interaction keeps the listener hovered.

// div.rs:L1797:C501
// /// Use hit testing even when the last input was from the keyboard. This changes only

// div.rs:L1798:C502
// /// keyboard-modality filtering; all other [`StatefulInteractiveElement::on_hover`] behavior

// div.rs:L1799:C503
// /// remains unchanged.

// div.rs:L1842:C504
// /// Construct a new [`Div`] element

// div.rs:L1860:C505
// /// Where a [`Div`]'s [`Interactivity`] lives. Divs built while a frame is drawn, which is

// div.rs:L1861:C506
// /// nearly all of them, use the element arena so they don't each cost a heap allocation;

// div.rs:L1862:C507
// /// the arena outlives every element built during the frame.

// div.rs:L1869:C508
// /// Builds the `Interactivity` in place, since moving one in would copy over a kilobyte.

// div.rs:L1904:C509
// /// A [`Div`] element, the all-in-one element for building complex UIs in GPUI

// div.rs:L1906:C510
// // Kept out of line because builder methods move the `Div` by value on every call,

// div.rs:L1907:C511
// // and `Interactivity` is over a kilobyte.

// div.rs:L1916:C512
// /// Add a listener to be called when the children of this `Div` are prepainted.

// div.rs:L1917:C513
// /// This allows you to store the [`Bounds`] of the children for later use.

// div.rs:L1926:C514
// /// Add an image cache at the location of this div in the element tree.

// div.rs:L1932:C515
// /// Specify a function that determines the order in which children are prepainted.

// div.rs:L1933:C516
// ///

// div.rs:L1934:C517
// /// The function is called at prepaint time and should return a vector of child indices

// div.rs:L1935:C518
// /// in the desired prepaint order. Each index should appear exactly once.

// div.rs:L1936:C519
// ///

// div.rs:L1937:C520
// /// This is useful when the prepaint of one child affects state that another child reads.

// div.rs:L1938:C521
// /// For example, in split editor views, the editor with an autoscroll request should

// div.rs:L1939:C522
// /// be prepainted first so its scroll position update is visible to the other editor.

// div.rs:L1949:C523
// /// A frame state for a `Div` element, which contains layout IDs for its children.

// div.rs:L1950:C524
// ///

// div.rs:L1951:C525
// /// This struct is used internally by the `Div` element to manage the layout state of its children

// div.rs:L1952:C526
// /// during the UI update cycle. It holds a small vector of `LayoutId` values, each corresponding to

// div.rs:L1953:C527
// /// a child element of the `Div`. These IDs are used to query the layout engine for the computed

// div.rs:L1954:C528
// /// bounds of the children after the layout phase is complete.

// div.rs:L1959:C529
// /// Interactivity state displayed an manipulated in the inspector.

// div.rs:L1962:C530
// /// The inspected element's base style. This is used for both inspecting and modifying the

// div.rs:L1963:C531
// /// state. In the future it will make sense to separate the read and write, possibly tracking

// div.rs:L1964:C532
// /// the modifications.

// div.rs:L1967:C533
// /// Inspects the bounds of the element.

// div.rs:L1969:C534
// /// Size of the children of the element, or `bounds.size` if it has no children.

// div.rs:L2008:C535
// // Nodes with `GenericContainer` should never be reported to accesskit.

// div.rs:L2009:C536
// // Equivalent to an HTML div with no role.

// div.rs:L2125:C537
// // skip children

// div.rs:L2181:C538
// // skip children

// div.rs:L2220:C539
// /// The interactivity struct. Powers all of the general-purpose

// div.rs:L2221:C540
// /// interactivity in the `Div` element.

// div.rs:L2224:C541
// /// The element ID of the element. In id is required to support a stateful subset of the interactivity such as on_click.

// div.rs:L2226:C542
// /// Whether the element was clicked. This will only be present after layout.

// div.rs:L2228:C543
// /// Whether the element was hovered. This will only be present after paint if an hitbox

// div.rs:L2229:C544
// /// was created for the interactive element.

// div.rs:L2241:C545
// /// The base style of the element, before any modifications are applied

// div.rs:L2242:C546
// /// by focus, active, etc.

// div.rs:L2299:C547
// /// Layout this element according to this interactivity state's configured styles

// div.rs:L2342:C548
// // Ensure we store a focus handle in our element state if we're focusable.

// div.rs:L2343:C549
// // If there's an explicit focus handle we're tracking, use that. Otherwise

// div.rs:L2344:C550
// // create a new handle and store it in the element state, which lives for as

// div.rs:L2345:C551
// // as frames contain an element with this id.

// div.rs:L2392:C552
// /// Commit the bounds of this element according to this interactivity state's configured styles.

// div.rs:L2428:C553
// // Focusable, but with no element id it can't have an

// div.rs:L2429:C554
// // accessibility node, so screen readers fall back to the

// div.rs:L2430:C555
// // whole window.

// div.rs:L2466:C556
// // If there is no longer a tooltip builder, remove the active tooltip.

// div.rs:L2546:C557
// // Scrolling to an item needs this frame's bounds and overflow.

// div.rs:L2547:C558
// // What the handle remembers is from the last frame, and is

// div.rs:L2548:C559
// // empty the first time the element is drawn.

// div.rs:L2560:C560
// // Taffy lays the box out with the padding snapped to the device pixel

// div.rs:L2561:C561
// // grid (`to_taffy`); recomputed unsnapped, e.g. py_1 at a fractional

// div.rs:L2562:C562
// // rem size, it exceeds `bounds` and leaves the box scrollable by the

// div.rs:L2563:C563
// // sub-pixel difference.

// div.rs:L2569:C564
// // The floating point values produced by Taffy and ours often vary

// div.rs:L2570:C565
// // slightly after ~5 decimal places. This can lead to cases where after

// div.rs:L2571:C566
// // subtracting these, the container becomes scrollable for less than

// div.rs:L2572:C567
// // 0.00000x pixels. As we generally don't benefit from a precision that

// div.rs:L2573:C568
// // high for the maximum scroll, we round the scroll max to 2 decimal

// div.rs:L2574:C569
// // places here.

// div.rs:L2579:C570
// // Clamp scroll offset in case scroll max is smaller now (e.g., if children

// div.rs:L2580:C571
// // were removed or the bounds became larger).

// div.rs:L2601:C572
// /// Paint this element according to this interactivity state's configured styles

// div.rs:L2602:C573
// /// and bind the element's mouse and keyboard events.

// div.rs:L2603:C574
// ///

// div.rs:L2604:C575
// /// content_size is the size of the content of the element, which may be larger than the

// div.rs:L2605:C576
// /// element's bounds if the element is scrollable.

// div.rs:L2606:C577
// ///

// div.rs:L2607:C578
// /// the final computed style will be passed to the provided function, along

// div.rs:L2608:C579
// /// with the current scroll offset

// div.rs:L2653:C580
// // Register the container's own focus handle *inside* its

// div.rs:L2654:C581
// // tab group, so that focusing the container and then

// div.rs:L2655:C582
// // calling `focus_next` descends into this group's first

// div.rs:L2656:C583
// // item. Inserting it before `with_tab_group` would give the

// div.rs:L2657:C584
// // container a shallower tab path than its children; with

// div.rs:L2658:C585
// // sibling groups every container would then sort ahead of

// div.rs:L2659:C586
// // every item, and `focus_next` from a container would jump

// div.rs:L2660:C587
// // to the first item in the whole window instead of its own.

// div.rs:L2873:C588
// // If this element can be focused, register a mouse down listener

// div.rs:L2874:C589
// // that will automatically transfer focus when hitting the element.

// div.rs:L2875:C590
// // This behavior can be suppressed by using `cx.prevent_default()`.

// div.rs:L2884:C591
// // If there is a parent that is also focusable, prevent it

// div.rs:L2885:C592
// // from transferring focus because we already did so.

// div.rs:L3126:C593
// // Record the focus generation at which an enter/space key

// div.rs:L3127:C594
// // down event happened on this element. The next key up

// div.rs:L3128:C595
// // event will be mapped to a click event if both of the

// div.rs:L3129:C596
// // following are true:

// div.rs:L3130:C597
// // - no other key events happen in between

// div.rs:L3131:C598
// // - the focus generation is the same (implying focus did not move)

// div.rs:L3132:C599
// //

// div.rs:L3133:C600
// // This design avoids an ABA problem that happens if you

// div.rs:L3134:C601
// // store the focus handle that registered the keypress.

// div.rs:L3149:C602
// // Press enter, space to trigger click, when the element is focused.

// div.rs:L3182:C603
// // Releasing any other key mid-press means

// div.rs:L3183:C604
// // this isn't a clean activation, so cancel

// div.rs:L3184:C605
// // the pending keydown.

// div.rs:L3196:C606
// // Clear the pending mouse down during the capture phase,

// div.rs:L3197:C607
// // so that it happens even if another event handler stops

// div.rs:L3198:C608
// // propagation.

// div.rs:L3205:C609
// // Clear the pending mouse down event (without firing click handlers)

// div.rs:L3206:C610
// // if the hitbox is not being hovered.

// div.rs:L3207:C611
// // This avoids dragging elements that changed their position

// div.rs:L3208:C612
// // immediately after being clicked.

// div.rs:L3209:C613
// // See https://github.com/zed-industries/zed/issues/24600 for more details

// div.rs:L3214:C614
// // Fire click handlers during the bubble phase.

// div.rs:L3287:C615
// // The pointer can leave the window without a final MouseMove, so also

// div.rs:L3288:C616
// // clear hover on MouseExited.

// div.rs:L3314:C617
// // Use bounds instead of testing hitbox since this is called during prepaint.

// div.rs:L3342:C618
// // We unconditionally bind both the mouse up and mouse down active state handlers

// div.rs:L3343:C619
// // Because we might not get a chance to render a frame before the mouse up event arrives.

// div.rs:L3498:C620
// /// Compute the visual style for this element, based on the current bounds and the element's state.

// div.rs:L3514:C621
// /// Called from internal methods that have already called with_element_state.

// div.rs:L3715:C622
// /// The per-frame state of an interactive element. Used for tracking stateful interactions like clicks

// div.rs:L3716:C623
// /// and scroll offsets.

// div.rs:L3724:C624
// /// Set to the window's [`focus_generation`](crate::Window::focus_generation)

// div.rs:L3725:C625
// /// when an Enter/Space keydown is received while this element is focused,

// div.rs:L3726:C626
// /// recording that we are waiting for the matching keyup to fire a keyboard

// div.rs:L3727:C627
// /// click. On keyup the click only fires if the stored generation still

// div.rs:L3728:C628
// /// matches the window's current one, i.e. focus never moved during the

// div.rs:L3729:C629
// /// press (mirroring the browser clearing a control's pressed state on

// div.rs:L3730:C630
// /// blur). `None` means no activation key is pending.

// div.rs:L3738:C631
// /// Whether or not the element or a group that contains it is clicked by the mouse.

// div.rs:L3741:C632
// /// True if this element's group has been clicked, false otherwise

// div.rs:L3744:C633
// /// True if this element has been clicked, false otherwise

// div.rs:L3754:C634
// /// Whether or not the element or a group that contains it is hovered.

// div.rs:L3757:C635
// /// True if this element's group is hovered, false otherwise

// div.rs:L3760:C636
// /// True if this element is hovered, false otherwise

// div.rs:L3765:C637
// /// Currently delaying before showing the tooltip.

// div.rs:L3767:C638
// /// Tooltip is visible, element was hovered or for hoverable tooltips, the tooltip was hovered.

// div.rs:L3772:C639
// /// Tooltip is visible and hoverable, but the mouse is no longer hovering. Currently delaying

// div.rs:L3773:C640
// /// before hiding it.

// div.rs:L3912:C641
// /// Handles displaying tooltips when an element is hovered.

// div.rs:L3913:C642
// ///

// div.rs:L3914:C643
// /// The mouse hovering logic also relies on being called from window prepaint in order to handle the

// div.rs:L3915:C644
// /// case where the element the tooltip is on is not rendered - in that case its mouse listeners are

// div.rs:L3916:C645
// /// also not registered. During window prepaint, the hitbox information is not available, so

// div.rs:L3917:C646
// /// `check_is_hovered_during_prepaint` is used which bases the check off of the absolute bounds of

// div.rs:L3918:C647
// /// the element.

// div.rs:L3919:C648
// ///

// div.rs:L3920:C649
// /// TODO: There's a minor bug due to the use of absolute bounds while checking during prepaint - it

// div.rs:L3921:C650
// /// does not know if the hitbox is occluded. In the case where a tooltip gets displayed and then

// div.rs:L3922:C651
// /// gets occluded after display, it will stick around until the mouse exits the hover bounds.

// div.rs:L3935:C652
// // Separates logic for what mutation should occur from applying it, to avoid overlapping

// div.rs:L3936:C653
// // RefCell borrows.

// div.rs:L3987:C654
// // Cancel waiting to show tooltip when it is no longer hovered.

// div.rs:L4067:C655
// /// Returns a callback which will be called by window prepaint to update tooltip visibility. The

// div.rs:L4068:C656
// /// purpose of doing this logic here instead of the mouse move handler is that the mouse move

// div.rs:L4069:C657
// /// handler won't get called when the element is not painted (e.g. via use of `visible_on_hover`).

// div.rs:L4078:C658
// // Separates logic for what mutation should occur from applying it, to avoid overlapping RefCell

// div.rs:L4079:C659
// // borrows.

// div.rs:L4137:C660
// // Cancel waiting to hide tooltip when it becomes hovered.

// div.rs:L4175:C661
// /// A wrapper around an element that can store state, produced after assigning an ElementId.

// div.rs:L4290:C662
// /// Represents an element that can be scrolled *to* in its parent element.

// div.rs:L4291:C663
// /// Contrary to [ScrollHandle::scroll_to_active_item], an anchored element does not have to be an immediate child of the parent.

// div.rs:L4299:C664
// /// Creates a [ScrollAnchor] associated with a given [ScrollHandle].

// div.rs:L4306:C665
// /// Request scroll to this item on the next frame.

// div.rs:L4343:C666
// /// A handle to the scrollable aspects of an element.

// div.rs:L4344:C667
// /// Used for accessing scroll state, like the current scroll offset,

// div.rs:L4345:C668
// /// and for mutating the scroll state, like scrolling to a specific child.

// div.rs:L4356:C669
// /// Construct a new scroll handle.

// div.rs:L4361:C670
// /// Get the current scroll offset.

// div.rs:L4366:C671
// /// Get the maximum scroll offset.

// div.rs:L4371:C672
// /// Get the top child that's scrolled into view.

// div.rs:L4390:C673
// /// Get the bottom child that's scrolled into view.

// div.rs:L4409:C674
// /// Return the bounds into which this child is painted

// div.rs:L4414:C675
// /// Get the bounds for a specific child.

// div.rs:L4419:C676
// /// Update [ScrollHandleState]'s active item for scrolling to in prepaint

// div.rs:L4428:C677
// /// Update [ScrollHandleState]'s active item for scrolling to in prepaint

// div.rs:L4429:C678
// /// This scrolls the minimal amount to ensure that the child is the first visible element

// div.rs:L4438:C679
// /// Scrolls the minimal amount to either ensure that the child is

// div.rs:L4439:C680
// /// fully visible or the top element of the view depends on the

// div.rs:L4440:C681
// /// scroll strategy

// div.rs:L4489:C682
// /// Scrolls to the bottom.

// div.rs:L4495:C683
// /// Set the offset explicitly. The offset is the distance from the top left of the

// div.rs:L4496:C684
// /// parent container to the top left of the first child.

// div.rs:L4497:C685
// /// As you scroll further down the offset becomes more negative.

// div.rs:L4503:C686
// /// Get the logical scroll top, based on a child index and a pixel offset.

// div.rs:L4518:C687
// /// Get the logical scroll bottom, based on a child index and a pixel offset.

// div.rs:L4533:C688
// /// Get the count of children for scrollable item.
