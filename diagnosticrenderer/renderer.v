// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/diagnostics/src/diagnostic_renderer.rs.
module diagnosticrenderer

import math
import strconv
import sync.arc

$if !ownership ? { $compile_error('diagnosticrenderer requires V -ownership') }

pub struct Point implements Copy { pub: row u32 column u32 }
pub struct PointRange implements Copy { pub: start Point end Point }
pub struct OffsetRange implements Copy { pub: start u64 end u64 }
pub enum Severity { unknown error warning information hint }
pub struct Diagnostic {
pub:
	message string
	message_markdown ?string
	is_lsp_markdown bool
	is_primary bool
	group_id u64
	severity Severity
	source ?string
	code ?string
	code_description ?string
}
pub struct DiagnosticEntry { pub: range PointRange diagnostic Diagnostic }
pub struct EditorIdentity { pub: id u64 }
pub struct ToolbarIdentity { pub: id u64 }
pub struct LanguageRegistryIdentity { pub: id u64 }
pub struct ToolbarRef { pub: present bool value arc.Arc[ToolbarIdentity] = arc.new(ToolbarIdentity{}) }
pub fn toolbar_ref(value arc.Arc[ToolbarIdentity]) ToolbarRef { return ToolbarRef{present: true, value: value} }
pub struct LanguageRegistryRef { pub: present bool value arc.Arc[LanguageRegistryIdentity] = arc.new(LanguageRegistryIdentity{}) }
pub fn language_registry_ref(value arc.Arc[LanguageRegistryIdentity]) LanguageRegistryRef { return LanguageRegistryRef{present: true, value: value} }
pub struct MarkdownDocument { pub: content string language_registry LanguageRegistryRef }
pub struct DiagnosticBlock {
pub:
	initial_range PointRange
	severity Severity
	markdown arc.Arc[MarkdownDocument]
	diagnostics_editor ToolbarRef
	copy_message arc.Arc[string]
}

fn clone_toolbar(value &ToolbarRef) ToolbarRef {
	if value.present { return toolbar_ref(value.value.clone()) }
	return ToolbarRef{}
}
fn clone_registry(value &LanguageRegistryRef) LanguageRegistryRef {
	if value.present { return language_registry_ref(value.value.clone()) }
	return LanguageRegistryRef{}
}

// Markdown escaping is the sibling markdown component's plain-text operation.
pub fn escape_markdown(value &string) string {
	mut out := []rune{cap: value.len}
	mut leading := true
	for ch in value.runes() {
		if leading && ch == `\t` { out << [rune(0xa0), 0xa0, 0xa0, 0xa0] }
		else if leading && ch == ` ` { out << rune(0xa0) }
		else if ch == `\n` { out << [`\n`, `\n`] }
		else if ch >= 33 && ch <= 126 && !((ch >= `a` && ch <= `z`) || (ch >= `A` && ch <= `Z`) || (ch >= `0` && ch <= `9`)) {
			out << `\\`
			out << ch
		} else { out << ch }
		leading = ch == `\n` || (leading && (ch == ` ` || ch == `\t`))
	}
	return out.string()
}

pub fn markdown(diagnostic &Diagnostic) string {
	if value := diagnostic.message_markdown { return value.clone() }
	return escape_markdown(&diagnostic.message)
}

pub fn append_source_and_code(input string, diagnostic &Diagnostic) string {
	mut text := input
	if diagnostic.source == none && diagnostic.code == none { return text }
	text += if diagnostic.is_lsp_markdown { '\n\n(' } else { ' (' }
	if source := diagnostic.source { text += escape_markdown(&source) }
	if diagnostic.source != none && diagnostic.code != none { text += ' ' }
	if code := diagnostic.code {
		if description := diagnostic.code_description {
			text += '[' + escape_markdown(&code) + '](' + escape_markdown(&description) + ')'
		} else { text += escape_markdown(&code) }
	}
	text += ')'
	return text
}

pub fn diagnostic_blocks_for_group(group []DiagnosticEntry, buffer_id u64,
	diagnostics_editor ToolbarRef, language_registry LanguageRegistryRef) []DiagnosticBlock {
	mut primary_index := -1
	for index, entry in group { if entry.diagnostic.is_primary { primary_index = index; break } }
	if primary_index < 0 { return []DiagnosticBlock{} }
	primary := &group[primary_index]
	group_id := primary.diagnostic.group_id
	mut results := []DiagnosticBlock{}
	for entry in group {
		mut text := markdown(&entry.diagnostic)
		if entry.diagnostic.is_primary {
			text = append_source_and_code(text, &primary.diagnostic)
			for index, hint in group {
				distance := i64(hint.range.start.row) - i64(primary.range.start.row)
				if distance >= 5 || distance <= -5 {
					text += '\n- hint: [' + escape_markdown(&hint.diagnostic.message)
					text += '](file://#diagnostic-${buffer_id}-${group_id}-${index})\n'
				}
			}
			results << DiagnosticBlock{initial_range: primary.range, severity: primary.diagnostic.severity,
				copy_message: arc.new(primary.diagnostic.message.clone()), diagnostics_editor: clone_toolbar(&diagnostics_editor),
				markdown: arc.new(MarkdownDocument{content: text, language_registry: clone_registry(&language_registry)})}
		} else {
			text = append_source_and_code(text, &entry.diagnostic)
			text += ' ([back](file://#diagnostic-${buffer_id}-${group_id}-${primary_index}))'
			results << DiagnosticBlock{initial_range: entry.range, severity: entry.diagnostic.severity,
				copy_message: arc.new(entry.diagnostic.message.clone()), diagnostics_editor: clone_toolbar(&diagnostics_editor),
				markdown: arc.new(MarkdownDocument{content: text, language_registry: clone_registry(&language_registry)})}
		}
	}
	return results
}

pub interface EditorHost {
mut:
	anchor_after(point Point) u64
	toolbar_diagnostics(toolbar_id u64, buffer_id u64) []DiagnosticEntry
	editor_diagnostics(editor_id u64, buffer_id u64, group_id u64) []DiagnosticEntry
	map_buffer_range(editor_id u64, range PointRange) ?OffsetRange
	to_offsets(editor_id u64, range PointRange) OffsetRange
	open_markdown_url(editor_id u64, link string)
	unfold(editor_id u64, range OffsetRange, inclusive bool, autoscroll bool)
	select_cursor(editor_id u64, offset u64)
	focus_editor(editor_id u64)
}

pub struct BlockProperties {
pub:
	anchor u64
	height int = 1
	style string = 'flex'
	priority int = 1
	block DiagnosticBlock
	editor arc.Weak[EditorIdentity]
}

pub fn render_group(group []DiagnosticEntry, buffer_id u64, editor arc.Weak[EditorIdentity],
	language_registry LanguageRegistryRef, mut host EditorHost) []BlockProperties {
	blocks := diagnostic_blocks_for_group(group, buffer_id, ToolbarRef{}, language_registry)
	mut result := []BlockProperties{}
	for block in blocks {
		anchor := host.anchor_after(block.initial_range.start)
		result << BlockProperties{anchor: anchor, block: block, editor: editor.clone()}
	}
	return result
}

pub fn render_hover(group []DiagnosticEntry, range PointRange, buffer_id u64,
	language_registry LanguageRegistryRef) ?arc.Arc[MarkdownDocument] {
	blocks := diagnostic_blocks_for_group(group, buffer_id, ToolbarRef{}, language_registry)
	for block in blocks { if block.initial_range == range { return block.markdown.clone() } }
	return none
}

pub struct SeverityColors implements IClone { pub: background string border string }
pub struct BlockContext {
pub:
	em_width f32
	line_height f32
	buffer_font_size f32
	error_colors SeverityColors
	warning_colors SeverityColors
	info_colors SeverityColors
	hint_colors SeverityColors
	ignored_colors SeverityColors
}
// UI2 receives this typed card, including the original layout and event data.
pub struct Ui2DiagnosticCard {
pub:
	max_width f32
	padding_left_rem f32 = 0.375
	padding_right_rem f32 = 0.125
	gap_rem f32 = 0.25
	border_left_pixels f32 = 2
	align_start bool = true
	line_height f32
	colors SeverityColors
	markdown arc.Arc[MarkdownDocument]
	markdown_flex_grow f32 = 1
	markdown_min_width f32
	code_copy_button_visible bool
	code_wrap_button_visible bool
	code_border_visible bool
	copy_button_id string
	copy_message arc.Arc[string]
	copy_tooltip string = 'Copy Diagnostic'
	editor arc.Weak[EditorIdentity]
	diagnostics_editor ToolbarRef
}
pub interface Ui2Renderer { render_diagnostic(card Ui2DiagnosticCard) ! }
pub struct MissingUi2Renderer {}
pub fn (_ MissingUi2Renderer) render_diagnostic(_ Ui2DiagnosticCard) ! {
	return error('UI2 diagnostic markdown/card renderer is not connected')
}

pub fn (block &DiagnosticBlock) render_block(editor arc.Weak[EditorIdentity], context &BlockContext) Ui2DiagnosticCard {
	colors := match block.severity {
		.error { context.error_colors.clone() }
		.warning { context.warning_colors.clone() }
		.information { context.info_colors.clone() }
		.hint { context.hint_colors.clone() }
		.unknown { context.ignored_colors.clone() }
	}
	range := block.initial_range
	return Ui2DiagnosticCard{max_width: context.em_width * 120, colors: colors,
		line_height: f32(math.round(context.line_height * context.buffer_font_size)),
		markdown: block.markdown.clone(), copy_message: block.copy_message.clone(), editor: editor,
		diagnostics_editor: clone_toolbar(&block.diagnostics_editor),
		copy_button_id: 'copy-diagnostic-${range.start.row}-${range.start.column}-${range.end.row}-${range.end.column}'}
}

pub fn (card &Ui2DiagnosticCard) open_url(link string, mut host EditorHost) {
	if editor := card.editor.upgrade() { open_link(editor.get().id, &card.diagnostics_editor, link, mut host) }
}

pub fn renderer_open_link(editor_id u64, link string, mut host EditorHost) {
	empty := ToolbarRef{}
	open_link(editor_id, &empty, link, mut host)
}

pub fn open_link(editor_id u64, diagnostics_editor &ToolbarRef, link string, mut host EditorHost) {
	prefix := 'file://#diagnostic-'
	if !link.starts_with(prefix) { host.open_markdown_url(editor_id, link); return }
	parts := link[prefix.len..].split('-')
	if parts.len < 3 { return }
	buffer_id := strconv.parse_uint(parts[0], 10, 64) or { return }
	group_id := strconv.parse_uint(parts[1], 10, 64) or { return }
	index := strconv.parse_uint(parts[2], 10, 64) or { return }
	if buffer_id == 0 { return }
	if diagnostics_editor.present {
		entries := host.toolbar_diagnostics(diagnostics_editor.value.get().id, buffer_id)
		mut group_index := u64(0)
		for entry in entries {
			if entry.diagnostic.group_id != group_id { continue }
			if group_index == index {
				if range := host.map_buffer_range(editor_id, entry.range) { jump_to_offsets(editor_id, range, mut host) }
				return
			}
			group_index++
		}
	} else {
		entries := host.editor_diagnostics(editor_id, buffer_id, group_id)
		if index < u64(entries.len) { jump_to(editor_id, entries[int(index)].range, mut host) }
	}
}

pub fn jump_to(editor_id u64, range PointRange, mut host EditorHost) {
	offsets := host.to_offsets(editor_id, range)
	jump_to_offsets(editor_id, offsets, mut host)
}

fn jump_to_offsets(editor_id u64, range OffsetRange, mut host EditorHost) {
	host.unfold(editor_id, range, true, false)
	host.select_cursor(editor_id, range.start)
	host.focus_editor(editor_id)
}
