// SPDX-License-Identifier: GPL-3.0-or-later
module editorrenderbench

import os

pub fn init_context(mut host Host) {
	host.init(.test_settings)
	host.init(.load_test_fonts)
	host.init(.base_theme)
	host.init(.editor)
}

pub fn editor_multi_cursor_input(line_count int, mut host Host) {
	assert line_count >= 0
	init_context(mut host)
	text := 'line:\n'.repeat(line_count)
	buffer := host.build_simple(&text)
	window := host.add_empty_window()
	editor := host.new_editor(buffer, &window, false)
	host.set_style(&editor, &window, EditorStyle{})
	host.dispatch(&editor, &window, Action{ kind: .select_all })
	host.dispatch(&editor, &window, Action{ kind: .split_lines, keep_selections: true })
	host.focus(&editor, &window)
	host.bench_iter(Iteration{ kind: .multi_cursor, windows: [window], editors: [editor] })
}

pub fn open_editor_with_one_long_line(mut host Host) {
	init_context(mut host)
	host.bench_iter(Iteration{ kind: .long_line, text: 'char'.repeat(1000) })
}

pub fn editor_render(mut host Host) {
	init_context(mut host)
	rng := host.seed_rng(1)
	text_len := host.random_len(&rng, 10000, 90000)
	buffer := if host.random_bool(&rng) {
		text := host.random_chars(&rng, text_len)
		defer { drop_owned(text) }
		host.build_simple(&text)
	} else {
		host.build_random(&rng)
	}
	window := host.add_empty_window()
	editor := host.new_editor(buffer, &window, true)
	host.set_style(&editor, &window, EditorStyle{})
	host.focus(&editor, &window)
	host.bench_renderer(Renderer{ editor: editor, window: window, kind: .navigation })
}

pub fn editor_render_with_editorconfig(mut host Host) {
	init_context(mut host)
	configs := [jetbrains_editorconfig(), '[*.{ts,tsx}]\nindent_size = 2\n'.to_owned(),
		'[*]\ntrim_trailing_whitespace = false\n\n[*.ts]\nmax_line_length = 100\n'.to_owned(),
		'[*.{ts,tsx}]\nindent_style = space\n'.to_owned()]
	directories := ['', 'src', 'src/app', 'src/app/components']
	defer {
		drop_owned(configs)
		drop_owned(directories)
	}
	for i in 0 .. directories.len {
		host.set_local_settings(0, &directories[i], &configs[i]) or { panic(err) }
	}
	text := indented_code_text(3000)
	file := bench_file('src/app/components/editor_pane.ts'.to_owned())
	buffer := host.singleton(host.build_buffer(text, file, .local, .read_write))
	window := host.add_empty_window()
	editor := host.new_editor(buffer, &window, true)
	host.set_style(&editor, &window, EditorStyle{})
	host.focus(&editor, &window)
	host.bench_renderer(Renderer{ editor: editor, window: window, kind: .editorconfig })
}

pub fn editor_render_highlighted(mut host Host) {
	init_context(mut host)
	render_highlighted_editor(mut host)
}

pub fn editor_render_highlighted_minimap(mut host Host) {
	init_context(mut host)
	host.configure_minimap(.always, .all_editors)
	render_highlighted_editor(mut host)
}

pub fn render_highlighted_editor(mut host Host) {
	rng := host.seed_rng(1)
	text := join_owned_lines(host.random_rust_file(&rng, 10000))
	language := host.rust_language()
	syntax := host.syntax_theme()
	host.set_language_theme(&language, &syntax)
	probe := 'fn main() {}'
	assert host.highlight_has_next(&language, &probe, 0, probe.len), 'the benchmark language must resolve syntax highlights against the theme'
	buffer := host.singleton(host.local_buffer(text, language))
	host.run_until_idle()
	window := host.add_empty_window()
	editor := host.new_editor(buffer, &window, true)
	host.set_style(&editor, &window, EditorStyle{ syntax: [syntax.clone()] })
	host.focus(&editor, &window)
	host.bench_renderer(Renderer{ editor: editor, window: window, kind: .navigation })
}

pub fn multi_cursor_line_counts() []int {
	return multi_cursor_counts(os.getenv_opt('ZED_BENCH_HUGE') != none)
}

pub fn multi_cursor_counts(huge_env_present bool) []int {
	mut counts := [1000, 10000]
	if huge_env_present { counts << 100000 }
	return counts
}

pub enum BenchmarkKind {
	multi_cursor
	long_line
	render
	editorconfig
	highlighted
	highlighted_minimap
}

pub struct Benchmark implements Owned {
pub:
	kind        BenchmarkKind
	name        string
	group       string
	input_name  string
	inputs      []int
	sample_size int
}

// V equivalent of the two GPUI registration macros. A native benchmark harness
// selects a descriptor, then invokes run_benchmark for each registered input.
pub fn benchmarks() []Benchmark {
	return [Benchmark{
		kind:        .multi_cursor
		name:        'editor_multi_cursor_input'
		group:       'Multi-cursor input'
		input_name:  'cursors'
		inputs:      multi_cursor_line_counts()
		sample_size: 10
	}, Benchmark{ kind: .long_line, name: 'open_editor_with_one_long_line' },
		Benchmark{ kind: .render, name: 'editor_render' },
		Benchmark{ kind: .editorconfig, name: 'editor_render_with_editorconfig' },
		Benchmark{ kind: .highlighted, name: 'editor_render_highlighted' },
		Benchmark{ kind: .highlighted_minimap, name: 'editor_render_highlighted_minimap' }]
}

pub fn run_benchmark(kind BenchmarkKind, input int, mut host Host) {
	match kind {
		.multi_cursor { editor_multi_cursor_input(input, mut host) }
		.long_line { open_editor_with_one_long_line(mut host) }
		.render { editor_render(mut host) }
		.editorconfig { editor_render_with_editorconfig(mut host) }
		.highlighted { editor_render_highlighted(mut host) }
		.highlighted_minimap { editor_render_highlighted_minimap(mut host) }
	}
}
