// SPDX-License-Identifier: GPL-3.0-or-later
module timeformat

// Formats a timestamp using one captured locale and the selected platform.
pub fn (formatter &Formatter) format_localized_timestamp(stamp Timestamp, reference Timestamp, timezone int, style TimestampFormat) string {
	return formatter.format_local_timestamp(stamp.to_offset(timezone), reference.to_offset(timezone), style)
}

pub fn (formatter &Formatter) format_local_timestamp(stamp Timestamp, reference Timestamp, style TimestampFormat) string {
	return match style {
		.absolute { formatter.format_absolute_timestamp(stamp, reference, false) }
		.enhanced_absolute { formatter.format_absolute_timestamp(stamp, reference, true) }
		.medium_absolute { formatter.format_absolute_timestamp_medium(stamp, reference) }
		.relative {
			format_relative_time(stamp, reference) or { format_relative_date(stamp, reference) }
		}
	}
}

pub fn (formatter &Formatter) format_date(stamp Timestamp, reference Timestamp, enhanced bool) string {
	return formatter.format_absolute_date(stamp, reference, enhanced)
}

pub fn (formatter &Formatter) format_time(stamp Timestamp) string {
	return formatter.format_absolute_time(stamp)
}

pub fn (formatter &Formatter) format_date_medium(stamp Timestamp, reference Timestamp, enhanced bool) string {
	return formatter.format_absolute_date_medium(stamp, reference, enhanced)
}

fn enhanced_date(stamp Timestamp, reference Timestamp) ?string {
	if stamp.day_number() == reference.day_number() { return 'Today'.to_owned() }
	if stamp.day_number() == reference.day_number() - 1 { return 'Yesterday'.to_owned() }
	return none
}

fn (formatter &Formatter) format_absolute_date(stamp Timestamp, reference Timestamp, enhanced bool) string {
	if formatter.platform == .fallback {
		// todo(linux) respect user's date/time preferences
		return format_timestamp_naive_date(stamp, reference, is_12_hour_time_by_locale(&formatter.locale))
	}
	if enhanced {
		if date := enhanced_date(stamp, reference) { return date }
	}
	return if formatter.platform == .macos {
		formatter.macos_format_date(stamp)
	} else {
		formatter.windows_format_date(stamp)
	}
}

fn (formatter &Formatter) format_absolute_time(stamp Timestamp) string {
	return match formatter.platform {
		.macos { formatter.macos_format_time(stamp) }
		.windows { formatter.windows_format_time(stamp) }
		.fallback {
			format_timestamp_naive_time(stamp, is_12_hour_time_by_locale(&formatter.locale))
		}
	}
}

fn (formatter &Formatter) format_absolute_timestamp(stamp Timestamp, reference Timestamp, enhanced bool) string {
	if formatter.platform == .fallback {
		return formatter.format_timestamp_fallback(stamp, reference)
	}
	if enhanced {
		if date := enhanced_date(stamp, reference) {
			formatted_time := formatter.format_absolute_time(stamp)
			return '${date} at ${formatted_time}'
		}
	}
	date := formatter.format_absolute_date(stamp, reference, enhanced)
	formatted_time := formatter.format_absolute_time(stamp)
	return '${date} ${formatted_time}'
}

fn (formatter &Formatter) format_absolute_date_medium(stamp Timestamp, reference Timestamp, enhanced bool) string {
	if enhanced {
		if date := enhanced_date(stamp, reference) { return date }
	}
	return match formatter.platform {
		.macos { formatter.macos_format_date_medium(stamp) }
		.windows { formatter.windows_format_date_medium(stamp) }
		.fallback {
			format_timestamp_naive_date_medium(stamp, is_12_hour_time_by_locale(&formatter.locale))
		}
	}
}

fn (formatter &Formatter) format_absolute_timestamp_medium(stamp Timestamp, reference Timestamp) string {
	if formatter.platform == .fallback {
		// todo(linux) respect user's date/time preferences
		// todo(windows) respect user's date/time preferences
		return formatter.format_timestamp_fallback(stamp, reference)
	}
	return formatter.format_absolute_date_medium(stamp, reference, false)
}

// This fallback does not respect custom OS date/time preferences.
pub fn format_timestamp_naive_time(stamp Timestamp, twelve_hour bool) string {
	calendar := stamp.calendar()
	if !twelve_hour { return '${calendar.hour:02}:${calendar.minute:02}' }
	meridiem := if calendar.hour >= 12 { 'PM' } else { 'AM' }
	hour := if calendar.hour == 0 {
		12
	} else if calendar.hour >= 13 {
		calendar.hour - 12
	} else {
		calendar.hour
	}
	return '${hour}:${calendar.minute:02} ${meridiem}'
}

pub fn format_timestamp_naive_date(stamp Timestamp, reference Timestamp, twelve_hour bool) string {
	if date := enhanced_date(stamp, reference) { return date }
	return format_timestamp_naive_date_medium(stamp, twelve_hour)
}

pub fn format_timestamp_naive_date_medium(stamp Timestamp, twelve_hour bool) string {
	calendar := stamp.calendar()
	return if twelve_hour {
		'${calendar.month:02}/${calendar.day:02}/${calendar.year}'
	} else {
		'${calendar.day:02}/${calendar.month:02}/${calendar.year}'
	}
}

pub fn format_timestamp_naive(stamp Timestamp, reference Timestamp, twelve_hour bool) string {
	formatted_time := format_timestamp_naive_time(stamp, twelve_hour)
	if date := enhanced_date(stamp, reference) { return '${date} at ${formatted_time}' }
	date := format_timestamp_naive_date_medium(stamp, twelve_hour)
	return '${date} ${formatted_time}'
}

fn (formatter &Formatter) format_timestamp_fallback(stamp Timestamp, reference Timestamp) string {
	return format_timestamp_naive(stamp, reference, is_12_hour_time_by_locale(&formatter.locale))
}

// Returns true if the locale is recognized as a 12-hour time locale.
pub fn is_12_hour_time_by_locale(locale &string) bool {
	return *locale in ['es-MX', 'es-CO', 'es-SV', 'es-NI', 'es-HN', 'en-US', 'en-CA', 'en-AU',
		'en-NZ', 'ar-SA', 'ar-EG', 'ar-JO', 'en-IN', 'hi-IN', 'en-PK', 'ur-PK', 'en-PH', 'fil-PH',
		'bn-BD', 'ccp-BD', 'en-IE', 'ga-IE', 'en-MY', 'ms-MY']
}
