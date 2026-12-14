// SPDX-License-Identifier: GPL-3.0-or-later
// Local markdown cache, reuse, rendering and scroll policy.
module codecontextmenus

import sync.arc

pub fn (mut menu CompletionsMenu) start_markdown_parse_for_nearby_entries() {
	mut entries := menu.entries.snapshot()
	defer { entries.drop() }
	for index in outward(menu.selected_item, 2, 2, entries.values.len) {
		mut result := menu.get_or_create_entry_markdown(index) or {
			menu.report(err.msg().clone())
			continue
		}
		result.drop()
	}
}

pub fn (menu &CompletionsMenu) get_or_create_entry_markdown(index int) !MarkdownResult {
	mut entries := menu.entries.snapshot()
	defer { entries.drop() }
	if index < 0 || index >= entries.values.len || !entries.values[index].is_selectable() {
		return MarkdownResult{}
	}
	id := entries.values[index].matches[0].candidate_id
	mut completions := menu.completions.snapshot()
	defer { completions.drop() }
	documentation := completions.values[int(id)].documentation.clone()
	if documentation.kind == .multiline_markdown && documentation.text.len > 0 {
		return menu.get_or_create_markdown(id, [documentation.text.clone()], false, &completions.values)!
	}
	return MarkdownResult{}
}

pub fn (menu &CompletionsMenu) get_or_create_markdown(id u64, source []string, is_render bool, completions &[]Completion) !MarkdownResult {
	mut text := TextSources{ values: source }
	defer { text.drop() }
	mut cache := menu.markdown_cache.snapshot()
	defer { cache.drop() }
	mut index := -1
	mut has_completion_match := false
	for i in 0 .. cache.entries.len {
		mut entry := cache.entries[i].clone()
		defer { entry.drop() }
		if entry.key.kind == .candidate && entry.key.candidate_id == id {
			index = i
			break
		}
		if entry.key.kind == .completion_match { has_completion_match = true }
	}
	if has_completion_match && index < 0 {
		for i in 0 .. cache.entries.len {
			mut entry := cache.entries[i].clone()
			defer { entry.drop() }
			if entry.key.kind != .completion_match { continue }
			matches := if text.values.len > 0 {
				entry.key.markdown_source == text.values[0]
			} else {
				entry.key.new_text == completions[int(id)].new_text
			}
			if matches {
				index = i
				break
			}
		}
	}
	if index >= 0 {
		mut markdown := cache.entries[index].markdown.clone()
		defer { markdown.drop() }
		if text.values.len > 0 && cache.entries[index].key.kind == .completion_match {
			cache.entries[index] = MarkdownCacheEntry{ key: MarkdownCacheKey{ candidate_id: id }, markdown: markdown.clone() }
		}
		if is_render && index != 0 {
			rotate_cache_right(mut cache)
			swap_index := (index + 1) % cache.entries.len
			temp := cache.entries[0].clone()
			cache.entries[0] = cache.entries[swap_index].clone()
			cache.entries[swap_index] = temp
		}
		menu.markdown_cache.replace(cache.clone())
		state := if text.values.len > 0 {
			menu.host.get().markdown_reset(menu.host.get().resource.resource(), &markdown.get().native, &text.values[0])!
		} else {
			menu.host.get().markdown_state(menu.host.get().resource.resource(), &markdown.get().native)!
		}
		markdown.get().state.replace(state)
		return MarkdownResult{ markdown: [markdown.clone()], parsing: state.parsing }
	}
	if text.values.len == 0 { return MarkdownResult{} }
	if cache.entries.len < 16 {
		mut native := menu.host.get().create_markdown(MarkdownRequest{ source: text.values[0].clone(), language_registry: menu.language_registry.clone(), language: menu.language.clone() })!
		defer { native.drop() }
		mut observer := menu.host.get().markdown_observe(menu.host.get().resource.resource(), &native)!
		defer { observer.drop() }
		mut markdown := arc.new(Markdown{ native: native.clone(), observer: [observer.clone()], state: share(MarkdownState{ parsing: true }) })
		defer { markdown.drop() }
		cache.entries.prepend(MarkdownCacheEntry{ key: MarkdownCacheKey{ candidate_id: id }, markdown: markdown.clone() })
		menu.markdown_cache.replace(cache.clone())
		return MarkdownResult{ markdown: [markdown.clone()], parsing: true }
	}
	rotate_cache_right(mut cache)
	mut markdown := cache.entries[0].markdown.clone()
	defer { markdown.drop() }
	cache.entries[0] = MarkdownCacheEntry{ key: MarkdownCacheKey{ candidate_id: id }, markdown: markdown.clone() }
	menu.markdown_cache.replace(cache.clone())
	state := menu.host.get().markdown_reset(menu.host.get().resource.resource(), &markdown.get().native, &text.values[0])!
	markdown.get().state.replace(state)
	return MarkdownResult{ markdown: [markdown.clone()], parsing: true }
}

fn rotate_cache_right(mut cache MarkdownCache) {
	if cache.entries.len == 0 { return }
	mut entries := []MarkdownCacheEntry{cap: cache.entries.len}
	entries << cache.entries.last().clone()
	for i in 0 .. cache.entries.len - 1 { entries << cache.entries[i].clone() }
	cache.entries = entries
}

pub fn (mut menu CompletionsMenu) preserve_markdown_cache(prev_menu CompletionsMenu) {
	mut previous := prev_menu
	defer { previous.drop() }
	menu.markdown_cache.drop()
	menu.markdown_cache = previous.markdown_cache.clone()
	mut cache := menu.markdown_cache.snapshot()
	defer { cache.drop() }
	mut completions := previous.completions.snapshot()
	defer { completions.drop() }
	mut retained := []MarkdownCacheEntry{}
	for i in 0 .. cache.entries.len {
		mut entry := cache.entries[i].clone()
		defer { entry.drop() }
		if entry.key.kind == .completion_match {
			retained << entry.clone()
			continue
		}
		id := int(entry.key.candidate_id)
		if id >= completions.values.len { continue }
		completion := &completions.values[id]
		if completion.documentation.kind == .multiline_markdown {
			retained << MarkdownCacheEntry{ key: MarkdownCacheKey{ kind: .completion_match, new_text: completion.new_text.clone(), markdown_source: completion.documentation.text.clone() }, markdown: entry.markdown.clone() }
		}
	}
	menu.markdown_cache.replace(MarkdownCache{ entries: retained })
}

pub struct MarkdownView implements Owned, IClone, Drop {
pub mut:
	markdown             arc.Arc[Markdown]
	editor               WeakActionHandle
	host                 arc.Arc[CompletionHost]
	hover_markdown_style bool = true
	hide_copy_button     bool = true
	hide_wrap_button     bool = true
	code_block_border    bool
}

pub fn (menu &CompletionsMenu) render_markdown(markdown arc.Arc[Markdown]) MarkdownView {
	return MarkdownView{ markdown: markdown, editor: menu.editor.clone(), host: menu.host.clone() }
}

pub fn (view &MarkdownView) click_url(url &string) ! {
	mut workspaces := []ActionHandle{}
	defer {
		workspaces.clear()
		unsafe { workspaces.free() }
	}
	if acquired := view.editor.upgrade() {
		mut editor := acquired
		defer { editor.drop() }
		workspaces = view.host.get().workspace(view.host.get().resource.resource(), &editor) or { []ActionHandle{} }
	}
	view.host.get().perform(CompletionOperation{ kind: .open_url, text: url.clone(), handles: workspaces.clone() })!
}

pub enum AsideKind {
	none
	noninteractive_markdown
	plain_text
	markdown
}

pub struct CompletionAsideView implements Owned, IClone, Drop {
pub mut:
	kind              AsideKind
	text              string
	markdown          []MarkdownView
	scroll            ScrollHandle
	popover           bool   = true
	id                string = 'multiline_docs'
	padding_x         f32    = 8
	max_width         f32
	max_height        f32
	overflow_y_scroll bool = true
	occlude           bool = true
}

pub struct CompletionAsideResult implements Owned, Drop {
pub mut:
	views []CompletionAsideView
}

pub fn (menu &CompletionsMenu) render_aside(size ActionSize) !CompletionAsideResult {
	if !menu.show_completion_documentation { return CompletionAsideResult{} }
	mut entries := menu.entries.snapshot()
	defer { entries.drop() }
	if menu.selected_item < 0 || menu.selected_item >= entries.values.len {
		return CompletionAsideResult{}
	}
	entry := entries.values[menu.selected_item].clone()
	if !entry.is_selectable() { return CompletionAsideResult{} }
	id := entry.matches[0].candidate_id
	mut completions := menu.completions.snapshot()
	defer { completions.drop() }
	documentation := completions.values[int(id)].documentation.clone()
	mut kind := AsideKind.none
	mut text := ''
	mut markdown_views := []MarkdownView{}
	match documentation.kind {
		.noninteractive_markdown {
			kind = .noninteractive_markdown
			text = documentation.text.clone()
		}
		.multiline_plain_text {
			kind = .plain_text
			text = documentation.text.clone()
		}
		.single_and_multiline_plain_text {
			if documentation.plain_text.len == 0 { return CompletionAsideResult{} }
			kind = .plain_text
			text = documentation.plain_text[0].clone()
		}
		.multiline_markdown, .none {
			if documentation.kind == .multiline_markdown && documentation.text.len == 0 {
				return CompletionAsideResult{}
			}
			source := if documentation.kind == .none {
				[]string{}
			} else {
				[documentation.text.clone()]
			}
			mut result := menu.get_or_create_markdown(id, source, true, &completions.values)!
			defer { result.drop() }
			if result.markdown.len == 0 || result.parsing { return CompletionAsideResult{} }
			kind = .markdown
			markdown_views << menu.render_markdown(result.markdown[0].clone())
		}
		else { return CompletionAsideResult{} }
	}
	return CompletionAsideResult{ views: [CompletionAsideView{ kind: kind, text: text, markdown: markdown_views, scroll: menu.scroll_handle_aside.clone(), max_width: size.width, max_height: size.height }] }
}

pub enum ScrollAmountKind {
	line
	page
	column
	page_width
}

pub struct ScrollAmount implements Copy {
pub mut:
	kind  ScrollAmountKind
	count f32
}

pub fn (amount ScrollAmount) pixels(line_height f32, height f32) f32 {
	return match amount.kind {
		.line { line_height * amount.count }
		.page { height * amount.count }
		else { 0 }
	}
}

pub fn (mut menu CompletionsMenu) scroll_aside(amount ScrollAmount, line_height f32) {
	data := menu.scroll_handle_aside.data.snapshot()
	offset := Offset{ x: data.offset.x, y: data.offset.y - amount.pixels(line_height, data.height - 16) / 2 }
	menu.effect(CompletionOperation{ kind: .notify })
	menu.scroll_handle_aside.data.replace(ScrollData{ ...data, offset: offset })
	menu.effect(CompletionOperation{ kind: .set_scroll_offset, handles: [menu.scroll_handle_aside.native.clone()], offset: offset })
}
