module storedprompts

import sync.arc
import json2

#include "@VMODROOT/modules/agent/storedprompts/lease_probe.h"

fn C.prompts_reset()
fn C.prompts_release(u64)
fn C.prompts_releases(int) int
fn C.prompts_lock()
fn C.prompts_lock_count() int
fn C.prompts_detach(u64)
fn C.prompts_detach_count() int
fn C.prompts_register(&char, int, &char, int)
fn C.prompts_registered() int
fn C.prompts_name(int) &char
fn C.prompts_text(int) &char

fn release_probe(id u64) { C.prompts_release(id) }

fn detach_probe(id u64) { C.prompts_detach(id) }

struct MockWatch {
mut:
	dirs           []bool
	dir_index      int
	link           ?string
	entries        []DirectoryEntry
	loads          map[string]string
	batches        map[u64][]ChangeBatch
	positions      map[u64]int
	watch_paths    []string
	selected       []u64
	logs           []string
	parent_missing bool
}

fn (mut host MockWatch) parent(_ &string) ?string {
	if host.parent_missing { return none }
	return '/parent'.to_owned()
}

fn (mut host MockWatch) file_stem(path &string) ?string {
	name := path.all_after_last('/')
	return name.all_before_last('.').clone()
}

fn (mut host MockWatch) path_starts_with(path &string, directory &string) bool {
	return *path == *directory || path.starts_with(*directory + '/')
}

fn (mut host MockWatch) has_hbs_extension(path &string) bool { return path.ends_with('.hbs') }

fn (host &MockWatch) link_value() ?string {
	if value := host.link { return value.clone() }
	return none
}

fn (mut host MockWatch) read_link(_ u64, _ &string) !string {
	if value := host.link_value() { return value }
	return error('not a link')
}

fn (mut host MockWatch) read_dir(_ u64, _ &string) !DirectoryEntries {
	return DirectoryEntries{ entries: host.entries.clone() }
}

fn (mut host MockWatch) load(_ u64, path &string) !string {
	if *path !in host.loads { return error('load failed') }
	return host.loads[*path].clone()
}

fn (mut host MockWatch) watch(_ u64, path &string, interval_seconds u64) NativeHandle {
	assert interval_seconds == 1
	host.watch_paths << path.clone()
	return NativeHandle{ id: u64(30 + host.watch_paths.len), release: release_probe }
}

fn (mut host MockWatch) next_change(id u64) ?ChangeBatch {
	index := host.positions[id]
	if id !in host.batches || index >= host.batches[id].len { return none }
	host.positions[id] = index + 1
	return host.batches[id][index].clone()
}

fn (mut host MockWatch) select_changes(first u64, second u64) NativeHandle {
	host.selected = [first, second]
	return NativeHandle{ id: 40, release: release_probe }
}

fn (mut host MockWatch) list_assets(_ &string) ![]string { return ['prompts/base.hbs'] }

fn (mut host MockWatch) load_asset(_ &string) !Asset {
	return Asset{ found: true, bytes: 'built in'.bytes() }
}

fn (mut host MockWatch) log(_ LogLevel, message string) { host.logs << message }

fn change_batch(paths []string) ChangeBatch {
	mut events := []PathEvent{}
	for path in paths { events << PathEvent{ path: path.clone() } }
	return ChangeBatch{ events: events }
}

fn test_watch_scan_reload_removal_and_all_native_owner_releases() {
	C.prompts_reset()
	fs := arc.new(FsHandle{ native: NativeHandle{ id: 6, release: release_probe } })
	engine := arc.new(mock_engine(5))
	mut host := MockWatch{
		dirs:    [true, false, false, false]
		entries: [DirectoryEntry{ path: '/parent/prompts/a.hbs' },
			DirectoryEntry{ error_message: 'read error' },
			DirectoryEntry{ path: '/parent/prompts/after.hbs' }]
		loads:   {
			'/parent/prompts/a.hbs':     'override\r\n'
			'/parent/prompts/after.hbs': 'must not load'
		}
		batches: {
			u64(40): [
				change_batch(['/parent/prompts/a.hbs', '/parent/prompts_else/ignored.hbs',
					'/parent/prompts/missing.hbs']),
				change_batch(['/parent/prompts']),
			]
		}
	}
	job := TemplateWatch{ fs: fs.clone(), engine: engine.clone(), directory: '/parent/prompts' }
	run_template_watch(job, mut host)
	assert host.watch_paths == ['/parent', '/parent/prompts'] && host.selected == [
		u64(32),
		31,
	]
	assert C.prompts_registered() == 3
	assert unsafe { cstring_to_vstring(C.prompts_name(0)) } == 'a'
	assert unsafe { cstring_to_vstring(C.prompts_text(0)) } == 'override\r\n'
	assert unsafe { cstring_to_vstring(C.prompts_name(2)) } == 'base'
	assert host.logs.contains('load failed')
	assert host.logs.filter(it.contains('Using built-in prompts')).len == 0
	assert C.prompts_releases(31) == 1 && C.prompts_releases(32) == 1 && C.prompts_releases(40) == 1
	assert C.prompts_releases(10) == 3
	assert fs.strong_count() == 1 && engine.strong_count() == 1
}

fn test_watch_waits_for_creation_and_reports_broken_symlink_once() {
	C.prompts_reset()
	fs := arc.new(FsHandle{ native: NativeHandle{ id: 6, release: release_probe } })
	engine := arc.new(mock_engine(5))
	mut host := MockWatch{
		dirs:    [false, true, false, false, false]
		link:    '/missing'
		batches: {
			u64(31): [change_batch(['/other']), change_batch(['/parent/prompts'])]
			u64(40): [change_batch(['/parent/prompts'])]
		}
	}
	run_template_watch(TemplateWatch{ fs: fs.clone(), engine: engine.clone(), directory: '/parent/prompts' }, mut host)
	assert host.watch_paths == ['/parent', '/parent', '/parent/prompts']
	assert host.logs.filter(it.contains('Using built-in prompts')).len == 1
	assert host.logs.filter(it.contains('target is invalid')).len == 1
	assert host.logs.filter(it.contains('detected at /parent/prompts -> /missing.')).len == 1
	for id in [31, 32, 33, 40] {
		assert C.prompts_releases(id) == 1
	}
	assert fs.strong_count() == 1 && engine.strong_count() == 1
}

fn test_watch_without_parent_returns_and_asset_load_errors_are_logged() {
	C.prompts_reset()
	fs := arc.new(FsHandle{ native: NativeHandle{ id: 6, release: release_probe } })
	engine := arc.new(mock_engine(5))
	mut watch := MockWatch{ parent_missing: true }
	run_template_watch(TemplateWatch{ fs: fs.clone(), engine: engine.clone(), directory: '/' }, mut watch)
	assert watch.watch_paths.len == 0 && fs.strong_count() == 1 && engine.strong_count() == 1
	mut loader := MockLoader{ load_errors: true }
	new_builder(none, mut loader) or { panic(err) }
	assert loader.logs.filter(it == 'asset failed').len == 2
	assert C.prompts_registered() == 0
}

fn (mut host MockWatch) is_dir(_ u64, _ &string) bool {
	assert host.dir_index < host.dirs.len
	result := host.dirs[host.dir_index]
	host.dir_index++
	return result
}

fn lock_probe(_ u64) NativeHandle {
	C.prompts_lock()
	return NativeHandle{ id: 10, release: release_probe }
}

fn register_probe(id u64, name &string, text &string) ! {
	if id == 99 { return error('invalid template') }
	C.prompts_register(name.str, name.len, text.str, text.len)
}

fn content_probe(id u64, name &string, context &ContentPromptContext) !string {
	assert *name == 'content_prompt'
	if id == 99 { return error('render failure') }
	return json2.encode(context.clone())
}

fn content_v2_probe(id u64, name &string, context &ContentPromptContextV2) !string {
	assert *name == 'content_prompt_v2'
	if id == 99 { return error('render failure') }
	return json2.encode(context.clone())
}

fn terminal_probe(_ u64, name &string, context &TerminalAssistantPromptContext) !string {
	assert *name == 'terminal_assistant_prompt'
	return json2.encode(context.clone())
}

fn mock_engine(id u64) Engine {
	return Engine{
		native:     NativeHandle{ id: id, release: release_probe }
		lock:       lock_probe
		register:   register_probe
		content:    content_probe
		content_v2: content_v2_probe
		terminal:   terminal_probe
	}
}

struct MockSnapshot {}

fn (_ &MockSnapshot) clip(data &BufferData, offset int, bias Bias) int {
	mut clipped := offset
	if bias == .right {
		for clipped < data.text.len && (data.text[clipped] & 0xc0) == 0x80 { clipped++ }
	} else {
		for clipped > 0 && clipped < data.text.len && (data.text[clipped] & 0xc0) == 0x80 {
			clipped--
		}
	}
	return clipped
}

fn (_ &MockSnapshot) chunks(data &BufferData, range ByteRange) []string {
	return [data.text[range.start..range.end].clone()]
}

fn (_ &MockSnapshot) diagnostics(data &BufferData, range ByteRange, reversed bool) []Diagnostic {
	assert !reversed
	mut result := []Diagnostic{}
	for diagnostic in data.diagnostics {
		if diagnostic.range.start < range.end && diagnostic.range.end > range.start {
			result << diagnostic.clone()
		}
	}
	return result
}

fn snapshot(text string, diagnostics []Diagnostic) arc.Arc[SnapshotData] {
	return new_snapshot(BufferData{text, diagnostics}, MockSnapshot{})
}

fn test_project_catalog_rules_and_serialized_skip() {
	context := new_project_context([WorktreeContext{
		root_name:  'root'
		abs_path:   arc.new('/root'.to_owned())
		rules_file: rules_file(RulesFileContext{ path_in_worktree: arc.new('AGENTS.md'.to_owned()), text: 'rules', project_entry_id: 42 })
	}])
	assert context.has_rules && !context.has_skills() && context.skills().len() == 0
	huge := 'x'.repeat(60 * 1024)
	with_skills := context.with_skills([SkillSummary{ name: 'oversized', description: huge.clone(), location: '/skill' }])
	assert with_skills.has_skills() && with_skills.skills().get(0).description == huge
	wire := project_context_json(&with_skills)
	assert wire.contains('"has_skills":true') && !wire.contains('project_entry_id')
	assert wire.contains('"path_in_worktree":"AGENTS.md"') && wire.contains('"skills":[')
	assert rules_file_names.len == 9 && rules_file_names[4] == '.github/copilot-instructions.md'
}

fn test_inline_rewrite_diagnostics_and_native_mutex_release() {
	C.prompts_reset()
	builder := PromptBuilder{ engine: arc.new(mock_engine(5)) }
	language := 'Rust'
	buffer := snapshot('before\nold\nafter', [Diagnostic{ range: ByteRange{7, 10}, start_row: 1, message: 'error' }])
	encoded := builder.generate_inline_transformation_prompt('rewrite', &language, buffer, ByteRange{7, 10}) or { panic(err) }
	context := json2.decode[ContentPromptContext](encoded) or { panic(err) }
	assert context.document_content == 'before\n<rewrite_this>\nold\n</rewrite_this>\nafter'
	assert context.content_type == 'code' && context.user_prompt == 'rewrite'
	assert !context.is_insert && !context.is_truncated && context.rewrite_section or { '' } == 'old'
	assert context.diagnostic_errors.len == 1 && context.diagnostic_errors[0].line_number == 2
	assert context.diagnostic_errors[0].code_content == 'old'
	assert C.prompts_lock_count() == 1
	assert C.prompts_releases(10) == 1
	assert builder.engine.strong_count() == 1
}

fn test_insert_and_tools_use_distinct_markers_and_text_languages() {
	C.prompts_reset()
	builder := PromptBuilder{ engine: arc.new(mock_engine(5)) }
	language := 'Markdown'
	buffer := snapshot('ab', [])
	weak_snapshot := buffer.downgrade()
	first_snapshot := buffer.clone()
	second_snapshot := buffer
	first := builder.generate_inline_transformation_prompt('insert', &language, first_snapshot, ByteRange{1, 1}) or { panic(err) }
	v1 := json2.decode[ContentPromptContext](first) or { panic(err) }
	assert v1.is_insert && v1.content_type == 'text' && v1.rewrite_section == none
	assert v1.document_content == 'a<insert_here></insert_here>b'
	assert live_snapshot_count(&weak_snapshot) == 1
	second := builder.generate_inline_transformation_prompt_tools(none, second_snapshot, ByteRange{1, 1}) or { panic(err) }
	v2 := json2.decode[ContentPromptContextV2](second) or { panic(err) }
	assert v2.document_content == 'a<rewrite_this>\n\n</rewrite_this>b' && v2.rewrite_section == ''
	assert v2.language_name == none && v2.content_type == 'text'
	assert C.prompts_releases(10) == 2
	assert live_snapshot_count(&weak_snapshot) == 0
}

fn test_context_limit_clips_utf8_with_opposite_biases() {
	C.prompts_reset()
	builder := PromptBuilder{ engine: arc.new(mock_engine(5)) }
	text := 'xé' + 'a'.repeat(49999) + 'X' + 'b'.repeat(49999) + '界y'
	buffer := snapshot(text, [])
	encoded := builder.generate_inline_transformation_prompt_tools(none, buffer, ByteRange{50002, 50003}) or { panic(err) }
	context := json2.decode[ContentPromptContextV2](encoded) or { panic(err) }
	assert context.is_truncated && context.rewrite_section == 'X'
	assert context.document_content == 'a'.repeat(49999) + '<rewrite_this>\nX\n</rewrite_this>' + 'b'.repeat(49999)
}

fn test_terminal_context_borrows_inputs_and_render_failure_unlocks() {
	C.prompts_reset()
	builder := PromptBuilder{ engine: arc.new(mock_engine(5)) }
	user, shell, directory := 'explain', '/bin/sh', '/workspace'
	output := ['first', 'second']
	encoded := builder.generate_terminal_assistant_prompt(&user, &shell, &directory, &output) or { panic(err) }
	context := json2.decode[TerminalAssistantPromptContext](encoded) or { panic(err) }
	assert context.os == native_os() && context.arch == native_arch()
	assert context.latest_output == output && context.user_prompt == user
	assert context.shell or { '' } == shell && context.working_directory or { '' } == directory
	bad := PromptBuilder{ engine: arc.new(mock_engine(99)) }
	bad.generate_inline_transformation_prompt_tools(none, snapshot('', []), ByteRange{}) or {
		assert err.msg() == 'render failure' && C.prompts_releases(10) == 2
		return
	}
	assert false
}

struct MockLoader {
mut:
	engines       int
	first_invalid bool
	cwd_fail      bool
	cwd_calls     int
	jobs          []TemplateWatch
	logs          []string
	paths         []string
	load_errors   bool
}

fn (mut host MockLoader) new_engine() Engine {
	host.engines++
	return mock_engine(if host.first_invalid && host.engines == 1 { u64(99) } else { u64(5) })
}

fn (mut host MockLoader) current_dir() !string {
	host.cwd_calls++
	if host.cwd_fail { return error('cwd failed') }
	return '/repo'.to_owned()
}

fn (mut host MockLoader) prompt_overrides_dir(repo_path ?string) string {
	if root := repo_path {
		assert root == '/repo'
	}
	return '/parent/prompts'.to_owned()
}

fn (mut host MockLoader) spawn_background(app_id u64, job TemplateWatch) TaskHandle {
	assert app_id == 1
	host.jobs << job
	return TaskHandle{ id: 20, detach_native: detach_probe, release: release_probe }
}

fn (mut host MockLoader) list_assets(prefix &string) ![]string {
	assert *prefix == 'prompts'
	return if host.paths.len == 0 {
		['prompts/base.hbs', 'prompts/ignored.txt', 'prompts/missing.hbs']
	} else {
		host.paths.clone()
	}
}

fn (mut host MockLoader) load_asset(path &string) !Asset {
	if host.load_errors { return error('asset failed') }
	if path.ends_with('missing.hbs') { return Asset{} }
	return Asset{ found: true, bytes: [u8(`a`), `\r`, `\n`, `b`, `\r`, 0xff] }
}

fn (mut host MockLoader) log(_ LogLevel, message string) { host.logs << message }

fn test_builtin_registration_normalizes_utf8_and_new_detaches_owned_watch_job() {
	C.prompts_reset()
	mut host := MockLoader{}
	fs := arc.new(FsHandle{ native: NativeHandle{ id: 6, release: release_probe } })
	cx := App{ id: 1 }
	builder := load(fs.clone(), true, &cx, mut host)
	assert host.engines == 1 && host.cwd_calls == 1 && host.jobs.len == 1
	assert C.prompts_registered() == 1
	assert unsafe { cstring_to_vstring(C.prompts_name(0)) } == 'base'
	assert unsafe { cstring_to_vstring(C.prompts_text(0)) } == 'a\nb\n�'
	assert C.prompts_detach_count() == 1 && C.prompts_releases(20) == 1
	assert fs.strong_count() == 2 && builder.get().engine.strong_count() == 2
	host.jobs.clear()
	assert fs.strong_count() == 1 && builder.get().engine.strong_count() == 1
}

fn test_load_fallback_logs_errors_and_does_not_start_watch() {
	C.prompts_reset()
	mut host := MockLoader{ first_invalid: true, cwd_fail: true }
	fs := arc.new(FsHandle{ native: NativeHandle{ id: 6, release: release_probe } })
	cx := App{ id: 1 }
	builder := load(fs.clone(), true, &cx, mut host)
	assert host.engines == 2 && host.jobs.len == 0
	assert host.logs.contains('cwd failed') && host.logs.contains('invalid template')
	assert C.prompts_releases(99) == 1 && C.prompts_detach_count() == 0
	assert fs.strong_count() == 1 && builder.get().engine.strong_count() == 1
}

fn live_snapshot_count(weak &arc.Weak[SnapshotData]) u64 {
	if mut retained := weak.upgrade() {
		count := retained.strong_count() - 1
		retained.drop()
		return count
	}
	return 0
}
