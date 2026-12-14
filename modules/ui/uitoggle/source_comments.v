// SPDX-License-Identifier: GPL-3.0-or-later
// Original production comments from the pinned Rust source.
module uitoggle

// Rust source line 11
// TODO: Checkbox, CheckboxWithLabel, and Switch could all be
// Rust source line 12
// restructured to use a ToggleLike, similar to Button/Buttonlike, Label/Labellike
// Rust source line 14
/// Creates a new checkbox.
// Rust source line 19
/// Creates a new switch.
// Rust source line 24
/// The visual style of a toggle.
// Rust source line 27
/// Toggle has a transparent background
// Rust source line 30
/// Toggle has a filled background based on the
// Rust source line 31
/// elevation index of the parent container
// Rust source line 33
/// A custom style using a color to tint the toggle
// Rust source line 37
/// # Checkbox
// Rust source line 38
///
// Rust source line 39
/// Checkboxes are used for multiple choices, not for mutually exclusive choices.
// Rust source line 40
/// Each checkbox works independently from other checkboxes in the list,
// Rust source line 41
/// therefore checking an additional box does not affect any other selections.
// Rust source line 59
/// Creates a new [`Checkbox`].
// Rust source line 77
/// Sets the disabled state of the [`Checkbox`].
// Rust source line 83
/// Sets the disabled state of the [`Checkbox`].
// Rust source line 89
/// Binds a handler to the [`Checkbox`] that will be called when clicked.
// Rust source line 108
/// Sets the `fill` setting of the checkbox, indicating whether it should be filled.
// Rust source line 114
/// Makes the checkbox look enabled but without pointer cursor and hover styles.
// Rust source line 115
/// Primarily used for uninteractive markdown previews.
// Rust source line 121
/// Sets the style of the checkbox using the specified [`ToggleStyle`].
// Rust source line 127
/// Match the style of the checkbox to the current elevation using [`ToggleStyle::ElevationBased`].
// Rust source line 133
/// Sets the tooltip for the checkbox.
// Rust source line 139
/// Set the label for the checkbox.
// Rust source line 289
/// Defines the color for a switch component.
// Rust source line 326
/// Defines the color for a switch component.
// Rust source line 334
/// # Switch
// Rust source line 335
///
// Rust source line 336
/// Switches are used to represent opposite states, such as enabled or disabled.
// Rust source line 356
/// Creates a new [`Switch`].
// Rust source line 376
/// Sets the color of the switch using the specified [`SwitchColor`].
// Rust source line 382
/// Sets the disabled state of the [`Switch`].
// Rust source line 388
/// Binds a handler to the [`Switch`] that will be called when clicked.
// Rust source line 397
/// Sets the label of the [`Switch`].
// Rust source line 426
/// Display the keybinding that triggers the switch action.
// Rust source line 437
/// Sets the label announced by assistive technology.
// Rust source line 438
/// Defaults to the switch's visible label, if any.
// Rust source line 444
/// Sets the supplementary description announced by assistive technology
// Rust source line 445
/// after the switch's name, role, and state.
// Rust source line 586
/// # SwitchField
// Rust source line 587
///
// Rust source line 588
/// A field component that combines a label, description, and switch into one reusable component.
// Rust source line 589
///
// Rust source line 590
/// # Examples
// Rust source line 591
///
// Rust source line 592
/// ```
// Rust source line 593
/// use ui::prelude::*;
// Rust source line 594
/// use ui::{SwitchField, ToggleState};
// Rust source line 595
///
// Rust source line 596
/// let switch_field = SwitchField::new(
// Rust source line 597
///     "feature-toggle",
// Rust source line 598
///     Some("Enable feature"),
// Rust source line 599
///     Some("This feature adds new functionality to the app.".into()),
// Rust source line 600
///     ToggleState::Unselected,
// Rust source line 601
///     |state, window, cx| {
// Rust source line 602
///         // Logic here
// Rust source line 603
///     }
// Rust source line 604
/// );
// Rust source line 605
/// ```
// Rust source line 650
/// Sets the color of the switch using the specified [`SwitchColor`].
// Rust source line 651
/// This changes the color scheme of the switch when it's in the "on" state.
// Rust source line 684
// Intentional empty on click handler so that clicking on the info tooltip icon doesn't trigger the switch toggle
