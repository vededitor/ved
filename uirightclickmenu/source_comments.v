module uirightclickmenu

/// anchor defines which corner of the menu to anchor to the attachment point
/// (by default the cursor position, but see attach)
/// attach defines which corner of the handle to attach the menu's anchor to
/// Creates a [`RightClickMenu`]
// Since menus are rendered in a deferred fashion, their focus handles are
// not linked in the dispatch tree until after the deferred draw callback
// runs. We need to wait for that to happen before focusing it, so that
// calling `contains_focused` on the parent's focus handle returns `true`
// when the menu is focused. This prevents the pane's tab bar buttons from
// flickering when opening menus.
