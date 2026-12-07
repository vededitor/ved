// SPDX-License-Identifier: GPL-3.0-or-later
module gitblame

pub enum HashFormat { sha1 sha256 }
// Oid is Copy in the pinned sibling; abbreviated SHA-1 text is right-padded.
pub struct Oid implements Copy { pub: bytes [32]u8 format HashFormat }
pub fn parse_oid(value &string) !Oid {
	if !((value.len > 0 && value.len <= 40) || value.len == 64) { return error('invalid object id length') }
	mut bytes := [32]u8{}
	for i, byte in *value {
		digit := if byte >= `0` && byte <= `9` { byte - `0` }
			else if byte >= `a` && byte <= `f` { byte - `a` + 10 }
			else if byte >= `A` && byte <= `F` { byte - `A` + 10 }
			else { return error('invalid object id hex') }
		if i % 2 == 0 { bytes[i / 2] = digit << 4 } else { bytes[i / 2] |= digit }
	}
	return Oid{bytes: bytes, format: if value.len == 64 { .sha256 } else { .sha1 }}
}
pub fn (oid Oid) str() string {
	digits := '0123456789abcdef'
	width := if oid.format == .sha1 { 20 } else { 32 }
	mut output := []u8{cap: width * 2}
	for i in 0..width { output << digits[oid.bytes[i] >> 4]; output << digits[oid.bytes[i] & 15] }
	return output.bytestr()
}
pub fn (oid Oid) is_zero() bool {
	width := if oid.format == .sha1 { 20 } else { 32 }
	for i in 0..width { if oid.bytes[i] != 0 { return false } }
	return true
}
pub struct RowRange { pub: start u32 end u32 }
// Explicit Option storage keeps a borrowed filename tied to the entry itself.
pub struct OptionalText implements IClone { pub: present bool text string }
pub struct BlameEntry implements IClone {
pub mut:
	sha Oid
	range RowRange
	original_line_number u32
	author ?string
	author_mail ?string
	author_time ?i64
	author_tz ?string
	committer_name ?string
	committer_email ?string
	committer_time ?i64
	committer_tz ?string
	summary ?string
	previous OptionalText
	filename string
	boundary bool
}
pub struct Blame implements IClone {
pub:
	entries []BlameEntry
	messages map[string]string
	tag_names map[string][]string
}
// Missing repository::RepoPath and time services supply validated native values.
pub struct RepoPath implements IClone { pub: value string }
pub type RepoPathFactory = fn (&string) !RepoPath
pub struct RevisionTarget implements IClone { pub: sha Oid path RepoPath }
pub struct Previous['a] { pub: owner &'a BlameEntry sha Oid filename &'a string }
pub struct OffsetDateTime { pub: unix_seconds i64 offset_seconds int }
pub interface TimeHost {
mut:
	parse_offset_hour_minute(value &string) !int
	from_unix_timestamp(seconds i64) !OffsetDateTime
	to_offset(value OffsetDateTime, seconds int) OffsetDateTime
	now_utc() OffsetDateTime
}
pub fn (entry &BlameEntry) previous_sha_and_filename['a]() ?Previous['a] {
	if !entry.previous.present { return none }
	for i, byte in entry.previous.text {
		if byte == ` ` {
			sha := parse_oid(&entry.previous.text[..i]) or { return none }
			return Previous{owner: entry, sha: sha, filename: &entry.previous.text[i + 1..]}
		}
	}
	return none
}
pub fn (entry &BlameEntry) revision_target(highlighted ?Oid, make_path RepoPathFactory) ?RevisionTarget {
	if entry.sha.is_zero() { return none }
	if sha := highlighted { if sha == entry.sha { return none } }
	path := make_path(&entry.filename) or { return none }
	return RevisionTarget{entry.sha, path}
}
pub fn (entry &BlameEntry) previous_revision_target(make_path RepoPathFactory) ?RevisionTarget {
	previous := entry.previous_sha_and_filename() or { return none }
	path := make_path(previous.filename) or { return none }
	return RevisionTarget{previous.sha, path}
}
pub fn (entry &BlameEntry) author_offset_date_time(mut host TimeHost) !OffsetDateTime {
	if seconds := entry.author_time {
		if zone := entry.author_tz {
			offset := host.parse_offset_hour_minute(&zone)!
			utc := host.from_unix_timestamp(seconds)!
			return host.to_offset(utc, offset)
		}
	}
	// Directly return current time in UTC if there's no committer time or timezone
	return host.now_utc()
}
