// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/ui/src/utils/format_distance.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb (top1000 rank 878).
module uidistance

import time

// This won't be documented further as it is intended to be removed, or merged with the `time_format` crate.

// Typed chrono adapter. Seconds encode the civil date on the Unix epoch scale;
// nanoseconds retain subsecond precision for chrono's truncation toward zero.
pub struct NaiveDateTime implements Copy {
pub:
	seconds i64
	nanoseconds int
}

pub enum DateTimeKind { naive local }

pub struct DateTimeType implements Copy {
pub:
	kind DateTimeKind
	value NaiveDateTime
	// A local date stores its UTC timestamp and the offset that was in effect.
	local_offset_seconds int
}

pub fn naive(seconds i64) DateTimeType {
	return DateTimeType{value: NaiveDateTime{seconds: seconds}}
}

pub fn local(seconds i64, offset_seconds int) DateTimeType {
	return DateTimeType{kind: .local, value: NaiveDateTime{seconds: seconds}, local_offset_seconds: offset_seconds}
}

/// Converts DateTimeType to NaiveDateTime.
///
/// A naive date is returned as is. A local date is converted to its civil date,
/// retaining the offset captured with that date rather than today's offset.
pub fn (value DateTimeType) to_naive() NaiveDateTime {
	return match value.kind {
		.naive { value.value }
		.local { NaiveDateTime{seconds: value.value.seconds + value.local_offset_seconds, nanoseconds: value.value.nanoseconds} }
	}
}

// Unlike DateTimeType, Rust's builder is not Copy. Owned preserves consuming
// builder calls even though all of its payload fields happen to be scalar.
pub struct FormatDistance implements Owned {
	date DateTimeType
	base_date DateTimeType
mut:
	include_seconds_value bool
	add_suffix_value bool
	hide_prefix_value bool
}

pub fn new(date DateTimeType, base_date DateTimeType) FormatDistance {
	return FormatDistance{date: date, base_date: base_date}
}

pub fn (value FormatDistance) include_seconds(include_seconds bool) FormatDistance {
	mut result := value
	result.include_seconds_value = include_seconds
	return result
}

pub fn (value FormatDistance) add_suffix(add_suffix bool) FormatDistance {
	mut result := value
	result.add_suffix_value = add_suffix
	return result
}

pub fn (value FormatDistance) hide_prefix(hide_prefix bool) FormatDistance {
	mut result := value
	result.hide_prefix_value = hide_prefix
	return result
}

pub fn (value &FormatDistance) str() string {
	return format_distance(value.date, value.base_date.to_naive(), value.include_seconds_value,
		value.add_suffix_value, value.hide_prefix_value)
}

/// Calculates the distance in seconds between two naive dates.
/// Chrono truncates a signed duration toward zero, and the source negates it:
/// dates before the base have a positive distance (the "ago" direction).
pub fn distance_in_seconds(date NaiveDateTime, base_date NaiveDateTime) i64 {
	mut seconds := date.seconds - base_date.seconds
	nanos := date.nanoseconds - base_date.nanoseconds
	if seconds > 0 && nanos < 0 { seconds-- }
	if seconds < 0 && nanos > 0 { seconds++ }
	return -seconds
}

/// Generates a string describing the time distance between two dates in a human-readable way.
pub fn distance_string(distance i64, include_seconds bool, add_suffix bool, hide_prefix bool) string {
	suffix := if distance < 0 { ' from now' } else { ' ago' }
	delta := if distance < 0 { -distance } else { distance }
	minutes := delta / 60
	hours := delta / 3_600
	days := delta / 86_400
	months := delta / 2_592_000
	text := if delta < 5 && include_seconds {
		if hide_prefix { '5 seconds' } else { 'less than 5 seconds' }
	} else if delta < 10 && include_seconds {
		if hide_prefix { '10 seconds' } else { 'less than 10 seconds' }
	} else if delta < 20 && include_seconds {
		if hide_prefix { '20 seconds' } else { 'less than 20 seconds' }
	} else if delta < 40 && include_seconds {
		'half a minute'
	} else if delta < 60 && include_seconds {
		if hide_prefix { 'a minute' } else { 'less than a minute' }
	} else if delta < 90 && include_seconds {
		'1 minute'
	} else if delta < 30 {
		if hide_prefix { 'a minute' } else { 'less than a minute' }
	} else if delta < 90 {
		'1 minute'
	} else if delta < 2_700 {
		'${minutes} minutes'
	} else if delta < 5_400 {
		if hide_prefix { '1 hour' } else { 'about 1 hour' }
	} else if delta < 86_400 {
		if hide_prefix { '${hours} hours' } else { 'about ${hours} hours' }
	} else if delta < 172_800 {
		'1 day'
	} else if delta < 2_592_000 {
		'${days} days'
	} else if delta < 5_184_000 {
		if hide_prefix { '1 month' } else { 'about 1 month' }
	} else if delta < 7_776_000 {
		if hide_prefix { '2 months' } else { 'about 2 months' }
	} else if delta < 31_540_000 {
		'${months} months'
	} else if delta < 39_425_000 {
		if hide_prefix { '1 year' } else { 'about 1 year' }
	} else if delta < 55_195_000 {
		if hide_prefix { '1 year' } else { 'over 1 year' }
	} else if delta < 63_080_000 {
		if hide_prefix { '2 years' } else { 'almost 2 years' }
	} else {
		years := delta / 31_536_000
		remaining_months := (delta % 31_536_000) / 2_592_000
		if remaining_months < 3 {
			if hide_prefix { '${years} years' } else { 'about ${years} years' }
		} else if remaining_months < 9 {
			if hide_prefix { '${years} years' } else { 'over ${years} years' }
		} else if hide_prefix { '${years + 1} years' } else { 'almost ${years + 1} years' }
	}
	return if add_suffix { '${text}${suffix}' } else { text.clone() }
}

/// Get the time difference between two dates into a relative human readable string.
/// For example, "less than a minute ago", "about 2 hours ago", "3 months from now", etc.
/// Use format_distance_from_now to compare a naive date against now.
pub fn format_distance(date DateTimeType, base_date NaiveDateTime, include_seconds bool, add_suffix bool, hide_prefix bool) string {
	return distance_string(distance_in_seconds(date.to_naive(), base_date), include_seconds, add_suffix, hide_prefix)
}

/// Get the time difference between a date and now as relative human readable string.
/// For example, "less than a minute ago", "about 2 hours ago", "3 months from now", etc.
pub fn format_distance_from_now(datetime DateTimeType, include_seconds bool, add_suffix bool, hide_prefix bool) string {
	now := time.now()
	base := NaiveDateTime{seconds: now.local_unix(), nanoseconds: now.nanosecond}
	return format_distance(datetime, base, include_seconds, add_suffix, hide_prefix)
}
