// Zed crates/migrator/src/migrations/m_2025_06_25/settings.rs
// @ 1ee5d079e0c70319134f3579db345be210b808bb.
module migrator

const settings_version_pattern = '(document
    (object
        (pair
            key: (string (string_content) @key)
            value: (object
                (pair
                    key: (string (string_content) @version_key)
                    value: (_) @version_value
                ) @version_pair
            )
        )
    )
    (#eq? @key "agent")
    (#eq? @version_key "version")
)'

const settings_nested_version_pattern = '(document
    (object
        (pair
            key: (string (string_content) @language_models)
            value: (object
                (pair
                    key: (string (string_content) @provider)
                    value: (object
                        (pair
                            key: (string (string_content) @version_key)
                            value: (_) @version_value
                        ) @version_pair
                    )
                )
            )
        )
    )
    (#eq? @language_models "language_models")
    (#match? @provider "^(anthropic|openai)$")
    (#eq? @version_key "version")
)'

pub fn settings_patterns_2025_06_25() MigrationPatterns {
	return MigrationPatterns{values: [
		MigrationPattern{query_source: settings_version_pattern, callback_name: 'remove_version_fields'},
		MigrationPattern{query_source: settings_nested_version_pattern, callback_name: 'remove_nested_version_fields'},
	]}
}

pub fn remove_version_fields(contents &string, matched &MigrationMatch) ?Edit {
	pair := matched.capture('version_pair') or { return none }
	return remove_pair_with_whitespace(contents, matched, pair)
}

pub fn remove_nested_version_fields(contents &string, matched &MigrationMatch) ?Edit {
	pair := matched.capture('version_pair') or { return none }
	return remove_pair_with_whitespace(contents, matched, pair)
}

fn remove_pair_with_whitespace(contents &string, matched &MigrationMatch, pair int) ?Edit {
	if !matched.valid_node(pair) { return none }
	mut range_to_remove := matched.nodes[pair].range
	// Check if there's a comma after this pair
	if next := matched.nodes[pair].next_sibling {
		if matched.valid_node(next) && matched.nodes[next].kind == ',' {
			range_to_remove = ByteRange{start: range_to_remove.start, end: matched.nodes[next].range.end}
		}
	} else {
		// If no next sibling, check if there's a comma before
		if prev := matched.nodes[pair].prev_sibling {
			if matched.valid_node(prev) && matched.nodes[prev].kind == ',' {
				range_to_remove = ByteRange{start: matched.nodes[prev].range.start, end: range_to_remove.end}
			}
		}
	}
	if range_to_remove.start < 0 || range_to_remove.end > contents.len || range_to_remove.start > range_to_remove.end { return none }
	// Include any leading whitespace/newline, including comments
	text_before := (*contents)[..range_to_remove.start]
	if last_newline := text_before.last_index('\n') {
		whitespace_start := last_newline + 1
		potential_whitespace := (*contents)[whitespace_start..range_to_remove.start]
		// Check if it's only whitespace or comments
		mut is_whitespace_or_comment := true
		mut in_comment := false
		chars := potential_whitespace.runes()
		mut i := 0
		for i < chars.len {
			ch := chars[i]
			if in_comment {
				if ch == rune(10) { in_comment = false }
			} else if ch == rune(47) && i + 1 < chars.len && chars[i + 1] == rune(47) {
				in_comment = true
				i++ // Skip the second '/'
			} else if !rust_whitespace(ch) {
				is_whitespace_or_comment = false
				break
			}
			i++
		}
		if is_whitespace_or_comment {
			range_to_remove = ByteRange{start: whitespace_start, end: range_to_remove.end}
		}
	}
	// Also check if we need to include trailing whitespace up to the next line
	text_after := (*contents)[range_to_remove.end..]
	if newline_pos := text_after.index('\n') {
		mut only_whitespace := true
		for ch in text_after[..newline_pos].runes() {
			if !rust_whitespace(ch) { only_whitespace = false; break }
		}
		if only_whitespace {
			range_to_remove = ByteRange{start: range_to_remove.start, end: range_to_remove.end + newline_pos + 1}
		}
	}
	return Edit{range: range_to_remove, replacement: ''.to_owned()}
}
