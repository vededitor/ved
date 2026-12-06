// SPDX-License-Identifier: Apache-2.0
module gpuiinput

// Original production comments from the pinned Rust source.
/// Implement this trait to allow views to handle textual input when implementing an editor, field, etc.
///
/// Once your view implements this trait, you can use it to construct an [`ElementInputHandler<V>`].
/// This input handler can then be assigned during paint by calling [`Window::handle_input`].
///
/// Dismissing the software keyboard can leave the component focused. Call
/// [`Window::request_virtual_keyboard`] from an editing gesture, such as tapping
/// the field, to reopen it; repainting alone should not undo a dismissal.
///
/// After application-driven edits or selection changes, also call
/// [`Window::notify_text_input_changed`] or [`Window::notify_text_selection_changed`]
/// so native text services can invalidate their state.
///
/// UIKit text input also needs `text_length_utf16` (or a bounded
/// `text_input_editable_range`) and native selection updates through
/// `set_selected_text_range`. Supply `selection_bounds_for_range` for native
/// selection rectangles; it should return line/run fragments in one batch.
///
/// See [`InputHandler`] for details on how to implement each method.
/// See [`InputHandler::text_for_range`] for details
/// See [`InputHandler::selected_text_range`] for details
/// See [`InputHandler::marked_text_range`] for details
/// See [`InputHandler::unmark_text`] for details
/// See [`InputHandler::paste`] for details
/// See [`InputHandler::replace_text_in_range`] for details
/// See [`InputHandler::replace_and_mark_text_in_range`] for details
/// See [`InputHandler::bounds_for_range`] for details
/// See [`InputHandler::selection_bounds_for_range`] for details.
/// See [`InputHandler::character_index_for_point`] for details
/// See [`InputHandler::set_selected_text_range`] for details
/// See [`InputHandler::text_length_utf16`] for details
/// See [`InputHandler::accepts_text_input`] for details
/// See [`InputHandler::text_input_configuration`] for details
/// See [`InputHandler::text_input_editable_range`] for details
/// The canonical implementation of [`crate::PlatformInputHandler`]. Call [`Window::handle_input`]
/// with an instance during your element's paint.
/// Used in [`Element::paint`][element_paint] with the element's bounds, a `Window`, and a `App` context.
///
/// [element_paint]: crate::Element::paint
