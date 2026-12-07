// vtest vflags: -ownership
module editorrenderbench

import sync.arc
import crypto.sha256

struct CountRelease implements Owned, Drop {
mut:
	count arc.Atomic[int]
}

fn (value &CountRelease) release() { value.count.add(1) }

fn (mut value CountRelease) drop() { value.count.drop() }

struct RecordHost implements Owned {
mut:
	drops        arc.Atomic[int] = arc.new_atomic(0)
	created      int
	steps        []InitStep
	trace        []string
	actions      []Action
	texts        []string
	configs      []string
	directories  []string
	simple       bool = true
	iter_count   int  = 3
	render_count int  = 4
	files        []BenchFile
	retained     []Native
}

fn (mut host RecordHost) make(kind string) Native {
	host.trace << kind
	host.created++
	return unsafe { native(u64(host.created), CountRelease{ count: host.drops.clone() }) }
}

fn (mut host RecordHost) init(step InitStep) { host.steps << step }

fn (mut host RecordHost) seed_rng(seed u64) Native {
	assert seed == 1
	return host.make('rng')
}

fn (mut host RecordHost) random_len(rng &Native, start int, end int) int {
	assert rng.id() > 0 && start == 10000 && end == 90000
	host.trace << 'length'
	return 10003
}

fn (mut host RecordHost) random_bool(rng &Native) bool {
	assert rng.id() > 0
	host.trace << 'boolean'
	return host.simple
}

fn (mut host RecordHost) random_chars(rng &Native, count int) string {
	assert rng.id() > 0 && count == 10003
	host.trace << 'chars'
	return 'λ'.repeat(count)
}

fn (mut host RecordHost) random_rust_file(rng &Native, count int) []string {
	assert rng.id() > 0 && count == 10000
	host.trace << 'rust_text'
	return ['fn main() {'.to_owned(), '    let answer = 42;'.to_owned(), '}'.to_owned()]
}

fn (mut host RecordHost) build_simple(text &string) Native {
	host.texts << text.clone()
	return host.make('simple')
}

fn (mut host RecordHost) build_random(rng &Native) Native {
	assert rng.id() > 0
	return host.make('random')
}

fn (mut host RecordHost) build_buffer(text string, file BenchFile, replica ReplicaId, capability Capability) Native {
	assert replica == .local && capability == .read_write
	host.texts << text
	host.files << file
	return host.make('buffer')
}

fn (mut host RecordHost) local_buffer(text string, language Native) Native {
	host.texts << text
	host.retained << language
	return host.make('local_buffer')
}

fn (mut host RecordHost) singleton(buffer Native) Native {
	host.retained << buffer
	return host.make('singleton')
}

fn (mut host RecordHost) add_empty_window() Native { return host.make('window') }

fn (mut host RecordHost) new_editor(buffer Native, window &Native, replace_root bool) Native {
	assert window.id() > 0
	host.retained << buffer
	return host.make(if replace_root { 'replace_root' } else { 'new_editor' })
}

fn (mut host RecordHost) set_style(editor &Native, window &Native, style EditorStyle) {
	assert editor.id() > 0 && window.id() > 0
	host.trace << if style.syntax.len == 0 { 'default_style' } else { 'syntax_style' }
	for index in 0 .. style.syntax.len { host.retained << style.syntax[index].clone() }
	drop_owned(style)
}

fn (mut host RecordHost) dispatch(editor &Native, window &Native, action Action) {
	assert editor.id() > 0 && window.id() > 0
	host.actions << action
}

fn (mut host RecordHost) focus(editor &Native, window &Native) {
	assert editor.id() > 0 && window.id() > 0
	host.trace << 'focus'
}

fn (mut host RecordHost) set_local_settings(worktree u64, directory &string, content &string) ! {
	assert worktree == 0
	host.directories << directory.clone()
	host.configs << content.clone()
}

fn (mut host RecordHost) rust_language() Native { return host.make('rust_language') }

fn (mut host RecordHost) syntax_theme() Native { return host.make('syntax_theme') }

fn (mut host RecordHost) set_language_theme(language &Native, syntax &Native) {
	assert language.id() > 0 && syntax.id() > 0
	host.retained << syntax.clone()
	host.trace << 'set_language_theme'
}

fn (mut host RecordHost) highlight_has_next(language &Native, text &string, start int, end int) bool {
	assert language.id() > 0 && *text == 'fn main() {}' && start == 0 && end == text.len
	host.trace << 'highlight_probe'
	return true
}

fn (mut host RecordHost) run_until_idle() { host.trace << 'idle' }

fn (mut host RecordHost) configure_minimap(show ShowMinimap, display DisplayIn) {
	assert show == .always && display == .all_editors
	host.trace << 'minimap'
}

fn (mut host RecordHost) bench_iter(task Iteration) {
	for _ in 0 .. host.iter_count { task.run(mut host) }
	drop_owned(task)
}

fn (mut host RecordHost) bench_renderer(task Renderer) {
	mut owned := task
	defer { drop_owned(owned) }
	for _ in 0 .. host.render_count { owned.run(mut host) }
}

fn assert_init(host &RecordHost) {
	assert host.steps == [.test_settings, .load_test_fonts, .base_theme, .editor]
}

fn release_retained(mut host RecordHost) {
	host.retained.clear()
	assert host.drops.load() == host.created
}

fn test_bench_file_owned_shared_path_and_native_lifetime() {
	file := bench_file('src/editor/file.ts'.to_owned())
	other := file.clone()
	assert file.path().strong_count() == 2
	assert arc.ptr_eq(file.path(), other.path())
	assert *file.file_name() == 'file.ts'
	assert file.disk_state() == .new && file.as_local() == none
	assert file.worktree_id() == 0 && !file.is_private()
	$if windows {
		assert file.full_path() == 'root\\src\\editor\\file.ts'
	} $else {
		assert file.full_path() == 'root/src/editor/file.ts'
	}
	root := bench_file(''.to_owned())
	assert *root.file_name() == 'root' && root.full_path() == 'root'
	counter := arc.new_atomic(0)
	mut first := unsafe { native(17, CountRelease{ count: counter.clone() }) }
	mut second := first.clone()
	assert first.strong_count() == 2 && second.id() == 17
	first.drop()
	assert counter.load() == 0 && second.strong_count() == 1
	second.drop()
	assert counter.load() == 1
}

fn test_multi_cursor_order_flags_and_repeated_edits() {
	mut host := RecordHost{}
	editor_multi_cursor_input(3, mut host)
	assert_init(&host)
	assert host.texts == ['line:\nline:\nline:\n']
	assert host.trace == ['simple', 'window', 'new_editor', 'default_style', 'focus']
	assert host.actions.len == 11
	assert host.actions[0].kind == .select_all
	assert host.actions[1].kind == .split_lines && host.actions[1].keep_selections
	for iteration in 0 .. 3 {
		index := 2 + iteration * 3
		assert host.actions[index].kind == .input && host.actions[index].text == 'hello world'
		for offset in 1 .. 3 {
			assert host.actions[index + offset].kind == .delete_previous_word
			assert !host.actions[index + offset].ignore_newlines
			assert !host.actions[index + offset].ignore_brackets
		}
	}
	release_retained(mut host)
}

fn test_long_line_builds_a_fresh_editor_for_each_iteration() {
	mut host := RecordHost{}
	open_editor_with_one_long_line(mut host)
	assert_init(&host)
	assert host.created == 9 && host.texts.len == 3
	for i in 0 .. host.texts.len {
		assert host.texts[i] == 'char'.repeat(1000)
	}
	assert host.trace == ['simple', 'window', 'new_editor', 'default_style', 'focus', 'simple',
		'window', 'new_editor', 'default_style', 'focus', 'simple', 'window', 'new_editor',
		'default_style', 'focus']
	release_retained(mut host)
}

fn test_random_render_uses_one_rng_and_both_branches() {
	for simple in [true, false] {
		mut host := RecordHost{ simple: simple }
		editor_render(mut host)
		assert_init(&host)
		assert host.trace[..3] == ['rng', 'length', 'boolean']
		if simple {
			assert host.trace[3..5] == ['chars', 'simple']
			assert host.texts[0] == 'λ'.repeat(10003)
		} else {
			assert host.trace[3] == 'random' && host.texts.len == 0
		}
		assert host.actions.len == 4
		for i in 0 .. 4 {
			assert host.actions[i].kind == if i % 2 == 0 {
				ActionKind.move_down
			} else {
				ActionKind.move_up
			}
		}
		release_retained(mut host)
	}
}

fn test_editorconfig_hierarchy_and_toggle_callback() {
	mut host := RecordHost{}
	editor_render_with_editorconfig(mut host)
	assert_init(&host)
	assert host.directories == ['', 'src', 'src/app', 'src/app/components']
	assert host.configs[1] == '[*.{ts,tsx}]\nindent_size = 2\n'
	assert host.configs[2] == '[*]\ntrim_trailing_whitespace = false\n\n[*.ts]\nmax_line_length = 100\n'
	assert host.configs[3] == '[*.{ts,tsx}]\nindent_style = space\n'
	assert host.texts[0].count('\n') == 3300
	assert host.files[0].path().get().text == 'src/app/components/editor_pane.ts'
	assert host.trace == ['buffer', 'singleton', 'window', 'replace_root', 'default_style', 'focus']
	assert host.actions.len == 12
	for iteration in 0 .. 4 {
		index := iteration * 3
		assert host.actions[index].kind == if iteration % 2 == 0 {
			ActionKind.input
		} else {
			ActionKind.backspace
		}
		if iteration % 2 == 0 {
			assert host.actions[index].text == 'x'
		}
		assert host.actions[index + 1].kind == .move_down && host.actions[index + 2].kind == .move_up
	}
	release_retained(mut host)
}

fn test_highlighting_setup_minimap_and_renderer_order() {
	for minimap in [false, true] {
		mut host := RecordHost{}
		if minimap {
			editor_render_highlighted_minimap(mut host)
		} else {
			editor_render_highlighted(mut host)
		}
		assert_init(&host)
		expected := ['rng', 'rust_text', 'rust_language', 'syntax_theme', 'set_language_theme',
			'highlight_probe', 'local_buffer', 'singleton', 'idle', 'window', 'replace_root',
			'syntax_style', 'focus']
		if minimap {
			assert host.trace[0] == 'minimap' && host.trace[1..] == expected
		} else {
			assert host.trace == expected
		}
		assert host.texts == ['fn main() {\n    let answer = 42;\n}']
		assert host.actions.len == 4
		for i in 0 .. 4 {
			assert host.actions[i].kind == if i % 2 == 0 {
				ActionKind.move_down
			} else {
				ActionKind.move_up
			}
		}
		release_retained(mut host)
	}
}

fn test_registration_counts_and_exact_generated_content() {
	assert multi_cursor_counts(false) == [1000, 10000]
	assert multi_cursor_counts(true) == [1000, 10000, 100000]
	rows := benchmarks()
	assert rows.len == 6 && rows[0].sample_size == 10
	assert rows[0].group == 'Multi-cursor input' && rows[0].input_name == 'cursors'
	assert rows[5].kind == .highlighted_minimap
	assert indented_code_text(9) == ''
	assert indented_code_text(10) == indented_code_text(19)
	// These digests come from an independent evaluation of the pinned Rust
	// literals and loop bounds, not from the translated V implementation.
	assert sha256.hexhash(indented_code_text(3000)) == '78541f515b3e6eb0c438f43412efcc421280d101b2fec86aca47b2b55a09f209'
	assert sha256.hexhash(jetbrains_editorconfig()) == 'e8e2aa7d9d92ef6d3f1404c5b33480cfb42eeb6f5235aeeb95aaea81ab6c0c5b'
}
