// SPDX-License-Identifier: GPL-3.0-or-later
module uicallout

// Original documentation retained beside the translated API. Rust usage examples
// are archival; docs/uicallout.md contains the corresponding V usage.

// crates/ui/src/components/callout.rs:11
// /// A callout component for displaying important information that requires user attention.

// crates/ui/src/components/callout.rs:12
// ///

// crates/ui/src/components/callout.rs:13
// /// # Usage Example

// crates/ui/src/components/callout.rs:14
// ///

// crates/ui/src/components/callout.rs:15
// /// ```

// crates/ui/src/components/callout.rs:16
// /// use ui::prelude::*;

// crates/ui/src/components/callout.rs:17
// /// use ui::{Button, Callout, IconName, Label, Severity};

// crates/ui/src/components/callout.rs:18
// ///

// crates/ui/src/components/callout.rs:19
// /// let callout = Callout::new()

// crates/ui/src/components/callout.rs:20
// ///     .severity(Severity::Warning)

// crates/ui/src/components/callout.rs:21
// ///     .icon(IconName::Warning)

// crates/ui/src/components/callout.rs:22
// ///     .title("Be aware of your subscription!")

// crates/ui/src/components/callout.rs:23
// ///     .description("Your subscription is about to expire. Renew now!")

// crates/ui/src/components/callout.rs:24
// ///     .actions_slot(Button::new("renew", "Renew Now"));

// crates/ui/src/components/callout.rs:25
// /// ```

// crates/ui/src/components/callout.rs:26
// ///

// crates/ui/src/components/callout.rs:42
// /// Creates a new `Callout` component with default styling.

// crates/ui/src/components/callout.rs:58
// /// Sets the severity of the callout.

// crates/ui/src/components/callout.rs:64
// /// Sets the icon to display in the callout.

// crates/ui/src/components/callout.rs:70
// /// Sets the title of the callout.

// crates/ui/src/components/callout.rs:76
// /// Sets the description of the callout.

// crates/ui/src/components/callout.rs:77
// /// The description can be single or multi-line text.

// crates/ui/src/components/callout.rs:83
// /// Disable internal scrolling when a surrounding container scrolls the entire callout.

// crates/ui/src/components/callout.rs:89
// /// Allows for any element—like markdown elements—to fill the description slot of the callout.

// crates/ui/src/components/callout.rs:90
// /// This method wins over `description` if both happen to be set.

// crates/ui/src/components/callout.rs:96
// /// Sets the primary call-to-action button.

// crates/ui/src/components/callout.rs:102
// /// Sets an optional dismiss button, which is usually an icon button with a close icon.

// crates/ui/src/components/callout.rs:103
// /// This button is always rendered as the last one to the far right.

// crates/ui/src/components/callout.rs:109
// /// Sets a custom line height for the callout content.

// crates/ui/src/components/callout.rs:115
// /// Sets the border position in the callout.
