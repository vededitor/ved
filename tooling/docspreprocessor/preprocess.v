// SPDX-License-Identifier: GPL-3.0-or-later
module docspreprocessor

import modules.settings.keymapfile
import unicode

const rust_whitespace = '\t\n\v\f\r \u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000'
pub const front_matter_comment = '<!-- ZED_META {} -->'

pub fn handle_preprocessing(book Book, resources &Resources, host &Host) !Book {
	mut result := book
	mut errors := []PreprocessorError{}
	handle_frontmatter(mut result, mut errors)
	template_big_table_of_actions(mut result, resources)
	template_and_validate_keybindings(mut result, resources, mut errors)
	template_and_validate_actions(mut result, resources, mut errors)
	template_and_validate_json_snippets(mut result, resources, host, mut errors)!
	if errors.len > 0 {
		for issue in errors {
			message := '\x1b[31mERROR\x1b[0m: ${issue.str()}'
			host.warning(&message)
		}
		return error('Found ${errors.len} errors in docs')
	}
	return result
}

pub fn handle_frontmatter(mut book Book, mut errors []PreprocessorError) {
	for mut item in book.items {
		if item.kind != .chapter { continue }
		trimmed := item.chapter.content.trim_left(rust_whitespace)
		if !trimmed.starts_with('---') { continue }
		end_relative := trimmed[3..].index('---') or { continue }
		end := item.chapter.content.len - trimmed.len + 3 + end_relative + 3
		frontmatter := trimmed[3..3 + end_relative].trim(rust_whitespace).trim(' -\n')
		mut metadata := keymapfile.json_object()
		if frontmatter.len > 0 {
			for line in frontmatter.split_into_lines() {
				colon := line.index(':') or {
					add_error(mut errors, PreprocessorError{ kind: .invalid_frontmatter, value: chapter_breadcrumbs(&item.chapter) + ': ' + line })
					continue
				}
				name := line[..colon].trim(rust_whitespace)
				value := line[colon + 1..].trim(rust_whitespace)
				metadata.put(name, keymapfile.json_string(value))
			}
		}
		item.chapter.content = front_matter_comment.replace('{}', metadata.str()) + item.chapter.content[end..]
	}
}

pub fn template_big_table_of_actions(mut book Book, resources &Resources) {
	needle := '{#ACTIONS_TABLE#}'
	for mut item in book.items {
		if item.kind != .chapter { continue }
		if start := item.chapter.content.last_index(needle) {
			item.chapter.content = item.chapter.content[..start] + generate_big_table_of_actions(resources) + item.chapter.content[start + needle.len..]
		}
	}
}

struct Template {
	start   int
	end     int
	name    string
	overlay ?string
}

fn is_word(value rune) bool {
	return unicode.is_alphabetic(value) || unicode.is_digit(value) || unicode.is_mark(value) || unicode.category(value) == unicode.cat_pc || value in [
		rune(0x200c),
		0x200d,
	]
}

// Equivalent to the source's dot-all, non-greedy action/keybinding patterns.
// Byte offsets are preserved while Unicode whitespace and overlay names match
// regex's Unicode character classes.
fn find_template(text &string, kind string, from int) ?Template {
	prefix := '{#' + kind
	mut offset := from
	for offset < text.len {
		relative := text[offset..].index(prefix) or { return none }
		start := offset + relative
		mut cursor := start + prefix.len
		offset = cursor
		mut overlay := ?string(none)
		if kind == 'kb' && cursor < text.len && (*text)[cursor] == `:` {
			cursor++
			begin := cursor
			for value in text[cursor..].runes() {
				if !is_word(value) { break }
				cursor += value.length_in_bytes()
			}
			if cursor == begin { continue }
			overlay = text[begin..cursor]
		}
		first_space := cursor
		for value in text[cursor..].runes() {
			if !unicode.is_space(value) { break }
			cursor += value.length_in_bytes()
		}
		if cursor == first_space { continue }
		closing := text[cursor..].index('}') or { return none }
		return Template{ start: start, end: cursor + closing + 1, name: text[cursor..cursor + closing].trim(rust_whitespace), overlay: overlay }
	}
	return none
}

pub fn template_and_validate_keybindings(mut book Book, resources &Resources, mut errors []PreprocessorError) {
	for mut item in book.items {
		if item.kind != .chapter { continue }
		mut output := ''.to_owned()
		mut cursor := 0
		for {
			capture := find_template(&item.chapter.content, 'kb', cursor) or { break }
			output += item.chapter.content[cursor..capture.start]
			cursor = capture.end
			if is_missing_action(resources, &capture.name) {
				add_error(mut errors, new_for_not_found_action(resources, capture.name.clone()))
				continue
			}
			mut overlay := ?KeymapOverlay(none)
			if name := capture.overlay {
				overlay = parse_overlay(&name) or {
					add_error(mut errors, PreprocessorError{ kind: .unknown_overlay, value: name.clone() })
					continue
				}
			}
			macos := find_binding_with_overlay(resources, .macos, &capture.name, overlay) or { '' }
			linux := find_binding_with_overlay(resources, .linux, &capture.name, overlay) or { '' }
			if macos.len == 0 && linux.len == 0 {
				output += '<div>No default binding</div>'
				continue
			}
			macos_binding := format_binding(macos)
			linux_binding := format_binding(linux)
			output += '<kbd class="keybinding">${macos_binding}&#124;${linux_binding}</kbd>'
		}
		output += item.chapter.content[cursor..]
		item.chapter.content = output
	}
}

pub fn template_and_validate_actions(mut book Book, resources &Resources, mut errors []PreprocessorError) {
	for mut item in book.items {
		if item.kind != .chapter { continue }
		mut output := ''.to_owned()
		mut cursor := 0
		for {
			capture := find_template(&item.chapter.content, 'action', cursor) or { break }
			output += item.chapter.content[cursor..capture.start]
			cursor = capture.end
			if action := resources.find_action_by_name(&capture.name) {
				output += '<code class="hljs">${action.human_name}</code>'
			} else {
				if actions_available(resources) {
					add_error(mut errors, new_for_not_found_action(resources, capture.name.clone()))
				}
				output += '<code class="hljs">${capture.name}</code>'
			}
		}
		output += item.chapter.content[cursor..]
		item.chapter.content = output
	}
}

pub fn template_and_validate_json_snippets(mut book Book, resources &Resources, host &Host, mut errors []PreprocessorError) ! {
	schema := host.settings_schema()!
	validator := host.compile_schema(&schema) or { return error('failed to compile settings JSON schema: ${err}') }
	// The keymap schema is built from the action manifest. When `actions.json`
	// is unavailable (e.g. when running outside of CI without first generating
	// it) there are no actions, which produces an invalid schema (an empty
	// `anyOf`). In that case we skip keymap snippet validation rather than
	// panicking, consistent with the action validation skipped above.
	if actions_available(resources) {
		keymap_schema := keymap_schema_for_actions(&resources.manifest.actions, &resources.manifest.schema_definitions, host)
		keymap_validator := host.compile_schema(&keymap_schema) or { return error('failed to compile keymap JSON schema: ${err}') }
		for_each_labeled_code_block_mut(mut book, host, &validator, &keymap_validator, true, mut errors)
	} else {
		for_each_labeled_code_block_mut(mut book, host, &validator, &validator, false, mut errors)
	}
}

pub fn for_each_labeled_code_block_mut(mut book Book, host &Host, settings &Validator, keymap &Validator, has_actions bool, mut errors []PreprocessorError) {
	prefix := '```json ['
	for mut item in book.items {
		if item.kind != .chapter { continue }
		mut offset := 0
		for offset < item.chapter.content.len {
			relative := item.chapter.content[offset..].index(prefix) or { break }
			loc := offset + relative
			tag_start := loc + prefix.len
			offset = tag_start
			relative_end := item.chapter.content[tag_start..].index(']') or {
				add_error(mut errors, new_for_invalid_settings_json(&item.chapter, loc, item.chapter.content[loc..tag_start], 'Unclosed JSON block tag'))
				continue
			}
			tag_end := tag_start + relative_end
			tag := item.chapter.content[tag_start..tag_end]
			if tag.contains('\n') {
				add_error(mut errors, new_for_invalid_settings_json(&item.chapter, loc, item.chapter.content[loc..tag_start], 'Unclosed JSON block tag'))
				continue
			}
			snippet_start := tag_end + 1
			offset = snippet_start
			closing := item.chapter.content[snippet_start..].index('```') or {
				add_error(mut errors, new_for_invalid_settings_json(&item.chapter, loc, item.chapter.content[loc..tag_end + 1], 'Missing closing code block'))
				continue
			}
			snippet_end := snippet_start + closing
			offset = snippet_end + 3
			snippet := item.chapter.content[snippet_start..snippet_end]
			validate_snippet(&tag, &snippet, host, settings, keymap, has_actions) or {
				add_error(mut errors, new_for_invalid_settings_json(&item.chapter, loc, item.chapter.content[loc..snippet_end + 3], err.msg()))
				continue
			}
			offset -= tag_end + 1 - (tag_start - 1)
			item.chapter.content = item.chapter.content[..tag_start - 1] + item.chapter.content[tag_end + 1..]
		}
	}
}

fn validate_snippet(label &string, snippet &string, host &Host, settings &Validator, keymap &Validator, has_actions bool) ! {
	mut text := snippet.replace('\n>', '\n').trim(rust_whitespace)
	for text.starts_with('//') {
		if end := text.index('\n') {
			text = text[end..].trim(rust_whitespace)
		} else {
			text = ''
			break
		} // A comment-only snippet must terminate, not loop forever.
	}
	if *label == 'keymap' && !has_actions { return }
	object := *label in ['settings', 'icon-theme']
	if *label !in ['settings', 'keymap', 'debug', 'tasks', 'icon-theme', 'semantic_token_rules'] {
		return error('Unexpected JSON code block tag: ${*label}')
	}
	open := if object { '{' } else { '[' }
	close := if object { '}' } else { ']' }
	if !text.starts_with(open) || !text.ends_with(close) { text = open + text + '\n' + close }
	value := keymapfile.parse_json(&text, true)!
	if *label in ['settings', 'keymap'] {
		messages := if *label == 'settings' {
			settings.validate(settings.id, &value)
		} else {
			keymap.validate(keymap.id, &value)
		}
		if messages.len > 0 { return error(messages.join('\n')) }
	} else {
		host.validate_typed(label, &value)!
	}
}
