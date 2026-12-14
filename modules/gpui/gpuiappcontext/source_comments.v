// SPDX-License-Identifier: Apache-2.0
module gpuiappcontext

// Source documentation retained alongside the V callback/lease adapters.
// context.rs:L19
/// The app context, with specialized behavior for the given entity.
// context.rs:L44
/// The entity id of the entity backing this context.
// context.rs:L49
/// Returns a handle to the entity belonging to this context.
// context.rs:L56
/// Returns a weak handle to the entity belonging to this context.
// context.rs:L61
/// Arranges for the given function to be called whenever [`Context::notify`] is
// context.rs:L62
/// called with the given entity.
// context.rs:L78
/// Observe changes to ourselves
// context.rs:L92
/// Subscribe to an event type from another entity
// context.rs:L110
/// Subscribe to an event type from ourself
// context.rs:L125
/// Register a callback to be invoked when GPUI releases this entity.
// context.rs:L139
/// Register a callback to be run on the release of another entity
// context.rs:L162
/// Register a callback to for updates to the given global
// context.rs:L179
/// Register a callback to be invoked when the application is about to restart.
// context.rs:L193
/// Arrange for the given function to be invoked whenever the application is quit.
// context.rs:L194
/// The future returned from this callback will be polled for up to [crate::SHUTDOWN_TIMEOUT] until the app fully quits.
// context.rs:L215
/// Tell GPUI that this entity has changed and observers of it should be notified.
// context.rs:L220
/// Spawn the future returned by the given function.
// context.rs:L221
/// The function is provided a weak handle to the entity owned by this context and a context that can be held across await points.
// context.rs:L222
/// The returned task must be held or detached.
// context.rs:L235
/// Convenience method for accessing view state in an event callback.
// context.rs:L236
///
// context.rs:L237
/// Many GPUI callbacks take the form of `Fn(&E, &mut Window, &mut App)`,
// context.rs:L238
/// but it's often useful to be able to access view state in these
// context.rs:L239
/// callbacks. This method provides a convenient way to do so.
// context.rs:L253
/// Convenience method for producing view state in a closure.
// context.rs:L254
/// See `listener` for more details.
// context.rs:L265
/// Run something using this entity and cx, when the returned struct is dropped
// context.rs:L277
/// Focus the given view in the given window. View type is required to implement Focusable.
// context.rs:L282
/// Sets a given callback to be run on the next frame.
// context.rs:L294
/// Schedules the given function to be run at the end of the current effect cycle, allowing entities
// context.rs:L295
/// that are currently on the stack to be returned to the app.
// context.rs:L311
/// Observe another entity for changes to its state, as tracked by [`Context::notify`].
// context.rs:L333
/// Subscribe to events emitted by another entity.
// context.rs:L334
/// The entity to which you're subscribing must implement the [`EventEmitter`] trait.
// context.rs:L335
/// The callback will be invoked with a reference to the current view, a handle to the emitting `Entity`, the event, a mutable reference to the `Window`, and the context for the entity.
// context.rs:L361
/// Register a callback to be invoked when the view is released.
// context.rs:L362
///
// context.rs:L363
/// The callback receives a handle to the view's window. This handle may be
// context.rs:L364
/// invalid, if the window was closed before the view was released.
// context.rs:L374
/// Register a callback to be invoked when the given Entity is released.
// context.rs:L396
/// Register a callback to be invoked when the window is resized.
// context.rs:L409
/// Register a callback to be invoked when the window is activated or deactivated.
// context.rs:L424
/// Registers a callback to be invoked when the window's visibility changes
// context.rs:L425
/// (see [`WindowVisibility`]).
// context.rs:L440
/// Registers a callback to be invoked when the window appearance changes.
// context.rs:L455
/// Registers a callback invoked when the window moves to another display
// context.rs:L456
/// or its display's refresh interval changes. See
// context.rs:L457
/// [`Window::observe_window_display`].
// context.rs:L470
/// Registers a callback to be invoked when the window button layout changes.
// context.rs:L485
/// Registers a callback for [`App::observe_keystrokes`] that updates this entity.
// context.rs:L502
/// Register a callback to be invoked when the window's pending input changes.
// context.rs:L517
/// Register a listener to be called when the given focus handle receives focus.
// context.rs:L518
/// Returns a subscription and persists until the subscription is dropped.
// context.rs:L542
/// Register a listener to be called when the given focus handle or one of its descendants receives focus.
// context.rs:L543
/// This does not fire if the given focus handle - or one of its descendants - was previously focused.
// context.rs:L544
/// Returns a subscription and persists until the subscription is dropped.
// context.rs:L566
/// Register a listener to be called when the given focus handle loses focus.
// context.rs:L567
/// Returns a subscription and persists until the subscription is dropped.
// context.rs:L591
/// Register a listener to be called when nothing in the window has focus.
// context.rs:L592
/// This typically happens when the node that was focused is removed from the tree,
// context.rs:L593
/// and this callback lets you chose a default place to restore the users focus.
// context.rs:L594
/// Returns a subscription and persists until the subscription is dropped.
// context.rs:L612
/// Register a listener to be called when the given focus handle or one of its descendants loses focus.
// context.rs:L613
/// Returns a subscription and persists until the subscription is dropped.
// context.rs:L643
/// Schedule a future to be run asynchronously.
// context.rs:L644
/// The given callback is invoked with a [`WeakEntity<V>`] to avoid leaking the entity for a long-running process.
// context.rs:L645
/// It's also given an [`AsyncWindowContext`], which can be used to access the state of the entity across await points.
// context.rs:L646
/// The returned future will be polled on the main thread.
// context.rs:L658
/// Schedule a future to be run asynchronously with the given priority.
// context.rs:L659
/// The given callback is invoked with a [`WeakEntity<V>`] to avoid leaking the entity for a long-running process.
// context.rs:L660
/// It's also given an [`AsyncWindowContext`], which can be used to access the state of the entity across await points.
// context.rs:L661
/// The returned future will be polled on the main thread.
// context.rs:L678
/// Register a callback to be invoked when the given global state changes.
// context.rs:L689
// If the entity has been dropped, remove this observer.
// context.rs:L693
// If the window is unavailable (e.g. temporarily taken during a
// context.rs:L694
// nested update, or already closed), skip this notification but
// context.rs:L695
// keep the observer alive so it can fire on future changes.
// context.rs:L708
/// Register a callback to be invoked when the given Action type is dispatched to the window.
// context.rs:L725
/// Move focus to the current view, assuming it implements [`Focusable`].
// context.rs:L738
/// Emit an event of the specified type, which can be handled by other entities that have subscribed via `subscribe` methods on their respective contexts.
