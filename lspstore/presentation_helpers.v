module lspstore

import json2
import math
import sync.stdatomic

__global prompt_request_sequence = u64(0)

pub fn resolve_word_completion(snapshot &BufferSnapshot, mut completion Completion) {
	if completion.source.kind != .buffer_word || completion.source.resolved { return }
	start := snapshot.offset_for_point(completion.source.word_range.start)
	end := snapshot.offset_for_point(completion.source.word_range.end)
	if start > end || completion.new_text != snapshot.text[start..end] { return }
	for run in snapshot.syntax_runs {
		left := math.max(run.range.start, start)
		right := math.min(run.range.end, end)
		if left < right {
			completion.label.runs << LabelRun{ range: OffsetRange{ start: left - start, end: right - start }, highlight_id: run.highlight_id }
		}
	}
	completion.source.resolved = true
}

pub fn remove_empty_hover_blocks(hover Hover) ?Hover {
	mut result := hover
	result.contents = result.contents.filter(it.text.trim_space() != '')
	if result.contents.len == 0 { return none }
	return result
}

pub fn dedup_call_hierarchy_items(items []CallHierarchyItem) []CallHierarchyItem {
	mut seen := map[string]bool{}
	mut result := []CallHierarchyItem{}
	for item in items {
		key := '${item.buffer_id}:${json2.encode(item.selection_range)}:${item.name}'
		if key !in seen {
			seen[key] = true
			result << item.clone()
		}
	}
	return result
}

pub fn deduplicate_hovers(hovers []Hover) []Hover {
	mut result := []Hover{}
	for hover in hovers {
		mut duplicate := false
		for unique in result {
			if unique.contents == hover.contents {
				duplicate = true
				break
			}
		}
		if !duplicate { result << hover.clone() }
	}
	return result
}

pub fn populate_labels_for_completions(cores []CoreCompletion, language_name string, labels []?CodeLabel) []Completion {
	mut completions := []Completion{}
	mut label_index := 0
	for core in cores {
		mut label := CodeLabel.plain(core.new_text.clone())
		mut documentation := ?CompletionDocumentation(none)
		mut insert_text_mode := ?int(none)
		if core.source.kind == .lsp {
			item := completion_item_with_defaults(&core.source)
			label = fallback_completion_label(&item)
			if label_index < labels.len {
				if styled := labels[label_index] { label = styled }
			}
			label_index++
			documentation = item.documentation
			insert_text_mode = item.insert_text_mode
		}
		ensure_uniform_list_compatible_label(mut label)
		completions << Completion{ label: label, documentation: documentation, insert_text_mode: insert_text_mode, replace_range: core.replace_range.clone(), new_text: core.new_text.clone(), source: core.source.clone() }
	}
	return completions
}

// The external language grammar may provide styled labels through `labels`.
// Its text-only fallback still preserves detail/description and filter ranges.
fn fallback_completion_label(item &LspCompletionItem) CodeLabel {
	fields := json2.decode[map[string]json2.Any](item.raw_json.clone()) or { map[string]json2.Any{} }
	mut detail := if item.detail != '' { ?string(item.detail.clone()) } else { ?string(none) }
	mut filter_text := if item.filter_text != '' {
		?string(item.filter_text.clone())
	} else {
		?string(none)
	}
	mut description := ?string(none)
	if value := fields['detail'] {
		if value is string { detail = value.clone() }
	}
	if value := fields['filterText'] {
		if value is string { filter_text = value.clone() }
	}
	if label_details := fields['labelDetails'] {
		if label_details is map[string]json2.Any {
			if value := label_details['description'] {
				if value is string { description = value.clone() }
			}
		}
	}
	mut text := item.label.clone()
	mut appended_detail := false
	if value := detail {
		if value != item.label {
			text += ' ' + value
			appended_detail = true
		}
	}
	if !appended_detail {
		if value := description {
			if value != item.label { text += ' ' + value }
		}
	}
	mut range := OffsetRange{ end: item.label.len }
	if filter := filter_text {
		if index := text.index(filter.clone()) {
			range = OffsetRange{ start: index, end: index + filter.len }
		}
	}
	return CodeLabel{ text: text, filter_range: range }
}

pub fn collapse_newlines(text string, separator string) string {
	mut lines := []string{}
	for line in text.split_into_lines() {
		trimmed := line.trim_space()
		if trimmed != '' { lines << trimmed }
	}
	return lines.join(separator)
}

pub fn ensure_uniform_list_compatible_label(mut label CodeLabel) {
	mut new_text := ''
	mut offsets := []int{len: label.text.len + 1}
	mut previous_space := false
	mut new_index := 0
	mut old_index := 0
	mut removed_newline := false
	for ch in label.text.runes() {
		offsets[old_index] = new_index
		match ch {
			`\r`, `\n` {
				removed_newline = true
				if !previous_space {
					new_text += ' '
					new_index++
					previous_space = true
				}
			}
			` `, `\t` {
				if !previous_space {
					new_text += ' '
					new_index++
					previous_space = true
				}
			}
			else {
				new_text += ch.str()
				new_index += ch.str().len
				previous_space = false
			}
		}
		old_index += ch.str().len
	}
	offsets[label.text.len] = new_index
	// Spaces and tabs are left exactly as supplied unless a newline was present.
	if !removed_newline { return }
	mut runs := []LabelRun{}
	for original in label.runs {
		mut run := original.clone()
		if run.range.start < 0 || run.range.start >= offsets.len {
			eprintln('Completion label has an invalid highlight start')
			continue
		}
		run.range.start = offsets[run.range.start]
		if run.range.end < 0 || run.range.end >= offsets.len {
			eprintln('Completion label has an invalid highlight end')
			run.range.end = new_index
		} else {
			run.range.end = offsets[run.range.end]
		}
		runs << run
	}
	label.runs = runs
	if label.filter_range.start == 0 && label.filter_range.end == label.text.len {
		label.filter_range = OffsetRange{ end: new_text.len }
	} else {
		start := label.filter_range.start
		end := label.filter_range.end
		label.filter_range.start = if start >= 0 && start < offsets.len {
			offsets[start]
		} else {
			new_index
		}
		label.filter_range.end = if end >= 0 && end < offsets.len {
			offsets[end]
		} else {
			new_index
		}
		if start < 0 || end < 0 || start >= offsets.len || end >= offsets.len {
			eprintln('Completion label has an invalid filter range')
		}
	}
	label.text = new_text
}

pub struct RelatedInformation implements IClone {
pub mut:
	in_buffer bool
	uri       string
	range     LspRange
	message   string
}

pub fn related_information_from_lsp(diagnostic &LspDiagnostic, document_uri string) ?[]RelatedInformation {
	if diagnostic.related_information.len == 0 { return none }
	mut infos := []RelatedInformation{}
	for info in diagnostic.related_information {
		infos << RelatedInformation{ in_buffer: info.uri == document_uri, uri: info.uri.clone(), range: info.range.clone(), message: info.message.clone() }
	}
	return infos
}

pub enum PromptLevel {
	info
	warning
	critical
}

pub struct MessageActionItem implements IClone {
pub mut:
	title      string
	properties map[string]string
}

pub struct LanguageServerPromptRequest implements IClone {
pub mut:
	id               u64
	level            PromptLevel
	message          string
	actions          []MessageActionItem
	lsp_name         string
	response_channel u64
}

pub fn LanguageServerPromptRequest.new(level PromptLevel, message string, actions []MessageActionItem, lsp_name string, response_channel u64) LanguageServerPromptRequest {
	return LanguageServerPromptRequest{ id: stdatomic.add_u64(&prompt_request_sequence, 1) - 1, level: level, message: message, actions: actions, lsp_name: lsp_name, response_channel: response_channel }
}

pub fn (request LanguageServerPromptRequest) respond(index int, mut cx LspContext) ?u64 {
	if index < 0 || index >= request.actions.len { return none }
	return cx.begin_request(request.response_channel, 'channel.send_message_action', json2.encode(request.actions[index]))
}

pub fn (request &LanguageServerPromptRequest) equals(other &LanguageServerPromptRequest) bool {
	return request.message == other.message && request.actions == other.actions
}

pub struct LanguageServerShowDocumentRequest implements IClone {
pub mut:
	uri              string
	external         bool
	take_focus       bool
	selection        ?LspRange
	response_channel u64
}

pub fn (request LanguageServerShowDocumentRequest) respond(success bool, mut cx LspContext) {
	cx.emit('channel.try_send_bool', request.response_channel, {
		'value': success.str()
	})
}

pub fn (request &LanguageServerShowDocumentRequest) equals(other &LanguageServerShowDocumentRequest) bool {
	return request.uri == other.uri && request.external == other.external && request.take_focus == other.take_focus && request.selection == other.selection
}

pub struct SymbolLabelOperation implements IClone {
pub mut:
	id                u64
	symbols           []CoreSymbol
	adapter_name      ?string
	language_requests map[string]u64
	languages         map[string]string
	groups            map[string][]CoreSymbol
	label_requests    map[string]u64
	group_adapters    map[string]string
	grouped           bool
	complete          bool
	output            []Symbol
}

pub fn populate_labels_for_symbols(symbols []CoreSymbol, adapter_name ?string, mut cx LspContext) u64 {
	id := cx.allocate_id()
	mut operation := SymbolLabelOperation{ id: id, adapter_name: adapter_name }
	for symbol in symbols {
		filename := symbol.path.file_name() or { continue }
		operation.symbols << symbol.clone()
		if filename !in operation.language_requests {
			operation.language_requests[filename.clone()] = cx.begin_request(0, 'language_registry.load_language_for_file_path', json2.encode(filename))
		}
	}
	cx.symbol_label_operations[id] = operation
	return id
}

pub fn resume_populate_labels_for_symbols(id u64, mut cx LspContext) !Pending[[]Symbol] {
	mut operation := cx.symbol_label_operations[id] or { return error('unknown symbol label operation') }
	if operation.complete { return Pending[[]Symbol]{ value: operation.output.clone() } }
	if !operation.grouped {
		for filename, request_id in operation.language_requests {
			if filename in operation.languages { continue }
			response := cx.request_result(request_id) or {
				cx.log('no language found for symbol in file ${filename}')
				operation.languages[filename] = ''
				continue
			}
			payload := response.value or {
				cx.symbol_label_operations[id] = operation
				return Pending[[]Symbol]{}
			}
			language := json2.decode[Language](payload) or {
				cx.log('no language found for symbol in file ${filename}')
				operation.languages[filename] = ''
				continue
			}
			operation.languages[filename] = language.name.clone()
			cx.languages[language.name.clone()] = language
		}
		for symbol in operation.symbols {
			filename := symbol.path.file_name() or { continue }
			language_name := operation.languages[filename]
			operation.groups[language_name] << symbol.clone()
		}
		for language_name, group in operation.groups {
			if language_name == '' { continue }
			mut name := operation.adapter_name or { '' }
			if name == '' {
				if language := cx.languages[language_name] {
					if language.server_names.len > 0 { name = language.server_names[0].clone() }
				}
			}
			if name != '' {
				operation.group_adapters[language_name] = name.clone()
				operation.label_requests[language_name] = cx.begin_request(0, 'adapter.labels_for_symbols', json2.encode({
					'adapter':  name
					'language': language_name.clone()
					'symbols':  json2.encode(group)
				}))
			}
		}
		operation.grouped = true
	}
	mut groups := operation.groups.keys()
	groups.sort()
	mut labels_by_language := map[string][]?CodeLabel{}
	for language_name, request_id in operation.label_requests {
		response := cx.request_result(request_id) or {
			cx.log(err.msg())
			continue
		}
		payload := response.value or {
			cx.symbol_label_operations[id] = operation
			return Pending[[]Symbol]{}
		}
		labels_by_language[language_name] = json2.decode[[]?CodeLabel](payload) or {
			cx.log(err.msg())
			[]?CodeLabel{}
		}
	}
	for language_name in groups {
		labels := labels_by_language[language_name]
		for index, symbol in operation.groups[language_name] {
			mut label := CodeLabel.plain(symbol.name.clone())
			if index < labels.len {
				if supplied := labels[index] { label = supplied }
			}
			operation.output << Symbol{ language_server_name: symbol.language_server_name.clone(), source_worktree_id: symbol.source_worktree_id, source_language_server_id: symbol.source_language_server_id, path: symbol.path.clone(), name: symbol.name.clone(), kind: symbol.kind, range: symbol.range.clone(), container_name: symbol.container_name, label: label }
		}
	}
	operation.complete = true
	output := operation.output.clone()
	cx.symbol_label_operations[id] = operation
	return Pending[[]Symbol]{ value: output }
}
