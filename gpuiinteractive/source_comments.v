// SPDX-License-Identifier: Apache-2.0
module gpuiinteractive

// Original source comments, preserved with their Rust line identities.
// Rust line 8
/// An event from a platform input source.
// Rust line 10
/// Convert this event into the platform input enum.
// Rust line 14
/// A key event from the platform.
// Rust line 17
/// A mouse event from the platform.
// Rust line 20
/// A gesture event from the platform.
// Rust line 23
/// The key down event equivalent for the platform.
// Rust line 26
/// The keystroke that was generated.
// Rust line 29
/// Whether the key is currently held down.
// Rust line 32
/// Whether to prefer character input over keybindings for this keystroke.
// Rust line 33
/// In some cases, like AltGr on Windows, modifiers are significant for character input.
// Rust line 45
/// The key up event equivalent for the platform.
// Rust line 48
/// The keystroke that was released.
// Rust line 60
/// The modifiers changed event equivalent for the platform.
// Rust line 63
/// The new state of the modifier keys
// Rust line 65
/// The new state of the capslock key
// Rust line 85
/// The phase of a touch motion event.
// Rust line 86
/// Based on the winit enum of the same name.
// Rust line 89
/// The touch started.
// Rust line 91
/// The touch event is moving.
// Rust line 94
/// The touch phase has ended
// Rust line 96
/// The touch was cancelled: the system took it and it will not end
// Rust line 97
/// normally. Consumers must fully unwind any in-progress interaction,
// Rust line 98
/// treating the touch as if it never committed.
// Rust line 102
/// Identifies one touch (finger or stylus contact) for its lifetime, from
// Rust line 103
/// [`TouchPhase::Started`] through [`TouchPhase::Ended`] or
// Rust line 104
/// [`TouchPhase::Cancelled`].
// Rust line 105
///
// Rust line 106
/// The value is opaque and assigned by the platform. A platform window must
// Rust line 107
/// not reuse an identifier for a later touch.
// Rust line 111
/// A raw touch event from the platform.
// Rust line 112
///
// Rust line 113
///
// Rust line 114
/// Dispatch contract (core implementation pending): a touch is hit-tested
// Rust line 115
/// once, at [`TouchPhase::Started`], occlusion-aware; all subsequent events
// Rust line 116
/// for the same [`TouchId`] are delivered to the elements under the starting
// Rust line 117
/// position, even after the touch moves outside them.
// Rust line 120
/// Which touch this event belongs to.
// Rust line 122
/// The phase of the touch.
// Rust line 124
/// The position of the touch in window coordinates.
// Rust line 126
/// Where the platform predicts the touch will be roughly one frame from
// Rust line 127
/// now, in the same coordinate space as `position`, when the platform
// Rust line 128
/// offers a prediction for a [`TouchPhase::Moved`] event.
// Rust line 129
///
// Rust line 130
/// Best-effort latency compensation only: it may influence how far a
// Rust line 131
/// recognized pan scrolls within a frame, but never hit testing, gesture
// Rust line 132
/// classification, or velocity estimation, and any error it introduces
// Rust line 133
/// must be corrected by later events for the same touch.
// Rust line 135
/// Normalized touch force in `0.0..=1.0`, if the hardware reports it.
// Rust line 146
/// A mouse down event from the platform
// Rust line 149
/// Which mouse button was pressed.
// Rust line 152
/// The position of the mouse on the window.
// Rust line 155
/// The modifiers that were held down when the mouse was pressed.
// Rust line 158
/// The number of times the button has been clicked.
// Rust line 161
/// Whether this is the first, focusing click.
// Rust line 174
/// Returns true if this mouse up event should focus the element.
// Rust line 183
/// A mouse up event from the platform
// Rust line 186
/// Which mouse button was released.
// Rust line 189
/// The position of the mouse on the window.
// Rust line 192
/// The modifiers that were held down when the mouse was released.
// Rust line 195
/// The number of times the button has been clicked.
// Rust line 209
/// Returns true if this mouse up event should focus the element.
// Rust line 218
/// A click event, generated when a mouse button is pressed and released.
// Rust line 221
/// The mouse event when the button was pressed.
// Rust line 224
/// The mouse event when the button was released.
// Rust line 228
/// The stage of a pressure click event.
// Rust line 231
/// No pressure.
// Rust line 234
/// Normal click pressure.
// Rust line 236
/// High pressure, enough to trigger a force click.
// Rust line 240
/// A mouse pressure event from the platform. Generated when a force-sensitive trackpad is pressed hard.
// Rust line 241
/// Currently only implemented for macOS trackpads.
// Rust line 244
/// Pressure of the current stage as a float between 0 and 1
// Rust line 246
/// The pressure stage of the event.
// Rust line 248
/// The position of the mouse on the window.
// Rust line 250
/// The modifiers that were held down when the mouse pressure changed.
// Rust line 262
/// A click event that was generated by a keyboard button being pressed and released.
// Rust line 265
/// The keyboard button that was pressed to trigger the click.
// Rust line 268
/// The bounds of the element that was clicked.
// Rust line 272
/// A click event that was generated by a recognized tap gesture on a touch
// Rust line 273
/// screen.
// Rust line 276
/// The position of the tap in window coordinates.
// Rust line 278
/// The number of consecutive taps at this location (double tap = 2),
// Rust line 279
/// analogous to the mouse `click_count`.
// Rust line 281
/// Whether this was a long press rather than a tap. Long presses are
// Rust line 282
/// touch's secondary activation: they are delivered to aux-click
// Rust line 283
/// listeners alongside right clicks, not to primary click listeners.
// Rust line 287
/// A click event, generated when a mouse button or keyboard button is pressed and released,
// Rust line 288
/// or when a tap gesture is recognized on a touch screen.
// Rust line 291
/// A click event trigger by a mouse button being pressed and released.
// Rust line 293
/// A click event trigger by a keyboard button being pressed and released.
// Rust line 295
/// A click event triggered by a recognized tap gesture on a touch screen.
// Rust line 306
/// Returns the modifiers that were held during the click event
// Rust line 307
///
// Rust line 308
/// `Keyboard`: The keyboard click events never have modifiers.
// Rust line 309
/// `Mouse`: Modifiers that were held during the mouse key up event.
// Rust line 312
// Click events are only generated from keyboard events _without any modifiers_, so we know the modifiers are always Default
// Rust line 314
// Click events on the web only reflect the modifiers for the keyup event,
// Rust line 315
// tested via observing the behavior of the `ClickEvent.shiftKey` field in Chrome 138
// Rust line 316
// under various combinations of modifiers and keyUp / keyDown events.
// Rust line 318
// Touch screens have no modifier keys.
// Rust line 323
/// Returns the position of the click event
// Rust line 324
///
// Rust line 325
/// `Keyboard`: The bottom left corner of the clicked hitbox
// Rust line 326
/// `Mouse`: The position of the mouse when the button was released.
// Rust line 327
/// `Touch`: The position of the tap.
// Rust line 336
/// Returns the mouse position of the click event
// Rust line 337
///
// Rust line 338
/// `Keyboard`: None
// Rust line 339
/// `Mouse`: The position of the mouse when the button was released.
// Rust line 340
/// `Touch`: None, touches are not mouse input and there is no cursor.
// Rust line 349
/// Returns if this was a right click
// Rust line 350
///
// Rust line 351
/// `Keyboard`: false
// Rust line 352
/// `Mouse`: Whether the right button was pressed and released
// Rust line 363
/// Returns if this was a middle click
// Rust line 364
///
// Rust line 365
/// `Keyboard`: false
// Rust line 366
/// `Mouse`: Whether the middle button was pressed and released
// Rust line 377
/// Returns whether the click is a secondary activation, i.e. a context
// Rust line 378
/// menu trigger: a right click from a mouse (macOS ctrl-clicks arrive
// Rust line 379
/// already converted to right clicks by the platform layer), or a long
// Rust line 380
/// press on a touch screen.
// Rust line 391
/// Returns whether the click was a standard click
// Rust line 392
///
// Rust line 393
/// `Keyboard`: Always true
// Rust line 394
/// `Mouse`: Left button pressed and released
// Rust line 395
/// `Touch`: A tap, but not a long press
// Rust line 406
/// Returns whether the click focused the element
// Rust line 407
///
// Rust line 408
/// `Keyboard`: false, keyboard clicks only work if an element is already focused
// Rust line 409
/// `Mouse`: Whether this was the first focusing click
// Rust line 410
/// `Touch`: false, mobile windows are already active when tappable
// Rust line 419
/// Returns the click count of the click event
// Rust line 420
///
// Rust line 421
/// `Keyboard`: Always 1
// Rust line 422
/// `Mouse`: Count of clicks from MouseUpEvent
// Rust line 423
/// `Touch`: Count of consecutive taps
// Rust line 432
/// Returns whether the click event is generated by a keyboard event
// Rust line 441
/// An enum representing the keyboard button that was pressed for a click event.
// Rust line 444
/// Enter key was clicked
// Rust line 447
/// Space key was clicked
// Rust line 451
/// An enum representing the mouse button that was pressed.
// Rust line 454
/// The left mouse button.
// Rust line 458
/// The right mouse button.
// Rust line 461
/// The middle mouse button.
// Rust line 464
/// A navigation button, such as back or forward.
// Rust line 469
/// Get all the mouse buttons in a list.
// Rust line 481
/// A navigation direction, such as back or forward.
// Rust line 484
/// The back button.
// Rust line 488
/// The forward button.
// Rust line 492
/// A mouse move event from the platform.
// Rust line 495
/// The position of the mouse on the window.
// Rust line 498
/// The mouse button that was pressed, if any.
// Rust line 501
/// The modifiers that were held down when the mouse was moved.
// Rust line 514
/// Returns true if the left mouse button is currently held down.
// Rust line 520
/// One step of scrolling from a mouse wheel, trackpad, or touch pan.
// Rust line 523
/// The position the scroll targets. For touch pans this is where the pan
// Rust line 524
/// started, so the whole gesture stays with the container it began on.
// Rust line 527
/// The change in scroll position for this event.
// Rust line 530
/// The modifiers that were held down when the scroll happened.
// Rust line 533
/// The phase of the scroll gesture.
// Rust line 536
/// The kind of input that produced this scroll.
// Rust line 540
/// The former name of [`ScrollEvent`].
// Rust line 544
/// The kind of input that produced a [`ScrollEvent`].
// Rust line 547
/// A scroll the platform reported from a pointing device, such as a mouse
// Rust line 548
/// wheel or a trackpad. [`ScrollDelta::precise`] tells continuous devices
// Rust line 549
/// apart from wheel notches.
// Rust line 552
/// A pan of a finger on a touchscreen, recognized by GPUI, including the
// Rust line 553
/// momentum GPUI synthesizes after the finger lifts.
// Rust line 573
/// The scroll delta for a [`ScrollEvent`].
// Rust line 576
/// An exact scroll delta in pixels.
// Rust line 578
/// An inexact scroll delta in lines.
// Rust line 588
/// A pinch gesture event from the platform, generated when the user performs
// Rust line 589
/// a pinch-to-zoom gesture (typically on a trackpad).
// Rust line 590
///
// Rust line 593
/// The position of the pinch center on the window.
// Rust line 596
/// The zoom delta for this event.
// Rust line 597
/// Positive values indicate zooming in, negative values indicate zooming out.
// Rust line 598
/// For example, 0.1 represents a 10% zoom increase.
// Rust line 601
/// The modifiers that were held down during the pinch gesture.
// Rust line 604
/// The phase of the pinch gesture.
// Rust line 626
/// Returns true if this is a precise scroll delta in pixels.
// Rust line 634
/// Converts this scroll event into exact pixels.
// Rust line 642
/// Combines two scroll deltas into one.
// Rust line 643
/// If the signs of the deltas are the same (both positive or both negative),
// Rust line 644
/// the deltas are added together. If the signs are opposite, the second delta
// Rust line 645
/// (other) is used, effectively overriding the first delta.
// Rust line 685
/// A mouse exit event from the platform, generated when the mouse leaves the window.
// Rust line 688
/// The position of the mouse relative to the window.
// Rust line 690
/// The mouse button that was pressed, if any.
// Rust line 692
/// The modifiers that were held down when the mouse was moved.
// Rust line 713
/// A collection of paths from the platform, such as from a file drop.
// Rust line 718
/// Convert this collection of paths into a slice.
// Rust line 724
/// Data offered to the platform when an internal drag leaves the window and is
// Rust line 725
/// promoted to a native drag session.
// Rust line 728
/// Real on-disk paths, handed to the platform as an outbound file drag.
// Rust line 732
/// Paths handed to the platform for a native file drag. Directory metadata is
// Rust line 733
/// provided by the caller to avoid querying it when the platform drag starts.
// Rust line 738
/// Creates a native file-drag payload from paths paired with whether each path is a directory.
// Rust line 743
/// The dragged paths, each paired with whether it is a directory.
// Rust line 751
// the platform will render icons for the dragged files
// Rust line 756
/// A file drop event from the platform, generated when files are dragged and dropped onto the window.
// Rust line 759
/// The files have entered the window.
// Rust line 761
/// The position of the mouse relative to the window.
// Rust line 763
/// The paths of the files that are being dragged.
// Rust line 766
/// The files are being dragged over the window
// Rust line 768
/// The position of the mouse relative to the window.
// Rust line 771
/// The files have been dropped onto the window.
// Rust line 773
/// The position of the mouse relative to the window.
// Rust line 776
/// The user has stopped dragging the files over the window.
// Rust line 778
/// The platform-owned drag session has ended.
// Rust line 790
/// An enum corresponding to all kinds of platform input events.
// Rust line 793
/// A key was pressed.
// Rust line 795
/// A key was released.
// Rust line 797
/// The keyboard modifiers were changed.
// Rust line 799
/// The mouse was pressed.
// Rust line 801
/// The mouse was released.
// Rust line 803
/// Mouse pressure.
// Rust line 805
/// The mouse was moved.
// Rust line 807
/// The mouse exited the window.
// Rust line 809
/// A mouse wheel or trackpad scrolled. Touch pans reach the window as
// Rust line 810
/// [`PlatformInput::Touch`] and are recognized into scrolls by GPUI.
// Rust line 812
/// A pinch gesture was performed.
// Rust line 814
/// A long-press gesture recognized from touch input.
// Rust line 816
/// A direct touch drag claimed by an element.
// Rust line 818
/// A back-navigation gesture recognized by the platform.
// Rust line 820
/// Files were dragged and dropped onto the window.
// Rust line 822
/// A raw touch event on a touch screen.
// Rust line 867
/// A short static name for this input's variant, for diagnostics and
// Rust line 868
/// telemetry.
// Rust line 889
/// Returns the touch event contained in this input, if any.
