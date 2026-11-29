// SPDX-License-Identifier: GPL-3.0-or-later
module markdownview

pub fn markdown_new(source string, registry ?u64, fallback ?string, mut rt MarkdownRuntime) Markdown {
	return markdown_new_with_options(source, registry, fallback, MarkdownOptions{}, mut rt)
}

pub fn markdown_new_deferred(source string, registry ?u64, mut rt MarkdownRuntime) Markdown {
	return markdown_new_with_options(source, registry, none, MarkdownOptions{ defer_parsing: true }, mut rt)
}

pub fn markdown_new_text(source string, mut rt MarkdownRuntime) Markdown {
	return markdown_new_with_options(source, none, none, MarkdownOptions{ parse_links_only: true }, mut rt)
}

pub fn markdown_new_with_options(source string, registry ?u64, fallback ?string, options MarkdownOptions, mut rt MarkdownRuntime) Markdown {
	md := Markdown{ id: rt.allocate_id(), generation: 1 }
	focus := rt.allocate_id()
	rt.states[md.id] = MarkdownState{ handle: md, source: source, focus_handle: focus, language_registry: registry, fallback_code_block_language: fallback, options: options, mermaid_theme_subscription: options.render_mermaid_diagrams }
	md.parse(mut rt) or { rt.effects << Effect{ kind: .log, text: err.msg() } }
	return md
}

pub fn (md Markdown) is_code_block_wrapped(id int, rt &MarkdownRuntime) bool {
	s := rt.state(md) or { return false }
	return id in s.wrapped_code_blocks
}

pub fn (md Markdown) toggle_code_block_wrap(id int, mut rt MarkdownRuntime) ! {
	mut s := rt.state(md)!
	if id in s.wrapped_code_blocks {
		s.wrapped_code_blocks.delete(id)
	} else {
		s.wrapped_code_blocks[id] = true
	}
	rt.states[md.id] = s
}

pub fn (md Markdown) code_block_scroll_handle(id int, mut rt MarkdownRuntime) ?u64 {
	mut s := rt.state(md) or { return none }
	if id in s.wrapped_code_blocks { return none }
	if handle := s.code_block_scroll_handles[id] { return handle }
	handle := rt.new_scroll_handle()
	s.code_block_scroll_handles[id] = handle
	rt.states[md.id] = s
	return handle
}

pub fn (md Markdown) retain_code_block_scroll_handles(ids []int, mut rt MarkdownRuntime) ! {
	mut s := rt.state(md)!
	mut kept := map[int]u64{}
	for k, v in s.code_block_scroll_handles {
		if k in ids { kept[k] = v } else { rt.release_scroll(v) }
	}
	s.code_block_scroll_handles = kept
	rt.states[md.id] = s
}

pub fn (md Markdown) clear_code_block_scroll_handles(mut rt MarkdownRuntime) ! {
	mut s := rt.state(md)!
	for _, handle in s.code_block_scroll_handles { rt.release_scroll(handle) }
	s.code_block_scroll_handles.clear()
	rt.states[md.id] = s
}

pub fn (md Markdown) invalidate_mermaid_cache(mut rt MarkdownRuntime) ! {
	mut s := rt.state(md)!
	if !s.options.render_mermaid_diagrams || s.parsed_markdown.mermaid_diagrams.len == 0 { return }
	s.mermaid_state.clear()
	rt.states[md.id] = s
	md.update_mermaid_state(mut rt)!
	rt.notify(md)
}

fn (md Markdown) mermaid_view(offset int, mut rt MarkdownRuntime) !MermaidViewState {
	mut s := rt.state(md)!
	if v := s.mermaid_views[offset] { return v }
	v := mermaid_view_state_default(mut rt)
	s.mermaid_views[offset] = v
	rt.states[md.id] = s
	return v
}

pub fn (md Markdown) is_mermaid_showing_code(offset int, rt &MarkdownRuntime) bool {
	s := rt.state(md) or { return false }
	if v := s.mermaid_views[offset] { return v.showing_code }
	return false
}

pub fn (md Markdown) toggle_mermaid_tab(offset int, mut rt MarkdownRuntime) ! {
	mut v := md.mermaid_view(offset, mut rt)!
	v.showing_code = !v.showing_code
	mut s := rt.state(md)!
	s.mermaid_views[offset] = v
	rt.states[md.id] = s
}

pub fn (md Markdown) mermaid_zoom_level(offset int, rt &MarkdownRuntime) f64 {
	s := rt.state(md) or { return 1 }
	if v := s.mermaid_views[offset] { return v.zoom }
	return 1
}

pub fn (md Markdown) mermaid_min_zoom_level(offset int, rt &MarkdownRuntime) f64 {
	s := rt.state(md) or { return 1 }
	if d := s.parsed_markdown.mermaid_diagrams[offset] {
		if raster := s.mermaid_state[d.contents] {
			if size := raster.natural_size {
				if v := s.mermaid_views[offset] {
					if width := v.container_width(rt) {
						if size.width <= width { return 1 }
						return width / size.width
					}
				}
			}
		}
	}
	return 1
}

pub fn (md Markdown) set_mermaid_zoom_level(offset int, requested f64, mut rt MarkdownRuntime) ! {
	min_zoom := md.mermaid_min_zoom_level(offset, rt)
	mut zoom := clampf(requested, min_zoom, mermaid_max_zoom)
	if absf(zoom - 1) <= mermaid_zoom_snap_tolerance { zoom = 1 }
	tracking := requested < min_zoom || (zoom <= min_zoom && zoom < 1)
	mut v := md.mermaid_view(offset, mut rt)!
	if tid := v.debounce_task { rt.cancel_timer(tid) }
	task := md.schedule_mermaid_rerasterize(offset, mut rt)
	v.zoom = zoom
	v.zoomed_to_fit = tracking
	v.debounce_task = task
	mut s := rt.state(md)!
	s.mermaid_views[offset] = v
	rt.states[md.id] = s
	rt.notify(md)
}

pub fn (md Markdown) effective_mermaid_zoom_level(offset int, mut rt MarkdownRuntime) !f64 {
	zoom := md.mermaid_zoom_level(offset, rt)
	s := rt.state(md)!
	view := s.mermaid_views[offset] or { return zoom }
	if !view.zoomed_to_fit { return zoom }
	min_zoom := md.mermaid_min_zoom_level(offset, rt)
	if absf(min_zoom - zoom) < 0.001 { return zoom }
	if tid := view.debounce_task { rt.cancel_timer(tid) }
	task := md.schedule_mermaid_rerasterize(offset, mut rt)
	mut v := view
	v.zoom = min_zoom
	v.debounce_task = task
	mut current := rt.state(md)!
	current.mermaid_views[offset] = v
	rt.states[md.id] = current
	return min_zoom
}

pub fn (md Markdown) schedule_mermaid_rerasterize(offset int, mut rt MarkdownRuntime) u64 {
	id := rt.allocate_id()
	rt.timers << TimerRecord{ id: id, markdown: md, due_ms: rt.now_ms + mermaid_zoom_debounce_ms, kind: .mermaid_raster, source_offset: offset }
	return id
}

pub fn (md Markdown) mermaid_scroll_handle(offset int, mut rt MarkdownRuntime) !u64 {
	v := md.mermaid_view(offset, mut rt)!
	return v.scroll_handle
}

pub fn (md Markdown) rerasterize_mermaid_diagram(offset int, mut rt MarkdownRuntime) ! {
	mut s := rt.state(md)!
	if d := s.parsed_markdown.mermaid_diagrams[offset] {
		zoom := md.mermaid_zoom_level(offset, rt)
		id := rt.allocate_id()
		mut raster := MermaidRaster{ contents: d.contents.clone(), pending: true, generation: id }
		if old := s.mermaid_state[d.contents] {
			raster = MermaidRaster{ contents: d.contents.clone(), natural_size: old.natural_size, image: old.image, pending: true, generation: id }
		}
		s.mermaid_state[d.contents] = raster
		rt.states[md.id] = s
		rt.requests << AdapterRequest{ id: id, markdown: md, kind: .mermaid_raster, source: d.contents.clone(), zoom: zoom, generation: id }
		rt.notify(md)
	}
}

fn (md Markdown) update_mermaid_state(mut rt MarkdownRuntime) ! {
	mut s := rt.state(md)!
	mut retained := map[string]MermaidRaster{}
	for offset, d in s.parsed_markdown.mermaid_diagrams {
		if old := s.mermaid_state[d.contents] {
			retained[d.contents] = old.clone()
			continue
		}
		id := rt.allocate_id()
		zoom := if v := s.mermaid_views[offset] { v.zoom } else { 1.0 }
		retained[d.contents] = MermaidRaster{ contents: d.contents.clone(), pending: true, generation: id }
		rt.requests << AdapterRequest{ id: id, markdown: md, kind: .mermaid_update, source: d.contents.clone(), zoom: zoom, generation: id }
	}
	s.mermaid_state = retained
	rt.states[md.id] = s
}

pub fn (mut rt MarkdownRuntime) complete_mermaid(md Markdown, contents string, generation u64, natural_size ?Size, image ?ImageSource, failure ?string) ! {
	mut s := rt.state(md)!
	if old := s.mermaid_state[contents] {
		if old.generation != generation { return }
		s.mermaid_state[contents] = MermaidRaster{
			contents:     contents.clone()
			natural_size: natural_size
			image:        if failure == none {
				image
			} else {
				old.image
			}
			pending:      false
			generation:   generation
		}
		rt.states[md.id] = s
		if msg := failure { rt.effects << Effect{ kind: .log, text: msg } }
		rt.notify(md)
	}
}

pub fn (mut rt MarkdownRuntime) advance_time(now_ms i64) ! {
	if now_ms < rt.now_ms { return error('time must be monotonic') }
	rt.now_ms = now_ms
	mut due := []TimerRecord{}
	for i in 0 .. rt.timers.len {
		if !rt.timers[i].cancelled && rt.timers[i].due_ms <= now_ms {
			due << rt.timers[i].clone()
			rt.timers[i].cancelled = true
		}
	}
	rt.timers = rt.timers.filter(!it.cancelled)
	for t in due {
		mut s := rt.state(t.markdown) or { continue }
		if t.kind == .mermaid_raster {
			if old := s.mermaid_views[t.source_offset] {
				if old.debounce_task != ?u64(t.id) { continue }
				mut v := old
				v.debounce_task = none
				s.mermaid_views[t.source_offset] = v
				rt.states[t.markdown.id] = s
				t.markdown.rerasterize_mermaid_diagram(t.source_offset, mut rt)!
			}
		} else {
			s.copied_code_blocks.delete(t.copied_id)
			rt.states[t.markdown.id] = s
			rt.notify(t.markdown)
		}
	}
}

pub fn (md Markdown) autoscroll_code_block(index int, p Point, mut rt MarkdownRuntime) ! {
	s := rt.state(md)!
	mut found := ?u64(none)
	mut start := -1
	for key, handle in s.code_block_scroll_handles {
		if key <= index && key > start {
			start = key
			found = handle
		}
	}
	handle := found or { return }
	mut scroll := rt.scroll_state(handle) or { return }
	b := scroll.bounds
	if p.y < b.origin.y || p.y > b.bottom() { return }
	delta := if p.x < b.origin.x {
		b.origin.x - p.x
	} else if p.x > b.right() {
		b.right() - p.x
	} else {
		return
	}
	scroll.offset = Point{scroll.offset.x + delta, scroll.offset.y}
	rt.scrolls[handle] = scroll
}

pub fn (md Markdown) is_parsing(rt &MarkdownRuntime) bool {
	s := rt.state(md) or { return false }
	return s.pending_parse != none
}

pub fn (md Markdown) scroll_to_heading_when_parsed(slug string, mut rt MarkdownRuntime) ! {
	mut s := rt.state(md)!
	if s.pending_parse != none || s.options.defer_parsing || s.source.len == 0 {
		s.pending_heading_scroll = slug
		rt.states[md.id] = s
	} else {
		md.scroll_to_heading(slug, mut rt)
	}
}

pub fn (md Markdown) scroll_to_heading(slug string, mut rt MarkdownRuntime) ?int {
	mut s := rt.state(md) or { return none }
	if index := s.parsed_markdown.heading_slugs[slug] {
		s.autoscroll_request = index + 0
		rt.states[md.id] = s
		rt.notify(md)
		return index
	}
	return none
}

pub fn (md Markdown) source(rt &MarkdownRuntime) !string {
	s := rt.state(md)!
	return s.source.clone()
}

pub fn (md Markdown) non_rendered_source_ranges(rt &MarkdownRuntime) []SourceRange {
	s := rt.state(md) or { return []SourceRange{} }
	if s.source != s.parsed_markdown.source_text { return []SourceRange{} }
	return s.parsed_markdown.non_rendered_source_ranges()
}

pub fn (md Markdown) first_code_block_language(rt &MarkdownRuntime) ?Language {
	s := rt.state(md) or { return none }
	for e in s.parsed_markdown.event_stream {
		if e.kind == .start && e.tag.kind == .code_block {
			if l := s.parsed_markdown.code_block_language(e.tag.code_kind) { return l }
		}
	}
	return none
}

pub fn (md Markdown) append(text string, mut rt MarkdownRuntime) ! {
	mut s := rt.state(md)!
	s.source += text
	rt.states[md.id] = s
	md.parse(mut rt)!
}

pub fn (md Markdown) replace(text string, mut rt MarkdownRuntime) ! {
	mut s := rt.state(md)!
	s.source = text
	rt.states[md.id] = s
	md.parse(mut rt)!
}

pub fn (md Markdown) request_autoscroll_to_source_index(index int, mut rt MarkdownRuntime) ! {
	mut s := rt.state(md)!
	if s.pending_parse != none || s.options.defer_parsing {
		s.pending_autoscroll = index
	} else {
		s.autoscroll_request = index
	}
	rt.states[md.id] = s
	rt.effect(.refresh_windows, md)
}

pub fn (md Markdown) footnote_definition_content_start(label string, rt &MarkdownRuntime) ?int {
	s := rt.state(md) or { return none }
	if index := s.parsed_markdown.footnote_definitions[label] { return index }
	return none
}

pub fn (md Markdown) set_active_root_for_source_index(index ?int, mut rt MarkdownRuntime) ! {
	mut s := rt.state(md)!
	active := if i := index { s.parsed_markdown.root_block_for_source_index(i) } else { ?int(none) }
	if s.active_root_block == active { return }
	s.active_root_block = active
	rt.states[md.id] = s
	rt.notify(md)
}

pub fn (md Markdown) reset(source string, mut rt MarkdownRuntime) ! {
	mut s := rt.state(md)!
	if source == s.source {
		if s.pending_parse == none && !s.options.defer_parsing {
			if slug := s.pending_heading_scroll {
				s.pending_heading_scroll = none
				s.pending_autoscroll = none
				rt.states[md.id] = s
				md.scroll_to_heading(slug, mut rt)
			} else if index := s.pending_autoscroll {
				s.pending_autoscroll = none
				s.autoscroll_request = index
				rt.states[md.id] = s
				rt.effect(.refresh_windows, md)
			}
		}
		return
	}
	if s.source.len > 0 { s.pending_heading_scroll = none }
	s.source = source
	s.selection = Selection{}
	s.autoscroll_request = none
	s.pending_autoscroll = none
	if task := s.pending_parse { rt.cancel_parse(task) }
	s.pending_parse = none
	s.should_reparse = false
	s.search_highlights.clear()
	s.active_search_highlight = none
	// Keep existing rendered content visible until the new parse completes.
	rt.states[md.id] = s
	md.parse(mut rt)!
}

pub fn (md Markdown) has_selection(rt &MarkdownRuntime) bool {
	s := rt.state(md) or { return false }
	return s.selection.end > s.selection.start
}

pub fn (md Markdown) selected_source(rt &MarkdownRuntime) ?string {
	s := rt.state(md) or { return none }
	if s.selection.end <= s.selection.start { return none }
	return source_slice(s.source, SourceRange{s.selection.start, s.selection.end}) or { return none }
}

pub fn (md Markdown) set_search_highlights(ranges []SourceRange, active ?int, mut rt MarkdownRuntime) ! {
	for i in 1 .. ranges.len {
		assert ranges[i - 1].start < ranges[i].start || (ranges[i - 1].start == ranges[i].start && ranges[i - 1].end <= ranges[i].end)
	}
	mut s := rt.state(md)!
	s.search_highlights = ranges.clone()
	s.active_search_highlight = valid_active(active, ranges.len)
	rt.states[md.id] = s
	rt.notify(md)
}

fn valid_active(active ?int, len int) ?int {
	if a := active {
		if a >= 0 && a < len { return a }
	}
	return none
}

pub fn (md Markdown) clear_search_highlights(mut rt MarkdownRuntime) ! {
	mut s := rt.state(md)!
	if s.search_highlights.len > 0 || s.active_search_highlight != none {
		s.search_highlights.clear()
		s.active_search_highlight = none
		rt.states[md.id] = s
		rt.notify(md)
	}
}

pub fn (md Markdown) set_active_search_highlight(active ?int, mut rt MarkdownRuntime) ! {
	mut s := rt.state(md)!
	a := valid_active(active, s.search_highlights.len)
	if s.active_search_highlight != a {
		s.active_search_highlight = a
		rt.states[md.id] = s
		rt.notify(md)
	}
}

pub fn (md Markdown) search_highlights(rt &MarkdownRuntime) []SourceRange {
	s := rt.state(md) or { return []SourceRange{} }
	return s.search_highlights.clone()
}

pub fn (md Markdown) active_search_highlight(rt &MarkdownRuntime) ?int {
	s := rt.state(md) or { return none }
	return s.active_search_highlight
}

pub fn (md Markdown) copy(text RenderedText, mut rt MarkdownRuntime) ! {
	s := rt.state(md)!
	if s.selection.end <= s.selection.start { return }
	rt.clipboard(text.text_for_range(SourceRange{s.selection.start, s.selection.end}), false)
}

pub fn (md Markdown) copy_as_markdown(mut rt MarkdownRuntime) ! {
	mut s := rt.state(md)!
	if text := s.context_menu_selected_markdown {
		s.context_menu_selected_markdown = none
		rt.states[md.id] = s
		rt.clipboard(text, false)
		return
	}
	if s.selection.end <= s.selection.start { return }
	text := s.parsed_markdown.rebalanced_markdown_for_selection(SourceRange{s.selection.start, s.selection.end}, rt.adapters)!
	rt.clipboard(text, false)
}

pub fn (md Markdown) capture_for_context_menu(link ?string, text ?RenderedText, mut rt MarkdownRuntime) ! {
	mut s := rt.state(md)!
	range := SourceRange{s.selection.start, s.selection.end}
	if range.end > range.start {
		markdown := s.parsed_markdown.rebalanced_markdown_for_selection(range, rt.adapters)!
		s.context_menu_selected_markdown = markdown.clone()
		s.context_menu_selected_text = if rendered := text {
			rendered.text_for_range(range)
		} else {
			markdown.clone()
		}
	} else {
		s.context_menu_selected_markdown = none
		s.context_menu_selected_text = none
	}
	s.context_menu_link = link
	rt.states[md.id] = s
}

pub fn (md Markdown) context_menu_link(rt &MarkdownRuntime) ?string {
	s := rt.state(md) or { return none }
	return s.context_menu_link
}

pub fn (md Markdown) context_menu_selected_text(rt &MarkdownRuntime) ?string {
	s := rt.state(md) or { return none }
	return s.context_menu_selected_text
}

pub fn (md Markdown) context_menu_selected_markdown(rt &MarkdownRuntime) ?string {
	s := rt.state(md) or { return none }
	return s.context_menu_selected_markdown
}

pub fn (md Markdown) ensure_parsed(mut rt MarkdownRuntime) ! {
	mut s := rt.state(md)!
	if s.options.defer_parsing {
		s.options.defer_parsing = false
		rt.states[md.id] = s
		md.parse(mut rt)!
	}
}

pub fn (md Markdown) has_pending_render(rt &MarkdownRuntime) bool {
	s := rt.state(md) or { return false }
	if s.pending_parse != none { return true }
	for _, r in s.mermaid_state { if r.pending { return true } }
	return false
}

pub fn (md Markdown) focus_handle(rt &MarkdownRuntime) !u64 {
	s := rt.state(md)!
	return s.focus_handle
}

pub fn (md Markdown) notify_parsed(mut rt MarkdownRuntime) {
	rt.notify(md)
	s := rt.state(md) or { return }
	if s.read_without_view { rt.effect(.refresh_windows, md) }
}
