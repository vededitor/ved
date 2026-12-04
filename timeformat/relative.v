// SPDX-License-Identifier: GPL-3.0-or-later
module timeformat

fn duration_minutes(stamp Timestamp, reference Timestamp) i64 {
	mut seconds := reference.unix_seconds - stamp.unix_seconds
	nanos := reference.nanosecond - stamp.nanosecond
	if seconds > 0 && nanos < 0 { seconds-- }
	if seconds < 0 && nanos > 0 { seconds++ }
	return seconds / 60
}

pub fn format_relative_time(stamp Timestamp, reference Timestamp) ?string {
	minutes := duration_minutes(stamp, reference)
	if minutes == 0 { return 'Just now'.to_owned() }
	if minutes == 1 { return '1 minute ago'.to_owned() }
	if minutes >= 2 && minutes <= 59 { return '${minutes} minutes ago' }
	hours := minutes / 60
	if hours == 1 { return '1 hour ago'.to_owned() }
	if hours >= 2 && hours <= 23 { return '${hours} hours ago' }
	return none
}

pub fn format_relative_date(stamp Timestamp, reference Timestamp) string {
	days := reference.day_number() - stamp.day_number()
	if days == 0 { return 'Today'.to_owned() }
	if days == 1 { return 'Yesterday'.to_owned() }
	if days >= 2 && days <= 6 { return '${days} days ago' }
	weeks := days / 7
	if weeks == 1 { return '1 week ago'.to_owned() }
	if weeks >= 2 && weeks <= 4 { return '${weeks} weeks ago' }
	months := calculate_month_difference(stamp, reference)
	if months <= 1 { return '1 month ago'.to_owned() }
	if months <= 11 { return '${months} months ago' }
	// Match git's show_date_relative: under five years retain years and months.
	if months < 60 { return format_compound_year_month(months) }
	// Beyond five years, round to the nearest year.
	return '${(months + 6) / 12} years ago'
}

pub fn format_compound_year_month(months_total u64) string {
	years := months_total / 12
	months := months_total % 12
	year_unit := if years == 1 { 'year' } else { 'years' }
	if months == 0 { return '${years} ${year_unit} ago' }
	month_unit := if months == 1 { 'month' } else { 'months' }
	return '${years} ${year_unit}, ${months} ${month_unit} ago'
}

// The reference timestamp should always be greater than the timestamp.
pub fn calculate_month_difference(stamp Timestamp, reference Timestamp) u64 {
	a := stamp.calendar()
	b := reference.calendar()
	month_diff := if b.month >= a.month {
		u64(b.month - a.month)
	} else {
		u64(12 - a.month + b.month)
	}
	year_diff := u64(b.year - a.year)
	if year_diff == 0 { return u64(b.month) - u64(a.month) }
	if month_diff == 0 { return year_diff * 12 }
	if a.month > b.month { return (year_diff - 1) * 12 + month_diff }
	return year_diff * 12 + month_diff
}
