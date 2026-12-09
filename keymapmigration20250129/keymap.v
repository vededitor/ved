// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/migrator/src/migrations/m_2025_01_29/keymap.rs at 1ee5d079.
module keymapmigration20250129

pub struct ByteRange {
pub:
	start int
	end int
}

pub struct Capture {
pub:
	index u32
	range ByteRange
}

// Typed tree-sitter boundary: the caller supplies the original query capture
// indexes and match byte ranges. The transformation rules execute here.
pub struct Query {
pub:
	capture_indexes map[string]u32
}

pub struct QueryMatch {
pub:
	captures []Capture
}

pub struct Replacement {
pub:
	range ByteRange
	text string
}

pub enum Pattern {
	action_array
	action_array_argument_object
	action_string
	context
}

pub const keymap_patterns = [Pattern.action_array, .action_array_argument_object, .action_string, .context]

fn captured(mat &QueryMatch, query &Query, name string) ?ByteRange {
	index := query.capture_indexes[name] or { return none }
	for capture in mat.captures {
		if capture.index == index { return capture.range }
	}
	return none
}

fn source_text(contents &string, span ByteRange) ?string {
	if span.start < 0 || span.end < span.start || span.end > contents.len { return none }
	if (span.start < contents.len && (*contents)[span.start] & 0xc0 == 0x80)
		|| (span.end < contents.len && (*contents)[span.end] & 0xc0 == 0x80) { return none }
	return (*contents)[span.start..span.end].clone()
}

pub fn replace_array_with_single_string(contents &string, mat &QueryMatch, query &Query) ?Replacement {
	mut action := ''
	mut argument := ''
	mut replacement := ''
	array := captured(mat, query, 'array')?
	action = source_text(contents, captured(mat, query, 'action_name')?)?
	argument = source_text(contents, captured(mat, query, 'argument')?)?
	replacement = transform_array['${action}\x00${argument}'] or { return none }
	return Replacement{range: array, text: '"${replacement}"'}
}

/// [ "editor::FoldAtLevel", { "level": 1 } ] -> [ "editor::FoldAtLevel", 1 ]
pub fn replace_action_argument_object_with_single_value(contents &string, mat &QueryMatch, query &Query) ?Replacement {
	mut action := ''
	mut key := ''
	mut value := ''
	mut replacement := ''
	array := captured(mat, query, 'array')?
	action = source_text(contents, captured(mat, query, 'action_name')?)?
	key = source_text(contents, captured(mat, query, 'argument_key')?)?
	value = source_text(contents, captured(mat, query, 'argument_value')?)?
	replacement = unwrap_objects['${action}\x00${key}'] or { return none }
	return Replacement{range: array, text: '["${replacement}", ${value}]'}
}

pub fn replace_string_action(contents &string, mat &QueryMatch, query &Query) ?Replacement {
	mut action := ''
	mut replacement := ''
	span := captured(mat, query, 'action_name')?
	action = source_text(contents, span)?
	replacement = string_replace[action] or { return none }
	return Replacement{range: span, text: replacement.clone()}
}

pub fn rename_context_key(contents &string, mat &QueryMatch, query &Query) ?Replacement {
	mut old := ''
	mut updated := ''
	span := captured(mat, query, 'context_predicate')?
	old = source_text(contents, span)?
	// Both keys have the same prefix, so either HashMap iteration order in
	// Rust produces the same final substitution.
	updated = old.clone()
	for key, value in context_replace { updated = updated.replace(key, value) }
	if updated == old { return none }
	return Replacement{range: span, text: updated}
}

pub fn apply_pattern(pattern Pattern, contents &string, mat &QueryMatch, query &Query) ?Replacement {
	return match pattern {
		.action_array { replace_array_with_single_string(contents, mat, query) }
		.action_array_argument_object { replace_action_argument_object_with_single_value(contents, mat, query) }
		.action_string { replace_string_action(contents, mat, query) }
		.context { rename_context_key(contents, mat, query) }
	}
}
