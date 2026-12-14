// SPDX-License-Identifier: GPL-3.0-or-later
module settingsui

import modules.project.devcontainer

// Rust: settings_ui.rs:2410
pub fn split_into_words(parts []string) []string {
	mut result := []string{}
	for part in parts {
		mut word := []rune{}
		for ch in part.runes() {
			if devcontainer.is_unicode_alphanumeric(ch) {
				word << ch
			} else if word.len > 0 {
				result << devcontainer.unicode_lowercase(word.clone().string())
				word.clear()
			}
		}
		if word.len > 0 { result << devcontainer.unicode_lowercase(word.clone().string()) }
	}
	return result
}

fn unicode_whitespace(ch rune) bool {
	return ch in [`\t`, `\n`, `\v`, `\f`, `\r`, ` `, rune(0x85), rune(0xa0), rune(0x1680),
		rune(0x2028), rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)] || (ch >= 0x2000 && ch <= 0x200a)
}

fn whitespace_words(text string) []string {
	mut words := []string{}
	mut word := []rune{}
	for ch in text.runes() {
		if unicode_whitespace(ch) {
			if word.len > 0 {
				words << word.clone().string()
				word.clear()
			}
		} else {
			word << ch
		}
	}
	if word.len > 0 { words << word.clone().string() }
	return words
}

// Rust: settings_ui.rs:2425
pub fn push_candidates(mut candidates []SearchCandidate, key_index int, input string) {
	mut word := []u8{}
	for ch in input.bytes() {
		if ch in [u8(9), 10, 12, 13, 32] {
			if word.len > 0 {
				candidates << SearchCandidate{ id: key_index, text: word.clone().bytestr() }
				word.clear()
			}
		} else {
			word << ch
		}
	}
	if word.len > 0 { candidates << SearchCandidate{ id: key_index, text: word.clone().bytestr() } }
}

// Rust: settings_ui.rs:2409
pub fn (mut window SettingsWindow) build_search_index() {
	mut index := SearchIndex{}
	for page_index, page in window.pages {
		mut header_index := 0
		mut header := ''
		for item_index, item in page.items {
			key := index.key_lut.len
			mut path := ?string(none)
			mut parts := []string{}
			mut candidate_parts := []string{}
			match item.kind {
				.setting, .dynamic {
					s := if item.kind == .setting {
						item.setting.clone()
					} else {
						item.dynamic.discriminant.clone()
					}
					if p := s.field.json_path { path = p.trim_right('$') }
					parts = [page.title, header, s.title, s.description]
					candidate_parts = [s.title, s.description]
				}
				.section_header {
					parts = [item.header]
					candidate_parts = [item.header]
					header_index = item_index
					header = item.header
				}
				.subpage {
					path = item.subpage.json_path
					parts = [page.title, header, item.subpage.title]
					parts << item.subpage.search_aliases
					candidate_parts = [item.subpage.title]
					candidate_parts << item.subpage.search_aliases
				}
				.action {
					parts = [page.title, header, item.action.title]
					candidate_parts = [item.action.title]
				}
			}
			index.documents << SearchDocument{ id: key, words: split_into_words(parts) }
			for part in candidate_parts { push_candidates(mut index.candidates, key, part) }
			push_candidates(mut index.candidates, key, page.title)
			push_candidates(mut index.candidates, key, header)
			index.key_lut << SearchKeyLUTEntry{ page_index: page_index, header_index: header_index, item_index: item_index, json_path: path }
		}
	}
	window.search_index = index
}

// Rust: settings_ui.rs:2184
pub fn (window &SettingsWindow) visible_navbar_entries() []int {
	mut result := []int{}
	mut index := 0
	for index < window.navbar_entries.len {
		entry := window.navbar_entries[index]
		filter := window.filter_table[entry.page_index] or { []bool{} }
		included := if item := entry.item_index {
			filter[item] or { false }
		} else {
			filter.len == 0 || filter.any(it)
		}
		if !included {
			index++
			continue
		}
		result << index
		index++
		if entry.is_root && !entry.expanded && !window.has_query {
			for index < window.navbar_entries.len && !window.navbar_entries[index].is_root {
				index++
			}
		}
	}
	return result
}

// Rust: settings_ui.rs:2223
pub fn (mut window SettingsWindow) filter_matches_to_file() {
	mask := window.current_file.mask()
	for page_index, page in window.pages {
		if page_index >= window.filter_table.len { continue }
		mut filter := window.filter_table[page_index].clone()
		mut header := 0
		mut found := true
		for i, item in page.items {
			if item.kind == .section_header {
				if !found && header < filter.len { filter[header] = false }
				header = i
				found = false
				continue
			}
			files := match item.kind {
				.setting { item.setting.files }
				.dynamic { item.dynamic.discriminant.files }
				.subpage { item.subpage.files }
				.action { item.action.files }
				else { u8(0) }
			}
			if !file_mask_contains(files, mask) { filter[i] = false } else { found = true }
		}
		if !found && header < filter.len { filter[header] = false }
		window.filter_table[page_index] = filter
	}
}

// Rust: settings_ui.rs:2267
pub fn (window &SettingsWindow) filter_by_json_path(query string) []int {
	if !query.starts_with('#') { return []int{} }
	index := window.search_index or { return []int{} }
	path := query[1..]
	mut matches := []int{}
	for i, key in index.key_lut {
		json_path := key.json_path or { continue }
		if json_path.starts_with(path) {
			post := json_path[path.len..]
			if post == '' || post.starts_with('.') { matches << i }
		}
	}
	return matches
}

// Rust: settings_ui.rs:2290
pub fn (mut window SettingsWindow) apply_match_indices(indices []int, query string, mut cx Host) {
	index := window.search_index or { return }
	for mut page in window.filter_table {
		for mut flag in page { flag = false }
	}
	for id in indices {
		if id < 0 || id >= index.key_lut.len { continue }
		key := index.key_lut[id]
		window.filter_table[key.page_index][key.header_index] = true
		window.filter_table[key.page_index][key.item_index] = true
	}
	window.has_query = true
	window.filter_matches_to_file()
	words := whitespace_words(devcontainer.unicode_lowercase(query.clone()))
	window.open_best_matching_nav_page(words.clone(), mut cx)
	window.reset_list_state()
	window.scroll_content_to_best_match(words, mut cx)
}

// Rust: settings_ui.rs:2319
pub fn (mut window SettingsWindow) update_matches(mut cx Host) {
	if task := window.search_task {
		cx.finish(task, true)
		cx.pending_searches.delete(task)
		window.search_task = none
	}
	window.search_generation++
	query := window.search_text.clone()
	if query == '' || window.search_index == none {
		for mut page in window.filter_table {
			for mut flag in page { flag = true }
		}
		window.has_query = false
		window.filter_matches_to_file()
		window.reset_list_state()
		cx.notify(window.id)
		return
	}
	if query.starts_with('#') {
		indices := window.filter_by_json_path(query.clone())
		if indices.len > 0 {
			window.apply_match_indices(indices, query.clone(), mut cx)
			cx.notify(window.id)
			return
		}
	}
	index := (window.search_index or { return }).clone()
	words := whitespace_words(devcontainer.unicode_lowercase(query.clone()))
	mut exact := []int{}
	if words.len > 0 {
		for document in index.documents {
			mut all := true
			for word in words {
				if !document.words.any(it.starts_with(word)) {
					all = false
					break
				}
			}
			if all { exact << document.id }
		}
	}
	request := cx.request(NativeRequest{
		operation:  .fuzzy_search
		owner:      window.weak()
		text:       query.clone()
		candidates: index.candidates.clone()
		fields:     {
			'smart_case':  'false'
			'match_paths': 'true'
			'limit':       index.candidates.len.str()
		}
		callback:   'complete_search'
	})
	cx.pending_searches[request] = PendingSearch{ request_id: request, window: window.weak(), generation: window.search_generation, query: query, exact: exact }
	window.search_task = request
}

pub fn (mut window SettingsWindow) complete_search(request_id u64, mut cx Host) {
	pending := (cx.pending_searches[request_id] or { return }).clone()
	reply := (cx.replies[request_id] or { return }).clone()
	if !reply.complete { return }
	cx.pending_searches.delete(request_id)
	cx.finish(request_id, false)
	if pending.generation != window.search_generation || !cx.alive(pending.window) { return }
	if err := reply.error {
		cx.log_error(err)
		window.search_task = none
		return
	}
	mut matches := pending.exact.clone()
	for item in reply.fuzzy_matches {
		if item.score < 0.5 { break }
		matches << item.candidate_id
	}
	window.apply_match_indices(matches, pending.query, mut cx)
	cx.notify(window.id)
	timer := cx.request(NativeRequest{ operation: .timer, owner: window.weak(), amount: 1000, text: pending.query, callback: 'search_telemetry' })
	window.search_task = timer
}

pub fn (mut window SettingsWindow) complete_search_timer(request_id u64, mut cx Host) {
	if task := window.search_task {
		if task != request_id { return }
	} else {
		return
	}
	reply := cx.replies[request_id] or { return }
	if !reply.complete { return }
	mut query := ''
	for r in cx.requests {
		if r.id == request_id {
			query = r.text
			break
		}
	}
	cx.finish(request_id, false)
	window.search_task = none
	cx.telemetry('Settings Searched', {
		'query': query
	})
}

// Rust: settings_ui.rs:2401
pub fn (mut window SettingsWindow) build_filter_table() {
	window.filter_table.clear()
	for page in window.pages { window.filter_table << []bool{len: page.items.len, init: true} }
}

// Rust: settings_ui.rs:2686
pub fn (mut window SettingsWindow) open_best_matching_nav_page(words []string, mut cx Host) {
	visible := window.visible_navbar_entries()
	if visible.len == 0 { return }
	mut best := visible[0]
	mut logical := 0
	mut count := 0
	for position, id in visible {
		entry := window.navbar_entries[id]
		if entry.is_root { continue }
		title := whitespace_words(devcontainer.unicode_lowercase(entry.title))
		mut matches := 0
		for word in words { if title.any(it.starts_with(word)) { matches++ } }
		if matches > 0 && matches >= count {
			best = id
			logical = position
			count = matches
		}
	}
	window.open_navbar_entry_page(best, mut cx)
	cx.request(NativeRequest{ operation: .scroll_top, object_id: window.navbar_scroll_handle, index: logical + 1 })
}

// Rust: settings_ui.rs:2714
pub fn (mut window SettingsWindow) scroll_content_to_best_match(words []string, mut cx Host) {
	for position, id in window.visible_page_items() {
		item := window.pages[window.current_page_index()].items[id]
		if item.kind != .section_header { continue }
		title := whitespace_words(devcontainer.unicode_lowercase(item.header))
		mut all := true
		for word in words {
			if !title.any(it.starts_with(word)) {
				all = false
				break
			}
		}
		if all {
			window.list_state.logical_top = position + 1
			window.list_state.offset = 0
			cx.request(NativeRequest{ operation: .scroll_top, object_id: window.id, index: position + 1 })
			return
		}
	}
}

// Rust: settings_ui.rs:2738
pub fn (mut window SettingsWindow) open_first_nav_page(mut cx Host) {
	visible := window.visible_navbar_entries()
	if visible.len > 0 { window.open_navbar_entry_page(visible[0], mut cx) }
}

// Rust: settings_ui.rs:3465
pub fn (window &SettingsWindow) visible_page_items() []int {
	page := window.current_page_index()
	if page >= window.pages.len || page >= window.filter_table.len { return []int{} }
	mut items := []int{}
	for i, _ in window.pages[page].items { if window.filter_table[page][i] { items << i } }
	return items
}
