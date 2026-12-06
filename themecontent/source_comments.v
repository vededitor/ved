module themecontent

// Complete production source documentation. Field comments also accompany the generated declarations.
/// OpenType font features as a map of feature tag to value.
/// This is a content type that mirrors `gpui::FontFeatures` but without the Arc wrapper.
/// Values can be specified as booleans (true=1, false=0) or integers.
/// Settings for rendering text in UI and text buffers.
/// The default font size for text in the UI.
/// The name of a font to use for rendering in the UI.
/// The font fallbacks to use for rendering in the UI.
/// The OpenType features to enable for text in the UI.
/// The weight of the UI font in CSS units from 100 to 900.
/// The name of a font to use for rendering in text buffers.
/// The font fallbacks to use for rendering in text buffers.
/// The default font size for rendering in text buffers.
/// The weight of the editor font in CSS units from 100 to 900.
/// The buffer's line height.
/// The OpenType features to enable for rendering in text buffers.
/// The name of a font to use for agent responses in the agent panel. Falls back to the UI font if unset.
/// The font size for agent responses in the agent panel. Falls back to the UI font size if unset.
/// The name of a font to use for user messages in the agent panel. Falls back to the buffer font if unset.
/// The font size for user messages in the agent panel.
/// The name of a font to use for rendering Mermaid diagrams in the agent
/// panel and markdown preview. Falls back to the UI font if unset.
/// The name of the Zed theme to use.
/// The name of the icon theme to use.
/// UNSTABLE: Expect many elements to be broken.
///
// Controls the density of the UI.
/// How much to fade out unused code.
/// EXPERIMENTAL: Overrides for the current theme.
///
/// These values will override the ones on the current theme specified in `theme`.
/// Overrides per theme
///
/// These values will override the ones on the specified theme
/// A font size value in pixels, wrapping around `f32` for custom settings UI rendering.
/// Represents the selection of a theme, which can be either static or dynamic.
/// A static theme selection, represented by a single theme name.
/// A dynamic theme selection, which can change based the [ThemeMode].
/// The mode used to determine which theme to use.
/// The theme to use for light mode.
/// The theme to use for dark mode.
/// Represents the selection of an icon theme, which can be either static or dynamic.
/// A static icon theme selection, represented by a single icon theme name.
/// A dynamic icon theme selection, which can change based on the [`ThemeMode`].
/// The mode used to determine which theme to use.
/// The icon theme to use for light mode.
/// The icon theme to use for dark mode.
/// The mode use to select a theme.
///
/// `Light` and `Dark` will select their respective themes.
///
/// `System` will select the theme based on the system's appearance.
/// Use the specified `light` theme.
/// Use the specified `dark` theme.
/// Use the theme based on the system's appearance.
/// Specifies the density of the UI.
/// Note: This setting is still experimental. See [this tracking issue](https://github.com/zed-industries/zed/issues/18078)
/// A denser UI with tighter spacing and smaller elements.
/// The default UI density.
/// A looser UI with more spacing and larger elements.
/// The spacing ratio of a given density.
/// TODO: Standardize usage throughout the app or remove
/// Font family name.
/// The buffer's line height.
/// A less dense line height.
/// The default line height.
/// A custom line height, where 1.0 is the font's height. Must be at least 1.0.
/// The content of a serialized theme.
/// The styles for syntax nodes.
/// Theme name.
/// Icon Theme Name
/// Border color. Used for most borders, is usually a high contrast color.
/// Border color. Used for deemphasized borders, like a visual divider between two sections
/// Border color. Used for focused elements, like keyboard focused list item.
/// Border color. Used for selected elements, like an active search filter or selected checkbox.
/// Border color. Used for transparent borders. Used for placeholder borders when an element gains a border on state change.
/// Border color. Used for disabled elements, like a disabled input or button.
/// Background color. Used for elevated surfaces, like a context menu, popup, or dialog.
/// Background Color. Used for grounded surfaces like a panel or tab.
/// Background Color. Used for the app background and blank panels or windows.
/// Background Color. Used for the background of an element that should have a different background than the surface it's on.
///
/// Elements might include: Buttons, Inputs, Checkboxes, Radio Buttons...
///
/// For an element that should have the same background as the surface it's on, use `ghost_element_background`.
/// Background Color. Used for the hover state of an element that should have a different background than the surface it's on.
///
/// Hover states are triggered by the mouse entering an element, or a finger touching an element on a touch screen.
/// Background Color. Used for the active state of an element that should have a different background than the surface it's on.
///
/// Active states are triggered by the mouse button being pressed down on an element, or the Return button or other activator being pressed.
/// Background Color. Used for the selected state of an element that should have a different background than the surface it's on.
///
/// Selected states are triggered by the element being selected (or "activated") by the user.
///
/// This could include a selected checkbox, a toggleable button that is toggled on, etc.
/// Background Color. Used for the disabled state of an element that should have a different background than the surface it's on.
///
/// Disabled states are shown when a user cannot interact with an element, like a disabled button or input.
/// Background Color. Used for the background of selections in a UI element.
/// Background Color. Used for the area that shows where a dragged element will be dropped.
/// Border Color. Used for the border that shows where a dragged element will be dropped.
/// Used for the background of a ghost element that should have the same background as the surface it's on.
///
/// Elements might include: Buttons, Inputs, Checkboxes, Radio Buttons...
///
/// For an element that should have a different background than the surface it's on, use `element_background`.
/// Background Color. Used for the hover state of a ghost element that should have the same background as the surface it's on.
///
/// Hover states are triggered by the mouse entering an element, or a finger touching an element on a touch screen.
/// Background Color. Used for the active state of a ghost element that should have the same background as the surface it's on.
///
/// Active states are triggered by the mouse button being pressed down on an element, or the Return button or other activator being pressed.
/// Background Color. Used for the selected state of a ghost element that should have the same background as the surface it's on.
///
/// Selected states are triggered by the element being selected (or "activated") by the user.
///
/// This could include a selected checkbox, a toggleable button that is toggled on, etc.
/// Background Color. Used for the disabled state of a ghost element that should have the same background as the surface it's on.
///
/// Disabled states are shown when a user cannot interact with an element, like a disabled button or input.
/// Text Color. Default text color used for most text.
/// Text Color. Color of muted or deemphasized text. It is a subdued version of the standard text color.
/// Text Color. Color of the placeholder text typically shown in input fields to guide the user to enter valid data.
/// Text Color. Color used for text denoting disabled elements. Typically, the color is faded or grayed out to emphasize the disabled state.
/// Text Color. Color used for emphasis or highlighting certain text, like an active filter or a matched character in a search.
/// Fill Color. Used for the default fill color of an icon.
/// Fill Color. Used for the muted or deemphasized fill color of an icon.
///
/// This might be used to show an icon in an inactive pane, or to deemphasize a series of icons to give them less visual weight.
/// Fill Color. Used for the disabled fill color of an icon.
///
/// Disabled states are shown when a user cannot interact with an element, like a icon button.
/// Fill Color. Used for the placeholder fill color of an icon.
///
/// This might be used to show an icon in an input that disappears when the user enters text.
/// Fill Color. Used for the accent fill color of an icon.
///
/// This might be used to show when a toggleable icon button is selected.
/// Color used to accent some of the debuggers elements
/// Only accent breakpoint & breakpoint related symbols right now
/// The deprecated version of `scrollbar.thumb.background`.
///
/// Don't use this field.
/// The color of the scrollbar thumb.
/// The color of the scrollbar thumb when hovered over.
/// The color of the scrollbar thumb whilst being actively dragged.
/// The border color of the scrollbar thumb.
/// The background color of the scrollbar track.
/// The border color of the scrollbar track.
/// The color of the minimap thumb.
/// The color of the minimap thumb when hovered over.
/// The color of the minimap thumb whilst being actively dragged.
/// The border color of the minimap thumb.
/// Text color used for CodeLens items in the editor.
/// Background of active line of debugger
/// Text Color. Used for the text of the line number in the editor gutter.
/// Text Color. Used for the text of the line number in the editor gutter when the line is highlighted.
/// Text Color. Used for the text of the line number in the editor gutter when the line is hovered over.
/// Text Color. Used to mark invisible characters in the editor.
///
/// Example: spaces, tabs, carriage returns, etc.
/// Read-access of a symbol, like reading a variable.
///
/// A document highlight is a range inside a text document which deserves
/// special attention. Usually a document highlight is visualized by changing
/// the background color of its range.
/// Read-access of a symbol, like reading a variable.
///
/// A document highlight is a range inside a text document which deserves
/// special attention. Usually a document highlight is visualized by changing
/// the background color of its range.
/// Highlighted brackets background color.
///
/// Matching brackets in the cursor scope are highlighted with this background color.
/// Filled background color for added diff hunk row highlights in the editor.
/// Hollow background color for added diff hunk row highlights in the editor.
/// Hollow border color for added diff hunk row highlights in the editor.
/// Filled background color for deleted diff hunk row highlights in the editor.
/// Hollow background color for deleted diff hunk row highlights in the editor.
/// Hollow border color for deleted diff hunk row highlights in the editor.
/// Terminal background color.
/// Terminal foreground color.
/// Terminal ANSI background color.
/// Bright terminal foreground color.
/// Dim terminal foreground color.
/// Black ANSI terminal color.
/// Bright black ANSI terminal color.
/// Dim black ANSI terminal color.
/// Red ANSI terminal color.
/// Bright red ANSI terminal color.
/// Dim red ANSI terminal color.
/// Green ANSI terminal color.
/// Bright green ANSI terminal color.
/// Dim green ANSI terminal color.
/// Yellow ANSI terminal color.
/// Bright yellow ANSI terminal color.
/// Dim yellow ANSI terminal color.
/// Blue ANSI terminal color.
/// Bright blue ANSI terminal color.
/// Dim blue ANSI terminal color.
/// Magenta ANSI terminal color.
/// Bright magenta ANSI terminal color.
/// Dim magenta ANSI terminal color.
/// Cyan ANSI terminal color.
/// Bright cyan ANSI terminal color.
/// Dim cyan ANSI terminal color.
/// White ANSI terminal color.
/// Bright white ANSI terminal color.
/// Dim white ANSI terminal color.
/// Added version control color.
/// Deleted version control color.
/// Modified version control color.
/// Renamed version control color.
/// Conflict version control color.
/// Ignored version control color.
/// Color for added words in word diffs.
/// Color for deleted words in word diffs.
/// Background color for row highlights of "ours" regions in merge conflicts.
/// Background color for row highlights of "theirs" regions in merge conflicts.
/// Deprecated in favor of `version_control_conflict_marker_ours`.
/// Deprecated in favor of `version_control_conflict_marker_theirs`.
/// Background color for Vim Normal mode indicator.
/// Background color for Vim Insert mode indicator.
/// Background color for Vim Replace mode indicator.
/// Background color for Vim Visual mode indicator.
/// Background color for Vim Visual Line mode indicator.
/// Background color for Vim Visual Block mode indicator.
/// Background color for Vim yank highlight.
/// Foreground color for Helix jump labels.
/// Background color for Vim Helix Normal mode indicator.
/// Background color for Vim Helix Select mode indicator.
/// Background color for Vim Normal mode indicator.
/// Foreground color for Vim Insert mode indicator.
/// Foreground color for Vim Replace mode indicator.
/// Foreground color for Vim Visual mode indicator.
/// Foreground color for Vim Visual Line mode indicator.
/// Foreground color for Vim Visual Block mode indicator.
/// Foreground color for Vim Helix Normal mode indicator.
/// Foreground color for Vim Helix Select mode indicator.
/// Indicates some kind of conflict, like a file changed on disk while it was open, or
/// merge conflicts in a Git repository.
/// Indicates something new, like a new file added to a Git repository.
/// Indicates that something no longer exists, like a deleted file.
/// Indicates a system error, a failed operation or a diagnostic error.
/// Represents a hidden status, such as a file being hidden in a file tree.
/// Indicates a hint or some kind of additional information.
/// Indicates that something is deliberately ignored, such as a file or operation ignored by Git.
/// Represents informational status updates or messages.
/// Indicates a changed or altered status, like a file that has been edited.
/// Indicates something that is predicted, like automatic code completion, or generated code.
/// Represents a renamed status, such as a file that has been renamed.
/// Indicates a successful operation or task completion.
/// Indicates some kind of unreachable status, like a block of code that can never be reached.
/// Represents a warning status, like an operation that is about to fail.
/// The background appearance of the window.
