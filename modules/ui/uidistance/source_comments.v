// Original production comments retained for auditable source correspondence.
module uidistance

// Rust line 1
// This won't be documented further as it is intended to be removed, or merged with the `time_format` crate.

// Rust line 12
/// Converts the [`DateTimeType`] to a [`NaiveDateTime`].

// Rust line 13
///

// Rust line 14
/// If the [`DateTimeType`] is already a [`NaiveDateTime`], it will be returned as is.

// Rust line 15
/// If the [`DateTimeType`] is a [`DateTime<Local>`], it will be converted to a [`NaiveDateTime`].

// Rust line 74
/// Calculates the distance in seconds between two [`NaiveDateTime`] objects.

// Rust line 75
/// It returns a signed integer denoting the difference. If `date` is earlier than `base_date`, the returned value will be negative.

// Rust line 76
///

// Rust line 77
/// ## Arguments

// Rust line 78
///

// Rust line 79
/// * `date` - A [NaiveDateTime`] object representing the date of interest

// Rust line 80
/// * `base_date` - A [NaiveDateTime`] object representing the base date against which the comparison is made

// Rust line 86
/// Generates a string describing the time distance between two dates in a human-readable way.

// Rust line 224
/// Get the time difference between two dates into a relative human readable string.

// Rust line 225
///

// Rust line 226
/// For example, "less than a minute ago", "about 2 hours ago", "3 months from now", etc.

// Rust line 227
///

// Rust line 228
/// Use [`format_distance_from_now`] to compare a NaiveDateTime against now.

// Rust line 241
/// Get the time difference between a date and now as relative human readable string.

// Rust line 242
///

// Rust line 243
/// For example, "less than a minute ago", "about 2 hours ago", "3 months from now", etc.
