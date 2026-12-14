// vtest vflags: -ownership
module timeformat

import sync.arc

fn test_naive_midnight_noon_and_24_hour() {
	assert format_timestamp_naive_time(timestamp(2024, 2, 29, 0, 7, 0, 0), true) == '12:07 AM'
	assert format_timestamp_naive_time(timestamp(2024, 2, 29, 12, 0, 0, 0), true) == '12:00 PM'
	assert format_timestamp_naive_time(timestamp(2024, 2, 29, 23, 8, 0, 0), true) == '11:08 PM'
	assert format_timestamp_naive_time(timestamp(2024, 2, 29, 1, 8, 0, 0), false) == '01:08'
}

fn test_calendar_days_and_localized_offset() {
	f := new_formatter('en-US'.to_owned(), .fallback, UnavailableNativeFormatter{})
	stamp := timestamp(2024, 2, 29, 22, 30, 0, 0)
	reference := timestamp(2024, 3, 1, 0, 30, 0, 0)
	assert f.format_local_timestamp(stamp, reference, .absolute) == 'Yesterday at 10:30 PM'
	assert f.format_localized_timestamp(stamp, reference, 10800, .enhanced_absolute) == 'Today at 1:30 AM'
	assert format_timestamp_naive_date(timestamp(1969, 12, 31, 23, 30, 0, 0), timestamp(1970, 1, 1, 0, 0, 0, 0), false) == 'Yesterday'
}

fn test_relative_boundaries_and_fractional_seconds() {
	stamp := Timestamp{ unix_seconds: 1000, nanosecond: 900000000 }
	assert format_relative_time(stamp, Timestamp{ unix_seconds: 1060 })? == 'Just now'
	assert format_relative_time(stamp, Timestamp{ unix_seconds: 1061 })? == '1 minute ago'
	assert format_relative_time(Timestamp{}, Timestamp{ unix_seconds: 3599 })? == '59 minutes ago'
	assert format_relative_time(Timestamp{}, Timestamp{ unix_seconds: 3600 })? == '1 hour ago'
	assert format_relative_time(Timestamp{}, Timestamp{ unix_seconds: 86399 })? == '23 hours ago'
	assert format_relative_time(Timestamp{}, Timestamp{ unix_seconds: 86400 }) == none
	assert format_relative_time(Timestamp{ unix_seconds: 30 }, Timestamp{})? == 'Just now'
}

fn test_relative_months_years_and_rounding() {
	start := timestamp(2020, 2, 1, 0, 0, 0, 0)
	assert format_relative_date(start, timestamp(2021, 12, 1, 0, 0, 0, 0)) == '1 year, 10 months ago'
	assert format_relative_date(start, timestamp(2022, 2, 1, 0, 0, 0, 0)) == '2 years ago'
	assert format_relative_date(start, timestamp(2025, 8, 1, 0, 0, 0, 0)) == '6 years ago'
	assert calculate_month_difference(timestamp(2020, 11, 30, 0, 0, 0, 0), timestamp(2021, 1, 1, 0, 0, 0, 0)) == 2
	assert format_compound_year_month(13) == '1 year, 1 month ago'
	assert format_relative_date(start, timestamp(2020, 2, 15, 0, 0, 0, 0)) == '2 weeks ago'
}

fn test_fallback_quirks_and_locale_table() {
	f := new_formatter('en-GB'.to_owned(), .fallback, UnavailableNativeFormatter{})
	stamp := timestamp(2024, 2, 24, 15, 0, 0, 0)
	reference := timestamp(2024, 3, 1, 0, 0, 0, 0)
	assert f.format_local_timestamp(stamp, reference, .medium_absolute) == '24/02/2024 15:00'
	assert f.format_date_medium(stamp, reference, false) == '24/02/2024'
	assert f.format_date(reference, reference, false) == 'Today'
	for locale in ['en-US', 'es-MX', 'ccp-BD', 'ms-MY'] {
		assert is_12_hour_time_by_locale(&locale)
	}
	for locale in ['en-GB', 'de-DE', 'C', 'en-us'] {
		assert !is_12_hour_time_by_locale(&locale)
	}
}

struct EchoNative {}

fn (_ EchoNative) format_macos(seconds f64, style DateStyle) !string {
	return '${seconds:.0f}:${style}'
}

fn (_ EchoNative) format_windows(ticks i64, style DateStyle) !string { return '${ticks}:${style}' }

fn test_platform_adapter_dispatch_and_epochs() {
	mac := new_formatter('en-US'.to_owned(), .macos, EchoNative{})
	stamp := timestamp(2001, 1, 1, 0, 0, 0, 0)
	assert mac.format_time(stamp) == '0:short_time'
	assert mac.format_date(stamp, stamp, false) == '0:short_date'
	assert mac.format_date_medium(stamp, stamp, false) == '0:medium_date'
	assert mac.format_local_timestamp(stamp, stamp, .enhanced_absolute) == 'Today at 0:short_time'
	windows := new_formatter('en-US'.to_owned(), .windows, EchoNative{})
	assert windows.format_time(Timestamp{}) == '116444736000000000:short_time'
	assert to_winrt_datetime(timestamp(1601, 1, 1, 0, 0, 0, 0)) == 0
	assert to_winrt_datetime(Timestamp{ unix_seconds: -11644473601, nanosecond: 999999999 }) == 0
}

fn test_windows_native_failure_matches_source_fallback() {
	windows := new_formatter('en-GB'.to_owned(), .windows, UnavailableNativeFormatter{})
	stamp := timestamp(2024, 2, 24, 15, 1, 0, 0)
	assert windows.format_time(stamp) == '3:01 PM'
	// The Rust date fallback uses the timestamp as its own reference.
	assert windows.format_date(stamp, Timestamp{}, false) == 'Today'
	assert windows.format_date_medium(stamp, Timestamp{}, false) == 'Today'
}

struct OrderedNative {
	sequence arc.Atomic[int]
}

fn (native &OrderedNative) format_macos(_ f64, style DateStyle) !string {
	previous := native.sequence.load()
	native.sequence.store(previous + 1)
	return '${previous}:${style}'
}

fn (native &OrderedNative) format_windows(_ i64, style DateStyle) !string {
	previous := native.sequence.load()
	native.sequence.store(previous + 1)
	return '${previous}:${style}'
}

fn test_native_date_precedes_time_for_absolute_timestamps() {
	stamp := timestamp(2024, 2, 24, 12, 0, 0, 0)
	reference := timestamp(2024, 3, 1, 0, 0, 0, 0)
	for platform in [Platform.macos, .windows] {
		formatter := new_formatter('en-US'.to_owned(), platform, OrderedNative{sequence: arc.new_atomic(0)})
		assert formatter.format_local_timestamp(stamp, reference, .absolute) == '0:short_date 1:short_time'
		assert formatter.format_local_timestamp(stamp, reference, .enhanced_absolute) == '2:short_date 3:short_time'
		assert formatter.format_local_timestamp(stamp, stamp, .enhanced_absolute) == 'Today at 4:short_time'
	}
}
