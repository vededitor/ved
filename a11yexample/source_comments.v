// SPDX-License-Identifier: Apache-2.0
// Original production comments from crates/gpui/examples/a11y.rs.
// Rust documentation code is retained as provenance; equivalent V examples are exercised by the module tests.
module a11yexample

// Source line 3
// //! Accessibility (AccessKit) demo app.

// Source line 4
// //!

// Source line 5
// //! Run with: `cargo run -p gpui --example a11y`

// Source line 6
// //!

// Source line 7
// //! Or on Linux: `cargo run -p gpui --features gpui_platform/wayland,gpui_platform/x11 --example a11y`

// Source line 8
// //!

// Source line 9
// //! This app uses GPUI's accessibility APIs to attach structured information to

// Source line 10
// //! the element tree, which allows assistive technology to see and interact with

// Source line 11
// //! the UI programmatically.

// Source line 12
// //!

// Source line 13
// //! The app behaves as follows:

// Source line 14
// //! - It opens a single window.

// Source line 15
// //! - The window's title is "GPUI Accessibility Demo".

// Source line 16
// //! - The window has a sequence of UI elements, stacked vertically:

// Source line 17
// //!   - A heading with the text "Accessibility Demo".

// Source line 18
// //!   - A row containing two elements:

// Source line 19
// //!     - A spin button (role `SpinButton`) labelled "Counter: <n>", where

// Source line 20
// //!       `<n>` is the current count. It supports `Increment` and `Decrement`

// Source line 21
// //!       accessible actions, and also increments on click. The numeric value

// Source line 22
// //!       is clamped to a minimum of 0.

// Source line 23
// //!     - A button labelled "Reset counter" that resets the count to 0.

// Source line 24
// //!   - A row containing two elements:

// Source line 25
// //!     - A switch, that can be toggled, and starts disabled. Toggling the switch

// Source line 26
// //!       does nothing.

// Source line 27
// //!     - The text "Enable feature".

// Source line 28
// //!   - A "to-do" list, with three items, each represented with a `Text` element:

// Source line 29
// //!     - "1. Write code"

// Source line 30
// //!     - "2. Run tests"

// Source line 31
// //!     - "3. Ship it"

// Source line 78
// // Heading

// Source line 89
// // Counter — uses a SpinButton role with Increment/Decrement

// Source line 90
// // actions so screen readers can adjust the value directly.

// Source line 91
// // Click also works via the built-in handler.

// Source line 157
// // A toggle switch

// Source line 197
// // A short list

// Source line 219
// // Note: even though this `text!` macro

// Source line 220
// // produces multiple elements, it doesn't

// Source line 221
// // need its own unique ID because the parent

// Source line 222
// // div has different IDs for each string.

