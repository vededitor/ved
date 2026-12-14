module editsession

import sync.arc
import json2
import modules.project.lsplogstore as native
import modules.agent.streamingeditparser as parser
import modules.agent.streamingfuzzymatcher as fuzzy
import modules.text.streamingdiff as diff

struct RequestPayload {
mut:
	requests []NativeRequest
}

struct RequestSlot {
mut:
	data shared RequestPayload
}

struct CleanSubscriptionPayload {
mut:
	senders []CleanSender
}

struct CleanSubscriptionSlot {
mut:
	data shared CleanSubscriptionPayload
}

struct AppliedEdit {
	version  u64
	start    int
	end      int
	inserted int
}

struct TestHost {
mut:
	requests              []arc.Arc[RequestSlot]
	buffer                []native.Entity
	text                  string
	disk_text             string
	version               u64
	dirty                 bool
	mtime                 i64  = 2
	read_time             i64  = 1
	has_read_time         bool = true
	format_enabled        bool
	format_text           []string
	global_path           string
	global_style          PathStyle
	style                 PathStyle
	directories           map[string]bool
	delays                map[string]int
	failures              map[string]string
	started               map[string]int
	trace                 []string
	history               []AppliedEdit
	decision              DirtyDecision = .save
	clean_subscriptions   []arc.Arc[CleanSubscriptionSlot]
	buffer_state_reads    int
	permissions           []PermissionOutcome
	contents              []string
	locations             []string
	reveals               []AnchorRange
	diffs                 []native.Entity
	replays               []string
	short_path            string
	subagent              bool
	missing_absolute      bool
	request_releases      arc.Atomic[int]  @[required]
	guard_releases        arc.Atomic[int]  @[required]
	subscription_releases arc.Atomic[int]  @[required]
	entity_releases       arc.Atomic[int]  @[required]
	effect_open           arc.Atomic[bool] @[required]
	agent_log_pending     bool
}

fn fixture_entity(id u64, count &arc.Atomic[int]) native.Entity {
	seen := count.clone()
	return native.new_entity(id, fn [seen] (_ u64) { seen.add(1) })
}

fn make_host(text string) TestHost {
	released := arc.new_atomic(0)
	return TestHost{
		text:                  text.clone()
		disk_text:             text
		buffer:                [fixture_entity(10, &released)]
		directories:           {
			'/root':          true
			'/root/file.txt': false
		}
		request_releases:      arc.new_atomic(0)
		guard_releases:        arc.new_atomic(0)
		subscription_releases: arc.new_atomic(0)
		entity_releases:       released
		effect_open:           arc.new_atomic(false)
	}
}

fn fixture_context(host &TestHost) (arc.Arc[EditSessionContext], native.Entity) {
	thread_entity := fixture_entity(2, &host.entity_releases)
	context := new_context(fixture_entity(1, &host.entity_releases), thread_entity.downgrade(), fixture_entity(3, &host.entity_releases), fixture_entity(4, &host.entity_releases))
	return context, thread_entity
}

fn request_name(request &NativeRequest) string {
	return match request {
		GlobalPathRequest { 'global' }
		GlobalDirectoryRequest { 'directory' }
		AuthorizeEditRequest { 'authorize' }
		OpenBufferRequest { 'open' }
		DirtyPromptRequest { 'prompt' }
		SaveBufferRequest { 'save' }
		ReloadBufferRequest { 'reload' }
		FormatBufferRequest { 'format' }
		SnapshotTextRequest { 'text' }
		ComputeDiffRequest { 'diff' }
	}
}

fn drain_slot(slot &arc.Arc[RequestSlot], counter &arc.Atomic[int]) {
	data := slot.get()
	lock data.data {
		data.data.requests = []NativeRequest{}
	}
	counter.add(1)
}

fn (mut host TestHost) begin(request NativeRequest) native.Entity {
	kind := request_name(&request)
	host.trace << 'begin:' + kind
	host.started[kind]++
	slot := arc.new(RequestSlot{ data: RequestPayload{ requests: [request] } })
	host.requests << slot.clone()
	count := host.request_releases.clone()
	return native.new_entity(u64(host.requests.len - 1), fn [slot, count] (_ u64) {
		drain_slot(&slot, &count)
	})
}

fn (mut host TestHost) poll(task &native.Entity) !NativePoll {
	data := host.requests[int(task.id())].get()
	rlock data.data {
		assert data.data.requests.len == 1
		request := &data.data.requests[0]
		kind := request_name(request)
		if host.delays[kind] > 0 {
			host.delays[kind]--
			return NativePoll{ state: .pending }
		}
		if message := host.failures[kind] { return error(message.clone()) }
		return host.reply(request)
	}
}

fn (mut host TestHost) reply(request &NativeRequest) NativePoll {
	value := match request {
		GlobalPathRequest {
			NativeValue(PathValue{
				path: if host.global_path == '' {
					[]string{}
				} else {
					[host.global_path.clone()]
				}
			})
		}
		GlobalDirectoryRequest {
			NativeValue(BoolValue{
				value: if request.path in host.directories {
					[host.directories[request.path]]
				} else {
					[]bool{}
				}
			})
		}
		AuthorizeEditRequest { NativeValue(UnitValue{}) }
		OpenBufferRequest { NativeValue(BufferValue{ buffer: host.buffer[0].clone() }) }
		DirtyPromptRequest { NativeValue(DirtyValue{ decision: host.decision }) }
		SaveBufferRequest {
			host.dirty = false
			host.mtime++
			host.disk_text = host.text.clone()
			NativeValue(UnitValue{})
		}
		ReloadBufferRequest {
			host.dirty = false
			host.text = host.disk_text.clone()
			host.version++
			NativeValue(UnitValue{})
		}
		FormatBufferRequest {
			if host.format_text.len > 0 { host.text = host.format_text[0].clone() }
			NativeValue(UnitValue{})
		}
		SnapshotTextRequest { NativeValue(TextValue{ text: request.snapshot.text.clone() }) }
		ComputeDiffRequest {
			old := request.old_text.get()
			NativeValue(DiffValue{
				new_text: request.snapshot.text.clone()
				diff:     if *old == request.snapshot.text {
					''
				} else {
					'@@ changed @@\n-' + *old + '\n+' + request.snapshot.text
				}
			})
		}
	}
	return NativePoll{ state: .ready, value: value }
}

fn (mut host TestHost) find_project_path(_ &native.Entity, path &string) ?ProjectPath {
	if *path == '/root' { return ProjectPath{ worktree_id: 1 } }
	if path.starts_with('/root/') { return ProjectPath{ worktree_id: 1, path: path[6..].clone() } }
	return none
}

fn (mut host TestHost) entry_for_path(_ &native.Entity, path &ProjectPath) ?Entry {
	abs := if path.path == '' { '/root' } else { '/root/' + path.path }
	if dir := host.directories[abs] { return Entry{ is_file: !dir, is_dir: dir } }
	return none
}

fn (mut host TestHost) absolute_path(_ &native.Entity, path &ProjectPath) ?string {
	if host.missing_absolute { return none }
	return '/root/' + path.path
}

fn (mut host TestHost) short_full_path(_ &native.Entity, _ &ProjectPath) ?string {
	return if host.short_path == '' { none } else { ?string(host.short_path.clone()) }
}

fn (mut host TestHost) native_path_style() PathStyle { return host.style }

fn (mut host TestHost) global_path_style(_ &native.Entity) PathStyle { return host.global_style }

fn (mut host TestHost) parent_path(path &string, style PathStyle) ?string {
	host.trace << 'parent:' + style.str()
	mut last := -1
	for i in 0 .. path.len {
		if (*path)[i] == `/` || (style == .windows && (*path)[i] == `\\`) { last = i }
	}
	if last < 0 { return if path.len > 0 { ?string('') } else { none } }
	if last == 0 { return '/' }
	return path[..last].clone()
}

fn (mut host TestHost) file_name(path &string, style PathStyle) ?string {
	mut last := -1
	for i in 0 .. path.len {
		if (*path)[i] == `/` || (style == .windows && (*path)[i] == `\\`) { last = i }
	}
	if last + 1 >= path.len { return none }
	return path[last + 1..].clone()
}

fn (mut host TestHost) buffer_snapshot(_ &native.Entity) Snapshot {
	return Snapshot{ buffer_id: 10, version: host.version, text: host.text.clone() }
}

fn (mut host TestHost) buffer_state(_ &native.Entity) DiskState {
	host.buffer_state_reads++
	return DiskState{ mtime: host.mtime, dirty: host.dirty }
}

fn (mut host TestHost) last_read_mtime(_ &native.Entity, _ &string) ?i64 {
	return if host.has_read_time { ?i64(host.read_time) } else { none }
}

fn (mut host TestHost) format_on_save(_ &native.Entity) bool { return host.format_enabled }

fn (mut host TestHost) thread_is_subagent(_ &native.Entity) bool { return host.subagent }

fn (mut host TestHost) set_agent_location(_ &native.Entity, _ native.WeakEntity, position Anchor) {
	host.locations << 'agent:${position.bias}:${position.offset}'
}

fn (mut host TestHost) log_buffer(_ &native.Entity, _ &native.Entity, kind BufferLogKind) {
	if host.agent_log_pending {
		assert host.effect_open.load()
		host.agent_log_pending = false
	}
	host.trace << 'log:' + kind.str()
}

fn (mut host TestHost) begin_effect() native.Entity {
	assert !host.effect_open.load()
	host.effect_open.store(true)
	flag := host.effect_open.clone()
	host.trace << 'effect'
	return native.new_entity(80, fn [flag] (_ u64) { flag.store(false) })
}

fn (mut host TestHost) start_transaction(_ &native.Entity) {
	assert host.effect_open.load()
	host.trace << 'start'
}

fn (mut host TestHost) end_transaction_agent(_ &native.Entity) {
	host.trace << 'end:agent'
	host.agent_log_pending = true
}

fn translated_offset(anchor Anchor, history &[]AppliedEdit) int {
	mut value := anchor.offset
	for edit in history {
		if edit.version < anchor.version { continue }
		if value > edit.end || (value == edit.end && edit.start != edit.end) {
			value += edit.inserted - (edit.end - edit.start)
		} else if value >= edit.start {
			value = edit.start + if anchor.bias == .after { edit.inserted } else { 0 }
		}
	}
	return value
}

fn (mut host TestHost) edit_buffer(_ &native.Entity, edits []BufferEdit) {
	host.trace << 'edit'
	for edit in edits {
		start := translated_offset(edit.range.start, &host.history)
		end := translated_offset(edit.range.end, &host.history)
		assert start >= 0 && end >= start && end <= host.text.len
		host.text = host.text[..start] + edit.text + host.text[end..]
		host.history << AppliedEdit{ version: host.version, start: start, end: end, inserted: edit.text.len }
		host.version++
	}
	host.dirty = true
}

fn (mut host TestHost) new_diff(_ &native.Entity) native.Entity {
	return fixture_entity(50, &host.entity_releases)
}

fn release_finalize_guard(weak &native.WeakEntity, count &arc.Atomic[int]) {
	mut owner := weak.upgrade() or { return }
	defer { owner.release() }
	assert owner.id() == 50
	count.add(1)
}

fn (mut host TestHost) finalize_diff_on_drop(weak native.WeakEntity) native.Entity {
	count := host.guard_releases.clone()
	return native.new_entity(60, fn [weak, count] (_ u64) { release_finalize_guard(&weak, &count) })
}

fn (mut host TestHost) reveal_diff(_ &native.Entity, range AnchorRange) { host.reveals << range }

fn (mut host TestHost) update_diff(_ &native.Entity, entity native.Entity) { host.diffs << entity }

fn (mut host TestHost) update_finalized_diff(_ &native.Entity, value FinalizedDiff) {
	host.replays << value.path + ':' + value.old_text + '=>' + value.new_text
}

fn (mut host TestHost) update_location(_ &native.Entity, path &string, line ?u32) {
	host.locations << *path + ':' + if row := line { row.str() } else { 'none' }
}

fn (mut host TestHost) update_content(_ &native.Entity, content []string) {
	host.contents << content
}

fn (mut host TestHost) resolve_authorization(_ &native.Entity, outcome PermissionOutcome) {
	host.permissions << outcome
}

fn cancel_clean_subscription(slot &arc.Arc[CleanSubscriptionSlot]) {
	data := slot.get()
	lock data.data {
		data.data.senders = []CleanSender{}
	}
}

fn release_clean_subscription(slot &arc.Arc[CleanSubscriptionSlot], count &arc.Atomic[int]) {
	cancel_clean_subscription(slot)
	count.add(1)
}

fn (mut host TestHost) subscribe_clean(_ &native.Entity, sender CleanSender) native.Entity {
	slot := arc.new(CleanSubscriptionSlot{ data: CleanSubscriptionPayload{ senders: [sender] } })
	host.clean_subscriptions << slot.clone()
	count := host.subscription_releases.clone()
	return native.new_entity(70, fn [slot, count] (_ u64) {
		release_clean_subscription(&slot, &count)
	})
}

fn (mut host TestHost) emit_clean_event(event CleanBufferEvent) {
	slot := host.clean_subscriptions[0].clone()
	buffer := host.buffer[0].clone()
	data := slot.get()
	lock data.data {
		if data.data.senders.len > 0 { data.data.senders[0].handle_event(event, &buffer, mut host) }
	}
}

fn (host &TestHost) clean_sender_count() int {
	data := host.clean_subscriptions[0].get()
	rlock data.data {
		return data.data.senders.len
	}
}

fn (mut host TestHost) log_error(message string) { host.trace << 'error:' + message }

fn (mut host TestHost) log_debug(_ string) {}

fn open_session(mut host TestHost, mode Mode) EditSession {
	context, thread_owner := fixture_context(&host)
	assert thread_owner.id() == 2
	mut task := new_session('/root/file.txt', mode, 'edit_file', context, fixture_entity(5, &host.entity_releases))
	for _ in 0 .. 20 {
		if (task.poll(mut host) or { panic(err) }) == .ready {
			return take_session(task) or { panic(err) }
		}
	}
	panic('session did not become ready')
}

fn test_fixture_and_owned_session_initialization() {
	mut host := make_host('original')
	session := open_session(mut host, .edit)
	assert *session.old_text.get() == 'original'
	assert session.abs_path == '/root/file.txt'
	assert host.started['authorize'] == 1 && host.started['open'] == 1
	assert host.request_releases.load() == 4
}

fn test_output_untagged_json_round_trip_alias_and_display() {
	encoded := '{"original_path":"a\\tb","old_text":"old","new_text":"new","diff":"@@"}'
	output := output_from_json(&encoded) or { panic(err) }
	assert output.kind == .success && output.input_path == ['a\tb']
	assert *output.old_text[0].get() == 'old'
	assert output.str() == 'Edited a\tb successfully'
	round_trip := output.to_json()
	decoded := output_from_json(&round_trip) or { panic(err) }
	assert decoded.new_text == 'new' && decoded.diff == '@@'
	error_value := error_output('cannot edit')
	assert error_value.to_json() == '{"error":"cannot edit"}'
	assert error_value.str() == 'cannot edit\nNo edits were made.'
	partial := SessionOutput{ kind: .error, input_path: ['file'], error_message: 'stopped', diff: '-a\n+b' }
	assert partial.str() == 'stopped\nEdited file:\n\n```diff\n-a\n+b\n```'
	no_change := SessionOutput{ kind: .success, input_path: ['a'], old_text: [arc.new('x')], new_text: 'x' }
	assert tool_result(no_change) == 'No edits were made.'
	bad := '{}'
	if _ := output_from_json(&bad) {
		assert false
	} else {
		assert err.msg() == 'invalid edit session output'
	}
}

fn test_output_variants_ignore_unrelated_fields_and_preserve_null_rules() {
	with_other_error := '{"input_path":"a","old_text":"old","new_text":"new","error":5}'
	assert (output_from_json(&with_other_error) or { panic(err) }).kind == .success
	error_alias := '{"error":"failed","original_path":"ignored","old_text":5}'
	value := output_from_json(&error_alias) or { panic(err) }
	assert value.kind == .error && value.input_path.len == 0
	null_path := '{"error":"failed","input_path":null}'
	assert (output_from_json(&null_path) or { panic(err) }).input_path.len == 0
	null_diff := '{"error":"failed","diff":null}'
	if _ := output_from_json(&null_diff) {
		assert false
	} else {
		assert err.msg().contains('diff')
	}
	duplicate_alias := '{"input_path":"a","original_path":"b","old_text":"old","new_text":"new"}'
	if _ := output_from_json(&duplicate_alias) {
		assert false
	} else {
		assert err.msg() == 'invalid edit session output'
	}
}

struct PathInput {
	path string
}

fn extract_fixture_path(raw &string) !string { return json2.decode[PathInput](*raw)!.path }

fn title_fixture(context &EditSessionContext, path string, mut host TestHost) string {
	fallback := 'Edit file'
	return context.initial_title_from_path(&path, &fallback, mut host)
}

fn partial_title_fixture(context &EditSessionContext, raw string, mut host TestHost) string {
	fallback := 'Edit file'
	return initial_title_from_partial_path(context, &raw, extract_fixture_path, &fallback, mut host)
}

fn path_fixture(mode Mode, path string, project &native.Entity, mut host TestHost) !ProjectPath {
	return resolve_path(mode, &path, project, mut host)
}

fn write_fixture(mut session EditSession, content string, mut host TestHost) ! {
	session.finalize_write(&content, mut host)!
}

fn test_titles_unicode_trim_and_replay() {
	mut host := make_host('a')
	context, thread_owner := fixture_context(&host)
	assert thread_owner.id() == 2
	host.short_path = 'project/file.txt'
	assert title_fixture(context.get(), '/root/file.txt', mut host) == 'project/file.txt'
	assert title_fixture(context.get(), '', mut host) == 'Edit file'
	assert partial_title_fixture(context.get(), '{"path":"\u3000/root/file.txt\u00a0"}', mut host) == 'project/file.txt'
	assert partial_title_fixture(context.get(), '{"path":"\u3000\u0085"}', mut host) == 'Edit file'
	assert partial_title_fixture(context.get(), '{broken', mut host) == 'Edit file'
	context.get().replay_output(SessionOutput{ kind: .success, input_path: ['file'], old_text: [arc.new('old')], new_text: 'new' }, fixture_entity(5, &host.entity_releases), mut host) or { panic(err) }
	context.get().replay_output(error_output('failed'), fixture_entity(5, &host.entity_releases), mut host) or { panic(err) }
	assert host.replays == ['file:old=>new']
}

fn test_agent_location_skips_subagents_and_expired_threads() {
	mut host := make_host('a')
	context, mut thread_owner := fixture_context(&host)
	assert thread_owner.id() == 2
	buffer := host.buffer[0].clone()
	context.get().set_agent_location(buffer.downgrade(), Anchor{ offset: 1 }, mut host)
	assert host.locations.len == 1
	host.subagent = true
	context.get().set_agent_location(buffer.downgrade(), Anchor{}, mut host)
	assert host.locations.len == 1
	thread_owner.release()
	host.subagent = false
	context.get().set_agent_location(buffer.downgrade(), Anchor{}, mut host)
	assert host.locations.len == 1
}

fn test_project_path_validation_and_creation() {
	mut host := make_host('a')
	context, thread_owner := fixture_context(&host)
	assert thread_owner.id() == 2
	project := context.get().project.clone()
	assert (path_fixture(.edit, '/root/file.txt', &project, mut host) or { panic(err) }).path == 'file.txt'
	assert (path_fixture(.write, '/root/new.txt', &project, mut host) or { panic(err) }).path == 'new.txt'
	// RelPath accepts embedded NUL bytes; pre-auth validation must not add a
	// filesystem restriction absent from the source's relative-path conversion.
	assert (path_fixture(.write, '/root/a\x00b', &project, mut host) or { panic(err) }).path == 'a\x00b'
	if _ := path_fixture(.edit, '/root/missing', &project, mut host) {
		assert false
	} else {
		assert err.msg() == "Can't edit file: path not found"
	}
	if _ := path_fixture(.edit, '/root', &project, mut host) {
		assert false
	} else {
		assert err.msg() == "Can't edit file: path is a directory"
	}
	if _ := path_fixture(.write, '/root', &project, mut host) {
		assert false
	} else {
		assert err.msg() == "Can't write to file: path is a directory"
	}
	if _ := path_fixture(.write, '/absent/new', &project, mut host) {
		assert false
	} else {
		assert err.msg() == "Can't create file: parent directory doesn't exist"
	}
	if _ := path_fixture(.write, '/root/file.txt/new', &project, mut host) {
		assert false
	} else {
		assert err.msg() == "Can't create file: parent is not a directory"
	}
	if _ := path_fixture(.write, '/root/..', &project, mut host) {
		assert false
	} else {
		assert err.msg() == "Can't create file: invalid filename"
	}
}

fn test_global_skill_remote_path_style_and_pre_authorization_failure() {
	mut host := make_host('a')
	context, thread_owner := fixture_context(&host)
	assert thread_owner.id() == 2
	host.global_path = 'C:\\skills\\new.md'
	host.global_style = .windows
	host.directories['C:\\skills'] = true
	mut global := resolve_global_skill_path_for_edit_session(.write, 'skill/new.md', context.clone())
	assert (global.poll(mut host) or { panic(err) }) == .ready
	assert (take_global_path(global) or { panic(err) }) == ['C:\\skills\\new.md']
	assert 'parent:windows' in host.trace && 'parent:unix' !in host.trace
	mut invalid := new_session('skill/new.md', .edit, 'edit_file', context.clone(), fixture_entity(5, &host.entity_releases))
	if _ := invalid.poll(mut host) {
		assert false
	} else {
		assert err.msg() == "Can't edit file: path not found"
	}
	assert host.started['authorize'] == 0 && host.started['open'] == 0
	assert invalid.request.len == 0 && invalid.global.len == 0
}

fn resolve_manual_fixture(mode Mode) {
	mut host := make_host('a')
	context, thread_owner := fixture_context(&host)
	assert thread_owner.id() == 2
	host.delays['prompt'] = 1
	mut task := resolve_dirty_buffer(host.buffer[0].clone(), mode, context, fixture_entity(5, &host.entity_releases))
	assert (task.poll(mut host) or { panic(err) }) == .pending
	assert host.request_releases.load() == 0
	host.emit_clean_event(.saved)
	if mode == .edit {
		assert (task.poll(mut host) or { panic(err) }) == .ready
		assert host.permissions[0].id == 'save' && host.permissions[0].allow_once
	} else {
		if _ := task.poll(mut host) {
			assert false
		} else {
			assert err.msg().contains('file overwrite was cancelled to preserve them')
		}
		assert host.permissions[0].id == 'keep' && !host.permissions[0].allow_once
	}
	assert host.started['save'] == 0 && host.started['reload'] == 0
	assert host.request_releases.load() == 1 && host.subscription_releases.load() == 1
}

fn test_dirty_manual_resolution_has_priority_over_ready_prompt() {
	resolve_manual_fixture(.edit)
	resolve_manual_fixture(.write)
}

fn clean_event_fixture(event CleanBufferEvent) {
	mut host := make_host('unsaved')
	context, thread_owner := fixture_context(&host)
	assert thread_owner.id() == 2
	host.delays['prompt'] = 20
	mut task := resolve_dirty_buffer(host.buffer[0].clone(), .edit, context, fixture_entity(5, &host.entity_releases))
	assert (task.poll(mut host) or { panic(err) }) == .pending
	host.emit_clean_event(.other)
	assert host.buffer_state_reads == 0 && !task.signal.resolved()
	host.dirty = true
	host.emit_clean_event(event)
	assert host.buffer_state_reads == 1 && !task.signal.resolved()
	assert (task.poll(mut host) or { panic(err) }) == .pending
	host.dirty = false
	host.emit_clean_event(event)
	assert host.buffer_state_reads == 2 && task.signal.resolved()
	// A later qualifying event must not re-send through the taken sender.
	// Reset only the receiver's test flag to observe a second send distinctly.
	task.signal.ready.store(false)
	host.emit_clean_event(event)
	assert host.buffer_state_reads == 3 && !task.signal.resolved()
	task.signal.ready.store(true)
	assert (task.poll(mut host) or { panic(err) }) == .ready
	assert host.permissions.len == 1 && host.permissions[0].id == 'save'
	assert host.clean_sender_count() == 0 && host.subscription_releases.load() == 1
}

fn test_dirty_subscription_filters_events_checks_clean_state_and_sends_once() {
	clean_event_fixture(.saved)
	clean_event_fixture(.reloaded)
	clean_event_fixture(.dirty_changed)
}

fn cancelled_sender_fixture(mode Mode) {
	mut host := make_host('unsaved')
	host.dirty = true
	context, thread_owner := fixture_context(&host)
	assert thread_owner.id() == 2
	host.delays['prompt'] = 1
	mut task := resolve_dirty_buffer(host.buffer[0].clone(), mode, context, fixture_entity(5, &host.entity_releases))
	assert (task.poll(mut host) or { panic(err) }) == .pending
	assert !task.signal.resolved() && host.clean_sender_count() == 1
	// The buffer callback can be destroyed while its subscription guard lives.
	// Its unsent sender cancellation wins even though the prompt is now ready.
	cancel_clean_subscription(&host.clean_subscriptions[0])
	assert task.signal.resolved() && host.clean_sender_count() == 0
	assert host.subscription_releases.load() == 0
	if mode == .edit {
		assert (task.poll(mut host) or { panic(err) }) == .ready
		assert host.permissions[0].id == 'save' && host.permissions[0].allow_once
	} else {
		if _ := task.poll(mut host) {
			assert false
		} else {
			assert err.msg().contains('file overwrite was cancelled to preserve them')
		}
		assert host.permissions[0].id == 'keep' && !host.permissions[0].allow_once
	}
	assert host.permissions.len == 1 && host.buffer_state_reads == 0
	assert host.started['save'] == 0 && host.started['reload'] == 0
	assert host.request_releases.load() == 1 && host.subscription_releases.load() == 1
}

fn test_dirty_sender_cancellation_completes_biased_receiver() {
	cancelled_sender_fixture(.edit)
	cancelled_sender_fixture(.write)
}

fn test_dirty_task_cancellation_drops_subscription_sender_and_prompt() {
	mut host := make_host('unsaved')
	context, thread_owner := fixture_context(&host)
	assert thread_owner.id() == 2
	host.delays['prompt'] = 1
	mut task := resolve_dirty_buffer(host.buffer[0].clone(), .edit, context, fixture_entity(5, &host.entity_releases))
	assert (task.poll(mut host) or { panic(err) }) == .pending
	assert !task.signal.resolved() && host.clean_sender_count() == 1
	task.cancel()
	assert task.signal.resolved() && host.clean_sender_count() == 0
	assert host.request_releases.load() == 1 && host.subscription_releases.load() == 1
	assert (task.poll(mut host) or { panic(err) }) == .ready && host.permissions.len == 0
	task.cancel()
	assert host.request_releases.load() == 1 && host.subscription_releases.load() == 1
}

fn dirty_decision_fixture(decision DirtyDecision, fail bool) {
	mut host := make_host('unsaved')
	host.disk_text = 'disk'
	host.dirty = true
	host.decision = decision
	if fail { host.failures[if decision == .save { 'save' } else { 'reload' }] = 'native failure' }
	context, thread_owner := fixture_context(&host)
	assert thread_owner.id() == 2
	mut task := resolve_dirty_buffer(host.buffer[0].clone(), .write, context, fixture_entity(5, &host.entity_releases))
	if fail || decision == .keep {
		if _ := task.poll(mut host) {
			assert false
		} else {
			if fail {
				assert err.msg() == if decision == .save {
					'Failed to save buffer: native failure'
				} else {
					'Failed to discard unsaved changes: native failure'
				}
			} else {
				assert err.msg().contains('user chose to keep')
				assert host.contents.len == 1
			}
		}
	} else {
		assert (task.poll(mut host) or { panic(err) }) == .ready
		assert !host.dirty
		if decision == .discard {
			assert host.text == 'disk'
		} else {
			assert host.disk_text == 'unsaved'
		}
	}
	assert host.subscription_releases.load() == 1
	assert host.request_releases.load() == if decision == .keep { 1 } else { 2 }
}

fn test_dirty_save_discard_keep_and_native_errors() {
	dirty_decision_fixture(.save, false)
	dirty_decision_fixture(.discard, false)
	dirty_decision_fixture(.keep, false)
	dirty_decision_fixture(.save, true)
	dirty_decision_fixture(.discard, true)
}

fn test_disk_changed_check_precedes_dirty_buffer_save() {
	mut host := make_host('unsaved')
	host.dirty = true
	host.read_time = host.mtime
	context, thread_owner := fixture_context(&host)
	assert thread_owner.id() == 2
	mut task := ensure_buffer_saved(host.buffer[0].clone(), '/root/file.txt', .edit, context.clone(), fixture_entity(5, &host.entity_releases))
	assert (task.poll(mut host) or { panic(err) }) == .ready
	assert !(take_changed(task) or { panic(err) })
	assert host.mtime == 3
	mut changed := ensure_buffer_saved(host.buffer[0].clone(), '/root/file.txt', .edit, context.clone(), fixture_entity(5, &host.entity_releases))
	assert (changed.poll(mut host) or { panic(err) }) == .ready
	assert take_changed(changed) or { panic(err) }
	host.has_read_time = false
	mut unknown := ensure_buffer_saved(host.buffer[0].clone(), '/root/file.txt', .edit, context.clone(), fixture_entity(5, &host.entity_releases))
	assert (unknown.poll(mut host) or { panic(err) }) == .ready
	assert !(take_changed(unknown) or { panic(err) })
}

fn test_save_logs_format_and_save_errors_then_records_edit() {
	mut host := make_host('a')
	context, thread_owner := fixture_context(&host)
	assert thread_owner.id() == 2
	host.format_enabled = true
	host.failures['format'] = 'format unavailable'
	host.failures['save'] = 'disk unavailable'
	mut task := save_after_edit(context, host.buffer[0].clone())
	assert task.poll(mut host) == .ready
	assert host.trace == ['begin:format', 'error:format unavailable', 'begin:save',
		'error:disk unavailable', 'log:edited']
	assert host.request_releases.load() == 2
}

fn test_new_session_waits_for_authorization_and_cancels_native_work() {
	mut host := make_host('a')
	context, thread_owner := fixture_context(&host)
	assert thread_owner.id() == 2
	host.delays['authorize'] = 1
	host.delays['text'] = 1
	mut task := new_session('/root/file.txt', .edit, 'edit_file', context, fixture_entity(5, &host.entity_releases))
	assert (task.poll(mut host) or { panic(err) }) == .pending
	assert host.started['open'] == 0
	assert (task.poll(mut host) or { panic(err) }) == .pending
	assert host.started['open'] == 1 && host.started['text'] == 1
	assert host.guard_releases.load() == 0
	task.cancel()
	assert host.request_releases.load() == 4
	assert host.guard_releases.load() == 1
	assert task.buffer.len == 0 && task.diff_entity.len == 0
}

fn test_streamed_write_replaces_then_appends_in_single_effect_cycles() {
	mut host := make_host('old')
	mut session := open_session(mut host, .write)
	first := 'new'
	session.process_write(&first, mut host) or { panic(err) }
	assert host.text == 'new'
	second := 'new text'
	session.process_write(&second, mut host) or { panic(err) }
	session.finalize_write(&second, mut host) or { panic(err) }
	assert host.text == 'new text' && !host.effect_open.load()
	assert host.trace.filter(it == 'effect').len == 2
	assert host.trace.filter(it == 'log:edited').len == 2
	event := fixture_entity(5, &host.entity_releases)
	if _ := session.process_edit(none, &event, mut host) {
		assert false
	} else {
		assert err.msg() == 'Cannot apply partial edits on a write session'
	}
}

fn test_empty_write_has_no_parser_events_and_edit_mode_rejects_write() {
	mut host := make_host('old')
	mut session := open_session(mut host, .write)
	write_fixture(mut session, '', mut host) or { panic(err) }
	assert host.text == 'old'
	mut edit := open_session(mut host, .edit)
	if _ := write_fixture(mut edit, 'a', mut host) {
		assert false
	} else {
		assert err.msg() == 'Cannot finalize a write on an edit session'
	}
	if _ := edit.process_write(none, mut host) {
		assert false
	} else {
		assert err.msg() == 'Cannot apply partial content on an edit session'
	}
}

fn test_character_operations_use_utf8_bytes_and_keep_anchor_bias() {
	mut host := make_host('aéz')
	context, thread_owner := fixture_context(&host)
	assert thread_owner.id() == 2
	buffer := host.buffer[0].clone()
	snapshot := host.buffer_snapshot(&buffer)
	operations := [diff.CharOperation{ kind: .keep, bytes: 1 },
		diff.CharOperation{ kind: .delete, bytes: 2 },
		diff.CharOperation{ kind: .insert, text: '雪' }, diff.CharOperation{ kind: .keep, bytes: 1 }]
	assert apply_char_operations(&operations, &buffer, &snapshot, 0, &context.get().action_log, mut host) == 4
	assert host.text == 'a雪z'
	assert host.trace == ['effect', 'start', 'edit', 'end:agent', 'log:edited']
}

fn finalized_edit_fixture(original string, old_text string, new_text string, expected string) {
	mut host := make_host(original)
	mut session := open_session(mut host, .edit)
	event := fixture_entity(5, &host.entity_releases)
	session.finalize_edit([parser.Edit{ old_text: old_text, new_text: new_text }], &event, mut host) or { panic(err) }
	assert host.text == expected
	assert '/root/file.txt:1' in host.locations
}

fn test_exact_midline_fuzzy_indentation_and_trailing_newline() {
	finalized_edit_fixture('    value = old;\n', 'old', 'new', '    value = new;\n')
	finalized_edit_fixture('    alpha\n        beta\n', 'alpha\n    beta', 'gamma\n    delta', '    gamma\n        delta\n')
	finalized_edit_fixture('old\nnext\n', 'old', 'new\n', 'new\nnext\n')
}

fn test_partial_edits_reveal_then_finalize_and_refresh_snapshot() {
	mut host := make_host('alpha\nbeta\n')
	mut session := open_session(mut host, .edit)
	event := fixture_entity(5, &host.entity_releases)
	partial := [parser.PartialEdit{ old_text: 'alpha\nb' }]
	session.process_edit(&partial, &event, mut host) or { panic(err) }
	assert host.reveals.len > 0
	session.finalize_edit([
		parser.Edit{ old_text: 'alpha\nbeta', new_text: 'changed\nbeta' },
		parser.Edit{ old_text: 'beta', new_text: 'next' },
	], &event, mut host) or { panic(err) }
	assert host.text == 'changed\nnext\n'
	assert '/root/file.txt:2' in host.locations
}

fn test_final_new_text_event_consumes_unmatched_old_text_state() {
	mut host := make_host('alpha')
	context, thread_owner := fixture_context(&host)
	assert thread_owner.id() == 2
	buffer := host.buffer[0].clone()
	diff_owner := fixture_entity(50, &host.entity_releases)
	event_owner := fixture_entity(5, &host.entity_releases)
	path := '/root/file.txt'
	mut pipeline := EditPipeline{}
	pipeline.ensure_resolving_old_text(&buffer, mut host)
	assert pipeline.matcher.len == 1
	event := parser.EditEvent{ kind: .new_text, done: true, chunk: 'ignored' }
	pipeline.process_event(&event, &buffer, &diff_owner, &path, context.get(), &event_owner, mut host) or { panic(err) }
	assert pipeline.matcher.len == 0 && pipeline.streaming.len == 0
	assert host.text == 'alpha'
}

fn test_match_errors_report_disk_changes_and_ambiguous_lines() {
	snapshot := Snapshot{ text: 'one\ntwo\nthree' }
	if _ := extract_match(fuzzy.SearchMatches{}, &snapshot, 3, true) {
		assert false
	} else {
		assert err.msg().contains('index 3') && err.msg().contains('changed on disk')
	}
	if _ := extract_match(fuzzy.SearchMatches{}, &snapshot, 0, false) {
		assert false
	} else {
		assert !err.msg().contains('changed on disk')
	}
	matches := fuzzy.SearchMatches{
		kind:    .fuzzy
		matches: [
			fuzzy.SearchMatch{ range: fuzzy.ByteRange{ start: 0, end: 3 } },
			fuzzy.SearchMatch{ range: fuzzy.ByteRange{ start: 8, end: 13 } },
		]
	}
	if _ := extract_match(matches, &snapshot, 2, false) {
		assert false
	} else {
		assert err.msg().contains('lines: 1, 3')
	}
}

fn completed_output(mut task RunSessionTask, mut host TestHost) {
	assert (task.poll(mut host) or { panic(err) }) == .ready
}

fn test_run_success_saves_formats_exports_diff_and_finalizes_guard() {
	mut host := make_host('old')
	mut session := open_session(mut host, .write)
	weak_diff := session.diff.downgrade()
	weak_project := session.context.get().project.downgrade()
	write_fixture(mut session, 'changed', mut host) or { panic(err) }
	host.format_enabled = true
	host.format_text = ['formatted']
	host.delays['save'] = 1
	mut run := run_session(SessionCompleted{ session: [session] }, fixture_entity(5, &host.entity_releases))
	assert (run.poll(mut host) or { panic(err) }) == .pending
	assert host.guard_releases.load() == 0 && host.started['diff'] == 0
	completed_output(mut run, mut host)
	output := take_output(run) or { panic(err) }
	assert output.kind == .success && output.new_text == 'formatted'
	assert *output.old_text[0].get() == 'old' && output.diff.contains('+formatted')
	assert host.disk_text == 'formatted' && host.guard_releases.load() == 1
	host.diffs = []native.Entity{}
	assert weak_diff.upgrade() == none
	assert weak_project.upgrade() == none
}

fn failed_session_fixture(changed bool) {
	mut host := make_host('old')
	mut session := open_session(mut host, .write)
	if changed { write_fixture(mut session, 'partial', mut host) or { panic(err) } }
	mut run := run_session(SessionFailed{ error_message: 'interrupted', session: [session] }, fixture_entity(5, &host.entity_releases))
	completed_output(mut run, mut host)
	output := take_output(run) or { panic(err) }
	assert output.kind == .error && output.error_message == 'interrupted'
	assert output.input_path == ['/root/file.txt']
	assert (output.diff != '') == changed
	assert host.contents.len == if changed { 0 } else { 1 }
	assert host.started['save'] == 1 && host.guard_releases.load() == 1
}

fn test_run_failed_with_partial_edits_empty_diff_and_without_session() {
	failed_session_fixture(true)
	failed_session_fixture(false)
	mut host := make_host('old')
	mut run := run_session(SessionFailed{ error_message: 'invalid request' }, fixture_entity(5, &host.entity_releases))
	completed_output(mut run, mut host)
	output := take_output(run) or { panic(err) }
	assert output.kind == .error && output.input_path.len == 0 && output.diff == ''
	assert host.contents == ['invalid request'] && host.started['save'] == 0
}
