// SPDX-License-Identifier: GPL-3.0-or-later
module markdownview

pub struct TableState implements IClone {
pub mut:
	alignments []Alignment
	in_head    bool
	in_cell    bool
	row_index  int
	col_index  int
}

pub fn (mut t TableState) start(alignments []Alignment) {
	t.alignments = alignments.clone()
	t.in_head = false
	t.in_cell = false
	t.row_index = 0
	t.col_index = 0
}

pub fn (mut t TableState) end() {
	t.alignments.clear()
	t.in_head = false
	t.in_cell = false
	t.row_index = 0
	t.col_index = 0
}

pub fn (mut t TableState) start_head() { t.in_head = true }

pub fn (mut t TableState) end_head() { t.in_head = false }

pub fn (mut t TableState) start_row() { t.col_index = 0 }

pub fn (mut t TableState) end_row() { t.row_index++ }

pub fn (mut t TableState) start_cell() { t.in_cell = true }

pub fn (mut t TableState) end_cell() {
	t.in_cell = false
	t.col_index++
}

pub fn (t &TableState) current_cell_alignment() ?Alignment {
	if t.alignments.len == 0 { return none }
	if t.in_head { return .center }
	if t.col_index >= t.alignments.len { return none }
	return t.alignments[t.col_index]
}

pub fn alignment_to_text_align(a Alignment) ?TextAlign {
	return match a {
		.left { TextAlign.left }
		.center { TextAlign.center }
		.right { TextAlign.right }
		.none { none }
	}
}

pub struct TaskListMarker {
pub:
	range   SourceRange
	checked bool
}

pub fn task_list_marker_for_item(events []MarkdownEvent, index int) ?TaskListMarker {
	mut next := index + 1
	if next >= events.len { return none }
	if events[next].kind == .start && events[next].tag.kind == .paragraph {
		next++
	} else if events[next].kind != .task_list_marker {
		return none
	}
	if next >= events.len || events[next].kind != .task_list_marker { return none }
	entry := events[next].clone()
	return TaskListMarker{ range: SourceRange{entry.range.start + 0, entry.range.end + 0}, checked: entry.checked == true }
}

pub struct MarkdownHighlights implements IClone {
pub mut:
	search_highlights         []SourceRange
	active_search_highlight   ?int
	search_match_color        Color
	active_search_match_color Color
	selection                 ?ColoredRange
	next_search_highlight_ix  int
}

pub fn (mut h MarkdownHighlights) highlights_for_line(range SourceRange) []ColoredRange {
	mut out := []ColoredRange{}
	for h.next_search_highlight_ix < h.search_highlights.len && h.search_highlights[h.next_search_highlight_ix].end <= range.start {
		h.next_search_highlight_ix++
	}
	for i := h.next_search_highlight_ix; i < h.search_highlights.len; i++ {
		r := h.search_highlights[i]
		if r.start >= range.end { break }
		clamped := SourceRange{int_max(r.start, range.start), int_min(r.end, range.end)}
		if clamped.start < clamped.end {
			color := if h.active_search_highlight == ?int(i) {
				h.active_search_match_color
			} else {
				h.search_match_color
			}
			out << ColoredRange{ range: clamped, color: color }
		}
	}
	if s := h.selection {
		clamped := SourceRange{int_max(s.range.start, range.start), int_min(s.range.end, range.end)}
		if clamped.start < clamped.end { out << ColoredRange{ range: clamped, color: s.color } }
	}
	return out
}

pub enum LineBreakMode {
	text_layout
	flex_wrap
}

pub struct DivStackEntry implements IClone {
pub mut:
	div             AnyDiv
	line_break_mode LineBreakMode
}

pub fn div_stack_entry_new(div AnyDiv) DivStackEntry { return DivStackEntry{ div: div } }

pub struct PendingLine implements IClone {
pub mut:
	text            string
	runs            []TextRun
	source_mappings []SourceMapping
	code_chips      []ColoredRange
}

pub struct ListStackEntry {
pub mut:
	bullet_index ?u64
}

pub struct MarkdownElementBuilder implements Owned {
pub mut:
	div_stack                   []DivStackEntry
	rendered_lines              []RenderedLine
	pending_line                PendingLine
	rendered_links              []RenderedLink
	rendered_image_links        []RenderedImageLink
	rendered_footnote_refs      []RenderedFootnoteRef
	current_source_index        int
	first_block_start           int
	html_comment                bool
	rendered_footnote_separator bool
	base_text_style             TextStyle
	text_style_stack            []TextStyleRefinement
	code_block_stack            []?Language
	link_depth                  int
	list_stack                  []ListStackEntry
	table                       TableState
	syntax_theme                map[int]TextStyleRefinement
	highlights                  MarkdownHighlights
}

pub fn markdown_element_builder_new(container StyleRefinement, base TextStyle, syntax map[int]TextStyleRefinement, highlights MarkdownHighlights, first int) MarkdownElementBuilder {
	mut node := Node{ id: 'inner', style: container }
	node.style.set('debug-selector', 'inner')
	return MarkdownElementBuilder{ div_stack: [div_stack_entry_new(div_from(node))], base_text_style: base, syntax_theme: syntax, highlights: highlights, first_block_start: first }
}

pub fn (mut b MarkdownElementBuilder) push_code_chip_text(text string, range SourceRange, color ?Color, adapters NativeAdapters) ! {
	start := b.pending_line.text.len
	b.push_text(text, range, adapters)!
	if bg := color {
		end := b.pending_line.text.len
		if start < end {
			b.pending_line.code_chips << ColoredRange{ range: SourceRange{start, end}, color: bg }
		}
	}
}

pub fn (mut b MarkdownElementBuilder) push_text_style(style TextStyleRefinement) {
	b.text_style_stack << style
}

pub fn (b &MarkdownElementBuilder) text_style() TextStyle {
	mut s := b.base_text_style.clone()
	for r in b.text_style_stack { s.refine(r) }
	return s
}

pub fn (mut b MarkdownElementBuilder) pop_text_style() {
	if b.text_style_stack.len > 0 { b.text_style_stack.delete_last() }
}

pub fn (mut b MarkdownElementBuilder) push_div(node Node, range SourceRange, markdown_end int) ! {
	b.flush_text()!
	mut n := node.clone()
	if range.start == b.first_block_start { n.style.set('margin-top', '0px') }
	if range.end == markdown_end { n.style.set('margin-bottom', '0rem') }
	b.div_stack << div_stack_entry_new(div_from(n))
}

pub fn (mut b MarkdownElementBuilder) push_root_block(range SourceRange, markdown_end int) ! {
	b.push_div(div_node({
		'group':    'markdown-root-block'
		'position': 'relative'
	}), range, markdown_end)!
	b.push_div(div_node({
		'padding-left': '1rem'
	}), range, markdown_end)!
}

pub fn (mut b MarkdownElementBuilder) push_image_child(child Node) ! {
	align := b.text_style().text_align
	mut props := {
		'display':        'flex'
		'flex-direction': 'row'
		'flex-wrap':      'wrap'
	}
	if b.table.in_cell {
		props['align-items'] = 'center'
		props['align-content'] = 'center'
		alignment := b.table.current_cell_alignment()
		props['justify-content'] = if alignment == ?Alignment(.center) {
			'center'
		} else if alignment == ?Alignment(.right) {
			'end'
		} else {
			'start'
		}
	} else {
		props['align-items'] = 'start'
		props['justify-content'] = align_justify(align)
	}
	b.modify_current_div(StyleRefinement{ properties: props }, []Node{})!
	b.div_stack[b.div_stack.len - 1].line_break_mode = .flex_wrap
	b.append_child(child)!
}

pub fn (mut b MarkdownElementBuilder) push_line_break(range SourceRange, adapters NativeAdapters) ! {
	if b.uses_flex_line_breaks() {
		b.modify_current_div(StyleRefinement{}, [Node{
			kind:  .flex_break
			style: StyleRefinement{
				properties: {
					'width':  'full'
					'height': '0px'
				}
			}
		}])!
	} else {
		b.push_text('\n', range, adapters)!
	}
}

pub fn (mut b MarkdownElementBuilder) push_soft_break(range SourceRange, adapters NativeAdapters) ! {
	if b.uses_flex_line_breaks() && b.pending_line.text.len == 0 { return }
	b.push_text(' ', range, adapters)!
}

pub fn (mut b MarkdownElementBuilder) append_child(child Node) ! {
	if b.div_stack.len == 0 { return error('markdown div stack underflow') }
	b.div_stack[b.div_stack.len - 1].div.node.children << child
}

pub fn (b &MarkdownElementBuilder) uses_flex_line_breaks() bool {
	return b.div_stack.len > 0 && b.div_stack.last().line_break_mode == .flex_wrap
}

pub fn (mut b MarkdownElementBuilder) modify_current_div(style StyleRefinement, children []Node) ! {
	b.flush_text()!
	if b.div_stack.len > 0 {
		i := b.div_stack.len - 1
		b.div_stack[i].div.node.style.refine(style)
		for child in children { b.div_stack[i].div.node.children << child.clone() }
	}
}

pub fn (mut b MarkdownElementBuilder) pop_root_block(active bool, active_color Color, hover_color Color) ! {
	b.pop_div()!
	mut gutter := div_node({
		'height':        'full'
		'width':         '4px'
		'corner-radius': 'xs'
		'position':      'absolute'
		'left':          '0px'
		'top':           '0px'
		'group-hover':   'markdown-root-block'
	})
	if active {
		gutter.style.set('background', color_string(active_color))
	} else {
		gutter.style.set('hover-background', color_string(hover_color))
	}
	b.modify_current_div(StyleRefinement{}, [gutter])!
	b.pop_div()!
}

pub fn (mut b MarkdownElementBuilder) pop_div() ! {
	b.flush_text()!
	if b.div_stack.len <= 1 { return error('markdown div stack underflow') }
	entry := b.div_stack.pop()
	b.append_child(entry.div.into_any_element())!
}

pub fn (mut b MarkdownElementBuilder) push_sourced_element(range SourceRange, element Node) ! {
	b.flush_text()!
	anchor := b.render_source_anchor(range)!
	mut div := div_node({
		'position': 'relative'
	})
	div.children << anchor
	div.children << element
	b.append_child(div)!
}

pub fn (mut b MarkdownElementBuilder) push_list(index ?u64) {
	b.list_stack << ListStackEntry{ bullet_index: index }
}

pub fn (mut b MarkdownElementBuilder) next_bullet_index() ?u64 {
	if b.list_stack.len == 0 { return none }
	i := b.list_stack.len - 1
	if n := b.list_stack[i].bullet_index {
		b.list_stack[i].bullet_index = n + 1
		return n
	}
	return none
}

pub fn (mut b MarkdownElementBuilder) pop_list() {
	if b.list_stack.len > 0 { b.list_stack.delete_last() }
}

pub fn (mut b MarkdownElementBuilder) push_code_block(language ?Language) {
	b.code_block_stack << language
}

pub fn (mut b MarkdownElementBuilder) pop_code_block() {
	if b.code_block_stack.len > 0 { b.code_block_stack.delete_last() }
}

pub fn (mut b MarkdownElementBuilder) push_link(url string, range SourceRange) {
	b.rendered_links << RenderedLink{ source_range: range, destination_url: url }
}

pub fn (mut b MarkdownElementBuilder) push_image_link(url string, bounds u64) {
	b.rendered_image_links << RenderedImageLink{ destination_url: url, bounds_cell: bounds }
}

pub fn (mut b MarkdownElementBuilder) push_footnote_ref(label string, range SourceRange) {
	b.rendered_footnote_refs << RenderedFootnoteRef{ label: label, source_range: range }
}

pub fn (mut b MarkdownElementBuilder) push_text(text string, range SourceRange, adapters NativeAdapters) ! {
	b.push_highlighted_text(text, range, none, adapters)!
}

pub fn (mut b MarkdownElementBuilder) push_highlighted_text(text string, range SourceRange, highlights ?ResolvedHighlights, adapters NativeAdapters) ! {
	start := b.pending_line.text.len
	b.pending_line.source_mappings << SourceMapping{ rendered_index: start, source_index: range.start }
	if text.len > range.len() {
		mut previous := range.start
		mut offset := 0
		for i, c in text.runes() {
			if i > 0 {
				source_index := range.start + offset * range.len() / text.len
				if source_index > previous {
					b.pending_line.source_mappings << SourceMapping{ rendered_index: start + offset, source_index: source_index }
					previous = source_index
				}
			}
			offset += c.str().len
		}
	}
	b.pending_line.text += text
	b.current_source_index = range.end
	style := b.text_style()
	mut language := ?Language(none)
	if b.code_block_stack.len > 0 { language = b.code_block_stack.last() }
	if lang := language {
		if resolved := highlights {
			runs := if resolved.current {
				resolved.runs.clone()
			} else {
				adapters.highlight(lang, text.clone())!.runs.clone()
			}
			mut offset := 0
			for r in runs {
				if r.range.start < offset || r.range.end < r.range.start || r.range.end > text.len {
					return error('invalid resolved highlight runs')
				}
				if r.range.start > offset {
					b.pending_line.runs << TextRun{ len: r.range.start - offset, style: style.clone() }
				}
				mut run_style := style.clone()
				if highlight := b.syntax_theme[r.highlight_id] { run_style.refine(highlight) }
				b.pending_line.runs << TextRun{ len: r.range.len(), style: run_style }
				offset = r.range.end
			}
			if offset < text.len {
				b.pending_line.runs << TextRun{ len: text.len - offset, style: style.clone() }
			}
			return
		}
	}
	b.pending_line.runs << TextRun{ len: text.len, style: style }
}

pub fn (mut b MarkdownElementBuilder) trim_trailing_newline() {
	if b.pending_line.text.ends_with('\n') {
		b.pending_line.text = b.pending_line.text[..b.pending_line.text.len - 1].clone()
		if b.pending_line.runs.len > 0 { b.pending_line.runs[b.pending_line.runs.len - 1].len-- }
		b.current_source_index--
	}
}

pub fn (mut b MarkdownElementBuilder) replace_pending_checkbox(callback u64, markdown Markdown) ! {
	text := b.pending_line.text.clone()
	trimmed := unicode_trim(text.clone())
	if trimmed !in ['[x]', '[X]', '[ ]'] { return }
	checked := trimmed != '[ ]'
	leading := text.len - unicode_trim_start(text.clone()).len
	range := b.source_range_for_rendered(SourceRange{leading, leading + trimmed.len}) or { return error('pending checkbox text must have source mappings') }
	b.pending_line = PendingLine{}
	mut checkbox := Node{
		kind:  .checkbox
		id:    'table_checkbox_${range.start}_${range.end}'
		style: StyleRefinement{
			properties: {
				'fill':    'true'
				'checked': checked.str()
			}
		}
	}
	if callback != 0 {
		checkbox.actions << ElementAction{ kind: .checkbox_toggle, markdown: markdown, callback: callback, source_range: range, checked: !checked }
	} else {
		checkbox.style.set('visualization-only', 'true')
	}
	mut container := div_node({
		'display':         'flex'
		'flex-direction':  'row'
		'width':           'full'
		'justify-content': align_justify(b.text_style().text_align)
	})
	container.children << checkbox
	b.append_child(container)!
}

pub fn (b &MarkdownElementBuilder) source_range_for_rendered(range SourceRange) ?SourceRange {
	return source_range_for_rendered(b.pending_line.source_mappings, range)
}

pub fn (mut b MarkdownElementBuilder) render_source_anchor(range SourceRange) !Node {
	mut style := b.base_text_style.clone()
	style.color = Color{}
	text := '\u200b'
	i := b.rendered_lines.len
	b.rendered_lines << RenderedLine{ layout: NativeTextLayout{ text: text }, source_mappings: [SourceMapping{ source_index: range.start }], source_end: range.end, runs: [TextRun{ len: text.len, style: style }], invisible_anchor: true }
	return Node{
		kind:       .source_anchor
		line_index: i
		style:      StyleRefinement{
			properties: {
				'position': 'absolute'
				'top':      '0px'
				'left':     '0px'
				'opacity':  '0'
			}
		}
	}
}

pub fn (mut b MarkdownElementBuilder) flush_text() ! {
	align := b.text_style().text_align
	line := b.pending_line.clone()
	b.pending_line = PendingLine{}
	if line.text.len == 0 { return }
	highlights := if line.source_mappings.len > 0 {
		b.highlights.highlights_for_line(SourceRange{line.source_mappings[0].source_index, b.current_source_index})
	} else {
		[]ColoredRange{}
	}
	language := if b.code_block_stack.len > 0 { b.code_block_stack.last() } else { ?Language(none) }
	i := b.rendered_lines.len
	b.rendered_lines << RenderedLine{ layout: NativeTextLayout{ text: line.text.clone() }, source_mappings: line.source_mappings.clone(), source_end: b.current_source_index, language: language, text_align: align, highlights: highlights, code_chips: line.code_chips.clone(), runs: line.runs.clone() }
	b.append_child(Node{ kind: .line, line_index: i })!
}

pub fn (mut b MarkdownElementBuilder) build() !RenderedMarkdown {
	if b.div_stack.len != 1 { return error('unbalanced markdown div stack (${b.div_stack.len})') }
	b.flush_text()!
	entry := b.div_stack.pop()
	return RenderedMarkdown{ element: entry.div.into_any_element(), text: RenderedText{ lines: b.rendered_lines.clone(), links: b.rendered_links.clone(), image_links: b.rendered_image_links.clone(), footnote_refs: b.rendered_footnote_refs.clone() } }
}

fn div_node(props map[string]string) Node {
	return Node{ style: StyleRefinement{ properties: props } }
}

fn align_justify(align TextAlign) string {
	return match align {
		.left { 'start' }
		.center { 'center' }
		.right { 'end' }
	}
}
