// SPDX-License-Identifier: GPL-3.0-or-later
module docspreprocessor

// Original production comments from pinned main.rs; V-specific wording is next to its implementation.

// Rust source line 345
// Find the last binding (in keymap order) for the given action.

// Rust source line 346
// Exact action matches are preferred over parameterized variants.

// Rust source line 360
// Look for exact match

// Rust source line 365
// Look for parameterized match

// Rust source line 407
// The keymap schema is built from the action manifest. When `actions.json`

// Rust source line 408
// is unavailable (e.g. when running outside of CI without first generating

// Rust source line 409
// it) there are no actions, which produces an invalid schema (an empty

// Rust source line 410
// `anyOf`). In that case we skip keymap snippet validation rather than

// Rust source line 411
// panicking, consistent with the action validation skipped above.

// Rust source line 584
/// Removes any configurable options from the stringified action if existing,

// Rust source line 585
/// ensuring that only the actual action name is returned. If the action consists

// Rust source line 586
/// only of a string and nothing else, the string is returned as-is.

// Rust source line 587
///

// Rust source line 588
/// Example:

// Rust source line 589
///

// Rust source line 590
/// This will return the action name unmodified.

// Rust source line 591
///

// Rust source line 592
/// ```

// Rust source line 593
/// let action_as_str = "workspace::Save";

// Rust source line 594
/// let action_name = name_for_action(action_as_str);

// Rust source line 595
/// assert_eq!(action_name, "workspace::Save");

// Rust source line 596
/// ```

// Rust source line 597
///

// Rust source line 598
/// This will return the action name with any trailing options removed.

// Rust source line 599
///

// Rust source line 600
///

// Rust source line 601
/// ```

// Rust source line 602
/// let action_as_str = "\"editor::ToggleComments\", {\"advance_downwards\":false}";

// Rust source line 603
/// let action_name = name_for_action(action_as_str);

// Rust source line 604
/// assert_eq!(action_name, "editor::ToggleComments");

// Rust source line 605
/// ```

// Rust source line 857
// Start the definition list with custom styling for better spacing

// Rust source line 861
// Add the humanized action name as the term with margin

// Rust source line 868
// Add the definition with keymap name and description

// Rust source line 871
// Add the description, escaping HTML if needed

// Rust source line 895
// Close the definition list
