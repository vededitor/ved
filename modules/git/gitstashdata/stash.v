// Zed crates/git/src/stash.rs @ 1ee5d079e0c70319134f3579db345be210b808bb, rank 1142.
module gitstashdata

import modules.git.gitcore
import sync.arc
import strconv
import log

pub struct StashEntry implements IClone {
pub:
	index usize
	oid gitcore.Oid
	message string
	branch ?string
	timestamp i64
}
pub struct GitStash {
pub mut:
	entries ?arc.Arc[[]StashEntry]
}
pub fn (stash &GitStash) clone() GitStash {
	if entries := stash.entries { return GitStash{entries: entries.clone()} }
	return GitStash{}
}
pub fn (mut stash GitStash) apply(other GitStash) { stash.entries = other.entries }
pub fn from_str(s &string) !GitStash {
	if s.trim_space().len == 0 { return GitStash{} }
	mut entries := []StashEntry{}
	mut errors := []string{}
	for line_num, line in s.split_into_lines() {
		if line.trim_space().len == 0 { continue }
		entry := parse_stash_line(&line) or {
			errors << 'Line ${line_num + 1}: ${err}'
			continue
		}
		entries << entry
	}
	// If we have some valid entries but also some errors, log the errors but continue.
	if errors.len > 0 && entries.len > 0 {
		log.warn('Failed to parse some stash entries: ${errors.join(", ")}')
	} else if errors.len > 0 {
		return error('Failed to parse stash entries: ${errors.join(", ")}')
	}
	return GitStash{entries: arc.new(entries)}
}
// Parse a single stash line in the format: "stash@{N}\0<oid>\0<timestamp>\0<message>".
pub fn parse_stash_line(line &string) !StashEntry {
	parts := line.split_nth('\x00', 4)
	if parts.len != 4 { return error('Expected 4 null-separated parts, got ${parts.len}') }
	index := parse_stash_index(&parts[0]) or { return error("Failed to parse stash index from '${parts[0]}': ${err}") }
	oid := gitcore.oid_from_str(&parts[1]) or { return error("Failed to parse OID from '${parts[1]}': ${err}") }
	timestamp := strconv.parse_int(parts[2].clone(), 10, 64) or { return error("Failed to parse timestamp from '${parts[2]}': ${err}") }
	message := parse_stash_message(&parts[3])
	return StashEntry{index: index, oid: oid, message: message.text, branch: message.branch, timestamp: timestamp}
}
// Parse stash index from format "stash@{N}" where N is the index.
pub fn parse_stash_index(input &string) !usize {
	trimmed := input.trim_space()
	if !trimmed.starts_with('stash@{') || !trimmed.ends_with('}') {
		return error("Invalid stash index format: expected 'stash@{N}'")
	}
	index_str := trimmed[7..trimmed.len-1]
	n := strconv.parse_uint(index_str.clone(), 10, int(sizeof(usize) * 8)) or {
		return error("Invalid stash index number: '${index_str}'")
	}
	return usize(n)
}
pub struct StashMessage { pub: branch ?string; text string }
// Parse stash message and extract branch information if present.
//
// Handles the following formats:
// - "WIP on <branch>: <message>" -> (Some(branch), message)
// - "On <branch>: <message>" -> (Some(branch), message)
// - "<message>" -> (None, message)
pub fn parse_stash_message(input &string) StashMessage {
	// Handle "WIP on <branch>: <message>" pattern.
	// Handle "On <branch>: <message>" pattern.
	for prefix in ['WIP on ', 'On '] {
		if input.starts_with(prefix) {
			stripped := (*input)[prefix.len..]
			if colon := stripped.index(': ') {
				if colon > 0 && colon + 2 < stripped.len {
					return StashMessage{branch: stripped[..colon].clone(), text: stripped[colon+2..].clone()}
				}
			}
		}
	}
	// Fallback: treat entire input as message with no branch.
	return StashMessage{text: input.clone()}
}
