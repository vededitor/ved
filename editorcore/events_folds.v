// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

pub struct StoredFold implements IClone {
pub:
	start             int
	end               int
	start_fingerprint ?string
	end_fingerprint   ?string
}

pub struct RestoredFold implements IClone {
pub:
	start             int
	end               int
	start_fingerprint string
	end_fingerprint   string
}

pub struct FoldRestoration implements IClone {
pub mut:
	folds     []RestoredFold
	migration []RestoredFold
}

fn event_clip_utf8(text string, offset int, right bool) int {
	mut clipped := if offset < 0 {
		0
	} else if offset > text.len {
		text.len
	} else {
		offset
	}
	for clipped > 0 && clipped < text.len && text[clipped] & u8(0xc0) == u8(0x80) {
		if right { clipped++ } else { clipped-- }
	}
	return clipped
}

fn event_contains_at(text string, offset int, needle string) bool {
	return offset >= 0 && offset <= text.len && needle.len <= text.len - offset
		&& text[offset..offset + needle.len] == needle
}

// editor.rs:11326–11344. The Rust chars_at traversal searches only UTF-8
// boundaries and does not add an extra probe after its final character.
fn event_find_fingerprint(text string, fingerprint string, search_start int) ?int {
	mut offset := event_clip_utf8(text, search_start, false)
	search_end := if text.len >= fingerprint.len { text.len - fingerprint.len } else { 0 }
	for offset < text.len {
		if offset > search_end { break }
		if event_contains_at(text, offset, fingerprint) { return offset }
		offset++
		for offset < text.len && text[offset] & u8(0xc0) == u8(0x80) { offset++ }
	}
	return none
}

// editor.rs:11346–11407. Fingerprint searches advance in stored document order
// so repeated snippets do not restore several folds onto the first occurrence.
pub fn restore_stored_folds(text string, stored []StoredFold, needs_migration bool) FoldRestoration {
	mut result := FoldRestoration{}
	mut search_start := 0
	for fold in stored {
		start_fingerprint := fold.start_fingerprint or { continue }
		end_fingerprint := fold.end_fingerprint or { continue }
		end_check := if fold.end > end_fingerprint.len { fold.end - end_fingerprint.len } else { 0 }
		start_matches := fold.start < text.len && event_contains_at(text, fold.start, start_fingerprint)
		end_matches := end_check >= fold.start && fold.end <= text.len
			&& event_contains_at(text, end_check, end_fingerprint)
		mut start := fold.start
		mut end := fold.end
		if !start_matches || !end_matches {
			start = event_find_fingerprint(text, start_fingerprint, search_start) or { continue }
			if start_fingerprint == end_fingerprint {
				end = start + (fold.end - fold.start)
			} else {
				end_position := event_find_fingerprint(text, end_fingerprint, start + start_fingerprint.len) or { continue }
				end = end_position + end_fingerprint.len
			}
		}
		search_start = end
		if end <= start { continue }
		if needs_migration {
			result.migration << RestoredFold{
				start:             start
				end:               end
				start_fingerprint: start_fingerprint.clone()
				end_fingerprint:   end_fingerprint.clone()
			}
		}
		result.folds << RestoredFold{
			start:             event_clip_utf8(text, start, false)
			end:               event_clip_utf8(text, end, true)
			start_fingerprint: start_fingerprint.clone()
			end_fingerprint:   end_fingerprint.clone()
		}
	}
	return result
}
