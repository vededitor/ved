// SPDX-License-Identifier: GPL-3.0-or-later
module uiinput

/// An Input Field component that can be used to create text fields like search inputs, form fields, etc.
///
/// It wraps a single line [`Editor`] and allows for common field properties like labels, placeholders, icons, etc.
/// An optional label for the text field.
///
/// Its position is determined by the [`FieldLabelLayout`].
/// The size of the label text.
/// The placeholder text for the text field.
/// An optional icon that is displayed at the start of the text field.
///
/// For example, a magnifying glass icon in a search field.
/// The minimum width of for the input
/// The tab index for keyboard navigation order.
/// Whether this field is a tab stop (can be focused via Tab key).
/// Whether the field content is masked (for sensitive fields like passwords or API keys).
/// An optional validation error. When set, the field's border turns red
/// and the message is shown as hint subtext below the field.
/// Sets this field as a masked/sensitive input (e.g., for passwords or API keys).
/// Sets a validation error message, turning the field's border red and
/// showing the message as hint subtext below the field. Pass `None` to
/// clear the error.
