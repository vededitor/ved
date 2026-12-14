// SPDX-License-Identifier: GPL-3.0-or-later
module gitblame

// Returns a BlameEntry by parsing the first line of a `git blame --incremental`
// entry. The line MUST have this format:
//
//     <40-byte-hex-sha1> <sourceline> <resultline> <num-lines>
pub fn new_from_blame_line(line &string) !BlameEntry {
	parts := unicode_fields(line)
	if parts.len < 1 { return error('parsing sha') }
	sha := parse_oid(&parts[0]) or { return error('parsing sha') }
	if parts.len < 2 { return error('parsing original line number') }
	original := u32(parse_unsigned(&parts[1], max_u32) or { return error('parsing original line number') })
	if parts.len < 3 { return error('parsing final line number') }
	final := u32(parse_unsigned(&parts[2], max_u32) or { return error('parsing final line number') })
	if parts.len < 4 { return error('parsing line count') }
	count := u32(parse_unsigned(&parts[3], max_u32) or { return error('parsing line count') })
	start := if final == 0 { u32(0) } else { final - 1 }
	return BlameEntry{sha: sha, range: RowRange{start, start + count}, original_line_number: original}
}

// GitBlameParser parses the output of `git blame --incremental`, which returns
// all the blame-entries for a given path incrementally, as it finds them.
//
// Each entry *always* starts with:
//
//     <40-byte-hex-sha1> <sourceline> <resultline> <num-lines>
//
// Each entry *always* ends with:
//
//     filename <whitespace-quoted-filename-goes-here>
//
// Line numbers are 1-indexed.
//
// A `git blame --incremental` entry looks like this:
//
//    6ad46b5257ba16d12c5ca9f0d4900320959df7f4 2 2 1
//    author Joe Schmoe
//    author-mail <joe.schmoe@example.com>
//    author-time 1709741400
//    author-tz +0100
//    committer Joe Schmoe
//    committer-mail <joe.schmoe@example.com>
//    committer-time 1709741400
//    committer-tz +0100
//    summary Joe's cool commit
//    previous 486c2409237a2c627230589e567024a96751d475 index.js
//    filename index.js
//
// If the entry has the same SHA as an entry that was already printed then no
// signature information is printed:
//
//    6ad46b5257ba16d12c5ca9f0d4900320959df7f4 3 4 1
//    previous 486c2409237a2c627230589e567024a96751d475 index.js
//    filename index.js
//
// More about `--incremental` output: https://mirrors.edge.kernel.org/pub/software/scm/git/docs/git-blame.html
pub struct GitBlameParser {
pub mut:
	entries []BlameEntry
	index map[string]int
	current_entry BlameEntry
	has_current_entry bool
}
pub fn new_parser() GitBlameParser { return GitBlameParser{} }
pub fn (mut parser GitBlameParser) push_line(line &string) ! {
	if !parser.has_current_entry {
		mut entry := new_from_blame_line(line)!
		key := entry.sha.str()
		if slot := parser.index[key] {
			if slot >= 0 && slot < parser.entries.len {
				existing := &parser.entries[slot]
				if text := existing.author { entry.author = text.clone() }
				if text := existing.author_mail { entry.author_mail = text.clone() }
				if stamp := existing.author_time { entry.author_time = i64(stamp) }
				if text := existing.author_tz { entry.author_tz = text.clone() }
				if text := existing.committer_name { entry.committer_name = text.clone() }
				if text := existing.committer_email { entry.committer_email = text.clone() }
				if stamp := existing.committer_time { entry.committer_time = i64(stamp) }
				if text := existing.committer_tz { entry.committer_tz = text.clone() }
				if text := existing.summary { entry.summary = text.clone() }
				entry.boundary = existing.boundary
			}
		}
		parser.current_entry = entry
		parser.has_current_entry = true
		return
	}
	if *line == 'boundary' { parser.current_entry.boundary = true; return }
	mut space := -1
	for i, byte in *line { if byte == ` ` { space = i; break } }
	if space == -1 { return }
	key := line[..space].clone()
	value := line[space + 1..].clone()
	committed := !parser.current_entry.sha.is_zero()
	match key {
		'filename' { parser.current_entry.filename = unquote_git_path(&value); parser.push_current_entry() }
		'previous' {
			mut previous_space := -1
			for i, byte in value { if byte == ` ` { previous_space = i; break } }
			text := if previous_space >= 0 { '${value[..previous_space]} ${unquote_git_path(&value[previous_space + 1..])}' } else { value.clone() }
			parser.current_entry.previous = OptionalText{present: true, text: text}
		}
		'summary' { if committed { parser.current_entry.summary = value.clone() } }
		'author' { if committed { parser.current_entry.author = value.clone() } }
		'author-mail' { if committed { parser.current_entry.author_mail = value.clone() } }
		'author-time' { if committed { parser.current_entry.author_time = parse_signed(&value)! } }
		'author-tz' { if committed { parser.current_entry.author_tz = value.clone() } }
		'committer' { if committed { parser.current_entry.committer_name = value.clone() } }
		'committer-mail' { if committed { parser.current_entry.committer_email = value.clone() } }
		'committer-time' { if committed { parser.current_entry.committer_time = parse_signed(&value)! } }
		'committer-tz' { if committed { parser.current_entry.committer_tz = value.clone() } }
		else {}
	}
}
pub fn (mut parser GitBlameParser) push_current_entry() {
	if !parser.has_current_entry { return }
	entry := parser.current_entry
	parser.current_entry = BlameEntry{}
	parser.has_current_entry = false
	parser.index[entry.sha.str()] = parser.entries.len
	// We only want annotations that have a commit.
	if !entry.sha.is_zero() { parser.entries << entry }
}
