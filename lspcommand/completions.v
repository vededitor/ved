// SPDX-License-Identifier: GPL-3.0-or-later
module lspcommand

struct SharedDefaultsSlot { mut: value ?SharedCompletionDefaults }
fn (slot &SharedDefaultsSlot) clone_value() ?SharedCompletionDefaults { if shared := slot.value { return shared.clone() }; return none }

pub fn (completion &Completion) cloned_defaults() ?SharedCompletionDefaults { if shared := completion.defaults { return shared.clone() }; return none }

pub struct CompletionRanges implements Copy { pub: replace AnchorRange insert AnchorRange }

pub fn completion_token_range(snapshot &Snapshot, offset int) !ByteRange {
	range, word := snapshot.surrounding_word(snapshot, offset, true)!
	return if word { range } else { ByteRange{start: offset, end: offset} }
}
pub fn new_requested_completion_token(position Anchor, snapshot &Snapshot) !RequestedCompletionToken {
	offset := snapshot.anchor_offset(position)!
	token_start := completion_token_range(snapshot, offset)!.start
	prefix_end := snapshot.anchor_at_offset(offset, .left)
	prefix_start := if token_start < offset { snapshot.anchor_at_offset(token_start, .right) } else { prefix_end }
	return RequestedCompletionToken{position: position, version: snapshot.version.clone(), prefix: AnchorRange{start: prefix_start, end: prefix_end}, separator: snapshot.anchor_at_offset(token_start, .left)}
}
pub fn (token &RequestedCompletionToken) fallback_ranges(snapshot &Snapshot) ?CompletionRanges {
	offset := snapshot.anchor_offset(token.position) or { return none }
	prefix_start := snapshot.anchor_offset(token.prefix.start) or { return none }
	separator_kept := snapshot.can_resolve(token.separator)
	prefix_kept := snapshot.can_resolve(token.prefix.start) || snapshot.can_resolve(token.prefix.end)
	if prefix_start < 0 || offset < prefix_start || offset > snapshot.text.len { return none }
	mut prefix_is_word := true
	for scalar in snapshot.text[prefix_start..offset].runes() { if !snapshot.word_classifier(snapshot, scalar, true) { prefix_is_word = false; break } }
	range := completion_token_range(snapshot, offset) or { return none }
	joined_across_deleted_separator := range.start < prefix_start && !separator_kept
	if !prefix_kept || !prefix_is_word || joined_across_deleted_separator { return none }
	start := snapshot.anchor_at_offset(if range.start < prefix_start { range.start } else { prefix_start }, .left)
	return CompletionRanges{replace: AnchorRange{start: start, end: snapshot.anchor_at_offset(range.end, .right)}, insert: AnchorRange{start: start, end: token.position}}
}
pub fn (token &RequestedCompletionToken) retain_valid_completions(mut responses []CompletionResponse, snapshot &Snapshot) {
	if snapshot.version == token.version { return }
	ranges := token.fallback_ranges(snapshot)
	for mut response in responses {
		original_len := response.completions.len
		mut retained := []Completion{}
		for completion in response.completions {
			if !completion.is_lsp { retained << completion.clone(); continue }
			mut defaults := ?CompletionDefaults(none)
			if shared := completion.defaults { defaults = shared.get().clone() }
			if completion_text_edit(&completion.item, defaults) != none { retained << completion.clone(); continue }
			if valid := ranges {
				retained << Completion{...completion, replace_range: valid.replace, insert_range: valid.insert}
			}
		}
		response.completions = retained
		if response.completions.len != original_len { response.is_incomplete = true }
	}
}
pub fn completion_text_edit(item &CompletionItem, defaults ?CompletionDefaults) ?CompletionTextEdit {
	if explicit := item.text_edit { return explicit.clone() }
	if values := defaults {
		if range := values.edit_range {
			text := item.text_edit_text or { item.label.clone() }
			return CompletionTextEdit{replace: range.replace, insert: range.insert, new_text: text}
		}
	}
	return none
}
pub fn parse_completion_text_edit(edit &CompletionTextEdit, snapshot &Snapshot) ?ParsedCompletionEdit {
	start := snapshot.clip_point(edit.replace.start, .left)
	end := snapshot.clip_point(edit.replace.end, .left)
	if start != edit.replace.start || end != edit.replace.end { return none }
	replace_range := AnchorRange{start: snapshot.anchor_before(start), end: snapshot.anchor_after(end)}
	mut insert_range := ?AnchorRange(none)
	if insert := edit.insert {
		insert_start := snapshot.clip_point(insert.start, .left)
		insert_end := snapshot.clip_point(insert.end, .left)
		if insert_start != insert.start || insert_end != insert.end { return none }
		insert_range = AnchorRange{start: snapshot.anchor_before(insert_start), end: snapshot.anchor_after(insert_end)}
	}
	return ParsedCompletionEdit{replace_range: replace_range, insert_range: insert_range, new_text: edit.new_text.clone()}
}
pub fn completions_from_lsp(command &Command, message &LspCompletionResponse, host &Host, buffer &BufferHandle, server_id u64) !CompletionResponse {
	// Adapter lookup precedes filtering, including an empty completion result.
	server := host.server_for_id(server_id)!
	_ = server
	snapshot := buffer.snapshot()
	mut shared_defaults := SharedDefaultsSlot{}
	if defaults := message.defaults { shared_defaults.value = shared_completion_defaults(defaults.clone()) }
	mut items := []CompletionItem{}
	mut edits := []ParsedCompletionEdit{}
	mut token_range := ?AnchorRange(none)
	for item in message.items {
		// Explicit or default overwrite ranges must be valid in this snapshot.
		if edit := completion_text_edit(&item, message.defaults) {
			if parsed := parse_completion_text_edit(&edit, snapshot) { items << item.clone(); edits << parsed }
		} else {
			// Infer the syntax-aware token only once when the server has supplied
			// neither an explicit edit nor a list-default edit range.
			if token_range == none {
				range := completion_token_range(snapshot, snapshot.anchor_offset(command.anchor)!)!
				token_range = AnchorRange{start: snapshot.anchor_at_offset(range.start, .left), end: snapshot.anchor_at_offset(range.end, .right)}
			}
			range := token_range or { return error('missing token range') }
			// This branch has already established that text_edit is absent.
			new_text := item.insert_text or { item.label.clone() }
			items << item.clone()
			edits << ParsedCompletionEdit{replace_range: range, insert_range: AnchorRange{start: range.start, end: command.anchor}, new_text: new_text.clone()}
		}
	}
	// Transiently invalid edit ranges make the result incomplete so the caller
	// re-queries it; adapter processing preserves the source's positional zip.
	is_incomplete := message.is_incomplete || items.len != message.items.len
	adapter := host.adapters()
	processed := adapter.process_completions(adapter.id, server_id, items)!
	mut result := []Completion{}
	limit := if processed.len < edits.len { processed.len } else { edits.len }
	for i in 0 .. limit {
		mut item := processed[i].clone()
		// Servers such as JDTLS need unchanged items when resolving. Preserve
		// other defaults separately; data is the one field needed for resolve.
		if item.data == none {
			if defaults := message.defaults { item.data = defaults.data }
		}
		defaults := shared_defaults.clone_value()
		edit := edits[i].clone()
		result << Completion{replace_range: edit.replace_range, insert_range: edit.insert_range, new_text: normalize_line_endings(&edit.new_text), server_id: server_id, item: item, defaults: defaults, resolved: false}
	}
	return CompletionResponse{completions: result, is_incomplete: is_incomplete}
}
