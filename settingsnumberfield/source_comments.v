// Original logic/documentation comments, preserved with Rust source line numbers.
module settingsnumberfield

// Rust source line 263
/// Stores a weak reference to the editor when in edit mode, so buttons can update its text
// Rust source line 265
/// Stores the on_change callback in Entity state so it's not stale in focus_out handlers
// Rust source line 267
/// Tracks the last prop value we synced to, so we can detect external changes (like reset)
// Rust source line 350
/// Sets the label announced by assistive technology.
// Rust source line 356
/// Sets the supplementary description announced by assistive technology
// Rust source line 357
/// after the field's name, role, and value.
// Rust source line 375
/// Best-effort conversion of a numeric field value to `f64` for reporting to
// Rust source line 376
/// assistive technology. Goes through the `Display` representation because
// Rust source line 377
/// `NumberFieldType` has no general numeric conversion.
// Rust source line 382
/// Best-effort conversion of an assistive-technology-provided `f64` back into
// Rust source line 383
/// a field value. Falls back to the rounded value for integer field types.
// Rust source line 393
// Sync the on_change callback to Entity state so focus_out handlers can access it
// Rust source line 550
// Some assistive technology (e.g. Orca via AT-SPI's Value
// Rust source line 551
// interface) can only set an absolute value, while other screen
// Rust source line 552
// readers dispatch Increment/Decrement, so support all three.
// Rust source line 754
// Detect if the value changed externally (e.g., reset button)
