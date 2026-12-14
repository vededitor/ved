// SPDX-License-Identifier: Apache-2.0
module asynccontext

// All source documentation retained with source line identities.
// Rust source line 15.
/// An async-friendly version of [App] with a static lifetime so it can be held across `await` points in async code.
// Rust source line 16.
/// You're provided with an instance when calling [App::spawn], and you can also create one with [App::to_async].
// Rust source line 17.
///
// Rust source line 18.
/// Internally, this holds a weak reference to an `App`. Methods will panic if the app has been dropped,
// Rust source line 19.
/// but this should not happen in practice when using foreground tasks spawned via `cx.spawn()`,
// Rust source line 20.
/// as the executor checks if the app is alive before running each task.
// Rust source line 149.
/// Schedules all windows in the application to be redrawn.
// Rust source line 153.
// A direct call would leave the refresh effect queued, which cannot wake
// Rust source line 154.
// a platform render loop that has already parked.
// Rust source line 158.
/// Get an executor which can be used to spawn futures in the background.
// Rust source line 163.
/// Whether this app runs on the deterministic test scheduler. See
// Rust source line 164.
/// [`BackgroundExecutor::is_test`].
// Rust source line 169.
/// Get an executor which can be used to spawn futures in the foreground.
// Rust source line 174.
/// Invoke the given function in the context of the app, then flush any effects produced during its invocation.
// Rust source line 182.
/// Arrange for the given callback to be invoked whenever the given entity emits an event of a given type.
// Rust source line 183.
/// The callback is provided a handle to the emitting entity and a reference to the emitted event.
// Rust source line 198.
/// Open a window with the given options based on the root view returned by the given function.
// Rust source line 215.
/// Schedule a future to be polled in the foreground.
// Rust source line 228.
/// Determine whether global state of the specified type has been assigned.
// Rust source line 235.
/// Reads the global state of the specified type, passing it to the given callback.
// Rust source line 236.
///
// Rust source line 237.
/// Panics if no global state of the specified type has been assigned.
// Rust source line 245.
/// Reads the global state of the specified type, passing it to the given callback.
// Rust source line 246.
///
// Rust source line 247.
/// Similar to [`AsyncApp::read_global`], but returns an error instead of panicking
// Rust source line 257.
/// Reads the global state of the specified type, passing it to the given callback.
// Rust source line 258.
/// A default value is assigned if a global of this type has not yet been assigned.
// Rust source line 271.
/// A convenience method for [`App::update_global`](BorrowAppContext::update_global)
// Rust source line 272.
/// for updating the global state of the specified type.
// Rust source line 279.
/// Run something using this entity and cx, when the returned struct is dropped
// Rust source line 293.
/// A cloneable, owned handle to the application context,
// Rust source line 294.
/// composed with the window associated with the current task.
// Rust source line 308.
/// Get the handle of the window this context is associated with.
// Rust source line 313.
/// A convenience method for [`App::update_window`].
// Rust source line 321.
/// A convenience method for [`App::update_window`].
// Rust source line 331.
/// A convenience method for [`Window::on_next_frame`].
// Rust source line 338.
/// A convenience method for [`App::global`].
// Rust source line 347.
/// A convenience method for [`App::update_global`](BorrowAppContext::update_global).
// Rust source line 348.
/// for updating the global state of the specified type.
// Rust source line 361.
/// Schedule a future to be executed on the main thread. This is used for collecting
// Rust source line 362.
/// the results of background tasks and updating the UI.
// Rust source line 375.
/// Present a platform dialog.
// Rust source line 376.
/// The provided message will be presented, along with buttons for each answer.
// Rust source line 377.
/// When a button is clicked, the returned Receiver will receive the index of the clicked button.
