// SPDX-License-Identifier: GPL-3.0-or-later
// Original production comments from the pinned Rust source.
module buttonlike

// Rust source line 11
/// A trait for buttons that can be Selected. Enables setting the [`ButtonStyle`] of a button when it is selected.
// Rust source line 16
/// A common set of traits all buttons must implement.
// Rust source line 18
/// A unique element ID to identify the button.
// Rust source line 21
/// The visual style of the button.
// Rust source line 22
///
// Rust source line 23
/// Most commonly will be [`ButtonStyle::Subtle`], or [`ButtonStyle::Filled`]
// Rust source line 24
/// for an emphasized button.
// Rust source line 27
/// The size of the button.
// Rust source line 28
///
// Rust source line 29
/// Most buttons will use the default size.
// Rust source line 30
///
// Rust source line 31
/// [`ButtonSize`] can also be used to help build non-button elements
// Rust source line 32
/// that are consistently sized with buttons.
// Rust source line 35
/// The tooltip that shows when a user hovers over the button.
// Rust source line 36
///
// Rust source line 37
/// Nearly all interactable elements should have a tooltip. Some example
// Rust source line 38
/// exceptions might a scroll bar, or a slider.
// Rust source line 113
// Used to go from ButtonStyle -> Color through tint colors.
// Rust source line 123
/// The visual appearance of a button.
// Rust source line 126
/// A filled button with a solid background color. Provides emphasis versus
// Rust source line 127
/// the more common subtle button.
// Rust source line 130
/// Used to emphasize a button in some way, like a selected state, or a semantic
// Rust source line 131
/// coloring like an error or success button.
// Rust source line 134
/// Usually used as a secondary action that should have more emphasis than
// Rust source line 135
/// a fully transparent button.
// Rust source line 138
/// A more de-emphasized version of the outlined button.
// Rust source line 141
/// Like [`ButtonStyle::Outlined`], but with a caller-provided border color.
// Rust source line 144
/// The default button style, used for most buttons. Has a transparent background,
// Rust source line 145
/// but has a background color to indicate states like hover and active.
// Rust source line 149
/// Used for buttons that only change foreground color on hover and active states.
// Rust source line 150
///
// Rust source line 151
/// TODO: Better docs for this.
// Rust source line 155
/// Rounding for a button that may have straight edges.
// Rust source line 158
/// Top-left corner rounding
// Rust source line 160
/// Top-right corner rounding
// Rust source line 162
/// Bottom-right corner rounding
// Rust source line 164
/// Bottom-left corner rounding
// Rust source line 306
// TODO: These are not great
// Rust source line 308
// TODO: These are not great
// Rust source line 350
// TODO: These are not great
// Rust source line 352
// TODO: These are not great
// Rust source line 450
/// The height of a button.
// Rust source line 451
///
// Rust source line 452
/// Can also be used to size non-button elements to align with [`Button`]s.
// Rust source line 475
/// A button-like element that can be used to create a custom button when
// Rust source line 476
/// prebuilt buttons are not sufficient. Use this sparingly, as it is
// Rust source line 477
/// unconstrained and may make the UI feel less consistent.
// Rust source line 478
///
// Rust source line 479
/// This is also used to build the prebuilt buttons.
// Rust source line 599
/// Sets the label announced by assistive technology for this button.
// Rust source line 605
/// Sets the keyboard shortcut announced by assistive technology for this
// Rust source line 606
/// button. Use a human-friendly display string (the accelerator shown to
// Rust source line 607
/// sighted users), e.g. `"Ctrl-S"` - see
// Rust source line 608
/// [`KeyBinding::keyboard_shortcut_text`](crate::KeyBinding::keyboard_shortcut_text).
// Rust source line 609
/// [`Button`](crate::Button) sets this automatically from its displayed
// Rust source line 610
/// keybinding.
// Rust source line 616
/// Sets the supplementary description announced by assistive technology
// Rust source line 617
/// after the button's name, role, and value.
// Rust source line 623
/// Sets the current value reported to assistive technology. Use this when
// Rust source line 624
/// the button represents a control with a value, such as a combobox
// Rust source line 625
/// trigger whose value is the current selection.
// Rust source line 631
/// Overrides the role reported to assistive technology.
// Rust source line 632
/// Defaults to [`Role::Button`].
// Rust source line 638
/// Sets the expanded state reported to assistive technology, for buttons
// Rust source line 639
/// that control a popup (e.g. dropdown or disclosure triggers).
// Rust source line 645
/// Registers a handler for an accessibility action (e.g.
// Rust source line 646
/// [`accesskit::Action::Expand`]) dispatched by assistive technology to
// Rust source line 647
/// this button. Also advertises the action to assistive technology.
// Rust source line 794
// Keep an already-focused button registered so disabling it does not
// Rust source line 795
// move focus outside the view.
// Rust source line 913
// ButtonLike should be at the bottom of the button list
