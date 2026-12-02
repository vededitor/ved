// SPDX-License-Identifier: Apache-2.0
// V translation of Zed GPUI div.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module gpuidiv

// Exact production-source comment ledger. Adapted comments also accompany V logic.

// DIV-C0001-L1
// //! Div is the central, reusable element that most GPUI trees will be built from.

// DIV-C0002-L2
// //! It functions as a container for other elements, and provides a number of

// DIV-C0003-L3
// //! useful features for laying out and styling its children as well as binding

// DIV-C0004-L4
// //! mouse events and action handlers. It is meant to be similar to the HTML `<div>`

// DIV-C0005-L5
// //! element, but for GPUI.

// DIV-C0006-L6
// //!

// DIV-C0007-L7
// //! # Build your own div

// DIV-C0008-L8
// //!

// DIV-C0009-L9
// //! GPUI does not directly provide APIs for stateful, multi step events like `click`

// DIV-C0010-L10
// //! and `drag`. We want GPUI users to be able to build their own abstractions for

// DIV-C0011-L11
// //! their own needs. However, as a UI framework, we're also obliged to provide some

// DIV-C0012-L12
// //! building blocks to make the process of building your own elements easier.

// DIV-C0013-L13
// //! For this we have the [`Interactivity`] and the [`StyleRefinement`] structs, as well

// DIV-C0014-L14
// //! as several associated traits. Together, these provide the full suite of Dom-like events

// DIV-C0015-L15
// //! and Tailwind-like styling that you can use to build your own custom elements. Div is

// DIV-C0016-L16
// //! constructed by combining these two systems into an all-in-one element.

// DIV-C0017-L56
// /// The styling information for a given group.

// DIV-C0018-L58
// /// The identifier for this group.

// DIV-C0019-L61
// /// The specific style refinement that this group would apply

// DIV-C0020-L62
// /// to its children.

// DIV-C0021-L66
// /// An event for when a drag is moving over this element, with the given state type.

// DIV-C0022-L68
// /// The mouse move event that triggered this drag move event.

// DIV-C0023-L71
// /// The bounds of this element.

// DIV-C0024-L78
// /// Returns the drag state for this event.

// DIV-C0025-L86
// /// An item that is about to be dropped.

// DIV-C0026-L93
// /// Create an `Interactivity`, capturing the caller location in debug mode.

// DIV-C0027-L103
// /// Create an `Interactivity`, capturing the caller location in debug mode.

// DIV-C0028-L109
// /// Gets the source location of construction. Returns `None` when not in debug mode.

// DIV-C0029-L122
// /// Bind the given callback to the mouse down event for the given mouse button, during the bubble phase.

// DIV-C0030-L123
// /// The imperative API equivalent of [`InteractiveElement::on_mouse_down`].

// DIV-C0031-L124
// ///

// DIV-C0032-L125
// /// See [`Context::listener`](crate::Context::listener) to get access to the view state from this callback.

// DIV-C0033-L142
// /// Bind the given callback to the mouse down event for any button, during the capture phase.

// DIV-C0034-L143
// /// The imperative API equivalent of [`InteractiveElement::capture_any_mouse_down`].

// DIV-C0035-L144
// ///

// DIV-C0036-L145
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0037-L158
// /// Bind the given callback to the mouse down event for any button, during the bubble phase.

// DIV-C0038-L159
// /// The imperative API equivalent to [`InteractiveElement::on_any_mouse_down`].

// DIV-C0039-L160
// ///

// DIV-C0040-L161
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0041-L174
// /// Bind the given callback to the mouse pressure event, during the bubble phase

// DIV-C0042-L175
// /// the imperative API equivalent to [`InteractiveElement::on_mouse_pressure`].

// DIV-C0043-L176
// ///

// DIV-C0044-L177
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0045-L190
// /// Bind the given callback to the mouse pressure event, during the capture phase

// DIV-C0046-L191
// /// the imperative API equivalent to [`InteractiveElement::on_mouse_pressure`].

// DIV-C0047-L192
// ///

// DIV-C0048-L193
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0049-L206
// /// Bind the given callback to the mouse up event for the given button, during the bubble phase.

// DIV-C0050-L207
// /// The imperative API equivalent to [`InteractiveElement::on_mouse_up`].

// DIV-C0051-L208
// ///

// DIV-C0052-L209
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0053-L226
// /// Bind the given callback to the mouse up event for any button, during the capture phase.

// DIV-C0054-L227
// /// The imperative API equivalent to [`InteractiveElement::capture_any_mouse_up`].

// DIV-C0055-L228
// ///

// DIV-C0056-L229
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0057-L242
// /// Bind the given callback to the mouse up event for any button, during the bubble phase.

// DIV-C0058-L243
// /// The imperative API equivalent to [`Interactivity::on_any_mouse_up`].

// DIV-C0059-L244
// ///

// DIV-C0060-L245
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0061-L258
// /// Bind the given callback to the mouse down event, on any button, during the capture phase,

// DIV-C0062-L259
// /// when the mouse is outside of the bounds of this element.

// DIV-C0063-L260
// /// The imperative API equivalent to [`InteractiveElement::on_mouse_down_out`].

// DIV-C0064-L261
// ///

// DIV-C0065-L262
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0066-L278
// /// Bind the given callback to the mouse up event, for the given button, during the capture phase,

// DIV-C0067-L279
// /// when the mouse is outside of the bounds of this element.

// DIV-C0068-L280
// /// The imperative API equivalent to [`InteractiveElement::on_mouse_up_out`].

// DIV-C0069-L281
// ///

// DIV-C0070-L282
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0071-L299
// /// Bind the given callback to the mouse move event, during the bubble phase.

// DIV-C0072-L300
// /// The imperative API equivalent to [`InteractiveElement::on_mouse_move`].

// DIV-C0073-L301
// ///

// DIV-C0074-L302
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0075-L315
// /// Bind the given callback to the mouse exit event, during the bubble phase.

// DIV-C0076-L316
// /// The imperative API equivalent to [`InteractiveElement::on_mouse_exit`].

// DIV-C0077-L317
// ///

// DIV-C0078-L318
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0079-L331
// /// Bind the given callback to [`FileDropEvent::Exited`] when a platform file drag

// DIV-C0080-L332
// /// leaves this element's window while the element is hovered.

// DIV-C0081-L333
// ///

// DIV-C0082-L334
// /// This is a window-local exit event, not notification that the platform drag session ended.

// DIV-C0083-L335
// /// The imperative API equivalent to [`InteractiveElement::on_file_drop_exit`].

// DIV-C0084-L336
// ///

// DIV-C0085-L337
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0086-L353
// /// Bind the given callback to the mouse drag event of the given type. Note that this

// DIV-C0087-L354
// /// will be called for all move events, inside or outside of this element, as long as the

// DIV-C0088-L355
// /// drag was started with this element under the mouse. Useful for implementing draggable

// DIV-C0089-L356
// /// UIs that don't conform to a drag and drop style interaction, like resizing.

// DIV-C0090-L357
// /// The imperative API equivalent to [`InteractiveElement::on_drag_move`].

// DIV-C0091-L358
// ///

// DIV-C0092-L359
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0093-L386
// /// Bind the given callback to scroll events during the bubble phase.

// DIV-C0094-L387
// /// The imperative API equivalent to [`InteractiveElement::on_scroll`].

// DIV-C0095-L388
// ///

// DIV-C0096-L389
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0097-L399
// /// The former name of [`Interactivity::on_scroll`].

// DIV-C0098-L408
// /// Bind the given callback to pinch gesture events during the bubble phase.

// DIV-C0099-L409
// ///

// DIV-C0100-L410
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0101-L420
// /// Bind the given callback to back-navigation gestures that start over this element.

// DIV-C0102-L421
// /// The imperative API equivalent to [`InteractiveElement::on_back_gesture`].

// DIV-C0103-L422
// ///

// DIV-C0104-L423
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0105-L438
// /// Bind the given callback to pinch gesture events during the capture phase.

// DIV-C0106-L439
// ///

// DIV-C0107-L440
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0108-L455
// /// Bind the given callback to an action dispatch during the capture phase.

// DIV-C0109-L456
// /// The imperative API equivalent to [`InteractiveElement::capture_action`].

// DIV-C0110-L457
// ///

// DIV-C0111-L458
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0112-L476
// /// Bind the given callback to an action dispatch during the bubble phase.

// DIV-C0113-L477
// /// The imperative API equivalent to [`InteractiveElement::on_action`].

// DIV-C0114-L478
// ///

// DIV-C0115-L479
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0116-L494
// /// Bind the given callback to an action dispatch, based on a dynamic action parameter

// DIV-C0117-L495
// /// instead of a type parameter. Useful for component libraries that want to expose

// DIV-C0118-L496
// /// action bindings to their users.

// DIV-C0119-L497
// /// The imperative API equivalent to [`InteractiveElement::on_boxed_action`].

// DIV-C0120-L498
// ///

// DIV-C0121-L499
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0122-L516
// /// Bind the given callback to key down events during the bubble phase.

// DIV-C0123-L517
// /// The imperative API equivalent to [`InteractiveElement::on_key_down`].

// DIV-C0124-L518
// ///

// DIV-C0125-L519
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0126-L532
// /// Bind the given callback to key down events during the capture phase.

// DIV-C0127-L533
// /// The imperative API equivalent to [`InteractiveElement::capture_key_down`].

// DIV-C0128-L534
// ///

// DIV-C0129-L535
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0130-L548
// /// Bind the given callback to key up events during the bubble phase.

// DIV-C0131-L549
// /// The imperative API equivalent to [`InteractiveElement::on_key_up`].

// DIV-C0132-L550
// ///

// DIV-C0133-L551
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0134-L561
// /// Bind the given callback to key up events during the capture phase.

// DIV-C0135-L562
// /// The imperative API equivalent to [`InteractiveElement::on_key_up`].

// DIV-C0136-L563
// ///

// DIV-C0137-L564
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0138-L577
// /// Bind the given callback to modifiers changing events.

// DIV-C0139-L578
// /// The imperative API equivalent to [`InteractiveElement::on_modifiers_changed`].

// DIV-C0140-L579
// ///

// DIV-C0141-L580
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0142-L588
// /// Bind the given callback to drop events of the given type, whether or not the drag started on this element.

// DIV-C0143-L589
// /// The imperative API equivalent to [`InteractiveElement::on_drop`].

// DIV-C0144-L590
// ///

// DIV-C0145-L591
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0146-L601
// /// Use the given predicate to determine whether or not a drop event should be dispatched to this element.

// DIV-C0147-L602
// /// The imperative API equivalent to [`InteractiveElement::can_drop`].

// DIV-C0148-L610
// /// Bind the given callback to click events of this element.

// DIV-C0149-L611
// /// The imperative API equivalent to [`StatefulInteractiveElement::on_click`].

// DIV-C0150-L612
// ///

// DIV-C0151-L613
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0152-L622
// /// Bind the given callback to non-primary click events of this element.

// DIV-C0153-L623
// /// The imperative API equivalent to [`StatefulInteractiveElement::on_aux_click`].

// DIV-C0154-L624
// ///

// DIV-C0155-L625
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0156-L633
// /// On drag initiation, this callback will be used to create a new view to render the dragged value for a

// DIV-C0157-L634
// /// drag and drop operation. This API should also be used as the equivalent of 'on drag start' with

// DIV-C0158-L635
// /// the [`Self::on_drag_move`] API.

// DIV-C0159-L636
// /// The imperative API equivalent to [`StatefulInteractiveElement::on_drag`].

// DIV-C0160-L637
// ///

// DIV-C0161-L638
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0162-L661
// /// Registers a callback resolving a payload to offer the platform if a drag started by this

// DIV-C0163-L662
// /// element leaves the window. It is invoked at most once per drag gesture, when the pointer

// DIV-C0164-L663
// /// exits the viewport. Must be called after [`Self::on_drag`], with the same dragged value

// DIV-C0165-L664
// /// type `T`.

// DIV-C0166-L689
// /// Bind the given callback on the hover start and end events of this element. Note that the boolean

// DIV-C0167-L690
// /// passed to the callback is true when the hover starts and false when it ends.

// DIV-C0168-L691
// /// Transitions caused by layout changes under a stationary mouse also invoke the callback.

// DIV-C0169-L692
// ///

// DIV-C0170-L693
// /// By default, keyboard input suppresses hover until the next mouse move, mouse down, or touch. Set

// DIV-C0171-L694
// /// [`HoverListenerMode::InputModalityIndependent`] with [`Self::hover_listener_mode`] to

// DIV-C0172-L695
// /// continue hit-testing hover after keyboard input.

// DIV-C0173-L696
// /// The imperative API equivalent to [`StatefulInteractiveElement::on_hover`].

// DIV-C0174-L697
// ///

// DIV-C0175-L698
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0176-L710
// /// Sets how [`Self::on_hover`] responds to key presses while the mouse is stationary.

// DIV-C0177-L711
// /// This affects only the hover listener, not hover styles or tooltips. The imperative API

// DIV-C0178-L712
// /// equivalent to [`StatefulInteractiveElement::hover_listener_mode`].

// DIV-C0179-L720
// /// Constructs a tooltip when the element is hovered or long-pressed.

// DIV-C0180-L721
// /// The imperative API equivalent to [`StatefulInteractiveElement::tooltip`].

// DIV-C0181-L736
// /// Constructs a tooltip when the element is hovered or long-pressed.

// DIV-C0182-L737
// /// The tooltip itself is also hoverable and won't disappear when the user moves the mouse into

// DIV-C0183-L738
// /// the tooltip. The imperative API equivalent to [`StatefulInteractiveElement::hoverable_tooltip`].

// DIV-C0184-L755
// /// Sets the delay before this element's tooltip is shown on hover.

// DIV-C0185-L756
// ///

// DIV-C0186-L757
// /// Touch long presses show the tooltip immediately once the gesture is recognized.

// DIV-C0187-L758
// /// The imperative API equivalent to [`StatefulInteractiveElement::tooltip_show_delay`].

// DIV-C0188-L763
// /// Block the mouse from all interactions with elements behind this element's hitbox. Typically

// DIV-C0189-L764
// /// `block_mouse_except_scroll` should be preferred.

// DIV-C0190-L765
// ///

// DIV-C0191-L766
// /// The imperative API equivalent to [`InteractiveElement::occlude`]

// DIV-C0192-L771
// /// Set the bounds of this element as a window control area for the platform window.

// DIV-C0193-L772
// /// The imperative API equivalent to [`InteractiveElement::window_control_area`]

// DIV-C0194-L777
// /// Block non-scroll mouse interactions with elements behind this element's hitbox.

// DIV-C0195-L778
// /// The imperative API equivalent to [`InteractiveElement::block_mouse_except_scroll`].

// DIV-C0196-L779
// ///

// DIV-C0197-L780
// /// See [`Hitbox::is_hovered`] for details.

// DIV-C0198-L790
// /// A trait for elements that want to use the standard GPUI event handlers that don't

// DIV-C0199-L791
// /// require any state.

// DIV-C0200-L793
// /// Retrieve the interactivity state associated with this element

// DIV-C0201-L796
// /// Assign this element to a group of elements that can be styled together

// DIV-C0202-L802
// /// Assign this element an ID, so that it can be used with interactivity

// DIV-C0203-L809
// /// Track the focus state of the given focus handle on this element.

// DIV-C0204-L810
// /// If the focus handle is focused by the application, this element will

// DIV-C0205-L811
// /// apply its focused styles.

// DIV-C0206-L818
// /// Set whether this element is a tab stop.

// DIV-C0207-L819
// ///

// DIV-C0208-L820
// /// When false, the element remains in tab-index order but cannot be reached via keyboard navigation.

// DIV-C0209-L821
// /// Useful for container elements: focus the container, then call `window.focus_next(cx)` to focus

// DIV-C0210-L822
// /// the first tab stop inside it while having the container element itself be unreachable via the keyboard.

// DIV-C0211-L823
// /// Should only be used with `tab_index`.

// DIV-C0212-L829
// /// Set index of the tab stop order, and set this node as a tab stop.

// DIV-C0213-L830
// /// This will default the element to being a tab stop. See [`Self::tab_stop`] for more information.

// DIV-C0214-L831
// /// This should only be used in conjunction with `tab_group`

// DIV-C0215-L832
// /// in order to not interfere with the tab index of other elements.

// DIV-C0216-L840
// /// Designate this div as a "tab group". Tab groups have their own location in the tab-index order,

// DIV-C0217-L841
// /// but for children of the tab group, the tab index is reset to 0. This can be useful for swapping

// DIV-C0218-L842
// /// the order of tab stops within the group, without having to renumber all the tab stops in the whole

// DIV-C0219-L843
// /// application.

// DIV-C0220-L852
// /// Set the keymap context for this element. This will be used to determine

// DIV-C0221-L853
// /// which action to dispatch from the keymap.

// DIV-C0222-L865
// /// Apply the given style to this element when the mouse hovers over it

// DIV-C0223-L875
// /// Apply the given style to this element when the mouse hovers over a group member

// DIV-C0224-L888
// /// Bind the given callback to the mouse down event for the given mouse button.

// DIV-C0225-L889
// /// The fluent API equivalent to [`Interactivity::on_mouse_down`].

// DIV-C0226-L890
// ///

// DIV-C0227-L891
// /// See [`Context::listener`](crate::Context::listener) to get access to the view state from this callback.

// DIV-C0228-L902
// /// Set a key that can be used to look up this element's bounds

// DIV-C0229-L903
// /// in the [`crate::VisualTestContext::debug_bounds`] map.

// DIV-C0230-L904
// ///

// DIV-C0231-L905
// /// Selectors are only recorded in debug builds with the `test-support`

// DIV-C0232-L906
// /// feature. Elsewhere this is a no-op, so `test-support` can stay enabled

// DIV-C0233-L907
// /// in release builds without the per-frame cost.

// DIV-C0234-L914
// /// Set a key that can be used to look up this element's bounds

// DIV-C0235-L915
// /// in the [`crate::VisualTestContext::debug_bounds`] map.

// DIV-C0236-L916
// ///

// DIV-C0237-L917
// /// Selectors are only recorded in debug builds with the `test-support`

// DIV-C0238-L918
// /// feature. Elsewhere this is a no-op, so `test-support` can stay enabled

// DIV-C0239-L919
// /// in release builds without the per-frame cost.

// DIV-C0240-L926
// /// Bind the given callback to the mouse down event for any button, during the capture phase.

// DIV-C0241-L927
// /// The fluent API equivalent to [`Interactivity::capture_any_mouse_down`].

// DIV-C0242-L928
// ///

// DIV-C0243-L929
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0244-L938
// /// Bind the given callback to the mouse down event for any button, during the capture phase.

// DIV-C0245-L939
// /// The fluent API equivalent to [`Interactivity::on_any_mouse_down`].

// DIV-C0246-L940
// ///

// DIV-C0247-L941
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0248-L950
// /// Bind the given callback to the mouse up event for the given button, during the bubble phase.

// DIV-C0249-L951
// /// The fluent API equivalent to [`Interactivity::on_mouse_up`].

// DIV-C0250-L952
// ///

// DIV-C0251-L953
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0252-L963
// /// Bind the given callback to the mouse up event for any button, during the capture phase.

// DIV-C0253-L964
// /// The fluent API equivalent to [`Interactivity::capture_any_mouse_up`].

// DIV-C0254-L965
// ///

// DIV-C0255-L966
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0256-L975
// /// Bind the given callback to the mouse pressure event, during the bubble phase

// DIV-C0257-L976
// /// the fluent API equivalent to [`Interactivity::on_mouse_pressure`]

// DIV-C0258-L977
// ///

// DIV-C0259-L978
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0260-L987
// /// Bind the given callback to the mouse pressure event, during the capture phase

// DIV-C0261-L988
// /// the fluent API equivalent to [`Interactivity::on_mouse_pressure`]

// DIV-C0262-L989
// ///

// DIV-C0263-L990
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0264-L999
// /// Bind the given callback to the mouse down event, on any button, during the capture phase,

// DIV-C0265-L1000
// /// when the mouse is outside of the bounds of this element.

// DIV-C0266-L1001
// /// The fluent API equivalent to [`Interactivity::on_mouse_down_out`].

// DIV-C0267-L1002
// ///

// DIV-C0268-L1003
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0269-L1012
// /// Bind the given callback to the mouse up event, for the given button, during the capture phase,

// DIV-C0270-L1013
// /// when the mouse is outside of the bounds of this element.

// DIV-C0271-L1014
// /// The fluent API equivalent to [`Interactivity::on_mouse_up_out`].

// DIV-C0272-L1015
// ///

// DIV-C0273-L1016
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0274-L1026
// /// Bind the given callback to the mouse move event, during the bubble phase.

// DIV-C0275-L1027
// /// The fluent API equivalent to [`Interactivity::on_mouse_move`].

// DIV-C0276-L1028
// ///

// DIV-C0277-L1029
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0278-L1038
// /// Bind the given callback to the mouse exit event, during the bubble phase.

// DIV-C0279-L1039
// /// The fluent API equivalent to [`Interactivity::on_mouse_exit`].

// DIV-C0280-L1040
// ///

// DIV-C0281-L1041
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0282-L1050
// /// Bind the given callback to [`FileDropEvent::Exited`] when a platform file drag

// DIV-C0283-L1051
// /// leaves this element's window while the element is hovered.

// DIV-C0284-L1052
// ///

// DIV-C0285-L1053
// /// This is a window-local exit event, not notification that the platform drag session ended.

// DIV-C0286-L1054
// /// The fluent API equivalent to [`Interactivity::on_file_drop_exit`].

// DIV-C0287-L1055
// ///

// DIV-C0288-L1056
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0289-L1065
// /// Bind the given callback to the mouse drag event of the given type. Note that this

// DIV-C0290-L1066
// /// will be called for all move events, inside or outside of this element, as long as the

// DIV-C0291-L1067
// /// drag was started with this element under the mouse. Useful for implementing draggable

// DIV-C0292-L1068
// /// UIs that don't conform to a drag and drop style interaction, like resizing.

// DIV-C0293-L1069
// /// The fluent API equivalent to [`Interactivity::on_drag_move`].

// DIV-C0294-L1070
// ///

// DIV-C0295-L1071
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0296-L1080
// /// Bind the given callback to scroll events during the bubble phase.

// DIV-C0297-L1081
// /// The fluent API equivalent to [`Interactivity::on_scroll`].

// DIV-C0298-L1082
// ///

// DIV-C0299-L1083
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0300-L1092
// /// The former name of [`InteractiveElement::on_scroll`].

// DIV-C0301-L1101
// /// Bind the given callback to pinch gesture events during the bubble phase.

// DIV-C0302-L1102
// /// The fluent API equivalent to [`Interactivity::on_pinch`].

// DIV-C0303-L1103
// ///

// DIV-C0304-L1104
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0305-L1110
// /// Bind the given callback to back-navigation gestures that start over this

// DIV-C0306-L1111
// /// element, such as the iOS swipe from the leading screen edge. The innermost

// DIV-C0307-L1112
// /// element with a back listener claims the gesture and receives every phase.

// DIV-C0308-L1113
// /// The fluent API equivalent to [`Interactivity::on_back_gesture`].

// DIV-C0309-L1114
// ///

// DIV-C0310-L1115
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0311-L1124
// /// Bind the given callback to pinch gesture events during the capture phase.

// DIV-C0312-L1125
// /// The fluent API equivalent to [`Interactivity::capture_pinch`].

// DIV-C0313-L1126
// ///

// DIV-C0314-L1127
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0315-L1135
// /// Capture the given action, before normal action dispatch can fire.

// DIV-C0316-L1136
// /// The fluent API equivalent to [`Interactivity::capture_action`].

// DIV-C0317-L1137
// ///

// DIV-C0318-L1138
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0319-L1147
// /// Bind the given callback to an action dispatch during the bubble phase.

// DIV-C0320-L1148
// /// The fluent API equivalent to [`Interactivity::on_action`].

// DIV-C0321-L1149
// ///

// DIV-C0322-L1150
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0323-L1161
// /// Bind the given callback to an action dispatch, based on a dynamic action parameter

// DIV-C0324-L1162
// /// instead of a type parameter. Useful for component libraries that want to expose

// DIV-C0325-L1163
// /// action bindings to their users.

// DIV-C0326-L1164
// /// The fluent API equivalent to [`Interactivity::on_boxed_action`].

// DIV-C0327-L1165
// ///

// DIV-C0328-L1166
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0329-L1176
// /// Bind the given callback to key down events during the bubble phase.

// DIV-C0330-L1177
// /// The fluent API equivalent to [`Interactivity::on_key_down`].

// DIV-C0331-L1178
// ///

// DIV-C0332-L1179
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0333-L1188
// /// Bind the given callback to key down events during the capture phase.

// DIV-C0334-L1189
// /// The fluent API equivalent to [`Interactivity::capture_key_down`].

// DIV-C0335-L1190
// ///

// DIV-C0336-L1191
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0337-L1200
// /// Bind the given callback to key up events during the bubble phase.

// DIV-C0338-L1201
// /// The fluent API equivalent to [`Interactivity::on_key_up`].

// DIV-C0339-L1202
// ///

// DIV-C0340-L1203
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0341-L1212
// /// Bind the given callback to key up events during the capture phase.

// DIV-C0342-L1213
// /// The fluent API equivalent to [`Interactivity::capture_key_up`].

// DIV-C0343-L1214
// ///

// DIV-C0344-L1215
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0345-L1224
// /// Bind the given callback to modifiers changing events.

// DIV-C0346-L1225
// /// The fluent API equivalent to [`Interactivity::on_modifiers_changed`].

// DIV-C0347-L1226
// ///

// DIV-C0348-L1227
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0349-L1237
// /// Apply the given style when the given data type is dragged over this element

// DIV-C0350-L1256
// /// Apply the given style when the given data type is dragged over this element's group

// DIV-C0351-L1272
// /// Bind the given callback to drop events of the given type, whether or not the drag started on this element.

// DIV-C0352-L1273
// /// The fluent API equivalent to [`Interactivity::on_drop`].

// DIV-C0353-L1274
// ///

// DIV-C0354-L1275
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0355-L1284
// /// Use the given predicate to determine whether or not a drop event should be dispatched to this element.

// DIV-C0356-L1285
// /// The fluent API equivalent to [`Interactivity::can_drop`].

// DIV-C0357-L1294
// /// Block the mouse from all interactions with elements behind this element's hitbox. Typically

// DIV-C0358-L1295
// /// `block_mouse_except_scroll` should be preferred.

// DIV-C0359-L1296
// /// The fluent API equivalent to [`Interactivity::occlude_mouse`].

// DIV-C0360-L1302
// /// Set the bounds of this element as a window control area for the platform window.

// DIV-C0361-L1303
// /// The fluent API equivalent to [`Interactivity::window_control_area`].

// DIV-C0362-L1309
// /// Block non-scroll mouse interactions with elements behind this element's hitbox.

// DIV-C0363-L1310
// /// The fluent API equivalent to [`Interactivity::block_mouse_except_scroll`].

// DIV-C0364-L1311
// ///

// DIV-C0365-L1312
// /// See [`Hitbox::is_hovered`] for details.

// DIV-C0366-L1318
// /// Set the given styles to be applied when this element, specifically, is focused.

// DIV-C0367-L1319
// /// Requires that the element is focusable. Elements can be made focusable using [`InteractiveElement::track_focus`].

// DIV-C0368-L1328
// /// Set the given styles to be applied when this element is inside another element that is focused.

// DIV-C0369-L1329
// /// Requires that the element is focusable. Elements can be made focusable using [`InteractiveElement::track_focus`].

// DIV-C0370-L1338
// /// Set the given styles to be applied when this element is focused via keyboard navigation.

// DIV-C0371-L1339
// /// This is similar to CSS's `:focus-visible` pseudo-class - it only applies when the element

// DIV-C0372-L1340
// /// is focused AND the user is navigating via keyboard (not mouse clicks).

// DIV-C0373-L1341
// /// Requires that the element is focusable. Elements can be made focusable using [`InteractiveElement::track_focus`].

// DIV-C0374-L1351
// /// A trait for elements that want to use the standard GPUI interactivity features

// DIV-C0375-L1352
// /// that require state.

// DIV-C0376-L1354
// /// Set the accessible role for this element.

// DIV-C0377-L1355
// ///

// DIV-C0378-L1356
// /// See the [accessibility guide](crate::_accessibility) for an overview.

// DIV-C0379-L1366
// /// Set the author-provided identifier exposed to accessibility clients.

// DIV-C0380-L1367
// ///

// DIV-C0381-L1368
// /// Unlike the GPUI element ID, this value is visible outside the process.

// DIV-C0382-L1369
// /// Keep it stable and unique within its accessibility tree.

// DIV-C0383-L1370
// /// AccessKit maps it to platform identifiers where supported, including

// DIV-C0384-L1371
// /// UIA `AutomationId` on Windows, `AXIdentifier` on macOS, and AT-SPI

// DIV-C0385-L1372
// /// `AccessibleId` on Linux stacks whose deployed adapter exposes it.

// DIV-C0386-L1378
// /// Set the accessible label for this element.

// DIV-C0387-L1384
// /// Set the accessible description for this element. Unlike the label (which

// DIV-C0388-L1385
// /// names the element), the description provides supplementary information

// DIV-C0389-L1386
// /// that assistive technology announces after the name, role, and value -

// DIV-C0390-L1387
// /// for example a settings subtitle or a hint.

// DIV-C0391-L1393
// /// Set the keyboard shortcut(s) that activate this element, announced by

// DIV-C0392-L1394
// /// assistive technology (maps to AccessKit's `keyboard_shortcut`).

// DIV-C0393-L1395
// ///

// DIV-C0394-L1396
// /// Note that this does not create a keymap. It simply instructs assistive

// DIV-C0395-L1397
// /// technology what the keymap is.

// DIV-C0396-L1403
// /// Report this element as the focused node in the accessibility tree,

// DIV-C0397-L1404
// /// overriding the element that holds real keyboard focus — but only while

// DIV-C0398-L1405
// /// one of its ancestors actually holds focus.

// DIV-C0399-L1406
// ///

// DIV-C0400-L1407
// /// This implements the `aria-activedescendant` pattern for composite

// DIV-C0401-L1408
// /// widgets that keep keyboard focus on a container (e.g. a menu or

// DIV-C0402-L1409
// /// listbox) while a child is "selected": set this on the selected child so

// DIV-C0403-L1410
// /// assistive technology announces and highlights it as focused.

// DIV-C0404-L1411
// ///

// DIV-C0405-L1412
// /// The element must also have a [`role`][Self::role] (and an id) so it

// DIV-C0406-L1413
// /// produces an accessibility node. Unlike the web's container-side

// DIV-C0407-L1414
// /// `aria-activedescendant`, this is set on the descendant; GPUI honors it

// DIV-C0408-L1415
// /// only when a focused ancestor is present in the tree, so it is safe to

// DIV-C0409-L1416
// /// set unconditionally on the selected child — if the container isn't

// DIV-C0410-L1417
// /// focused, the claim is ignored.

// DIV-C0411-L1423
// /// Contribute synthetic accessibility nodes — nodes that don't correspond

// DIV-C0412-L1424
// /// to any element — as children of this element's a11y node. For example,

// DIV-C0413-L1425
// /// text runs describing an editor's text content.

// DIV-C0414-L1426
// ///

// DIV-C0415-L1427
// /// The closure is called after this element is prepainted, and only if it

// DIV-C0416-L1428
// /// contributed a node to the accessibility tree (i.e. it has an id and a

// DIV-C0417-L1429
// /// [`role`][StatefulInteractiveElement::role]).

// DIV-C0418-L1430
// ///

// DIV-C0419-L1431
// /// See [`Element::a11y_synthetic_children`] for details.

// DIV-C0420-L1440
// /// Set the selected state for this element.

// DIV-C0421-L1446
// /// Set the expanded state for this element.

// DIV-C0422-L1452
// /// Set the toggled state for this element.

// DIV-C0423-L1458
// /// Set the numeric value for this element.

// DIV-C0424-L1464
// /// Set the step by which assistive technology should expect the numeric

// DIV-C0425-L1465
// /// value of this element to change (e.g. when incrementing a spin button).

// DIV-C0426-L1471
// /// Set the string value of this element, e.g. the text content of a simple

// DIV-C0427-L1472
// /// text input.

// DIV-C0428-L1478
// /// Set the placeholder text reported to assistive technology for this

// DIV-C0429-L1479
// /// element, shown when a text input is empty.

// DIV-C0430-L1485
// /// Set the minimum numeric value for this element.

// DIV-C0431-L1491
// /// Set the maximum numeric value for this element.

// DIV-C0432-L1497
// /// Set the orientation of this element.

// DIV-C0433-L1503
// /// Set the heading level of this element.

// DIV-C0434-L1509
// /// Set the position in set of this element.

// DIV-C0435-L1515
// /// Set the size of set for this element.

// DIV-C0436-L1521
// /// Set the row index for this element.

// DIV-C0437-L1527
// /// Set the column index for this element.

// DIV-C0438-L1533
// /// Set the row count for this element.

// DIV-C0439-L1539
// /// Set the column count for this element.

// DIV-C0440-L1545
// /// Register a handler for an accessibility action on this element.

// DIV-C0441-L1546
// /// The handler is called when a screen reader requests the given action.

// DIV-C0442-L1547
// ///

// DIV-C0443-L1548
// /// See the [accessibility guide](crate::_accessibility) for an overview.

// DIV-C0444-L1562
// /// Set this element to focusable.

// DIV-C0445-L1568
// /// Set the overflow x and y to scroll.

// DIV-C0446-L1575
// /// Set the overflow x to scroll.

// DIV-C0447-L1581
// /// Set the overflow y to scroll.

// DIV-C0448-L1587
// /// Restrict scrolling of this element to the axis of the input gesture.

// DIV-C0449-L1588
// ///

// DIV-C0450-L1589
// /// See [`Style::restrict_scroll_to_axis`](crate::Style::restrict_scroll_to_axis) for details.

// DIV-C0451-L1595
// /// Track the scroll state of this element with the given handle.

// DIV-C0452-L1601
// /// Track the scroll state of this element with the given handle.

// DIV-C0453-L1607
// /// Set the given styles to be applied when this element is active.

// DIV-C0454-L1616
// /// Set the given styles to be applied when this element's group is active.

// DIV-C0455-L1632
// /// Bind the given callback to click events of this element.

// DIV-C0456-L1633
// /// The fluent API equivalent to [`Interactivity::on_click`].

// DIV-C0457-L1634
// ///

// DIV-C0458-L1635
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0459-L1645
// /// Bind the given callback to non-primary click events of this element.

// DIV-C0460-L1646
// /// The fluent API equivalent to [`Interactivity::on_aux_click`].

// DIV-C0461-L1647
// ///

// DIV-C0462-L1648
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0463-L1660
// /// On drag initiation, this callback will be used to create a new view to render the dragged value for a

// DIV-C0464-L1661
// /// drag and drop operation. This API should also be used as the equivalent of 'on drag start' with

// DIV-C0465-L1662
// /// the [`InteractiveElement::on_drag_move`] API.

// DIV-C0466-L1663
// /// The callback also has access to the offset of triggering click from the origin of parent element.

// DIV-C0467-L1664
// /// The fluent API equivalent to [`Interactivity::on_drag`].

// DIV-C0468-L1665
// ///

// DIV-C0469-L1666
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0470-L1681
// /// Registers a callback resolving a payload to offer the platform if a drag started by this

// DIV-C0471-L1682
// /// element leaves the window. It is invoked at most once per drag gesture, when the pointer

// DIV-C0472-L1683
// /// exits the viewport. Must be called after [`Self::on_drag`], with the same dragged value

// DIV-C0473-L1684
// /// type `T`.

// DIV-C0474-L1685
// /// The fluent API equivalent to [`Interactivity::external_drag_payload`].

// DIV-C0475-L1698
// /// Bind the given callback on the hover start and end events of this element. Note that the boolean

// DIV-C0476-L1699
// /// passed to the callback is true when the hover starts and false when it ends.

// DIV-C0477-L1700
// /// Transitions caused by layout changes under a stationary mouse also invoke the callback.

// DIV-C0478-L1701
// ///

// DIV-C0479-L1702
// /// By default, keyboard input suppresses hover until the next mouse move, mouse down, or touch. Set

// DIV-C0480-L1703
// /// [`HoverListenerMode::InputModalityIndependent`] with [`Self::hover_listener_mode`] to

// DIV-C0481-L1704
// /// continue hit-testing hover after keyboard input.

// DIV-C0482-L1705
// /// The fluent API equivalent to [`Interactivity::on_hover`].

// DIV-C0483-L1706
// ///

// DIV-C0484-L1707
// /// See [`Context::listener`](crate::Context::listener) to get access to a view's state from this callback.

// DIV-C0485-L1716
// /// Sets how [`Self::on_hover`] responds to key presses while the mouse is stationary.

// DIV-C0486-L1717
// /// This affects only the hover listener, not hover styles or tooltips. The fluent API

// DIV-C0487-L1718
// /// equivalent to [`Interactivity::hover_listener_mode`].

// DIV-C0488-L1727
// /// Constructs a tooltip when the element is hovered or long-pressed.

// DIV-C0489-L1728
// /// The fluent API equivalent to [`Interactivity::tooltip`].

// DIV-C0490-L1737
// /// Constructs a tooltip when the element is hovered or long-pressed.

// DIV-C0491-L1738
// /// The tooltip itself is also hoverable and won't disappear when the user moves the mouse into

// DIV-C0492-L1739
// /// the tooltip. The fluent API equivalent to [`Interactivity::hoverable_tooltip`].

// DIV-C0493-L1751
// /// Sets the delay before this element's tooltip is shown on hover.

// DIV-C0494-L1752
// ///

// DIV-C0495-L1753
// /// Touch long presses show the tooltip immediately once the gesture is recognized.

// DIV-C0496-L1754
// /// The fluent API equivalent to [`Interactivity::tooltip_show_delay`].

// DIV-C0497-L1789
// /// Controls how [`StatefulInteractiveElement::on_hover`] responds to key presses while the mouse

// DIV-C0498-L1790
// /// is stationary.

// DIV-C0499-L1793
// /// Use input-modality-aware hit testing. Keyboard input suppresses hover until the mouse moves

// DIV-C0500-L1794
// /// again, unless pointer capture or an active mouse-down interaction keeps the listener hovered.

// DIV-C0501-L1797
// /// Use hit testing even when the last input was from the keyboard. This changes only

// DIV-C0502-L1798
// /// keyboard-modality filtering; all other [`StatefulInteractiveElement::on_hover`] behavior

// DIV-C0503-L1799
// /// remains unchanged.

// DIV-C0504-L1842
// /// Construct a new [`Div`] element

// DIV-C0505-L1860
// /// Where a [`Div`]'s [`Interactivity`] lives. Divs built while a frame is drawn, which is

// DIV-C0506-L1861
// /// nearly all of them, use the element arena so they don't each cost a heap allocation;

// DIV-C0507-L1862
// /// the arena outlives every element built during the frame.

// DIV-C0508-L1869
// /// Builds the `Interactivity` in place, since moving one in would copy over a kilobyte.

// DIV-C0509-L1904
// /// A [`Div`] element, the all-in-one element for building complex UIs in GPUI

// DIV-C0510-L1906
// // Kept out of line because builder methods move the `Div` by value on every call,

// DIV-C0511-L1907
// // and `Interactivity` is over a kilobyte.

// DIV-C0512-L1916
// /// Add a listener to be called when the children of this `Div` are prepainted.

// DIV-C0513-L1917
// /// This allows you to store the [`Bounds`] of the children for later use.

// DIV-C0514-L1926
// /// Add an image cache at the location of this div in the element tree.

// DIV-C0515-L1932
// /// Specify a function that determines the order in which children are prepainted.

// DIV-C0516-L1933
// ///

// DIV-C0517-L1934
// /// The function is called at prepaint time and should return a vector of child indices

// DIV-C0518-L1935
// /// in the desired prepaint order. Each index should appear exactly once.

// DIV-C0519-L1936
// ///

// DIV-C0520-L1937
// /// This is useful when the prepaint of one child affects state that another child reads.

// DIV-C0521-L1938
// /// For example, in split editor views, the editor with an autoscroll request should

// DIV-C0522-L1939
// /// be prepainted first so its scroll position update is visible to the other editor.

// DIV-C0523-L1949
// /// A frame state for a `Div` element, which contains layout IDs for its children.

// DIV-C0524-L1950
// ///

// DIV-C0525-L1951
// /// This struct is used internally by the `Div` element to manage the layout state of its children

// DIV-C0526-L1952
// /// during the UI update cycle. It holds a small vector of `LayoutId` values, each corresponding to

// DIV-C0527-L1953
// /// a child element of the `Div`. These IDs are used to query the layout engine for the computed

// DIV-C0528-L1954
// /// bounds of the children after the layout phase is complete.

// DIV-C0529-L1959
// /// Interactivity state displayed an manipulated in the inspector.

// DIV-C0530-L1962
// /// The inspected element's base style. This is used for both inspecting and modifying the

// DIV-C0531-L1963
// /// state. In the future it will make sense to separate the read and write, possibly tracking

// DIV-C0532-L1964
// /// the modifications.

// DIV-C0533-L1967
// /// Inspects the bounds of the element.

// DIV-C0534-L1969
// /// Size of the children of the element, or `bounds.size` if it has no children.

// DIV-C0535-L2008
// // Nodes with `GenericContainer` should never be reported to accesskit.

// DIV-C0536-L2009
// // Equivalent to an HTML div with no role.

// DIV-C0537-L2125
// // skip children

// DIV-C0538-L2181
// // skip children

// DIV-C0539-L2220
// /// The interactivity struct. Powers all of the general-purpose

// DIV-C0540-L2221
// /// interactivity in the `Div` element.

// DIV-C0541-L2224
// /// The element ID of the element. In id is required to support a stateful subset of the interactivity such as on_click.

// DIV-C0542-L2226
// /// Whether the element was clicked. This will only be present after layout.

// DIV-C0543-L2228
// /// Whether the element was hovered. This will only be present after paint if an hitbox

// DIV-C0544-L2229
// /// was created for the interactive element.

// DIV-C0545-L2241
// /// The base style of the element, before any modifications are applied

// DIV-C0546-L2242
// /// by focus, active, etc.

// DIV-C0547-L2299
// /// Layout this element according to this interactivity state's configured styles

// DIV-C0548-L2342
// // Ensure we store a focus handle in our element state if we're focusable.

// DIV-C0549-L2343
// // If there's an explicit focus handle we're tracking, use that. Otherwise

// DIV-C0550-L2344
// // create a new handle and store it in the element state, which lives for as

// DIV-C0551-L2345
// // as frames contain an element with this id.

// DIV-C0552-L2392
// /// Commit the bounds of this element according to this interactivity state's configured styles.

// DIV-C0553-L2428
// // Focusable, but with no element id it can't have an

// DIV-C0554-L2429
// // accessibility node, so screen readers fall back to the

// DIV-C0555-L2430
// // whole window.

// DIV-C0556-L2466
// // If there is no longer a tooltip builder, remove the active tooltip.

// DIV-C0557-L2546
// // Scrolling to an item needs this frame's bounds and overflow.

// DIV-C0558-L2547
// // What the handle remembers is from the last frame, and is

// DIV-C0559-L2548
// // empty the first time the element is drawn.

// DIV-C0560-L2560
// // Taffy lays the box out with the padding snapped to the device pixel

// DIV-C0561-L2561
// // grid (`to_taffy`); recomputed unsnapped, e.g. py_1 at a fractional

// DIV-C0562-L2562
// // rem size, it exceeds `bounds` and leaves the box scrollable by the

// DIV-C0563-L2563
// // sub-pixel difference.

// DIV-C0564-L2569
// // The floating point values produced by Taffy and ours often vary

// DIV-C0565-L2570
// // slightly after ~5 decimal places. This can lead to cases where after

// DIV-C0566-L2571
// // subtracting these, the container becomes scrollable for less than

// DIV-C0567-L2572
// // 0.00000x pixels. As we generally don't benefit from a precision that

// DIV-C0568-L2573
// // high for the maximum scroll, we round the scroll max to 2 decimal

// DIV-C0569-L2574
// // places here.

// DIV-C0570-L2579
// // Clamp scroll offset in case scroll max is smaller now (e.g., if children

// DIV-C0571-L2580
// // were removed or the bounds became larger).

// DIV-C0572-L2601
// /// Paint this element according to this interactivity state's configured styles

// DIV-C0573-L2602
// /// and bind the element's mouse and keyboard events.

// DIV-C0574-L2603
// ///

// DIV-C0575-L2604
// /// content_size is the size of the content of the element, which may be larger than the

// DIV-C0576-L2605
// /// element's bounds if the element is scrollable.

// DIV-C0577-L2606
// ///

// DIV-C0578-L2607
// /// the final computed style will be passed to the provided function, along

// DIV-C0579-L2608
// /// with the current scroll offset

// DIV-C0580-L2653
// // Register the container's own focus handle *inside* its

// DIV-C0581-L2654
// // tab group, so that focusing the container and then

// DIV-C0582-L2655
// // calling `focus_next` descends into this group's first

// DIV-C0583-L2656
// // item. Inserting it before `with_tab_group` would give the

// DIV-C0584-L2657
// // container a shallower tab path than its children; with

// DIV-C0585-L2658
// // sibling groups every container would then sort ahead of

// DIV-C0586-L2659
// // every item, and `focus_next` from a container would jump

// DIV-C0587-L2660
// // to the first item in the whole window instead of its own.

// DIV-C0588-L2873
// // If this element can be focused, register a mouse down listener

// DIV-C0589-L2874
// // that will automatically transfer focus when hitting the element.

// DIV-C0590-L2875
// // This behavior can be suppressed by using `cx.prevent_default()`.

// DIV-C0591-L2884
// // If there is a parent that is also focusable, prevent it

// DIV-C0592-L2885
// // from transferring focus because we already did so.

// DIV-C0593-L3126
// // Record the focus generation at which an enter/space key

// DIV-C0594-L3127
// // down event happened on this element. The next key up

// DIV-C0595-L3128
// // event will be mapped to a click event if both of the

// DIV-C0596-L3129
// // following are true:

// DIV-C0597-L3130
// // - no other key events happen in between

// DIV-C0598-L3131
// // - the focus generation is the same (implying focus did not move)

// DIV-C0599-L3132
// //

// DIV-C0600-L3133
// // This design avoids an ABA problem that happens if you

// DIV-C0601-L3134
// // store the focus handle that registered the keypress.

// DIV-C0602-L3149
// // Press enter, space to trigger click, when the element is focused.

// DIV-C0603-L3182
// // Releasing any other key mid-press means

// DIV-C0604-L3183
// // this isn't a clean activation, so cancel

// DIV-C0605-L3184
// // the pending keydown.

// DIV-C0606-L3196
// // Clear the pending mouse down during the capture phase,

// DIV-C0607-L3197
// // so that it happens even if another event handler stops

// DIV-C0608-L3198
// // propagation.

// DIV-C0609-L3205
// // Clear the pending mouse down event (without firing click handlers)

// DIV-C0610-L3206
// // if the hitbox is not being hovered.

// DIV-C0611-L3207
// // This avoids dragging elements that changed their position

// DIV-C0612-L3208
// // immediately after being clicked.

// DIV-C0613-L3209
// // See https://github.com/zed-industries/zed/issues/24600 for more details

// DIV-C0614-L3214
// // Fire click handlers during the bubble phase.

// DIV-C0615-L3287
// // The pointer can leave the window without a final MouseMove, so also

// DIV-C0616-L3288
// // clear hover on MouseExited.

// DIV-C0617-L3314
// // Use bounds instead of testing hitbox since this is called during prepaint.

// DIV-C0618-L3342
// // We unconditionally bind both the mouse up and mouse down active state handlers

// DIV-C0619-L3343
// // Because we might not get a chance to render a frame before the mouse up event arrives.

// DIV-C0620-L3498
// /// Compute the visual style for this element, based on the current bounds and the element's state.

// DIV-C0621-L3514
// /// Called from internal methods that have already called with_element_state.

// DIV-C0622-L3715
// /// The per-frame state of an interactive element. Used for tracking stateful interactions like clicks

// DIV-C0623-L3716
// /// and scroll offsets.

// DIV-C0624-L3724
// /// Set to the window's [`focus_generation`](crate::Window::focus_generation)

// DIV-C0625-L3725
// /// when an Enter/Space keydown is received while this element is focused,

// DIV-C0626-L3726
// /// recording that we are waiting for the matching keyup to fire a keyboard

// DIV-C0627-L3727
// /// click. On keyup the click only fires if the stored generation still

// DIV-C0628-L3728
// /// matches the window's current one, i.e. focus never moved during the

// DIV-C0629-L3729
// /// press (mirroring the browser clearing a control's pressed state on

// DIV-C0630-L3730
// /// blur). `None` means no activation key is pending.

// DIV-C0631-L3738
// /// Whether or not the element or a group that contains it is clicked by the mouse.

// DIV-C0632-L3741
// /// True if this element's group has been clicked, false otherwise

// DIV-C0633-L3744
// /// True if this element has been clicked, false otherwise

// DIV-C0634-L3754
// /// Whether or not the element or a group that contains it is hovered.

// DIV-C0635-L3757
// /// True if this element's group is hovered, false otherwise

// DIV-C0636-L3760
// /// True if this element is hovered, false otherwise

// DIV-C0637-L3765
// /// Currently delaying before showing the tooltip.

// DIV-C0638-L3767
// /// Tooltip is visible, element was hovered or for hoverable tooltips, the tooltip was hovered.

// DIV-C0639-L3772
// /// Tooltip is visible and hoverable, but the mouse is no longer hovering. Currently delaying

// DIV-C0640-L3773
// /// before hiding it.

// DIV-C0641-L3912
// /// Handles displaying tooltips when an element is hovered.

// DIV-C0642-L3913
// ///

// DIV-C0643-L3914
// /// The mouse hovering logic also relies on being called from window prepaint in order to handle the

// DIV-C0644-L3915
// /// case where the element the tooltip is on is not rendered - in that case its mouse listeners are

// DIV-C0645-L3916
// /// also not registered. During window prepaint, the hitbox information is not available, so

// DIV-C0646-L3917
// /// `check_is_hovered_during_prepaint` is used which bases the check off of the absolute bounds of

// DIV-C0647-L3918
// /// the element.

// DIV-C0648-L3919
// ///

// DIV-C0649-L3920
// /// TODO: There's a minor bug due to the use of absolute bounds while checking during prepaint - it

// DIV-C0650-L3921
// /// does not know if the hitbox is occluded. In the case where a tooltip gets displayed and then

// DIV-C0651-L3922
// /// gets occluded after display, it will stick around until the mouse exits the hover bounds.

// DIV-C0652-L3935
// // Separates logic for what mutation should occur from applying it, to avoid overlapping

// DIV-C0653-L3936
// // RefCell borrows.

// DIV-C0654-L3987
// // Cancel waiting to show tooltip when it is no longer hovered.

// DIV-C0655-L4067
// /// Returns a callback which will be called by window prepaint to update tooltip visibility. The

// DIV-C0656-L4068
// /// purpose of doing this logic here instead of the mouse move handler is that the mouse move

// DIV-C0657-L4069
// /// handler won't get called when the element is not painted (e.g. via use of `visible_on_hover`).

// DIV-C0658-L4078
// // Separates logic for what mutation should occur from applying it, to avoid overlapping RefCell

// DIV-C0659-L4079
// // borrows.

// DIV-C0660-L4137
// // Cancel waiting to hide tooltip when it becomes hovered.

// DIV-C0661-L4175
// /// A wrapper around an element that can store state, produced after assigning an ElementId.

// DIV-C0662-L4290
// /// Represents an element that can be scrolled *to* in its parent element.

// DIV-C0663-L4291
// /// Contrary to [ScrollHandle::scroll_to_active_item], an anchored element does not have to be an immediate child of the parent.

// DIV-C0664-L4299
// /// Creates a [ScrollAnchor] associated with a given [ScrollHandle].

// DIV-C0665-L4306
// /// Request scroll to this item on the next frame.

// DIV-C0666-L4343
// /// A handle to the scrollable aspects of an element.

// DIV-C0667-L4344
// /// Used for accessing scroll state, like the current scroll offset,

// DIV-C0668-L4345
// /// and for mutating the scroll state, like scrolling to a specific child.

// DIV-C0669-L4356
// /// Construct a new scroll handle.

// DIV-C0670-L4361
// /// Get the current scroll offset.

// DIV-C0671-L4366
// /// Get the maximum scroll offset.

// DIV-C0672-L4371
// /// Get the top child that's scrolled into view.

// DIV-C0673-L4390
// /// Get the bottom child that's scrolled into view.

// DIV-C0674-L4409
// /// Return the bounds into which this child is painted

// DIV-C0675-L4414
// /// Get the bounds for a specific child.

// DIV-C0676-L4419
// /// Update [ScrollHandleState]'s active item for scrolling to in prepaint

// DIV-C0677-L4428
// /// Update [ScrollHandleState]'s active item for scrolling to in prepaint

// DIV-C0678-L4429
// /// This scrolls the minimal amount to ensure that the child is the first visible element

// DIV-C0679-L4438
// /// Scrolls the minimal amount to either ensure that the child is

// DIV-C0680-L4439
// /// fully visible or the top element of the view depends on the

// DIV-C0681-L4440
// /// scroll strategy

// DIV-C0682-L4489
// /// Scrolls to the bottom.

// DIV-C0683-L4495
// /// Set the offset explicitly. The offset is the distance from the top left of the

// DIV-C0684-L4496
// /// parent container to the top left of the first child.

// DIV-C0685-L4497
// /// As you scroll further down the offset becomes more negative.

// DIV-C0686-L4503
// /// Get the logical scroll top, based on a child index and a pixel offset.

// DIV-C0687-L4518
// /// Get the logical scroll bottom, based on a child index and a pixel offset.

// DIV-C0688-L4533
// /// Get the count of children for scrollable item.
