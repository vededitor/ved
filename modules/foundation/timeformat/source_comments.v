// SPDX-License-Identifier: GPL-3.0-or-later
module timeformat

// Original comment provenance. V-specific ownership explanations accompany the code.

// time_format.rs:3
// /// The formatting style for a timestamp.

// time_format.rs:6
// /// Formats the timestamp as an absolute time, e.g. "2021-12-31 3:00AM".

// time_format.rs:8
// /// Formats the timestamp as an absolute time.

// time_format.rs:9
// /// If the message is from today or yesterday the date will be replaced with "Today at x" or "Yesterday at x" respectively.

// time_format.rs:10
// /// E.g. "Today at 12:00 PM", "Yesterday at 11:00 AM", "2021-12-31 3:00AM".

// time_format.rs:12
// /// Formats the timestamp as an absolute time, using month name, day of month, year. e.g. "Feb. 24, 2024".

// time_format.rs:14
// /// Formats the timestamp as a relative time, e.g. "just now", "1 minute ago", "2 hours ago", "2 months ago".

// time_format.rs:18
// /// Formats a timestamp, which respects the user's date and time preferences/custom format.

// time_format.rs:30
// /// Formats a timestamp, which respects the user's date and time preferences/custom format.

// time_format.rs:45
// /// Formats the date component of a timestamp

// time_format.rs:54
// /// Formats the time component of a timestamp

// time_format.rs:59
// /// Formats the date component of a timestamp in medium style

// time_format.rs:107
// // todo(linux) respect user's date/time preferences

// time_format.rs:129
// // todo(linux) respect user's date/time preferences

// time_format.rs:170
// // todo(linux) respect user's date/time preferences

// time_format.rs:214
// // todo(linux) respect user's date/time preferences

// time_format.rs:253
// // todo(linux) respect user's date/time preferences

// time_format.rs:254
// // todo(windows) respect user's date/time preferences

// time_format.rs:296
// // Match git's `show_date_relative` behavior: for dates under 5 years old,

// time_format.rs:297
// // include both years and months so, for example, 22 months is shown as

// time_format.rs:298
// // "1 year, 10 months ago" instead of being collapsed to "1 year ago".

// time_format.rs:300
// // Beyond 5 years, round to the nearest year.

// time_format.rs:324
// /// Calculates the difference in months between two timestamps.

// time_format.rs:325
// /// The reference timestamp should always be greater than the timestamp.

// time_format.rs:350
// /// Formats a timestamp, which is either in 12-hour or 24-hour time format.

// time_format.rs:351
// /// Note:

// time_format.rs:352
// /// This function does not respect the user's date and time preferences.

// time_format.rs:353
// /// This should only be used as a fallback mechanism when the OS time formatting fails.

// time_format.rs:366
// // Midnight

// time_format.rs:367
// // PM hours

// time_format.rs:368
// // AM hours

// time_format.rs:480
// /// Returns `true` if the locale is recognized as a 12-hour time locale.

// time_format.rs:485
// // Mexico, Colombia, El Salvador, Nicaragua, Honduras

// time_format.rs:486
// // U.S, Canada, Australia, New Zealand

// time_format.rs:487
// // Saudi Arabia, Egypt, Jordan

// time_format.rs:488
// // India, Hindu

// time_format.rs:489
// // Pakistan, Urdu

// time_format.rs:490
// // Philippines, Filipino

// time_format.rs:491
// // Bangladesh, Chakma

// time_format.rs:492
// // Ireland, Irish

// time_format.rs:493
// // Malaysia, Malay

// time_format.rs:532
// // Convert timestamp to macOS absolute time

// time_format.rs:615
// // DateTime uses 100-nanosecond intervals since January 1, 1601 (UTC).
