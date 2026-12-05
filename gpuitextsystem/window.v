module gpuitextsystem

import sync.arc

pub struct WindowTextSystem {
	text_system  arc.Arc[TextSystem]
	layout_cache LayoutBackend
mut:
	font_runs_buffer []FontRun
}

pub fn new_window_text_system(system arc.Arc[TextSystem], layout_cache LayoutBackend) WindowTextSystem {
	return WindowTextSystem{ text_system: system, layout_cache: layout_cache }
}

pub fn (window &WindowTextSystem) font_generation() u64 {
	return window.text_system.get().generation.load()
}

pub fn (window &WindowTextSystem) layout_index() int { return window.layout_cache.layout_index() }

pub fn (window &WindowTextSystem) reuse_layouts(start int, end int) {
	window.layout_cache.reuse_layouts(start, end)
}

pub fn (window &WindowTextSystem) truncate_layouts(index int) {
	window.layout_cache.truncate_layouts(index)
}

pub fn (window &WindowTextSystem) finish_frame() { window.layout_cache.finish_frame() }

fn same_decoration(a &TextRun, b &TextRun, include_background bool) bool {
	return a.color == b.color && a.underline == b.underline && a.strikethrough == b.strikethrough && (!include_background || a.background_color == b.background_color)
}

fn add_decoration(mut decorations []DecorationRun, run &TextRun, len int) bool {
	if decorations.len > 0 {
		last := decorations[decorations.len - 1]
		if last.color == run.color && last.underline == run.underline && last.strikethrough == run.strikethrough && last.background_color == run.background_color {
			decorations[decorations.len - 1].len += len
			return false
		}
	}
	decorations << DecorationRun{ len: len, color: run.color, background_color: run.background_color, underline: run.underline, strikethrough: run.strikethrough }
	return true
}

pub fn (mut window WindowTextSystem) shape_line(text string, size f32, runs &[]TextRun, force_width ?f32) ShapedLine {
	assert !text.contains('\n'), 'text argument should not contain newlines'
	mut decorations := []DecorationRun{}
	for run in runs { add_decoration(mut decorations, run, run.len) }
	layout := window.layout_line(&text, size, runs, force_width)
	return ShapedLine{layout, text, decorations}
}

pub fn (mut window WindowTextSystem) font_runs(runs &[]TextRun) []FontRun {
	window.font_runs_buffer.clear()
	mut result := []FontRun{}
	mut previous := -1
	for i, run in runs {
		mut changed := true
		if previous >= 0 {
			previous_run := runs[previous].clone()
			changed = !same_decoration(&previous_run, run, false)
		}
		if changed { previous = i }
		id := window.text_system.get().resolve_font(&run.font)
		if result.len > 0 && result[result.len - 1].font_id == id && !changed {
			result[result.len - 1].len += run.len
		} else {
			result << FontRun{ len: run.len, font_id: id }
		}
	}
	return result
}

pub fn (mut window WindowTextSystem) layout_line(text &string, size f32, runs &[]TextRun, force_width ?f32) LineLayout {
	font_runs := window.font_runs(runs)
	layout := window.layout_cache.layout_line(text, size, &font_runs, force_width)
	window.font_runs_buffer = font_runs
	return layout
}

pub fn (mut window WindowTextSystem) shape_text(text string, size f32, runs &[]TextRun, wrap_width ?f32, line_clamp ?int) ![]WrappedLine {
	mut lengths := []int{}
	mut active := []int{}
	for i, run in runs {
		if run.len > 0 {
			active << i
			lengths << run.len
		}
	}
	mut run_index := 0
	mut lines := []WrappedLine{}
	mut wrapped_lines := 0
	mut font_runs := []FontRun{}
	for line_text in text.split('\n') {
		font_runs.clear()
		mut decorations := []DecorationRun{}
		mut offset := 0
		for offset < line_text.len {
			if run_index >= active.len {
				eprintln('`TextRun`s do not cover the entire to be shaped text')
				break
			}
			run := runs[active[run_index]].clone()
			len := if line_text.len - offset < lengths[run_index] {
				line_text.len - offset
			} else {
				lengths[run_index]
			}
			changed := add_decoration(mut decorations, &run, len)
			id := window.text_system.get().resolve_font(&run.font)
			if font_runs.len > 0 && font_runs[font_runs.len - 1].font_id == id && !changed {
				font_runs[font_runs.len - 1].len += len
			} else {
				font_runs << FontRun{ len: len, font_id: id }
			}
			// Preserve the remainder of the run for the next line
			lengths[run_index] -= len
			if lengths[run_index] == 0 { run_index++ }
			offset += len
		}
		remaining := if clamp := line_clamp {
			?int(if clamp > wrapped_lines { clamp - wrapped_lines } else { 0 })
		} else {
			none
		}
		layout := window.layout_cache.layout_wrapped_line(&line_text, size, &font_runs, wrap_width, remaining)
		wrapped_lines += layout.wrap_boundaries.len
		lines << WrappedLine{layout, line_text.clone(), decorations}
		// Skip `\n` character.
		if run_index < active.len {
			lengths[run_index]--
			if lengths[run_index] == 0 { run_index++ }
		}
	}
	window.font_runs_buffer = font_runs
	return lines
}

pub fn (window &WindowTextSystem) layout_width(id FontId, size f32, ch rune) f32 {
	text := ch.str()
	runs := [FontRun{ len: text.len, font_id: id }]
	return window.layout_cache.layout_line(&text, size, &runs, none).width
}

pub fn (window &WindowTextSystem) em_layout_width(id FontId, size f32) f32 {
	return window.layout_width(id, size, `m`)
}
