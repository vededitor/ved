// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread
import json2
import os

// thread_view.rs:64
pub fn subagent_label(session &acpthread.AcpThread) string {
	if association := session.subagent_association() {
		if title := association.title { return title.clone() }
	}
	return session.title() or { 'Subagent' }
}

// thread_view.rs:290
pub fn GeneratingSpinner.new(variant GeneratingSpinnerVariant) GeneratingSpinner {
	return GeneratingSpinner{ variant: variant }
}

// thread_view.rs:296
pub fn (spinner &GeneratingSpinner) render() UiElement {
	return UiElement{ kind: 'spinner_label', style: {
		'variant': spinner.variant.str()
		'size':    'small'
	} }
}

// thread_view.rs:307
pub fn GeneratingSpinnerElement.new(variant GeneratingSpinnerVariant) GeneratingSpinnerElement {
	return GeneratingSpinnerElement{ variant: variant }
}

// thread_view.rs:313
pub fn (spinner &GeneratingSpinnerElement) render(window &Window, cx &ViewContext) UiElement {
	id := match spinner.variant {
		.dots { 'generating-spinner-view' }
		.sand { 'confirmation-spinner-view' }
		.other { 'spinner-view' }
	}
	// The host keys this retained child by the window-scoped ID. Rebuilding the
	// surrounding element must not restart its animation state.
	return UiElement{ kind: 'retained_view', id: id, style: {
		'window': window.id.clone()
	}, children: [GeneratingSpinner.new(spinner.variant).render()] }
}

// thread_view.rs:341
pub fn parse_cat_numbered_markdown_code_block(markdown string) ?ParsedCatNumberedCode {
	block := parse_single_fenced_code_block(markdown)?
	return parse_cat_numbered_code(block.code)
}

// thread_view.rs:346
pub fn parse_single_fenced_code_block(markdown string) ?FencedCodeBlock {
	mut fence_end := 0
	for fence_end < markdown.len && markdown[fence_end] == `\`` { fence_end++ }
	if fence_end < 3 || fence_end == markdown.len { return none }
	fence := markdown[..fence_end]
	after := markdown[fence_end..]
	tag_end := after.index('\n') or { return none }
	closing := '\n' + fence + '\n'
	code := after[tag_end + 1..]
	if !code.ends_with(closing) { return none }
	return FencedCodeBlock{ tag: after[..tag_end].clone(), code: code[..code.len - closing.len].clone() }
}

// thread_view.rs:362
pub fn parse_cat_numbered_code(code string) ?ParsedCatNumberedCode {
	if code.len == 0 { return none }
	mut output := []string{}
	mut first_number := ?u32(none)
	mut expected_number := ?u32(none)
	mut start := 0
	for start < code.len {
		rest := code[start..]
		length := if newline := rest.index('\n') { newline + 1 } else { rest.len }
		line := parse_cat_numbered_line(strip_line_ending(rest[..length]))?
		if expected := expected_number {
			if line.number != expected { return none }
		} else {
			first_number = line.number
		}
		expected_number = if line.number == u32(0xffffffff) {
			?u32(none)
		} else {
			?u32(line.number + 1)
		}
		output << line.text.clone()
		start += length
	}
	line_count := output.len
	return ParsedCatNumberedCode{ code: output.join('\n'), first_number: first_number?, line_count: line_count }
}

// thread_view.rs:400
pub fn strip_line_ending(line string) string {
	mut end := line.len
	if end > 0 && line[end - 1] == `\n` { end-- }
	if end > 0 && line[end - 1] == `\r` { end-- }
	return line[..end].clone()
}

// thread_view.rs:404
pub fn parse_cat_numbered_line(line string) ?NumberedCodeLine {
	tab := line.index('\t') or { return none }
	prefix := line[..tab]
	mut number := u64(0)
	mut digits := false
	mut after_digits := false
	for byte in prefix {
		if byte == ` ` {
			if digits { after_digits = true }
			continue
		}
		if byte < `0` || byte > `9` || after_digits { return none }
		digits = true
		number = number * 10 + u64(byte - `0`)
		if number > u64(0xffffffff) { return none }
	}
	if !digits { return none }
	return NumberedCodeLine{ number: u32(number), text: line[tab + 1..].clone() }
}

// thread_view.rs:427
pub fn (block &CatNumberedCodeBlock) render(mut cx ViewContext) UiElement {
	markdown := block.markdown
	ensure_thread_markdown_parsed(markdown, mut cx)
	mut language := ?string(none)
	if name := cx.thread_runtime.markdown_languages[markdown.id] { language = name.clone() }
	return render_cat_numbered_code_block(block.parsed.clone(), language, block.markdown_style.clone(), block.copy_button_id.clone(), cx)
}

pub fn ensure_thread_markdown_parsed(markdown &acpthread.Markdown, mut cx ViewContext) {
	if markdown.parsed() { return }
	if source := cx.thread_runtime.markdown_parse_sources[markdown.id] {
		if source == markdown.text { return }
	}
	cx.thread_runtime.markdown_parse_sources[markdown.id] = markdown.text.clone()
	cx.effect(HostEffect{ kind: 'markdown.ensure_parsed', payload: {
		'markdown_id': markdown.id.str()
		'source':      markdown.text.clone()
	} })
}

pub fn complete_thread_markdown_parse(markdown &acpthread.Markdown, source string, language ?string, mut cx ViewContext) ! {
	if markdown.text != source {
		return error('Markdown parsing completion belongs to an older source revision')
	}
	mut parsed := markdown
	parsed.parse_pending(mut cx.acp)
	if name := language {
		cx.thread_runtime.markdown_languages[parsed.id] = name.clone()
	} else {
		cx.thread_runtime.markdown_languages.delete(parsed.id)
	}
	cx.thread_runtime.markdown_parse_sources.delete(parsed.id)
	cx.notify()
}

fn thread_saturating_u32_add(left u32, right u64) u32 {
	if right > u64(0xffffffff) - u64(left) { return u32(0xffffffff) }
	return left + u32(right)
}

// thread_view.rs:441
pub fn render_cat_numbered_code_block(parsed ParsedCatNumberedCode, language ?string, markdown_style MarkdownStyle, copy_button_id string, cx &ViewContext) UiElement {
	last := thread_saturating_u32_add(parsed.first_number, u64(if parsed.line_count > 0 {
		parsed.line_count - 1
	} else {
		0
	}))
	width := last.str().len
	mut numbers := []string{}
	for index in 0 .. parsed.line_count {
		number := thread_saturating_u32_add(parsed.first_number, u64(index)).str()
		numbers << ' '.repeat(if width > number.len { width - number.len } else { 0 }) + number
	}
	mut text_style := {
		'font':      markdown_style.font.clone()
		'font_size': markdown_style.font_size.str()
		'color':     markdown_style.text_color.clone()
	}
	for key, value in markdown_style.code_text_style { text_style[key.clone()] = value.clone() }
	runs := highlight_code_runs(parsed.code.clone(), language, text_style.clone(), cx)
	mut gutter_style := text_style.clone()
	gutter_style['color'] = cx.ui.theme.text_muted.clone()
	gutter_style['flex'] = 'none'
	gutter_style['padding_right'] = '12'
	mut container_style := {
		'position':    'relative'
		'width':       'full'
		'white_space': 'nowrap'
		'group':       'read-file-code-block'
	}
	for key, value in markdown_style.code_block_style {
		container_style[key.clone()] = value.clone()
	}
	return UiElement{
		kind:     'div'
		id:       'read-file-code-block-${copy_button_id}'
		style:    container_style
		children: [
			UiElement{
				kind:     'h_flex'
				style:    {
					'align':     'start'
					'min_width': '0'
					'width':     'full'
				}
				children: [
					UiElement{ kind: 'styled_text', text: numbers.join('\n'), style: gutter_style },
					UiElement{
						kind:     'flex'
						id:       'read-file-code-scroll-${copy_button_id}'
						style:    {
							'flex':                 '1'
							'min_width':            '0'
							'overflow_x':           'scroll'
							'restrict_scroll_axis': 'horizontal'
						}
						children: [
							UiElement{ kind: 'styled_text', text: parsed.code.clone(), style: {
								'flex': 'none'
								'runs': json2.encode(runs)
							} },
						]
					},
				]
			},
			UiElement{ kind: 'copy_button', id: copy_button_id.clone(), tooltip: 'Copy Code', style: {
				'position':         'absolute'
				'top':              '0'
				'right':            '0'
				'width':            '4'
				'visible_on_hover': 'read-file-code-block'
			}, actions: [UiAction{ kind: 'copy_text', value: parsed.code.clone() }] },
		]
	}
}

// thread_view.rs:542
pub fn highlight_code_runs(code string, language ?string, code_text_style map[string]string, cx &ViewContext) []CodeTextRun {
	if code.len == 0 { return []CodeTextRun{} }
	language_id := language or { return [CodeTextRun{ length: code.len, style: code_text_style.clone() }] }
	mut runs := []CodeTextRun{}
	mut offset := 0
	for highlight in cx.thread_runtime.highlights[language_id + '\x00' + code] {
		if highlight.start > offset {
			runs << CodeTextRun{ length: highlight.start - offset, style: code_text_style.clone() }
		}
		mut style := code_text_style.clone()
		if override := cx.thread_runtime.syntax_styles[highlight.highlight] {
			for key, value in override { style[key.clone()] = value.clone() }
		}
		runs << CodeTextRun{ length: highlight.end - highlight.start, style: style }
		offset = highlight.end
	}
	if offset < code.len {
		runs << CodeTextRun{ length: code.len - offset, style: code_text_style.clone() }
	}
	return runs.clone()
}

// thread_view.rs:819
pub fn (view &ThreadView) focus_handle() string { return view.focus_handle.clone() }

// thread_view.rs:825
pub fn (view &ThreadView) activation_focus_handle() string {
	if view.parent_session_id != none { return view.focus_handle.clone() }
	return view.active_editor().focus_handle.clone()
}

// thread_view.rs:888
pub fn full_path_for_empty_project_path(file &ThreadFileSnapshot) ?string {
	separator := if file.path_style == .windows { '\\/' } else { '/' }
	mut path := file.path.trim_right(separator)
	for path.ends_with('/.') || (file.path_style == .windows && path.ends_with('\\.')) {
		path = path[..path.len - 2].trim_right(separator)
	}
	last := if file.path_style == .windows {
		path.replace('\\', '/').all_after_last('/')
	} else {
		path.all_after_last('/')
	}
	if last != '' && last != '.' && last != '..' && !(file.path_style == .windows && last.len == 2 && last[1] == `:`) {
		return none
	}
	if file.full_path == '' { return none }
	return file.full_path.clone()
}

// thread_view.rs:897
pub fn skill_issue_file_label(path string) string {
	mut clean := path.trim_right('/')
	$if windows {
		clean = clean.trim_right('\\')
	}
	for clean.ends_with('/.') { clean = clean[..clean.len - 2].trim_right('/') }
	if clean == '' || clean == '.' || clean == '..' { return path.clone() }
	file_name := os.file_name(clean.clone())
	if file_name in ['', '.', '..'] { return path.clone() }
	parent := os.dir(clean.clone())
	parent_name := os.file_name(parent.clone())
	if parent != clean && parent_name !in ['', '.', '..', '/'] {
		return parent_name + '/' + file_name
	}
	return file_name
}

fn thread_is_whitespace(character rune) bool {
	return (character >= 9 && character <= 13) || character in [rune(0x20), 0x85, 0xa0, 0x1680,
		0x2028, 0x2029, 0x202f, 0x205f, 0x3000] || (character >= 0x2000 && character <= 0x200a)
}

fn thread_trim_start(text string) string {
	mut offset := 0
	for character in text.runes() {
		if !thread_is_whitespace(character) { break }
		offset += character.str().len
	}
	return text[offset..].clone()
}

fn thread_trim(text string) string {
	characters := text.runes()
	mut start := 0
	mut end := characters.len
	for start < end && thread_is_whitespace(characters[start]) { start++ }
	for end > start && thread_is_whitespace(characters[end - 1]) { end-- }
	return characters[start..end].string()
}

// thread_view.rs:14769
pub fn markdown_plan_heading(source string) ?string {
	for raw in source.split('\n') {
		line := thread_trim_start(raw)
		mut level := 0
		for level < line.len && line[level] == `#` { level++ }
		if level < 1 || level > 6 || level == line.len { continue }
		rest := line[level..]
		if !thread_is_whitespace(rest.runes()[0]) { continue }
		heading := thread_trim(rest)
		if heading != '' { return heading }
	}
	return none
}

// thread_view.rs:14853
pub fn leading_native_command(text string, available_commands []acpthread.AcpAvailableCommand) ?string {
	trimmed := thread_trim_start(text)
	if !trimmed.starts_with('/') { return none }
	rest := trimmed[1..]
	mut end := 0
	for character in rest.runes() {
		if thread_is_whitespace(character) { break }
		end += character.str().len
	}
	name := rest[..end]
	for command in available_commands {
		if command.name == name {
			if category := acpthread.command_category_from_meta(command.meta) {
				if category == .native { return name.clone() }
			}
		}
	}
	return none
}

// thread_view.rs:14878
pub fn strip_leading_command(text string, command_name string) string {
	trimmed := thread_trim_start(text)
	if trimmed.starts_with('/') && trimmed[1..].starts_with(command_name) {
		return thread_trim_start(trimmed[1 + command_name.len..])
	}
	return trimmed
}
