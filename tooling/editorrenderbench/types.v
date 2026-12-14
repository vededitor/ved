// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/benchmarks/benches/editor_render.rs.
module editorrenderbench

import sync.arc

// A native entity has real shared ownership. The backend supplies the final
// release operation; cloning a handle retains the same native allocation.
pub interface Release {
	release()
}

struct NativeValue implements Owned, Drop {
	id u64
mut:
	release []Release
}

fn (mut value NativeValue) drop() {
	if value.release.len > 0 {
		value.release[0].release()
		drop_owned(value.release.pop())
	}
	unsafe { value.release.free() }
}

pub struct Native implements Owned, Drop {
mut:
	owner arc.Arc[NativeValue]
}

// The native adapter must own every payload captured by release, or ensure
// external native storage outlives the final handle. V currently loses borrow
// lifetime information through interfaces; this boundary is explicitly unsafe.
@[unsafe]
pub fn native(id u64, release Release) Native {
	$if !ownership ? {
		$compile_error('editorrenderbench requires V -ownership')
	}
	return Native{ owner: arc.new(NativeValue{ id: id, release: [release] }) }
}

pub fn (value &Native) clone() Native { return Native{ owner: value.owner.clone() } }

pub fn (mut value Native) drop() { value.owner.drop() }

pub fn (value &Native) id() u64 { return value.owner.get().id }

pub fn (value &Native) strong_count() u64 { return value.owner.strong_count() }

pub struct RelativePath implements Owned {
pub:
	text     string
	basename string
}

pub struct BenchFile implements Owned, Drop {
mut:
	relative arc.Arc[RelativePath]
}

pub fn bench_file(path string) BenchFile {
	assert !path.starts_with('/') && !path.contains('\\')
	name := if path.len == 0 { 'root'.to_owned() } else { path.all_after_last('/').clone() }
	return BenchFile{ relative: arc.new(RelativePath{ text: path, basename: name }) }
}

pub fn (file &BenchFile) clone() BenchFile { return BenchFile{ relative: file.relative.clone() } }

pub fn (mut file BenchFile) drop() { file.relative.drop() }

pub interface LocalFile {
	local_path() string
}

pub struct ProtoFile {}

pub enum DiskState {
	new
}

pub enum PathStyle {
	unix
	windows
}

pub fn (file &BenchFile) as_local() ?LocalFile { return none }

pub fn (file &BenchFile) disk_state() DiskState { return .new }

pub fn (file &'a BenchFile) path['a]() &'a arc.Arc[RelativePath] { return &file.relative }

pub fn (file &BenchFile) full_path() string {
	separator := if file.path_style() == .windows { '\\' } else { '/' }
	if file.relative.get().text.len == 0 { return 'root'.to_owned() }
	return 'root' + separator + file.relative.get().text.replace('/', separator)
}

pub fn (file &BenchFile) path_style() PathStyle {
	$if windows {
		return .windows
	} $else {
		return .unix
	}
}

pub fn (file &'a BenchFile) file_name['a]() &'a string { return &file.relative.get().basename }

pub fn (file &BenchFile) worktree_id() u64 { return 0 }

pub fn (file &BenchFile) to_proto() ProtoFile { panic('unimplemented: BenchFile::to_proto') }

pub fn (file &BenchFile) is_private() bool { return false }

pub enum InitStep {
	test_settings
	load_test_fonts
	base_theme
	editor
}

pub enum ActionKind {
	select_all
	split_lines
	input
	delete_previous_word
	move_down
	move_up
	backspace
}

pub struct Action implements Owned {
pub:
	kind            ActionKind
	text            string
	keep_selections bool
	ignore_newlines bool
	ignore_brackets bool
}

pub struct EditorStyle implements Owned {
pub:
	// Zero elements selects EditorStyle::default(); one retains its syntax Arc.
	syntax []Native
}

pub enum ReplicaId {
	local
}

pub enum Capability {
	read_write
}

pub enum ShowMinimap {
	always
}

pub enum DisplayIn {
	all_editors
}

// These methods are the missing GPUI/editor/language/settings/rand boundaries.
// Owned entity and text parameters transfer to the backend. Native calls that
// use a borrowed handle must clone it explicitly if they retain it.
pub interface Host {
mut:
	init(step InitStep)
	seed_rng(seed u64) Native
	random_len(rng &Native, start int, end int) int
	random_bool(rng &Native) bool
	random_chars(rng &Native, count int) string
	random_rust_file(rng &Native, count int) []string
	build_simple(text &string) Native
	build_random(rng &Native) Native
	build_buffer(text string, file BenchFile, replica ReplicaId, capability Capability) Native
	local_buffer(text string, language Native) Native
	singleton(buffer Native) Native
	add_empty_window() Native
	new_editor(buffer Native, window &Native, replace_root bool) Native
	set_style(editor &Native, window &Native, style EditorStyle)
	dispatch(editor &Native, window &Native, action Action)
	focus(editor &Native, window &Native)
	set_local_settings(worktree u64, directory &string, content &string) !
	rust_language() Native
	syntax_theme() Native
	set_language_theme(language &Native, syntax &Native)
	highlight_has_next(language &Native, text &string, start int, end int) bool
	run_until_idle()
	configure_minimap(show ShowMinimap, display DisplayIn)
	bench_iter(task Iteration)
	bench_renderer(task Renderer)
}

pub enum IterationKind {
	multi_cursor
	long_line
}

pub struct Iteration implements Owned {
pub:
	kind    IterationKind
	text    string
	windows []Native
	editors []Native
}

// The harness owns the callback and its captures for as many iterations as it
// chooses, exactly as BenchAppContext::bench_iter owns the Rust closure.
pub fn (task &Iteration) run(mut host Host) {
	match task.kind {
		.multi_cursor {
			assert task.windows.len == 1 && task.editors.len == 1
			host.dispatch(&task.editors[0], &task.windows[0], Action{ kind: .input, text: 'hello world' })
			for _ in 0 .. 2 {
				host.dispatch(&task.editors[0], &task.windows[0], Action{ kind: .delete_previous_word })
			}
		}
		.long_line {
			buffer := host.build_simple(&task.text)
			window := host.add_empty_window()
			editor := host.new_editor(buffer, &window, false)
			defer {
				drop_owned(editor)
				drop_owned(window)
			}
			host.set_style(&editor, &window, EditorStyle{})
			host.focus(&editor, &window)
		}
	}
}

pub enum RenderKind {
	navigation
	editorconfig
}

pub struct Renderer implements Owned {
pub:
	editor Native
	window Native
	kind   RenderKind
pub mut:
	first bool = true
}

pub fn (mut task Renderer) run(mut host Host) {
	match task.kind {
		.navigation {
			host.dispatch(&task.editor, &task.window, Action{ kind: if task.first {
				.move_down
			} else {
				.move_up
			} })
		}
		.editorconfig {
			if task.first {
				host.dispatch(&task.editor, &task.window, Action{ kind: .input, text: 'x' })
			} else {
				host.dispatch(&task.editor, &task.window, Action{ kind: .backspace })
			}
			host.dispatch(&task.editor, &task.window, Action{ kind: .move_down })
			host.dispatch(&task.editor, &task.window, Action{ kind: .move_up })
		}
	}
	task.first = !task.first
}
