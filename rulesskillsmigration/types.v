// SPDX-License-Identifier: GPL-3.0-or-later
module rulesskillsmigration

import sync.arc

pub const migration_done_key = 'rules_to_skills_migration_done'
pub const migration_result_key = 'rules_to_skills_migration_result'
pub const placeholder_description = '(no description)'
pub const max_slug_suffix = 1000

pub struct MigrationResult implements Owned, IClone {
pub mut:
	skill_names         []string
	agents_md_names     []string
	customized_builtins []string
}

pub fn (result &MigrationResult) clone() MigrationResult {
	return MigrationResult{ skill_names: result.skill_names.clone(), agents_md_names: result.agents_md_names.clone(), customized_builtins: result.customized_builtins.clone() }
}

pub fn (result &MigrationResult) is_empty() bool {
	return result.skill_names.len == 0 && result.agents_md_names.len == 0 && result.customized_builtins.len == 0
}

pub enum PromptKind {
	user
	builtin
}

pub struct PromptId implements Owned, IClone {
pub:
	kind       PromptKind
	user_id    string
	builtin_id int
}

pub fn (id &PromptId) clone() PromptId {
	return PromptId{ kind: id.kind, user_id: id.user_id.clone(), builtin_id: id.builtin_id }
}

pub struct PromptMetadata implements Owned {
pub:
	id         PromptId
	title      ?string
	is_default bool
}

pub struct BuiltinPrompt implements Owned {
pub:
	id              int
	title           string
	default_content string
}

pub struct Rule implements Owned {
pub:
	id    PromptId
	title string
}

pub struct RuleText implements Owned {
pub:
	title string
	body  string
}

pub enum EntryKind {
	customized_builtin
	default_user_rule
}

pub struct MigrationEntry implements Owned {
pub:
	title string
	body  string
	kind  EntryKind
}

pub struct ExistingSkillContents implements Owned {
pub mut:
	files  map[string]bool
	bodies map[string]bool
}

pub struct KvpValue implements Owned {
pub:
	found bool
	value string
}

pub struct Paths implements Owned {
pub:
	skills_dir     string
	agents_md_path string
	prompts_dir    string
}

pub struct NativeLease implements Owned, Drop {
pub:
	id      u64
	release fn (u64) @[required]
mut:
	released bool
}

fn (mut lease NativeLease) drop() {
	if lease.released { return }
	lease.released = true
	lease.release(lease.id)
}

pub struct NativeHandle implements Owned, IClone, Drop {
mut:
	owner arc.Arc[NativeLease] @[required]
}

pub fn native_handle(id u64, release fn (u64)) NativeHandle {
	return NativeHandle{ owner: arc.new(NativeLease{ id: id, release: release }) }
}

pub fn (handle &NativeHandle) clone() NativeHandle {
	return NativeHandle{ owner: handle.owner.clone() }
}

pub fn (handle &NativeHandle) id() u64 { return handle.owner.get().id }

pub fn (handle &'a NativeHandle) lease['a]() &'a NativeLease { return handle.owner.get() }

pub fn (mut handle NativeHandle) drop() { handle.owner.drop() }

pub struct NativeWeak implements Owned, IClone, Drop {
mut:
	owner arc.Weak[NativeLease] @[required]
}

pub fn (handle &NativeHandle) downgrade() NativeWeak {
	return NativeWeak{ owner: handle.owner.downgrade() }
}

pub fn (weak &NativeWeak) clone() NativeWeak { return NativeWeak{ owner: weak.owner.clone() } }

pub fn (weak &NativeWeak) upgrade() ?NativeHandle {
	return NativeHandle{ owner: weak.owner.upgrade() or { return none } }
}

pub fn (mut weak NativeWeak) drop() { weak.owner.drop() }

pub enum LogLevel {
	info
	warning
	error
}

pub enum IoKind {
	load_store
	read_dir
	next_entry
	load_file
	load_prompt
	is_dir
	create_dir
	write_file
	write_kvp
}

pub enum PollState {
	pending
	ready
	failed
	cancelled
}

pub struct IoRequest implements Owned, Drop {
pub mut:
	kind   IoKind
	path   string
	key    string
	text   string
	prompt PromptId
	owners []NativeHandle
mut:
	dropped bool
}

pub fn (mut request IoRequest) drop() {
	if request.dropped { return }
	request.dropped = true
	for request.owners.len > 0 {
		mut owner := request.owners.pop()
		owner.drop()
	}

	request.owners = []NativeHandle{}
	request.path = ''
	request.key = ''
	request.text = ''
	request.prompt = PromptId{}
}

pub struct IoJob implements Owned, Drop {
pub:
	kind IoKind
mut:
	native NativeHandle @[required]
}

pub fn io_job(native NativeHandle, kind IoKind) IoJob { return IoJob{ native: native, kind: kind } }

pub fn (mut job IoJob) drop() { job.native.drop() }

pub struct IoReply implements Owned, Drop {
pub mut:
	state   PollState
	boolean bool
	end     bool
	text    string
	failure string
	handles []NativeHandle
mut:
	dropped bool
}

pub fn (mut reply IoReply) drop() {
	if reply.dropped { return }
	reply.dropped = true
	for reply.handles.len > 0 {
		mut handle := reply.handles.pop()
		handle.drop()
	}

	reply.handles = []NativeHandle{}
	reply.text = ''
	reply.failure = ''
}

pub struct MigrationPoll implements Owned, Drop {
pub:
	state PollState
pub mut:
	values []MigrationResult
	errors []string
mut:
	dropped bool
}

pub fn (mut result MigrationPoll) drop() {
	if result.dropped { return }
	result.dropped = true
	result.values = []MigrationResult{}
	result.errors = []string{}
}

pub fn (mut result MigrationPoll) take() !MigrationResult {
	if result.state == .failed { return error(result.errors[0].clone()) }
	if result.state != .ready || result.values.len != 1 {
		return error('migration result is not ready')
	}
	return result.values.pop()
}

// Required native/sibling services. I/O requests own every retained argument and
// native lease. The adapter supplies operations, not the migration algorithm.
pub interface NativeApi {
	read_kvp(runtime &NativeHandle, kvp &NativeHandle, key &string) !KvpValue
	begin_io(runtime &NativeHandle, request IoRequest) IoJob
	poll_io(runtime &NativeHandle, job &NativeHandle, kind IoKind) IoReply
	metadata(runtime &NativeHandle, store &NativeHandle) []PromptMetadata
	builtins(runtime &NativeHandle) []BuiltinPrompt
	parse_skill_body(runtime &NativeHandle, file &string) !string
	encode_result(runtime &NativeHandle, result &MigrationResult) !string
	decode_result(runtime &NativeHandle, text &string) !MigrationResult
	spawn_worker(runtime &NativeHandle, worker MigrationWorker) NativeHandle
	detach_and_log(runtime &NativeHandle, task MigrationTask)
	log(runtime &NativeHandle, level LogLevel, message &string)
}

pub struct Services implements Owned, Drop {
pub mut:
	paths Paths
mut:
	apis        []NativeApi
	runtime     NativeHandle @[required]
	fs          NativeHandle @[required]
	kvp         NativeHandle @[required]
	application NativeHandle @[required]
	dropped     bool
}

pub fn new_services(runtime NativeHandle, fs NativeHandle, kvp NativeHandle, application NativeHandle, paths Paths, api NativeApi) Services {
	return Services{ runtime: runtime, fs: fs, kvp: kvp, application: application, paths: paths, apis: [api] }
}

fn (mut services Services) drop() {
	if services.dropped { return }
	services.dropped = true
	services.application.drop()
	services.kvp.drop()
	services.fs.drop()
	services.runtime.drop()

	services.paths = Paths{}
	services.apis = []NativeApi{}
}

struct ProcessData {
mut:
	claimed bool
}

struct ProcessState implements Owned, Drop {
mut:
	services Services @[required]
	data     shared ProcessData
}

fn (mut process ProcessState) drop() { process.services.drop() }

pub struct MigrationProcess implements Owned, IClone, Drop {
mut:
	owner arc.Arc[ProcessState] @[required]
}

pub fn new_process(services Services) MigrationProcess {
	return MigrationProcess{ owner: arc.new(ProcessState{ services: services, data: ProcessData{} }) }
}

pub fn (process &MigrationProcess) clone() MigrationProcess {
	return MigrationProcess{ owner: process.owner.clone() }
}

pub fn (mut process MigrationProcess) drop() { process.owner.drop() }

fn (process &MigrationProcess) try_claim() bool {
	state := process.owner.get()
	lock state.data {
		if state.data.claimed { return false }
		state.data.claimed = true
		return true
	}
}

pub fn (process &MigrationProcess) claimed() bool {
	state := process.owner.get()
	rlock state.data {
		return state.data.claimed
	}
}

fn emit_log(services &Services, level LogLevel, message string) {
	mut owned_message := message
	services.api().log(&services.runtime, level, &owned_message)
	owned_message = ''
}

pub fn migration_result(process &MigrationProcess) ?MigrationResult {
	services := &process.owner.get().services
	stored := services.api().read_kvp(&services.runtime, &services.kvp, &migration_result_key) or {
		emit_log(services, .error, err.msg().clone())
		return none
	}
	if !stored.found { return none }
	return services.api().decode_result(&services.runtime, &stored.value) or {
		emit_log(services, .error, err.msg().clone())
		return none
	}
}

pub fn migration_done(process &MigrationProcess) bool {
	services := &process.owner.get().services
	stored := services.api().read_kvp(&services.runtime, &services.kvp, &migration_done_key) or {
		emit_log(services, .error, err.msg().clone())
		return false
	}
	return stored.found
}

pub fn migrate_rules_to_skills_if_needed(process &MigrationProcess) {
	services := &process.owner.get().services
	if migration_done(process) {
		emit_log(services, .info, 'Rules-to-skills migration already marked done; skipping startup migration')
		return
	}
	if !process.try_claim() {
		emit_log(services, .info, 'Rules-to-skills migration already running; skipping duplicate startup request')
		return
	}
	task := spawn_rules_to_skills_migration(process)
	services.api().detach_and_log(&services.runtime, task)
}

pub fn rerun_rules_to_skills_migration(process &MigrationProcess) MigrationTask {
	emit_log(&process.owner.get().services, .info, 'Forcing rules-to-skills migration rerun from command')
	return spawn_rules_to_skills_migration(process)
}

fn (services &'a Services) api['a]() &'a NativeApi { return &services.apis[0] }
