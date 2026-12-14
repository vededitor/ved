// SPDX-License-Identifier: GPL-3.0-or-later
module markdownview

import encoding.utf8

pub fn (md Markdown) parse(mut rt MarkdownRuntime) ! {
	mut s := rt.state(md)!
	if s.options.defer_parsing { return }
	if s.source.len == 0 {
		s.should_reparse = false
		if task := s.pending_parse { rt.cancel_parse(task) }
		s.pending_parse = none
		s.pending_heading_scroll = none
		s.pending_autoscroll = none
		s.parsed_markdown = ParsedMarkdown{ source_text: s.source.clone() }
		s.active_root_block = none
		s.images_by_source_offset.clear()
		s.mermaid_state.clear()
		rt.states[md.id] = s
		md.notify_parsed(mut rt)
		return
	}
	if s.pending_parse != none {
		s.should_reparse = true
		rt.states[md.id] = s
		return
	}
	s.should_reparse = false
	rt.states[md.id] = s
	task := md.start_background_parse(mut rt)!
	mut current := rt.state(md)!
	current.pending_parse = task
	rt.states[md.id] = current
}

pub fn (md Markdown) start_background_parse(mut rt MarkdownRuntime) !u64 {
	s := rt.state(md)!
	id := rt.allocate_id()
	request := rt.allocate_id()
	rt.tasks[id] = ParseTask{ id: id, markdown: md, source: s.source.clone(), options: s.options, registry: s.language_registry, fallback: s.fallback_code_block_language, waiting_request: request }
	rt.requests << AdapterRequest{
		id:       request
		task_id:  id
		markdown: md
		kind:     if s.options.parse_links_only {
			.parse_links
		} else {
			.parse_markdown
		}
		source:   s.source.clone()
		options:  s.options
	}
	return id
}

fn (rt &MarkdownRuntime) task(id u64) !ParseTask {
	if t := rt.tasks[id] { return t.clone() }
	if id in rt.cancelled_tasks { return error('parse task cancelled') }
	return error('unknown parse task')
}

fn (mut rt MarkdownRuntime) validate_completion(id u64, request u64, expected ParseStage) !ParseTask {
	task := rt.task(id)!
	if task.cancelled { return error('parse task cancelled') }
	rt.state(task.markdown)!
	if task.waiting_request != ?u64(request) || task.stage != expected {
		return error('stale or out-of-order parse completion')
	}
	return task
}

pub fn (mut rt MarkdownRuntime) fail_parse(task_id u64, request_id u64, message string) ! {
	mut t := rt.task(task_id)!
	if t.cancelled || t.waiting_request != ?u64(request_id) { return error('stale parse failure') }
	t.stage = .failed
	t.waiting_request = none
	rt.tasks.delete(task_id)
	mut s := rt.state(t.markdown)!
	if s.pending_parse == ?u64(task_id) {
		s.pending_parse = none
		s.last_parse_error = message.clone()
		rt.states[t.markdown.id] = s
		t.markdown.notify_parsed(mut rt)
	}
	rt.effects << Effect{ kind: .log, markdown: t.markdown, text: message }
}

pub fn (mut rt MarkdownRuntime) complete_parse(task_id u64, request_id u64, output ParserOutput) ! {
	mut task := rt.validate_completion(task_id, request_id, .parser)!
	for e in output.events { source_slice(task.source, e.range)! }
	if task.options.render_mermaid_diagrams && !task.options.parse_links_only && !output.mermaid_extraction_complete {
		return error('Mermaid extraction adapter result is required')
	}
	task.waiting_request = none
	task.output = output.clone()
	task.parsed = ParsedMarkdown{ source_text: task.source.clone(), event_stream: output.events.clone() }
	if !task.options.parse_links_only {
		task.parsed.root_starts = output.root_block_starts.clone()
		task.parsed.html_blocks = output.html_blocks.clone()
		task.parsed.metadata_blocks = output.metadata_blocks.clone()
		task.parsed.heading_slugs = output.heading_slugs.clone()
		task.parsed.footnote_definitions = output.footnote_definitions.clone()
		task.parsed.link_definition_spans = output.link_definition_spans.clone()
		if task.options.render_mermaid_diagrams {
			task.parsed.mermaid_diagrams = output.mermaid_diagrams.clone()
		}
	}
	task.stage = .language_name
	rt.tasks[task_id] = task
	rt.progress_parse(task_id)!
}

fn (mut rt MarkdownRuntime) progress_parse(task_id u64) ! {
	mut t := rt.task(task_id)!
	if t.cancelled { return }
	rt.state(t.markdown)!
	if t.waiting_request != none { return }
	if t.registry != none && !t.options.parse_links_only {
		if t.stage == .language_name {
			if t.name_index < t.output.language_names.len {
				name := t.output.language_names[t.name_index].clone()
				id := rt.allocate_id()
				t.waiting_request = id
				rt.tasks[task_id] = t.clone()
				rt.requests << AdapterRequest{ id: id, task_id: task_id, markdown: t.markdown, registry: t.registry, kind: .language_name, name: name }
				return
			}
			t.stage = .language_path
		}
		if t.stage == .language_path {
			if t.path_index < t.output.language_paths.len {
				name := t.output.language_paths[t.path_index].clone()
				id := rt.allocate_id()
				t.waiting_request = id
				rt.tasks[task_id] = t.clone()
				rt.requests << AdapterRequest{ id: id, task_id: task_id, markdown: t.markdown, registry: t.registry, kind: .language_path, name: name }
				return
			}
			t.stage = .fallback
		}
		if t.stage == .fallback && t.output.has_untagged_code_block {
			if name := t.fallback {
				id := rt.allocate_id()
				t.waiting_request = id
				rt.tasks[task_id] = t.clone()
				rt.requests << AdapterRequest{ id: id, task_id: task_id, markdown: t.markdown, registry: t.registry, kind: .language_fallback, name: name }
				return
			}
		}
	}
	t.stage = .finished
	if !t.options.parse_links_only {
		for e in t.parsed.event_stream {
			if e.kind == .start && e.tag.kind == .image && e.tag.destination.starts_with('data:') {
				decoded := decode_data_image(e.tag.destination)
				if message := decoded.failure {
					rt.effects << Effect{ kind: .log, text: 'debug: ' + message }
				}
				if image := decoded.image { t.images[e.range.start] = image }
			}
		}
		t.parsed.code_block_highlights = compute_code_block_highlights(t.parsed, rt.adapters) or {
			rt.tasks[task_id] = t.clone()
			rt.fail_finished_parse(task_id, err.msg())!
			return
		}
	}
	rt.tasks[task_id] = t
	rt.finish_parse(task_id)!
}

pub fn (mut rt MarkdownRuntime) complete_language(task_id u64, request_id u64, language ?Language, failure ?string) ! {
	mut t := rt.task(task_id)!
	if t.stage !in [.language_name, .language_path, .fallback] {
		return error('parse task is not awaiting a language')
	}
	rt.validate_completion(task_id, request_id, t.stage)!
	t.waiting_request = none
	match t.stage {
		.language_name {
			name := t.output.language_names[t.name_index].clone()
			missing := language == none
			if l := language {
				if failure == none { t.parsed.languages_by_name[name] = l.clone() }
			}
			if (failure != none || missing) && !t.retry_first_word {
				if first := first_word_before_whitespace(name) {
					id := rt.allocate_id()
					t.retry_first_word = true
					t.waiting_request = id
					rt.tasks[task_id] = t.clone()
					rt.requests << AdapterRequest{ id: id, task_id: task_id, markdown: t.markdown, registry: t.registry, kind: .language_name, name: first }
					return
				}
			}
			t.name_index++
			t.retry_first_word = false
		}
		.language_path {
			if l := language {
				if failure == none {
					t.parsed.languages_by_path[t.output.language_paths[t.path_index]] = l.clone()
				}
			}
			t.path_index++
		}
		.fallback {
			if l := language {
				if failure == none { t.parsed.fallback_code_block_language = l.clone() }
			}
			t.stage = .finished
		}
		else {}
	}
	rt.tasks[task_id] = t
	rt.progress_parse(task_id)!
}

fn first_word_before_whitespace(s string) ?string {
	mut offset := 0
	for c in s.runes() {
		if utf8.is_space(c) { return s[..offset].clone() }
		offset += c.str().len
	}
	return none
}

fn (mut rt MarkdownRuntime) fail_finished_parse(id u64, message string) ! {
	mut t := rt.task(id)!
	t.stage = .failed
	rt.tasks.delete(id)
	mut s := rt.state(t.markdown)!
	s.pending_parse = none
	s.last_parse_error = message.clone()
	rt.states[t.markdown.id] = s
	rt.effects << Effect{ kind: .log, markdown: t.markdown, text: message }
	t.markdown.notify_parsed(mut rt)
}

fn (mut rt MarkdownRuntime) finish_parse(id u64) ! {
	t := rt.task(id)!
	rt.tasks.delete(id)
	if t.cancelled { return }
	mut s := rt.state(t.markdown)!
	if s.pending_parse != ?u64(id) { return }
	s.parsed_markdown = t.parsed.clone()
	s.images_by_source_offset = t.images.clone()
	s.last_parse_error = none
	if index := s.active_root_block {
		if index >= s.parsed_markdown.root_starts.len { s.active_root_block = none }
	}
	if s.options.render_mermaid_diagrams {
		mut kept := map[int]MermaidViewState{}
		for key, view in s.mermaid_views {
			if key in s.parsed_markdown.mermaid_diagrams {
				kept[key] = view
			} else {
				if timer := view.debounce_task { rt.cancel_timer(timer) }
				rt.release_scroll(view.scroll_handle)
			}
		}
		s.mermaid_views = kept
	} else {
		s.mermaid_state.clear()
		for _, view in s.mermaid_views {
			if timer := view.debounce_task { rt.cancel_timer(timer) }
			rt.release_scroll(view.scroll_handle)
		}
		s.mermaid_views.clear()
	}
	s.pending_parse = none
	reparse := s.should_reparse
	rt.states[t.markdown.id] = s
	if t.options.render_mermaid_diagrams { t.markdown.update_mermaid_state(mut rt)! }
	if reparse {
		t.markdown.parse(mut rt)!
	} else {
		mut state := rt.state(t.markdown)!
		mut handled := false
		if slug := state.pending_heading_scroll {
			state.pending_heading_scroll = none
			if index := state.parsed_markdown.heading_slugs[slug] {
				state.pending_autoscroll = none
				state.autoscroll_request = index
				handled = true
			}
		}
		if !handled {
			if index := state.pending_autoscroll {
				state.pending_autoscroll = none
				state.autoscroll_request = index
			}
		}
		rt.states[t.markdown.id] = state
	}
	t.markdown.notify_parsed(mut rt)
}

struct DataImageResult implements IClone {
	image   ?ImageSource
	failure ?string
}

fn decode_data_image(url string) DataImageResult {
	data_url := url[5..]
	comma := data_url.index(',') or { return DataImageResult{} }
	mime := data_url[..comma]
	semi := mime.index(';') or { return DataImageResult{} }
	format := mime[..semi]
	encoding := mime[semi + 1..]
	if encoding != 'base64' || format !in ['image/png', 'image/jpeg', 'image/gif', 'image/webp',
		'image/bmp', 'image/tiff', 'image/svg+xml', 'image/x-icon'] {
		return DataImageResult{}
	}
	bytes := decode_base64_strict(data_url[comma + 1..]) or { return DataImageResult{ failure: 'invalid base64 image data' } }
	return DataImageResult{ image: ImageSource{ kind: format.clone(), bytes: bytes } }
}

fn decode_base64_strict(data string) ?[]u8 {
	if data.len % 4 != 0 { return none }
	alphabet := 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
	mut output := []u8{}
	for i := 0; i < data.len; i += 4 {
		mut n := u32(0)
		mut padding := 0
		for j in 0 .. 4 {
			c := data[i + j]
			if c == `=` {
				padding++
				if j < 2 || i + 4 != data.len { return none }
				n <<= 6
			} else {
				if padding > 0 { return none }
				pos := alphabet.index_u8(c)
				if pos < 0 { return none }
				n = (n << 6) | u32(pos)
			}
		}
		if padding > 2 || (padding == 2 && n & 0xffff != 0) || (padding == 1 && n & 0xff != 0) {
			return none
		}
		output << u8(n >> 16)
		if padding < 2 { output << u8(n >> 8) }
		if padding < 1 { output << u8(n) }
	}
	return output
}
