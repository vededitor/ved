// SPDX-License-Identifier: GPL-3.0-or-later
// crates/time_format/src/time_format.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module timeformat

import os
import time

// The formatting style for a timestamp.
pub enum TimestampFormat {
	absolute
	enhanced_absolute
	medium_absolute
	relative
}

// OffsetDateTime and UtcOffset are copyable. The instant remains UTC; the
// offset changes only the calendar representation.
pub struct Timestamp implements Copy {
pub:
	unix_seconds   i64
	nanosecond     int
	offset_seconds int
}

pub fn timestamp(year int, month int, day int, hour int, minute int, second int, offset_seconds int) Timestamp {
	calendar := time.new(time.Time{ year: year, month: month, day: day, hour: hour, minute: minute, second: second })
	return Timestamp{ unix_seconds: calendar.unix() - offset_seconds, offset_seconds: offset_seconds }
}

pub fn (stamp Timestamp) to_offset(seconds int) Timestamp {
	return Timestamp{ unix_seconds: stamp.unix_seconds, nanosecond: stamp.nanosecond, offset_seconds: seconds }
}

fn (stamp Timestamp) calendar() time.Time {
	return time.unix(stamp.unix_seconds + stamp.offset_seconds)
}

fn (stamp Timestamp) day_number() i64 {
	seconds := stamp.unix_seconds + stamp.offset_seconds
	// Floor division is required before the Unix epoch.
	return if seconds >= 0 { seconds / 86400 } else { (seconds - 86399) / 86400 }
}

pub enum Platform {
	fallback
	macos
	windows
}

pub enum DateStyle {
	short_time
	short_date
	medium_date
}

// Missing CoreFoundation/WinRT services have typed boundaries. Results transfer
// an owned string; the formatter only borrows the backend during each call.
pub interface NativeDateFormatter {
	format_macos(absolute_seconds f64, style DateStyle) !string
	format_windows(universal_time i64, style DateStyle) !string
}

pub struct UnavailableNativeFormatter {}

pub fn (_ UnavailableNativeFormatter) format_macos(_ f64, _ DateStyle) !string {
	return error('CoreFoundation date formatter is not connected')
}

pub fn (_ UnavailableNativeFormatter) format_windows(_ i64, _ DateStyle) !string {
	return error('WinRT date formatter is not connected')
}

// An owned context replaces Rust's process/thread-local formatter owners. It
// captures the locale once and is borrowed for subsequent operations.
pub struct Formatter implements Owned {
	locale   string
	platform Platform
	native   NativeDateFormatter
}

pub fn new_formatter(locale string, platform Platform, native NativeDateFormatter) Formatter {
	return Formatter{ locale: locale, platform: platform, native: native }
}

pub fn system_formatter() Formatter {
	mut platform := Platform.fallback
	$if macos {
		platform = .macos
	}
	$if windows {
		platform = .windows
	}
	return new_formatter(detect_locale(), platform, UnavailableNativeFormatter{})
}

fn detect_locale() string {
	for key in ['LC_ALL', 'LC_TIME', 'LANG'] {
		value := os.getenv(key)
		if value.len > 0 { return value.all_before('.').all_before('@').replace('_', '-') }
	}
	return 'en-US'.to_owned()
}
