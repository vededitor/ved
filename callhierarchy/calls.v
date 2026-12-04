module callhierarchy

import math
import sync.arc

pub fn item_location(item &CallHierarchyItem) Location {
	return Location{ buffer: item.buffer.clone(), range: item.selection_range }
}

pub fn fetch_calls(item &CallHierarchyItem, owner &arc.Arc[Backend], mode CallHierarchyMode, mut runtime Runtime) []Call {
	fetch := owner.get().fetch
	raw_calls := fetch(CallsRequest{ item: item.clone(), mode: mode }) or {
		runtime.errors << err.msg()
		[]RawCall{}
	}
	if !runtime.picker_alive { return []Call{} }
	mut calls := []Call{}
	for raw in raw_calls {
		mut sites := raw.sites.clone()
		sites.sort_with_compare(fn (a &Location, b &Location) int {
			return if a.range.start < b.range.start {
				-1
			} else if a.range.start > b.range.start {
				1
			} else {
				0
			}
		})
		target := if sites.len > 0 { sites[0].clone() } else { item_location(&raw.item) }
		calls << Call{ item: raw.item.clone(), target: target, site_count: if sites.len > 0 {
			sites.len
		} else {
			1
		} }
	}
	attach_labels(mut calls, owner, mut runtime)
	for mut call in calls { call.display = compute_call_display(&call, &runtime) }
	calls.sort_with_compare(compare_calls)
	return calls
}

fn compare_calls(a &Call, b &Call) int {
	if a.display.path == none && b.display.path != none { return -1 }
	if a.display.path != none && b.display.path == none { return 1 }
	left := a.display.path or { '' }
	right := b.display.path or { '' }
	if left < right { return -1 }
	if left > right { return 1 }
	return if a.target.range.start < b.target.range.start {
		-1
	} else if a.target.range.start > b.target.range.start {
		1
	} else {
		0
	}
}

struct FallbackGroup {
	language string
	adapter  string
mut:
	indices []int
}

pub fn attach_labels(mut calls []Call, owner &arc.Arc[Backend], mut runtime Runtime) {
	mut groups := []FallbackGroup{}
	for index in 0 .. calls.len {
		item := calls[index].item.clone()
		language := item.buffer.get().language.clone()
		if language.len == 0 { continue }
		if label := signature_label(&item, owner, mut runtime) {
			calls[index].labels = [arc.new(label)]
			calls[index].label_includes_detail = true
			continue
		}
		mut found := -1
		for group_index, group in groups {
			if group.language == language {
				found = group_index
				break
			}
		}
		if found < 0 {
			groups << FallbackGroup{ language: language, adapter: item.buffer.get().lsp_adapter.clone(), indices: [index] }
		} else {
			groups[found].indices << index
		}
	}
	labels_for_symbols := owner.get().labels
	for group in groups {
		if group.adapter.len == 0 { continue }
		mut symbols := []Symbol{}
		for index in group.indices {
			symbols << Symbol{ name: calls[index].item.name.clone(), lsp_kind: calls[index].item.kind }
		}
		labels := labels_for_symbols(LabelsRequest{ language: group.language.clone(), adapter: group.adapter.clone(), symbols: symbols }) or {
			runtime.errors << err.msg()
			continue
		}
		for offset, result in labels {
			if offset >= group.indices.len { break }
			index := group.indices[offset]
			if result.labels.len > 0 {
				label := result.labels[0].clone()
				calls[index].label_includes_detail = detail_from_label_suffix(&label) != none
				calls[index].labels = [arc.new(label)]
			} else {
				calls[index].labels.clear()
				calls[index].label_includes_detail = false
			}
		}
	}
}

pub fn signature_label(item &CallHierarchyItem, owner &arc.Arc[Backend], mut runtime Runtime) ?CodeLabel {
	original := item.detail or { return none }
	detail := trim_unicode(&original)
	if detail.len == 0 { return none }
	signature := collapse_whitespace(&detail)
	start := find_symbol_name(&signature, &item.name) or { return none }
	highlight := owner.get().highlight
	runs := highlight(HighlightRequest{ language: item.buffer.get().language.clone(), source: signature + ' {}', range: ByteRange{ end: signature.len } }) or {
		runtime.errors << err.msg()
		return none
	}
	return CodeLabel{ text: signature, filter_range: ByteRange{ start: start, end: start + item.name.len }, runs: runs }
}

pub fn call_display_path(buffer &Buffer, runtime &Runtime) ?string {
	if buffer.files.len == 0 { return none }
	file := &buffer.files[0]
	if file.visible_project || !file.local { return file.full_path.clone() }
	if runtime.home.len > 0 {
		if file.absolute_path == runtime.home { return '~' }
		if file.absolute_path.starts_with(runtime.home + '/') {
			return '~' + file.absolute_path[runtime.home.len..]
		}
		$if windows {
			if file.absolute_path.starts_with(runtime.home + '\\') {
				return '~' + file.absolute_path[runtime.home.len..]
			}
		}
	}
	return file.absolute_path.clone()
}

/// Extracts display information from a `Call` for rendering in UI.
pub fn compute_call_display(call &Call, runtime &Runtime) CallDisplay {
	line_number := position_at(call.target.buffer.get(), call.target.range.start).row + 1
	mut path := ?string(none)
	if file_path := call_display_path(call.target.buffer.get(), runtime) {
		path = if call.site_count > 1 {
			'${file_path}:${line_number} (${call.site_count} calls)'
		} else {
			'${file_path}:${line_number}'
		}
	}
	mut detail := ?string(none)
	mut full_signature := call.item.name.clone()
	label_text := if call.labels.len > 0 {
		?string(call.labels[0].get().text.clone())
	} else {
		none
	}
	mut separate_detail := ?string(none)
	if value := extract_call_detail(call) {
		full_signature = '${call.item.name} ${value}'
		detail = value.clone()
		if label_text != none && !call.label_includes_detail { separate_detail = value.clone() }
	}
	return CallDisplay{ name: call.item.name.clone(), detail: detail, path: path, full_signature: full_signature, label_text: label_text, separate_detail: separate_detail }
}

pub fn shaped_width(text string, font string, font_size f64, owner &arc.Arc[Backend]) !f64 {
	shape := owner.get().shape
	return shape(ShapeRequest{ byte_len: text.len, text: text, font: font, font_size: font_size, color: 'hsla_default' })
}

pub fn (mut delegate CallHierarchyDelegate) load_and_apply_calls(root_item CallHierarchyItem, select_items []CallHierarchyItem, mut runtime Runtime) ! {
	if !runtime.picker_alive { return }
	mut calls := fetch_calls(&root_item, &delegate.owner, delegate.mode, mut runtime)
	if !runtime.picker_alive { return }
	available_width := delegate.modal_width - (runtime.spacing_base04 + runtime.spacing_base06) * 2
	for mut call in calls {
		snapshot := call.clone()
		name := if label_text := snapshot.display.label_text {
			label_text.clone()
		} else {
			call.display.name.clone()
		}
		name_width := math.ceil(shaped_width(name, runtime.buffer_font.clone(), runtime.buffer_font_size, &delegate.owner)!)
		mut detail_width := 0.0
		if !call.label_includes_detail {
			if detail := snapshot.display.detail {
				detail_width = math.ceil(shaped_width(detail.clone(), runtime.buffer_font.clone(), runtime.buffer_font_size, &delegate.owner)!) + runtime.rem_size * 0.25
			}
		}
		mut path_width := 0.0
		if path := snapshot.display.path {
			path_width = shaped_width(path.clone(), runtime.ui_font.clone(), runtime.path_font_size, &delegate.owner)!
		}
		call.display.needs_tooltip = math.max(name_width + detail_width, path_width) > available_width
	}
	delegate.state = .loaded
	delegate.calls = calls.clone()
	mut candidates := []StringMatchCandidate{}
	for index, call in delegate.calls {
		candidates << StringMatchCandidate{ id: index, text: call.item.name.clone() }
	}
	delegate.candidates = arc.new(candidates)
	delegate.matches = identity_matches(delegate.calls.len)
	delegate.selection = 0
	if select_items.len > 0 {
		target := &select_items[0]
		for index, call in delegate.calls {
			if call.item.buffer.get().remote_id == target.buffer.get().remote_id && call.item.selection_range == target.selection_range && call.item.name == target.name {
				delegate.set_selected_index(index, mut runtime)
				break
			}
		}
	}
	runtime.placeholder_refreshes++
	runtime.notifications++
}
