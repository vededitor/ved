// SPDX-License-Identifier: Apache-2.0
module keydispatch

// Original API examples below document the Rust integration points. Their V
// equivalents are new_listener/on_action/set_key_context and a Services adapter.

// Source line 1.
//! KeyDispatch is where GPUI deals with binding actions to key events.

// Source line 2.
//!

// Source line 3.
//! The key pieces to making a key binding work are to define an action,

// Source line 4.
//! implement a method that takes that action as a type parameter,

// Source line 5.
//! and then to register the action during render on a focused node

// Source line 6.
//! with a keymap context:

// Source line 7.
//!

// Source line 8.
//! ```ignore

// Source line 9.
//! actions!(editor,[Undo, Redo]);

// Source line 10.
//!

// Source line 11.
//! impl Editor {

// Source line 12.
//!   fn undo(&mut self, _: &Undo, _window: &mut Window, _cx: &mut Context<Self>) { ... }

// Source line 13.
//!   fn redo(&mut self, _: &Redo, _window: &mut Window, _cx: &mut Context<Self>) { ... }

// Source line 14.
//! }

// Source line 15.
//!

// Source line 16.
//! impl Render for Editor {

// Source line 17.
//!   fn render(&mut self, window: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {

// Source line 18.
//!     div()

// Source line 19.
//!       .track_focus(&self.focus_handle(cx))

// Source line 20.
//!       .key_context("Editor")

// Source line 21.
//!       .on_action(cx.listener(Editor::undo))

// Source line 22.
//!       .on_action(cx.listener(Editor::redo))

// Source line 23.
//!     ...

// Source line 24.
//!    }

// Source line 25.
//! }

// Source line 26.
//!```

// Source line 27.
//!

// Source line 28.
//! The keybindings themselves are managed independently by calling cx.bind_keys().

// Source line 29.
//! (Though mostly when developing Zed itself, you just need to add a new line to

// Source line 30.
//!  assets/keymaps/default-{platform}.json).

// Source line 31.
//!

// Source line 32.
//! ```ignore

// Source line 33.
//! cx.bind_keys([

// Source line 34.
//!   KeyBinding::new("cmd-z", Editor::undo, Some("Editor")),

// Source line 35.
//!   KeyBinding::new("cmd-shift-z", Editor::redo, Some("Editor")),

// Source line 36.
//! ])

// Source line 37.
//! ```

// Source line 38.
//!

// Source line 39.
//! With all of this in place, GPUI will ensure that if you have an Editor that contains

// Source line 40.
//! the focus, hitting cmd-z will Undo.

// Source line 41.
//!

// Source line 42.
//! In real apps, it is a little more complicated than this, because typically you have

// Source line 43.
//! several nested views that each register keyboard handlers. In this case action matching

// Source line 44.
//! bubbles up from the bottom. For example in Zed, the Workspace is the top-level view, which contains Pane's, which contain Editors. If there are conflicting keybindings defined

// Source line 45.
//! then the Editor's bindings take precedence over the Pane's bindings, which take precedence over the Workspace.

// Source line 46.
//!

// Source line 47.
//! In GPUI, keybindings are not limited to just single keystrokes, you can define

// Source line 48.
//! sequences by separating the keys with a space:

// Source line 49.
//!

// Source line 50.
//!  KeyBinding::new("cmd-k left", pane::SplitLeft, Some("Pane"))

// Source line 66.
/// ID of a node within `DispatchTree`. Note that these are **not** stable between frames, and so a

// Source line 67.
/// `DispatchNodeId` should only be used with the `DispatchTree` that provided it.

// Source line 370.
// Intentionally silence these errors without logging.

// Source line 371.
// If an action cannot be built by default, it's not available.

// Source line 396.
/// Returns key bindings that invoke an action on the currently focused element. Bindings are

// Source line 397.
/// returned in the order they were added. For display, the last binding should take precedence.

// Source line 398.
///

// Source line 399.
/// Bindings are only included if they are the highest precedence match for their keystrokes, so

// Source line 400.
/// shadowed bindings are not included.

// Source line 406.
// Ideally this would return a `DoubleEndedIterator` to avoid `highest_precedence_*`

// Source line 407.
// methods, but this can't be done very cleanly since keymap must be borrowed.

// Source line 418.
/// Returns the highest precedence binding for the given action and context stack. This is the

// Source line 419.
/// same as the last result of `bindings_for_action`, but more efficient than getting all bindings.

// Source line 465.
/// Find the bindings that can follow the current input sequence.

// Source line 476.
/// dispatch_key processes the keystroke

// Source line 477.
/// input should be set to the value of `pending` from the previous call to dispatch_key.

// Source line 478.
/// This returns three instructions to the input handler:

// Source line 479.
/// - bindings: any bindings to execute before processing this keystroke

// Source line 480.
/// - pending: the new set of pending keystrokes to store

// Source line 481.
/// - to_replay: any keystroke that had been pushed to pending, but are no-longer matched,

// Source line 482.
///   these should be replayed first.

// Source line 521.
/// If the user types a matching prefix of a binding and then waits for a timeout

// Source line 522.
/// flush_dispatch() converts any previously pending input to replay events.

// Source line 537.
/// Converts the longest prefix of input to a replay event and returns the rest.

// Source line 570.
// Reverse the path so it goes from the root to the focused node.

// Source line 584.
// Reverse the path so it goes from the root to the focused node.
