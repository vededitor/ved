// SPDX-License-Identifier: Apache-2.0
// Original production documentation and rationale from crates/gpui/src/window/native_view.rs.
// V implementations and adapter contracts preserve the referenced behavior.
module gpuinativeview

// Original source line 18
/// Identifies a [`NativeView`] within its window.

// Original source line 24
/// Makes an ID for a test that needs one without a window to attach a view to.

// Original source line 30
/// A view owned by the platform's UI toolkit, shown inside a GPUI window.

// Original source line 31
///

// Original source line 32
/// Only macOS shows native views so far, where the view is an `NSView`.

// Original source line 33
/// [`NativeView::new`] fails on every other platform.

// Original source line 34
///

// Original source line 35
/// The view is composited beneath the window's GPUI content and shows through

// Original source line 36
/// wherever this handle is used as an element, so elements painted after it

// Original source line 37
/// cover it like they would cover any other element. The view is treated as

// Original source line 38
/// opaque, and is not affected by element opacity or transformations.

// Original source line 39
///

// Original source line 40
/// Mouse input over the view goes to the view, and to nothing behind it,

// Original source line 41
/// wherever no element painted after the view takes mouse input. An element

// Original source line 42
/// that is only drawn over the view covers it without taking its mouse input. The window's own content is still told of a mouse press

// Original source line 43
/// there, as a press outside every element. An element behind the view hears

// Original source line 44
/// no mouse moves while the pointer is over it, so follow a drag that can cross

// Original source line 45
/// the view with `on_drag_move`, or with an element in front of the view.

// Original source line 46
///

// Original source line 47
/// The view takes keyboard input directly from the platform while its

// Original source line 48
/// [`FocusHandle`] is focused, which a click on the view does, as can an

// Original source line 49
/// assistive technology such as VoiceOver moving its cursor into the view.

// Original source line 50
/// A key the view doesn't use is then dispatched from the view's element like

// Original source line 51
/// any other key press, so key bindings apply to what the view leaves.

// Original source line 52
///

// Original source line 53
/// Two kinds of key reach key bindings before the view. Bindings for actions

// Original source line 54
/// passed to [`reserve_action`](Self::reserve_action) apply first, and their

// Original source line 55
/// keys never reach the view. A key held with Command or Control is offered to

// Original source line 56
/// the view as a key equivalent, which is how a web view takes it; a view that

// Original source line 57
/// only takes such keys as ordinary key presses, as AppKit's text views do,

// Original source line 58
/// gets one after key bindings have had it.

// Original source line 59
///

// Original source line 60
/// The view may take a moment to leave a key, so the keys of any other

// Original source line 61
/// multi-key binding can reach the view when they are typed quickly.

// Original source line 62
///

// Original source line 63
/// The view stays attached to the window it was created in, hidden when it

// Original source line 64
/// isn't painted, until the last clone of this handle is dropped. Painted more

// Original source line 65
/// than once in a frame, it shows only where it was painted first. It shows

// Original source line 66
/// nothing as an element of any other window, so showing the same platform

// Original source line 67
/// view in another window takes dropping this handle and creating one there.

// Original source line 76
/// The hitbox of the occurrence that shows the view, which is the one

// Original source line 77
/// painted first in a frame that paints the view more than once.

// Original source line 84
/// Attaches a platform view to the window.

// Original source line 85
///

// Original source line 86
/// # Errors

// Original source line 87
///

// Original source line 88
/// Fails on platforms that cannot composite native views, which is every

// Original source line 89
/// platform but macOS for now.

// Original source line 90
///

// Original source line 91
/// # Safety

// Original source line 92
///

// Original source line 93
/// `view` must point to a live view of the kind the window's platform

// Original source line 94
/// embeds, which is an `NSView` on macOS, and that view must not be in

// Original source line 95
/// another view hierarchy.

// Original source line 96
///

// Original source line 97
/// GPUI retains the view and puts it inside a view of its own, until the

// Original source line 98
/// last clone of the returned handle is dropped. Until then GPUI decides the

// Original source line 99
/// view's frame, whether it is hidden, and its order among the window's other

// Original source line 100
/// views, so the caller must leave those alone and must not move the view to

// Original source line 101
/// another superview.

// Original source line 104
// SAFETY: The caller upholds the platform's requirements for `view`.

// Original source line 123
/// Sets the color shown where the view has not caught up with its element.

// Original source line 124
///

// Original source line 125
/// The platform moves the view through its own compositor, so for a frame

// Original source line 126
/// or two after its element moves or resizes, part of the element can be

// Original source line 127
/// uncovered. A color close to the view's own background hides that. A

// Original source line 128
/// window showing several native views uses the color of the one painted

// Original source line 129
/// last.

// Original source line 135
// The color is part of what the element paints.

// Original source line 142
/// Makes key bindings for `A` apply before the view sees the key.

// Original source line 143
///

// Original source line 144
/// The view otherwise sees every key first and can keep any of them, so

// Original source line 145
/// this is for the few bindings that must work whatever the view shows.

// Original source line 146
/// The view never sees a key that such a binding starts with, even when the

// Original source line 147
/// rest of the binding's keys don't follow.

// Original source line 177
/// `None` in a window other than the one the view is attached to.

// Original source line 214
// The view is only where it is painted first, so a later occurrence

// Original source line 215
// must not keep mouse input from what is behind it. It still has a

// Original source line 216
// hitbox, which becomes the view's if a frame reuses this occurrence

// Original source line 217
// after the first one has gone. An occurrence that is clipped away

// Original source line 218
// paints nothing, and doesn't count as the first.

// Original source line 268
/// Tells the platform which native view, if any, the focused handle belongs to.

// Original source line 280
/// Ends an unfinished composition in the window's own content when keyboard

// Original source line 281
/// input is about to move to a native view.

// Original source line 282
///

// Original source line 283
/// The platform also asks for this as its own view loses keyboard input, but

// Original source line 284
/// that request needs the app, which is already borrowed when focus is moved

// Original source line 285
/// from inside an update. The entity being updated may also be the one that

// Original source line 286
/// holds the composition, so this waits for the update to end.

// Original source line 311
/// The native view that a mouse event at this position reaches, if no

// Original source line 312
/// GPUI hitbox is above it there.

// Original source line 324
/// Dispatches a key press that the focused native view has not seen yet, if

// Original source line 325
/// it continues a pending binding or is bound to an action the view reserved.

// Original source line 359
// The first key of a longer binding is reserved too, or the view

// Original source line 360
// could keep that key and the binding would never begin.

// Original source line 368
// The pending binding ends here, as it would in the window's own

// Original source line 369
// content. Left pending, it would be completed by a later key even

// Original source line 370
// after the view had used this one.

// Original source line 374
// The key is left for the view like any other. Dispatching it here

// Original source line 375
// as well would dispatch it twice when the view then leaves it.

// Original source line 378
// The key is GPUI's whether or not anything acts on it. Leaving it to

// Original source line 379
// the view as well would have it dispatched again when the view left it.

// Original source line 384
/// Focuses the handle of a native view that the platform gave keyboard input to.
