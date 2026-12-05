// SPDX-License-Identifier: GPL-3.0-or-later
module rulesskillsmigration

import json2
import sync.arc

const fixture = arc.new(Fixture{})

struct Fixture {
	data     shared FixtureData
	jobs     shared JobRegistry
	workers  shared WorkerRegistry
	detached shared DetachedRegistry
}

struct FixtureData {
mut:
	next_id           u64 = 100
	released          map[u64]int
	kinds             map[u64]string
	files             map[string]string
	dirs              map[string]bool
	kv                map[string]string
	prompts           map[string]string
	metadata          []PromptMetadata
	builtins          []BuiltinPrompt
	directory_entries []string
	failures          map[string]string
	trace             []string
	logs              []string
	levels            []LogLevel
	requests          []RequestRecord
	pending           int = 1
	stall             ?IoKind
	encode_error      bool
	read_kvp_error    bool
}

struct RequestRecord implements IClone {
pub:
	id        u64
	kind      IoKind
	path      string
	key       string
	text      string
	prompt    string
	owner_ids []u64
}

struct TestIo implements Owned, Drop {
mut:
	id        u64
	requests  []IoRequest
	remaining int
	cursor    int
}

fn (mut job TestIo) drop() {
	for job.requests.len > 0 {
		mut request := job.requests.pop()
		request.drop()
	}
	job.requests = []IoRequest{}
}

struct JobRegistry {
mut:
	jobs []TestIo
}

struct WorkerRecord implements Owned, Drop {
mut:
	id      u64
	workers []MigrationWorker
}

fn (mut record WorkerRecord) drop() {
	for record.workers.len > 0 {
		mut worker := record.workers.pop()
		worker.drop()
	}
	record.workers = []MigrationWorker{}
}

struct WorkerRegistry {
mut:
	items []WorkerRecord
}

struct DetachedRegistry {
mut:
	tasks []MigrationTask
}

struct MockApi {}

fn reset_fixture() {
	f := fixture.get()
	rlock f.jobs {
		assert f.jobs.jobs.len == 0
	}
	rlock f.workers {
		assert f.workers.items.len == 0
	}
	rlock f.detached {
		assert f.detached.tasks.len == 0
	}
	lock f.data {
		f.data.files.clear()
		f.data.dirs.clear()
		f.data.kv.clear()
		f.data.prompts.clear()
		f.data.metadata = []PromptMetadata{}
		f.data.builtins = []BuiltinPrompt{}
		f.data.directory_entries = []string{}
		f.data.failures.clear()
		f.data.trace = []string{}
		f.data.logs = []string{}
		f.data.levels = []LogLevel{}
		f.data.requests = []RequestRecord{}
		f.data.pending = 1
		f.data.stall = none
		f.data.encode_error = false
		f.data.read_kvp_error = false
	}
}

fn native_fixture(kind string) NativeHandle {
	f := fixture.get()
	mut id := u64(0)
	lock f.data {
		f.data.next_id++
		id = f.data.next_id
		f.data.kinds[id] = kind
	}
	return native_handle(id, release_fixture)
}

fn release_fixture(id u64) {
	f := fixture.get()
	lock f.data {
		f.data.released[id] = f.data.released[id] + 1
	}
	mut discarded := []TestIo{}
	mut kept := []TestIo{}
	lock f.jobs {
		for f.jobs.jobs.len > 0 {
			job := f.jobs.jobs.pop_left()
			if job.id == id { discarded << job } else { kept << job }
		}
		f.jobs.jobs = kept
	}
	for discarded.len > 0 {
		mut job := discarded.pop()
		job.drop()
	}
	mut workers := []WorkerRecord{}
	mut remaining := []WorkerRecord{}
	lock f.workers {
		for f.workers.items.len > 0 {
			worker := f.workers.items.pop_left()
			if worker.id == id { workers << worker } else { remaining << worker }
		}
		f.workers.items = remaining
	}
	for workers.len > 0 {
		mut worker := workers.pop()
		worker.drop()
	}
}

fn fixture_process() MigrationProcess {
	return new_process(new_services(native_fixture('runtime'), native_fixture('fs'), native_fixture('kvp'), native_fixture('application'), Paths{ skills_dir: '/skills', agents_md_path: '/AGENTS.md', prompts_dir: '/prompts' }, MockApi{}))
}

fn request_key(request &IoRequest) string {
	return if request.kind == .load_prompt {
		prompt_key(&request.prompt)
	} else if request.kind == .write_kvp {
		request.key.clone()
	} else {
		request.path.clone()
	}
}

fn prompt_key(id &PromptId) string {
	return if id.kind == .builtin { 'builtin:${id.builtin_id}' } else { id.user_id.clone() }
}

fn (api &MockApi) read_kvp(_runtime &NativeHandle, _kvp &NativeHandle, key &string) !KvpValue {
	f := fixture.get()
	rlock f.data {
		if f.data.read_kvp_error { return error('KVP read failed') }
		if *key in f.data.kv { return KvpValue{ found: true, value: f.data.kv[*key].clone() } }
	}
	return KvpValue{}
}

fn (api &MockApi) begin_io(_runtime &NativeHandle, request IoRequest) IoJob {
	kind := request.kind
	native := native_fixture('io:${kind}')
	id := native.id()
	f := fixture.get()
	mut pending := 0
	mut ids := []u64{}
	for i in 0 .. request.owners.len { ids << request.owners[i].id() }
	lock f.data {
		pending = f.data.pending
		if stalled := f.data.stall {
			if stalled == kind { pending = 1000000 }
		}
		f.data.trace << 'begin:${kind}:${request_key(&request)}'
		f.data.requests << RequestRecord{ id: id, kind: kind, path: request.path.clone(), key: request.key.clone(), text: request.text.clone(), prompt: prompt_key(&request.prompt), owner_ids: ids }
	}
	lock f.jobs {
		f.jobs.jobs << TestIo{ id: id, requests: [request], remaining: pending }
	}
	return io_job(native, kind)
}

fn take_job(id u64) TestIo {
	f := fixture.get()
	mut wanted := []TestIo{}
	mut kept := []TestIo{}
	lock f.jobs {
		for f.jobs.jobs.len > 0 {
			job := f.jobs.jobs.pop_left()
			if job.id == id { wanted << job } else { kept << job }
		}
		f.jobs.jobs = kept
	}
	assert wanted.len == 1
	return wanted.pop()
}

fn put_job(job TestIo) {
	f := fixture.get()
	lock f.jobs {
		f.jobs.jobs << job
	}
}

fn (api &MockApi) poll_io(_runtime &NativeHandle, native &NativeHandle, kind IoKind) IoReply {
	mut job := take_job(native.id())
	assert job.requests[0].kind == kind
	if job.remaining > 0 {
		job.remaining--
		put_job(job)
		return IoReply{ state: .pending }
	}
	reply := execute_request(&job.requests[0])
	put_job(job)
	return reply
}

fn execute_request(request &IoRequest) IoReply {
	f := fixture.get()
	key := '${request.kind}:${request_key(request)}'
	rlock f.data {
		if key in f.data.failures {
			return IoReply{ state: .failed, failure: f.data.failures[key].clone() }
		}
	}
	match request.kind {
		.load_store { return IoReply{ state: .ready, handles: [native_fixture('store')] } }
		.read_dir { return IoReply{ state: .ready, handles: [native_fixture('directory_stream')] } }
		.next_entry {
			// Every next() operation is a new future. The stream token is its first owner.
			stream_id := request.owners[0].id()
			path_key := 'stream:${stream_id}'
			lock f.data {
				index := f.data.kv[path_key].int()
				if index >= f.data.directory_entries.len {
					return IoReply{ state: .ready, end: true }
				}
				f.data.kv[path_key] = (index + 1).str()
				entry := f.data.directory_entries[index].clone()
				if entry == '!error' {
					return IoReply{ state: .failed, failure: 'directory entry failed' }
				}
				return IoReply{ state: .ready, text: entry }
			}
		}
		.load_file {
			rlock f.data {
				if request.path in f.data.files {
					return IoReply{ state: .ready, text: f.data.files[request.path].clone() }
				}
			}
			return IoReply{ state: .failed, failure: 'file missing or unreadable' }
		}
		.load_prompt {
			return load_prompt_reply(&request.prompt)
		}
		.is_dir {
			rlock f.data {
				return IoReply{ state: .ready, boolean: request.path in f.data.dirs }
			}
		}
		.create_dir {
			lock f.data {
				if request.path in f.data.files {
					return IoReply{ state: .failed, failure: 'path is a file' }
				}
				f.data.dirs[request.path.clone()] = true
				f.data.trace << 'mkdir:${request.path}'
			}
			return IoReply{ state: .ready }
		}
		.write_file {
			lock f.data {
				f.data.files[request.path.clone()] = request.text.clone()
				f.data.trace << 'write:${request.path}'
			}
			return IoReply{ state: .ready }
		}
		.write_kvp {
			lock f.data {
				f.data.kv[request.key.clone()] = request.text.clone()
				f.data.trace << 'kv:${request.key}'
			}
			return IoReply{ state: .ready }
		}
	}
}

fn load_prompt_reply(prompt &PromptId) IoReply {
	prompt_id := prompt_key(prompt)
	return lookup_prompt_reply(&prompt_id)
}

fn lookup_prompt_reply(prompt_id &string) IoReply {
	f := fixture.get()
	rlock f.data {
		if *prompt_id in f.data.prompts {
			return IoReply{ state: .ready, text: f.data.prompts[*prompt_id].clone() }
		}
	}
	return IoReply{ state: .failed, failure: 'prompt unavailable' }
}

fn clone_metadata(value &PromptMetadata) PromptMetadata {
	return PromptMetadata{ id: value.id.clone(), title: metadata_title(value), is_default: value.is_default }
}

fn (api &MockApi) metadata(_runtime &NativeHandle, _store &NativeHandle) []PromptMetadata {
	f := fixture.get()
	mut output := []PromptMetadata{}
	rlock f.data {
		for i in 0 .. f.data.metadata.len { output << clone_metadata(&f.data.metadata[i]) }
	}
	return output
}

fn (api &MockApi) builtins(_runtime &NativeHandle) []BuiltinPrompt {
	f := fixture.get()
	mut output := []BuiltinPrompt{}
	rlock f.data {
		for i in 0 .. f.data.builtins.len {
			item := &f.data.builtins[i]
			output << BuiltinPrompt{ id: item.id, title: item.title.clone(), default_content: item.default_content.clone() }
		}
	}
	return output
}

fn (api &MockApi) parse_skill_body(_runtime &NativeHandle, file &string) !string {
	f := fixture.get()
	rlock f.data {
		if 'parse:any' in f.data.failures { return error('parser failed') }
	}
	if !file.starts_with('---\n') { return error('invalid skill') }
	end := file.index('\n---\n') or { return error('invalid frontmatter') }
	return file[end + 5..].clone()
}

fn (api &MockApi) encode_result(_runtime &NativeHandle, result &MigrationResult) !string {
	f := fixture.get()
	rlock f.data {
		if f.data.encode_error { return error('serialize failed') }
	}
	return json2.encode(result, escape_unicode: true, time_as_unix: true)
}

fn (api &MockApi) decode_result(_runtime &NativeHandle, text &string) !MigrationResult {
	return json2.decode[MigrationResult](*text)
}

fn (api &MockApi) spawn_worker(_runtime &NativeHandle, worker MigrationWorker) NativeHandle {
	native := native_fixture('scheduler')
	id := native.id()
	f := fixture.get()
	lock f.data {
		f.data.trace << 'spawn'
	}
	lock f.workers {
		f.workers.items << WorkerRecord{ id: id, workers: [worker] }
	}
	return native
}

fn (api &MockApi) detach_and_log(_runtime &NativeHandle, task MigrationTask) {
	f := fixture.get()
	lock f.detached {
		f.detached.tasks << task
	}
}

fn (api &MockApi) log(_runtime &NativeHandle, level LogLevel, message &string) {
	f := fixture.get()
	lock f.data {
		f.data.logs << message.clone()
		f.data.levels << level
	}
}

fn settle(mut task MigrationTask) !MigrationResult {
	for _ in 0 .. 10000 {
		mut result := task.poll()
		if result.state == .pending {
			result.drop()
			continue
		}
		defer { result.drop() }
		return result.take()!
	}
	return error('task did not finish')
}

fn drain_detached() {
	f := fixture.get()
	mut tasks := []MigrationTask{}
	lock f.detached {
		for f.detached.tasks.len > 0 { tasks << f.detached.tasks.pop_left() }
	}
	for tasks.len > 0 {
		mut task := tasks.pop_left()
		if _ := settle(mut task) {
		} else {
			lock f.data {
				f.data.logs << err.msg().clone()
				f.data.levels << .error
			}
		}
		task.drop()
	}
}

fn native_alive(weak &NativeWeak) bool {
	mut handle := weak.upgrade() or { return false }
	handle.drop()
	return true
}

fn assert_native_released() {
	f := fixture.get()
	rlock f.data {
		for id, kind in f.data.kinds {
			assert f.data.released[id] == 1, '${kind} ${id}: ${f.data.released[id]} releases'
		}
	}
}

fn fixture_rules() {
	f := fixture.get()
	lock f.data {
		f.data.metadata = [
			PromptMetadata{ id: PromptId{ user_id: 's' }, title: 'Rock & Roll' },
			PromptMetadata{ id: PromptId{ user_id: 'dup' }, title: 'Duplicate Body' },
			PromptMetadata{ id: PromptId{ user_id: 'bad' }, title: '!!!' },
			PromptMetadata{ id: PromptId{ user_id: 'missing' }, title: 'Missing' },
			PromptMetadata{ id: PromptId{ user_id: 'd' }, title: 'Default', is_default: true },
			PromptMetadata{ id: PromptId{ kind: .builtin, builtin_id: 1 }, title: 'not user' },
			PromptMetadata{ id: PromptId{ user_id: 'untitled' } },
		]
		f.data.builtins = [
			BuiltinPrompt{ id: 1, title: 'Unchanged builtin', default_content: 'stock' },
			BuiltinPrompt{ id: 2, title: 'Custom builtin', default_content: 'stock' },
		]
		f.data.prompts = {
			's':         ' skill instructions '
			'dup':       ' skill instructions '
			'bad':       'unused'
			'd':         ' user instructions '
			'builtin:1': ' stock \n'
			'builtin:2': ' custom '
		}
	}
}

fn test_pure_sections_format_unicode_whitespace_and_slug_rules() {
	rules := [RuleText{ title: 'Example'.to_owned(), body: '\u00a0body\u3000'.to_owned() }]
	assert format_default_rules_section(&rules) == '## Example\n\nbody'
	name := 'example'
	body := ' \nbody\n '
	assert format_skill_file(&name, &body) == '---\nname: example\ndescription: (no description)\ndisable-model-invocation: true\n---\n\nbody\n'
	empty := ' '
	assert format_skill_file(&name, &empty).ends_with('true\n---\n')
	title := '  Rock & Roll! foo!bar  '
	assert slugify_skill_name(&title) or { '' } == 'rock-and-roll-foobar'
	invalid := 'é!!!'
	assert slugify_skill_name(&invalid) == none
	long := 'a'.repeat(63) + '-zz'
	assert slugify_skill_name(&long) or { '' } == 'a'.repeat(63)
	assert MigrationResult{}.is_empty()
	assert !MigrationResult{ customized_builtins: ['Built in'] }.is_empty()
	escaped := 'a\u0301\u200d"\n'
	assert debug_title(&escaped) == '"a\\u{301}\\u{200d}\\"\\n"'
}

fn test_full_migration_dedup_original_titles_builtin_order_and_result_before_done() {
	reset_fixture()
	fixture_rules()
	mut process := fixture_process()
	mut task := rerun_rules_to_skills_migration(&process)
	result := settle(mut task) or { panic(err) }
	assert result.skill_names == ['Rock & Roll', 'Duplicate Body']
	assert result.agents_md_names == ['Default']
	assert result.customized_builtins == ['Custom builtin']
	f := fixture.get()
	rlock f.data {
		assert f.data.files['/skills/rock-and-roll/SKILL.md'].contains('disable-model-invocation: true')
		assert '/skills/duplicate-body/SKILL.md' !in f.data.files
		assert f.data.files['/AGENTS.md'] == '## Custom builtin\n\ncustom\n\n## Default\n\nuser instructions\n'
		assert f.data.trace.index('kv:${migration_result_key}') < f.data.trace.index('kv:${migration_done_key}')
		assert f.data.logs.any(it.contains('Missing'))
		assert f.data.logs.any(it.contains('contains no characters'))
	}
	stored := migration_result(&process) or { panic('result missing') }
	assert stored.skill_names == result.skill_names
	assert migration_done(&process)
	task.drop()
	process.drop()
	assert_native_released()
}

fn test_startup_claim_is_shared_and_store_future_begins_before_spawn() {
	reset_fixture()
	fixture_rules()
	mut process := fixture_process()
	mut clone := process.clone()
	migrate_rules_to_skills_if_needed(&process)
	migrate_rules_to_skills_if_needed(&clone)
	f := fixture.get()
	rlock f.detached {
		assert f.detached.tasks.len == 1
	}
	rlock f.data {
		assert f.data.trace[0] == 'begin:load_store:'
		assert f.data.trace[1] == 'spawn'
		assert f.data.logs.any(it.contains('already running'))
		assert f.data.levels.all(it == .info)
	}
	assert process.claimed()
	drain_detached()
	migrate_rules_to_skills_if_needed(&process)
	rlock f.detached {
		assert f.detached.tasks.len == 0
	}
	rlock f.data {
		assert f.data.logs.any(it.contains('already marked done'))
	}
	clone.drop()
	process.drop()
	assert_native_released()
}

fn test_failed_store_load_keeps_startup_claim_and_force_bypasses_guards() {
	reset_fixture()
	f := fixture.get()
	lock f.data {
		f.data.failures['load_store:'] = 'LMDB unavailable'
	}
	mut process := fixture_process()
	migrate_rules_to_skills_if_needed(&process)
	drain_detached()
	assert process.claimed()
	assert !migration_done(&process)
	migrate_rules_to_skills_if_needed(&process)
	rlock f.detached {
		assert f.detached.tasks.len == 0
	}
	rlock f.data {
		assert f.data.logs.any(it.contains('loading prompt store: LMDB unavailable'))
	}
	lock f.data {
		f.data.failures.clear()
		f.data.kv[migration_done_key] = 'yes'
	}
	mut task := rerun_rules_to_skills_migration(&process)
	result := settle(mut task) or { panic(err) }
	assert result.is_empty()
	task.drop()
	process.drop()
	assert_native_released()
}

fn test_migration_result_reads_missing_corrupt_partial_and_presence_flag() {
	reset_fixture()
	mut process := fixture_process()
	assert migration_result(&process) == none
	assert !migration_done(&process)
	f := fixture.get()
	lock f.data {
		f.data.kv[migration_done_key] = ''
		f.data.kv[migration_result_key] = '{"skill_names":["A"]}'
	}
	assert migration_done(&process)
	value := migration_result(&process) or { panic('decode') }
	assert value.skill_names == ['A']
	assert value.agents_md_names.len == 0
	lock f.data {
		f.data.kv[migration_result_key] = 'invalid'
	}
	assert migration_result(&process) == none
	lock f.data {
		f.data.read_kvp_error = true
	}
	assert !migration_done(&process)
	assert migration_result(&process) == none
	rlock f.data {
		assert f.data.levels == [LogLevel.error, .error, .error]
	}
	process.drop()
	assert_native_released()
}

fn single_rule(id string, title string, body string) {
	f := fixture.get()
	lock f.data {
		f.data.metadata << PromptMetadata{ id: PromptId{ user_id: id.clone() }, title: title }
		f.data.prompts[id] = body
	}
}

fn test_existing_skill_scan_stream_errors_and_full_file_dedup_after_parse_failure() {
	reset_fixture()
	single_rule('a', 'Same', 'instructions')
	f := fixture.get()
	name := 'same'
	body := 'instructions'
	existing := format_skill_file(&name, &body)
	lock f.data {
		f.data.directory_entries = ['!error', '/skills/missing', '/skills/other']
		f.data.files['/skills/other/SKILL.md'] = existing
		f.data.failures['parse:any'] = 'parser failed'
	}
	mut process := fixture_process()
	mut task := rerun_rules_to_skills_migration(&process)
	result := settle(mut task) or { panic(err) }
	assert result.skill_names == ['Same']
	rlock f.data {
		assert '/skills/same/SKILL.md' !in f.data.files
	}
	task.drop()
	process.drop()
	assert_native_released()
}

fn test_read_dir_failure_still_migrates_and_collisions_choose_first_free_directory() {
	reset_fixture()
	single_rule('a', 'Name', 'new body')
	f := fixture.get()
	lock f.data {
		f.data.failures['read_dir:/skills'] = 'missing'
		f.data.dirs['/skills/name'] = true
		f.data.dirs['/skills/name-2'] = true
	}
	mut process := fixture_process()
	mut task := rerun_rules_to_skills_migration(&process)
	result := settle(mut task) or { panic(err) }
	assert result.skill_names == ['Name']
	rlock f.data {
		assert f.data.files['/skills/name-3/SKILL.md'].contains('name: name-3\n')
	}
	task.drop()
	process.drop()
	assert_native_released()
}

fn test_suffix_cap_is_exact_and_is_dir_is_not_exists() {
	reset_fixture()
	single_rule('a', 'Full', 'body')
	f := fixture.get()
	lock f.data {
		f.data.pending = 0
		f.data.dirs['/skills/full'] = true
		for i in 2 .. 1001 { f.data.dirs['/skills/full-${i}'] = true }
	}
	mut process := fixture_process()
	mut task := rerun_rules_to_skills_migration(&process)
	result := settle(mut task) or { panic(err) }
	assert result.skill_names.len == 0
	rlock f.data {
		assert f.data.requests.filter(it.kind == .is_dir).len == 1000
		assert f.data.logs.any(it.contains('after 1000 attempts'))
	}
	task.drop()
	process.drop()
	assert_native_released()
	reset_fixture()
	single_rule('a', 'Occupied', 'body')
	lock f.data {
		f.data.files['/skills/occupied'] = 'a file'
	}
	mut second_process := fixture_process()
	mut second := rerun_rules_to_skills_migration(&second_process)
	second_result := settle(mut second) or { panic(err) }
	assert second_result.skill_names.len == 0
	rlock f.data {
		assert f.data.requests.filter(it.kind == .is_dir).len == 1
		assert f.data.requests.any(it.kind == .create_dir && it.path == '/skills/occupied')
	}
	second.drop()
	second_process.drop()
	assert_native_released()
}

fn test_failed_skill_write_does_not_poison_body_dedup() {
	reset_fixture()
	single_rule('a', 'First', 'shared')
	single_rule('b', 'Second', 'shared')
	f := fixture.get()
	lock f.data {
		f.data.failures['write_file:/skills/first/SKILL.md'] = 'write denied'
	}
	mut process := fixture_process()
	mut task := rerun_rules_to_skills_migration(&process)
	result := settle(mut task) or { panic(err) }
	assert result.skill_names == ['Second']
	rlock f.data {
		assert '/skills/second/SKILL.md' in f.data.files
		assert f.data.logs.any(it.contains('Failed to write skill for rule "First"'))
	}
	task.drop()
	process.drop()
	assert_native_released()
}

fn default_rule(id string, title string, body string) {
	f := fixture.get()
	lock f.data {
		f.data.metadata << PromptMetadata{ id: PromptId{ user_id: id.clone() }, title: title, is_default: true }
		f.data.prompts[id] = body
	}
}

fn test_agents_dedup_compares_original_file_and_preserves_duplicate_titles() {
	reset_fixture()
	default_rule('a', 'Repeated', 'same')
	default_rule('b', 'Repeated', 'same')
	default_rule('c', 'Already', 'old')
	f := fixture.get()
	lock f.data {
		f.data.files['/AGENTS.md'] = ' Header\n\n## Already\n\nold\n '
	}
	mut process := fixture_process()
	mut task := rerun_rules_to_skills_migration(&process)
	result := settle(mut task) or { panic(err) }
	assert result.agents_md_names == ['Repeated', 'Repeated']
	rlock f.data {
		assert f.data.files['/AGENTS.md'] == 'Header\n\n## Already\n\nold\n\n## Repeated\n\nsame\n\n## Repeated\n\nsame\n'
		assert f.data.logs.any(it.contains('matching section already exists'))
	}
	task.drop()
	process.drop()
	assert_native_released()
}

fn test_unreadable_agents_is_recreated_and_write_failure_reports_nothing() {
	for failed in [false, true] {
		reset_fixture()
		default_rule('d', 'Default', ' body ')
		f := fixture.get()
		lock f.data {
			f.data.failures['load_file:/AGENTS.md'] = 'permission denied'
			if failed { f.data.failures['write_file:/AGENTS.md'] = 'write failed' }
		}
		mut process := fixture_process()
		mut task := rerun_rules_to_skills_migration(&process)
		result := settle(mut task) or { panic(err) }
		assert result.agents_md_names.len == if failed { 0 } else { 1 }
		assert migration_done(&process)
		if !failed {
			rlock f.data {
				assert f.data.files['/AGENTS.md'] == '## Default\n\nbody\n'
			}
		}
		task.drop()
		process.drop()
		assert_native_released()
	}
}

fn test_result_serialization_and_persistence_errors_still_reach_done_independently() {
	for failure in ['encode', 'result', 'done'] {
		reset_fixture()
		f := fixture.get()
		lock f.data {
			f.data.encode_error = failure == 'encode'
			if failure == 'result' {
				f.data.failures['write_kvp:${migration_result_key}'] = 'result failed'
			}
			if failure == 'done' {
				f.data.failures['write_kvp:${migration_done_key}'] = 'done failed'
			}
		}
		mut process := fixture_process()
		mut task := rerun_rules_to_skills_migration(&process)
		result := settle(mut task) or { panic(err) }
		assert result.is_empty()
		rlock f.data {
			assert f.data.requests.any(it.kind == .write_kvp && it.key == migration_done_key)
			if failure == 'encode' {
				assert !f.data.requests.any(it.kind == .write_kvp && it.key == migration_result_key)
			}
			assert f.data.logs.any(it.contains('failed'))
			assert f.data.levels.contains(if failure == 'encode' {
				LogLevel.warning
			} else {
				LogLevel.error
			})
		}
		task.drop()
		process.drop()
		assert_native_released()
	}
}

fn test_cancelling_each_pending_io_releases_jobs_captures_store_and_worker_allocations() {
	for kind in [IoKind.load_store, .read_dir, .next_entry, .load_file, .load_prompt, .is_dir,
		.create_dir, .write_file, .write_kvp] {
		reset_fixture()
		single_rule('a', 'Rule', 'body')
		f := fixture.get()
		lock f.data {
			f.data.directory_entries = ['/skills/existing']
			f.data.stall = kind
		}
		mut process := fixture_process()
		fs_weak := process.owner.get().services.fs.downgrade()
		app_weak := process.owner.get().services.application.downgrade()
		mut task := rerun_rules_to_skills_migration(&process)
		state_weak := task.owner.downgrade()
		schedule_weak := task.native_weak()
		process.drop()
		mut reached := false
		for _ in 0 .. 100 {
			mut result := task.poll()
			assert result.state == .pending
			result.drop()
			state := task.owner.get()
			rlock state.data {
				if state.data.work[0].jobs.len > 0 && state.data.work[0].jobs[0].kind == kind {
					reached = true
				}
			}
			if reached { break }
		}
		assert reached
		assert native_alive(&fs_weak)
		assert native_alive(&app_weak)
		mut requests := 0
		rlock f.data {
			requests = f.data.requests.len
		}
		task.cancel()
		assert !native_alive(&fs_weak)
		assert !native_alive(&app_weak)
		assert !native_alive(&schedule_weak)
		if mut owner := state_weak.upgrade() {
			owner.drop()
			assert false
		}
		mut cancelled := task.poll()
		assert cancelled.state == .cancelled
		cancelled.drop()
		rlock f.data {
			assert f.data.requests.len == requests
		}
		assert_native_released()
	}
}

fn poll_native_workers() {
	f := fixture.get()
	mut owners := []arc.Arc[TaskState]{}
	rlock f.workers {
		for i in 0 .. f.workers.items.len {
			item := &f.workers.items[i]
			if item.workers.len > 0 { owners << item.workers[0].owner.clone() }
		}
	}
	for owners.len > 0 {
		mut owner := owners.pop()
		_ = poll_state(owner.get())
		owner.drop()
	}
}

fn test_scheduler_can_finish_without_await_and_result_survives_process_drop() {
	reset_fixture()
	fixture_rules()
	mut process := fixture_process()
	runtime_weak := process.owner.get().services.runtime.downgrade()
	mut task := rerun_rules_to_skills_migration(&process)
	state_weak := task.owner.downgrade()
	process.drop()
	for _ in 0 .. 100 {
		poll_native_workers()
		state := task.owner.get()
		mut done := false
		rlock state.data {
			done = state.data.state == .ready
		}
		if done { break }
	}
	assert native_alive(&runtime_weak)
	mut ready := task.poll()
	assert ready.state == .ready
	result := ready.take() or { panic(err) }
	ready.drop()
	assert result.skill_names == ['Rock & Roll', 'Duplicate Body']
	task.drop()
	assert !native_alive(&runtime_weak)
	if mut owner := state_weak.upgrade() {
		owner.drop()
		assert false
	}
	assert_native_released()
}

fn abandon_task_at_scope_exit(process &MigrationProcess) NativeWeak {
	mut task := rerun_rules_to_skills_migration(process)
	mut pending := task.poll()
	assert pending.state == .pending
	pending.drop()
	return task.native_weak()
}

fn test_ordinary_scope_drop_cancels_owned_migration_without_an_explicit_cancel() {
	reset_fixture()
	mut process := fixture_process()
	weak := abandon_task_at_scope_exit(&process)
	assert !native_alive(&weak)
	f := fixture.get()
	rlock f.jobs {
		assert f.jobs.jobs.len == 0
	}
	rlock f.workers {
		assert f.workers.items.len == 0
	}
	assert !migration_done(&process)
	process.drop()
	assert_native_released()
}

fn startup_from_thread(process MigrationProcess) {
	mut owner := process
	defer { owner.drop() }
	migrate_rules_to_skills_if_needed(&owner)
}

fn test_process_claim_is_atomic_across_concurrent_startup_calls() {
	reset_fixture()
	mut process := fixture_process()
	mut calls := []thread{}
	for _ in 0 .. 12 { calls << spawn startup_from_thread(process.clone()) }
	for call in calls { call.wait() }
	f := fixture.get()
	rlock f.detached {
		assert f.detached.tasks.len == 1
	}
	assert process.claimed()
	drain_detached()
	process.drop()
	assert_native_released()
}
