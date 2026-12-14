// Zed crates/git_ui/src/git_timestamp.rs.
module gittimestamp

import time
pub enum TimestampFormat { relative enhanced_absolute absolute }
pub enum GitDateStyle { relative absolute }
// Project settings and localized time formatter are provided by the sibling
// application, including timezone offsets and locale-specific formatting.
pub interface TimestampHost {
	now_utc() time.Time
	local_offset() int
	custom_format(timestamp time.Time) ?string
	format_localized(timestamp time.Time,reference time.Time,offset int,format TimestampFormat) string
}
pub fn format_git_timestamp(timestamp time.Time,format TimestampFormat,host &TimestampHost) string {
	return format_timestamp(timestamp,host.now_utc(),host.local_offset(),format,host)
}
pub fn format_git_date(timestamp time.Time,style GitDateStyle,host &TimestampHost) string {
	format:=if style==.relative {TimestampFormat.relative} else {TimestampFormat.enhanced_absolute}
	return format_git_timestamp(timestamp,format,host)
}
pub fn longest_git_dates(host &TimestampHost) [3]string {
	offset:=host.local_offset()
	now:=host.now_utc()
	// Wednesday, September 25 at 23:59:59 has the longest weekday, month name, day, and time.
	september:=time.Time{year:2024,month:9,day:25,hour:23,minute:59,second:59}.add_seconds(-offset)
	// December 25 is also a Wednesday and has the longest unpadded month number.
	december:=time.Time{year:2024,month:12,day:25,hour:23,minute:59,second:59}.add_seconds(-offset)
	// The locale format shows recent commits as "Yesterday at 11:59 PM", which is wider than
	// an older date.
	return [format_timestamp(september,now,offset,.enhanced_absolute,host),format_timestamp(december,now,offset,.enhanced_absolute,host),format_timestamp(september,september.add_days(1),offset,.enhanced_absolute,host)]!
}
fn format_timestamp(timestamp time.Time,reference time.Time,offset int,format TimestampFormat,host &TimestampHost) string {
	if format!=.relative {
		if custom:=host.custom_format(timestamp.add_seconds(offset)) {return custom}
	}
	return host.format_localized(timestamp,reference,offset,format)
}
