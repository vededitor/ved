// SPDX-License-Identifier: GPL-3.0-or-later
module timeformat

fn (formatter &Formatter) macos_format_time(stamp Timestamp) string {
	return formatter.format_with_date_formatter(stamp, .short_time)
}

fn (formatter &Formatter) macos_format_date(stamp Timestamp) string {
	return formatter.format_with_date_formatter(stamp, .short_date)
}

fn (formatter &Formatter) macos_format_date_medium(stamp Timestamp) string {
	return formatter.format_with_date_formatter(stamp, .medium_date)
}

fn (formatter &Formatter) format_with_date_formatter(stamp Timestamp, style DateStyle) string {
	// Convert timestamp to macOS absolute time. The external adapter releases
	// its created CFString and transfers an owned V string back to this caller.
	return formatter.native.format_macos(f64(stamp.unix_seconds - 978307200), style) or { panic(err) }
}

fn (formatter &Formatter) windows_format_time(stamp Timestamp) string {
	return formatter.format_with_formatter(stamp, .short_time, true)
}

fn (formatter &Formatter) windows_format_date(stamp Timestamp) string {
	return formatter.format_with_formatter(stamp, .short_date, false)
}

fn (formatter &Formatter) windows_format_date_medium(stamp Timestamp) string {
	return formatter.format_with_formatter(stamp, .medium_date, false)
}

fn (formatter &Formatter) format_with_formatter(stamp Timestamp, style DateStyle, is_time bool) string {
	return formatter.native.format_windows(to_winrt_datetime(stamp), style) or {
		if is_time {
			format_timestamp_naive_time(stamp, true)
		} else {
			format_timestamp_naive_date(stamp, stamp, true)
		}
	}
}

pub fn to_winrt_datetime(stamp Timestamp) i64 {
	// DateTime uses 100-nanosecond intervals since January 1, 1601 (UTC).
	seconds := stamp.unix_seconds + 11644473600
	return seconds * 10000000 + i64(stamp.nanosecond / 100) + if seconds < 0 && stamp.nanosecond % 100 != 0 {
		i64(1)
	} else {
		i64(0)
	}
}
