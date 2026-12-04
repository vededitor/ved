// SPDX-License-Identifier: GPL-3.0-or-later
module vimstate

import sync.arc

pub fn registers_delegate_name() string { return 'registers view' }

pub fn (delegate &RegistersViewDelegate) match_count() int { return delegate.matches.len }

pub fn (delegate &RegistersViewDelegate) selected_index() int { return delegate.selection }

pub fn (mut delegate RegistersViewDelegate) set_selected_index(index int, host &Host) {
	delegate.selection = index
	host.notify()
}

pub fn (delegate &RegistersViewDelegate) placeholder_text() arc.Arc[vimstate.SharedText] {
	return text_owner('')
}

pub fn (mut delegate RegistersViewDelegate) update_matches(query string) ReadyTask {
	return ReadyTask{}
}

pub fn (mut delegate RegistersViewDelegate) confirm(secondary bool) {}

pub fn (mut delegate RegistersViewDelegate) dismissed() {}

fn text_style(theme &Theme) TextStyle {
	return TextStyle{ color: .editor_foreground, font: theme.font.clone(), font_size: theme.font_size, line_height: theme.font_size * theme.line_height }
}

fn highlighted(start int, end int, color Color) HighlightRun {
	return HighlightRun{ range: ByteRange{ start: start, end: end }, style: HighlightStyle{ color: color } }
}

pub fn (delegate &RegistersViewDelegate) render_match(index int, selected bool, host &Host) []Row {
	mut result := []Row{}
	delegate.append_render_match(index, selected, host, mut result)
	return result
}

fn (delegate &RegistersViewDelegate) append_render_match(index int, selected bool, host &Host, mut rows []Row) {
	if index < 0 || index >= delegate.matches.len { return }
	entry := &delegate.matches[index]
	mut output := '"' + entry.name.str()
	mut runs := [highlighted(0, output.len, .text_accent)]
	output += '  '
	mut base := output.len
	mut offset := 0
	chars := entry.contents.get().value.runes()
	for c in chars {
		if offset > 100 { break }
		spelling := c.str()
		mut replacement := OptionalText{}
		match c {
			`\t` { replacement = some_text('\\t') }
			`\n` { replacement = some_text('\\n') }
			`\r` { replacement = some_text('\\r') }
			else {
				if host.is_invisible(c) {
					if c <= rune(0x1f) {
						replacement = host.replacement(c)
					} else {
						hex := u32(c).hex().to_upper()
						padding := if hex.len < 4 { '0'.repeat(4 - hex.len) } else { '' }
						replacement = some_text('\\u' + padding + hex)
					}
				}
			}
		}
		if !replacement.present {
			output += spelling
			offset += spelling.len
			continue
		}
		output += replacement.text
		runs << highlighted(base + offset, base + offset + replacement.text.len, .text_muted)
		base += replacement.text.len - spelling.len
		offset += spelling.len
	}
	theme := host.theme()
	defer { drop_owned(theme) }
	rows << Row{ selected: selected, height: theme.font_size * theme.line_height, gap: 1, segments: [StyledSegment{ text: output, style: text_style(&theme), highlights: runs }] }
}

pub fn register_registers_view(workspace &arc.Arc[vimstate.Resource], host &Host) {
	host.register_modal_action(workspace.get(), .registers)
}

pub fn toggle_registers_view(workspace &arc.Arc[vimstate.Resource], window &Window, host &Host) {
	snapshot := host.workspace_snapshot(workspace.get())
	host.toggle_registers(workspace.get(), RegisterModalJob{ editors: snapshot.active_editor.clone() }, window)
	drop_owned(snapshot)
}

pub fn new_registers_view(globals &VimGlobals, editors &[]arc.Arc[vimstate.Resource], host &Host) RegistersView {
	mut matches := []RegisterMatch{}
	no_editors := []arc.Arc[vimstate.Resource]{}
	for name in [`"`, `+`, `*`] {
		registers := globals.read_register(name, &no_editors, host)
		if registers.len > 0 {
			matches << RegisterMatch{ name: name, contents: registers[0].text.clone() }
		}
		drop_owned(registers)
	}
	if editors.len > 0 {
		registers := globals.read_register(`%`, editors, host)
		if registers.len > 0 {
			matches << RegisterMatch{ name: `%`, contents: registers[0].text.clone() }
		}
		drop_owned(registers)
	}
	for i in 0 .. globals.registers.len {
		entry := &globals.registers[i]
		if entry.name in [`"`, `+`, `*`, `%`] { continue }
		matches << RegisterMatch{ name: entry.name, contents: entry.value.text.clone() }
	}
	matches.sort(a.name < b.name)
	return RegistersView{ delegate: RegistersViewDelegate{ matches: matches } }
}

pub fn (job RegisterModalJob) build(globals &VimGlobals, host &Host) RegistersView {
	result := new_registers_view(globals, &job.editors, host)
	drop_owned(job)
	return result
}

pub fn marks_info_from_chunks(chunks &[]Chunk, host &Host) MarksMatchInfo {
	mut line := ''
	mut highlights := []HighlightRun{}
	mut offset := 0
	for i in 0 .. chunks.len {
		chunk := chunks[i].clone()
		defer { drop_owned(chunk) }
		line += chunk.text
		if id := chunk.highlight_id {
			styles := host.syntax_style(id)
			if styles.len > 0 {
				highlights << HighlightRun{ range: ByteRange{ start: offset, end: offset + chunk.text.len }, style: styles[0].clone() }
			}
			drop_owned(styles)
		}
		offset += chunk.text.len
	}
	return MarksMatchInfo{ kind: .content, line: line, highlights: highlights }
}

pub fn marks_delegate_name() string { return 'marks view' }

pub fn (delegate &MarksViewDelegate) match_count() int { return delegate.matches.len }

pub fn (delegate &MarksViewDelegate) selected_index() int { return delegate.selection }

pub fn (mut delegate MarksViewDelegate) set_selected_index(index int, host &Host) {
	delegate.selection = index
	host.notify()
}

pub fn (delegate &MarksViewDelegate) placeholder_text() arc.Arc[vimstate.SharedText] {
	return text_owner('')
}

pub fn (mut delegate MarksViewDelegate) update_matches(query string, picker &arc.Arc[vimstate.Resource], host &Host) []Resource {
	if workspace := delegate.workspace.upgrade() {
		return [host.schedule_matches(UpdateMarksJob{ workspace: [workspace], picker: picker.downgrade() })]
	}
	return []Resource{}
}

fn add_seen(mut seen []string, name &string) bool {
	for prior in seen { if prior == *name { return false } }
	seen << name.clone()
	return true
}

pub fn (state &MarksState) collect_matches(input &MarksReadInput, host &Host) []MarksMatch {
	mut output := []MarksMatch{}
	state.append_matches(input, host, mut output)
	return output
}

fn (state &MarksState) append_matches(input &MarksReadInput, host &Host, mut result []MarksMatch) {
	mut seen := []string{}
	editor := host.editor_snapshot(input.editor.get())
	defer { drop_owned(editor) }
	multi_id := host.entity_id(editor.multibuffer.get())
	group := anchor_group_index(&state.multibuffer_marks, multi_id)
	if group >= 0 {
		entries := state.multibuffer_marks[group].entries.clone()
		defer { drop_owned(entries) }
		for i in 0 .. entries.len {
			entry := &entries[i]
			if !add_seen(mut seen, &entry.name) || entry.anchors.len == 0 { continue }
			snapshot := host.multibuffer_snapshot(editor.multibuffer.get())
			position := host.anchor_to_point(snapshot.owner.get(), entry.anchors[0])
			chunks := host.multibuffer_line_chunks(snapshot.owner.get(), LineRequest{ row: position.row })
			result << MarksMatch{ name: entry.name.clone(), position: position, info: marks_info_from_chunks(&chunks, host) }
			drop_owned(chunks)
			drop_owned(snapshot)
		}
	}
	buffers := host.multibuffer_singleton(editor.multibuffer.get())
	if buffers.len > 0 {
		buffer_group := text_group_index(&state.buffer_marks, host.buffer_id(buffers[0].get()))
		if buffer_group >= 0 {
			entries := state.buffer_marks[buffer_group].entries.clone()
			defer { drop_owned(entries) }
			for i in 0 .. entries.len {
				entry := &entries[i]
				if !add_seen(mut seen, &entry.name) || entry.anchors.len == 0 { continue }
				position := host.text_anchor_to_point(buffers[0].get(), entry.anchors[0])
				chunks := host.buffer_line_chunks(buffers[0].get(), LineRequest{ row: position.row })
				result << MarksMatch{ name: entry.name.clone(), position: position, info: marks_info_from_chunks(&chunks, host) }
				drop_owned(chunks)
			}
		}
	}
	drop_owned(buffers)
	workspace := host.workspace_snapshot(input.workspace.get())
	defer { drop_owned(workspace) }
	for i in 0 .. state.global_marks.len {
		entry := &state.global_marks[i]
		if !add_seen(mut seen, &entry.name) { continue }
		if entry.location.kind == .buffer {
			global_group := anchor_group_index(&state.multibuffer_marks, entry.location.entity_id)
			if global_group < 0 { continue }
			index := anchors_index(&state.multibuffer_marks[global_group].entries, &entry.name)
			if index < 0 || state.multibuffer_marks[global_group].entries[index].anchors.len == 0 {
				continue
			}
			anchor := state.multibuffer_marks[global_group].entries[index].anchors[0]
			for j in 0 .. workspace.editors.len {
				other := host.editor_snapshot(workspace.editors[j].get())
				if host.entity_id(other.multibuffer.get()) != entry.location.entity_id {
					drop_owned(other)
					continue
				}
				title := host.multibuffer_title(other.multibuffer.get())
				snapshot := host.multibuffer_snapshot(other.multibuffer.get())
				position := host.anchor_to_point(snapshot.owner.get(), anchor)
				result << MarksMatch{ name: entry.name.clone(), position: position, info: MarksMatchInfo{ kind: .title, title: title } }
				drop_owned(snapshot)
				drop_owned(other)
				break
			}
		} else {
			path := path_index(&state.serialized_marks, entry.location.paths[0].get())
			if path < 0 { continue }
			index := points_index(&state.serialized_marks[path].marks, &entry.name)
			if index < 0 || state.serialized_marks[path].marks.entries[index].points.len == 0 {
				continue
			}
			position := state.serialized_marks[path].marks.entries[index].points[0]
			result << MarksMatch{ name: entry.name.clone(), position: position, info: MarksMatchInfo{ kind: .path, paths: [entry.location.paths[0].clone()] } }
		}
	}
}

fn mark_sort_group(name &string) int {
	if name.len == 0 { return 0 }
	first := (*name)[0]
	if first >= `A` && first <= `Z` { return 2 }
	return 1
}

fn compare_marks(a &MarksMatch, b &MarksMatch) int {
	ag := mark_sort_group(&a.name)
	bg := mark_sort_group(&b.name)
	if ag < bg { return -1 }
	if ag > bg { return 1 }
	if a.name < b.name { return -1 }
	if a.name > b.name { return 1 }
	return 0
}

fn decimal_log10(value u32) int {
	assert value > 0
	mut count := 0
	mut remaining := value
	for remaining >= 10 {
		remaining /= 10
		count++
	}
	return count
}

pub fn prepare_marks_matches(matches []MarksMatch) MarksMatchesUpdate {
	mut update := MarksMatchesUpdate{ matches: matches }
	update.matches.sort_with_compare(compare_marks)
	mut digits := 0
	for i in 0 .. update.matches.len {
		position := update.matches[i].position
		count := decimal_log10(position.row + 1) + decimal_log10(position.column + 1)
		if count > digits { digits = count }
	}
	update.point_column_width = digits + 4
	return update
}

pub fn (job UpdateMarksJob) run(app &AppState, host &Host) {
	defer { drop_owned(job) }
	mut matches := []MarksMatch{}
	if job.workspace.len > 0 {
		workspace := host.workspace_snapshot(job.workspace[0].get())
		if workspace.active_editor.len > 0 {
			for i in 0 .. app.globals.marks.len {
				entry := &app.globals.marks[i]
				if entry.workspace_id != workspace.id { continue }
				input := MarksReadInput{ workspace: job.workspace[0].clone(), editor: workspace.active_editor[0].clone() }
				matches = host.read_marks_matches(entry.owner.get(), &input, host)
				drop_owned(input)
				break
			}
		}
		drop_owned(workspace)
	}
	if picker := job.picker.upgrade() {
		host.apply_marks_matches(picker.get(), prepare_marks_matches(matches), host)
		drop_owned(picker)
	} else {
		drop_owned(matches)
	}
}

pub fn (update MarksMatchesUpdate) apply(mut delegate MarksViewDelegate, host &Host) {
	delegate.point_column_width = update.point_column_width
	delegate.matches = update.matches
	host.notify()
}

pub fn (mut delegate MarksViewDelegate) confirm(secondary bool, window &Window, host &Host) {
	if workspace := delegate.workspace.upgrade() {
		defer { drop_owned(workspace) }
		editors := host.focused_editor(workspace.get(), window)
		defer { drop_owned(editors) }
		if editors.len == 0 { return }
		vims := host.vim_addon(editors[0].get())
		defer { drop_owned(vims) }
		if vims.len == 0 || delegate.selection < 0 || delegate.selection >= delegate.matches.len {
			return
		}
		text := text_owner(delegate.matches[delegate.selection].name.clone())
		host.vim_jump(vims[0].get(), text, false, false, window)
		host.emit_dismiss()
	}
}

pub fn (mut delegate MarksViewDelegate) dismissed() {}

pub fn (delegate &MarksViewDelegate) render_match(index int, selected bool, host &Host) []Row {
	mut result := []Row{}
	delegate.append_render_match(index, selected, host, mut result)
	return result
}

fn (delegate &MarksViewDelegate) append_render_match(index int, selected bool, host &Host, mut rows []Row) {
	if index < 0 || index >= delegate.matches.len { return }
	entry := &delegate.matches[index]
	mut left := '`' + entry.name
	left_runs := [highlighted(0, left.len, .text_accent)]
	left += '  '
	point := '${entry.position.row + 1},${entry.position.column + 1}'
	left += point
	if delegate.point_column_width >= point.len {
		left += ' '.repeat(delegate.point_column_width - point.len)
	}
	mut right := ''
	mut right_runs := []HighlightRun{}
	match entry.info.kind {
		.path {
			right = host.path_lossy(entry.info.paths[0].get())
			right_runs << highlighted(0, right.len, .text)
		}
		.title {
			right = entry.info.title.clone()
			right_runs << highlighted(0, right.len, .text)
		}
		.content {
			right = entry.info.line.clone()
			right_runs = entry.info.highlights.clone()
		}
	}
	theme := host.theme()
	defer { drop_owned(theme) }
	rows << Row{
		selected: selected
		height:   theme.font_size * theme.line_height
		segments: [
			StyledSegment{ text: left, style: text_style(&theme), highlights: left_runs },
			StyledSegment{ text: right, style: text_style(&theme), highlights: right_runs },
		]
	}
}

pub fn register_marks_view(workspace &arc.Arc[vimstate.Resource], host &Host) {
	host.register_modal_action(workspace.get(), .marks)
}

pub fn toggle_marks_view(workspace &arc.Arc[vimstate.Resource], window &Window, host &Host) {
	host.toggle_marks(workspace.get(), MarksModalJob{ workspace: workspace.downgrade() }, window)
}

pub fn new_marks_view(workspace arc.Weak[vimstate.Resource]) MarksView {
	return MarksView{ delegate: MarksViewDelegate{ workspace: workspace } }
}

pub fn (job MarksModalJob) build() MarksView { return new_marks_view(job.workspace) }
