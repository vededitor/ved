// SPDX-License-Identifier: GPL-3.0-or-later
module nativeagent

pub const compact_command_name = 'compact'
pub const maximum_retry_jitter_fraction = f64(0.1)

pub enum ContentKind {
	text
	image
	audio
	resource_link
	resource
	unknown
}

pub enum Role {
	user
	assistant
}

pub struct Annotations implements IClone {
pub mut:
	audience ?[]Role
	priority ?f64
}

pub struct ContentSource implements IClone {
pub mut:
	kind     string
	uri      string
	path     string
	metadata map[string]string
}

pub struct ContentBlock implements IClone {
pub mut:
	kind          ContentKind
	text          string
	data          string
	mime_type     string
	has_mime_type bool
	uri           string
	name          string
	title         ?string
	description   ?string
	annotations   ?Annotations
	source        ?ContentSource
	metadata      map[string]string
	raw_json      string
	// Preserve the embedded-resource variant when validating prompt content.
	resource_kind string = 'text'
	mention_kind  string
}

pub struct McpResource implements IClone {
pub mut:
	uri       string
	mime_type ?string
	text      ?string
	blob      ?string
}

pub enum McpContentKind {
	text
	image
	audio
	resource
}

pub struct McpMessageContent implements IClone {
pub mut:
	kind        McpContentKind
	text        string
	data        string
	mime_type   string
	resource    McpResource
	annotations ?Annotations
}

pub struct Templates implements IClone {
pub mut:
	id     u64
	values map[string]string
}

pub struct TelemetryWorktreeSnapshot implements IClone {
pub mut:
	worktree_id u64
	root_path   string
	root_name   string
	repository  string
	metadata    map[string]string
}

pub struct ProjectSnapshot implements IClone {
pub mut:
	worktree_snapshots []TelemetryWorktreeSnapshot
	timestamp          string
}

pub struct RulesLoadingError implements IClone {
pub mut:
	message string
}

pub enum SkillsState {
	idle
	scanning
	watching
}

pub enum RetryActionKind {
	prompt
	mcp
	skill
	compact
}

pub struct NativeRetryAction implements IClone {
pub mut:
	kind        RetryActionKind
	content     []ContentBlock
	prompt_name string
	server_id   string
	arguments   map[string]string
	skill       ?Skill
}

pub struct NativeAgentConnection implements IClone {
pub mut:
	agent_id u64
}

pub enum TaskState {
	pending
	succeeded
	failed
	cancelled
}

pub struct TaskHandle implements IClone {
pub mut:
	id          u64
	state       TaskState
	error       ?string
	session_id  string
	thread_id   string
	stop_reason string
	text        string
}

pub struct HostRequest implements IClone {
pub mut:
	id         u64
	agent_id   u64
	project_id u64
	session_id string
	thread_id  string
	kind       string
	paths      []string
	content    []ContentBlock
	text       string
	payload    map[string]string
	delay_ms   i64
	generation u64
}

pub struct NativeEvent implements IClone {
pub mut:
	kind         string
	agent_id     u64
	project_id   u64
	session_id   string
	thread_id    string
	text         string
	content      []ContentBlock
	payload      map[string]string
	skill_issues []SkillLoadingIssue
}

@[heap]
pub struct NativeAgent {
pub mut:
	id                  u64
	sessions            map[string]Session
	pending_sessions    map[string]PendingSession
	projects            map[u64]ProjectState
	thread_store        ThreadStore
	templates           Templates
	models              LanguageModels
	sibling_thread_host ?u64
	fs_id               u64
	subscriptions       []string
	skills_state        SkillsState
	global_skills       []Skill
	catalog             CatalogState
	execution           ExecutionState
	protocol            ProtocolState
}

pub struct NativeContext {
pub mut:
	next_id         u64 = 1
	now_ms          i64
	now_timestamp   string
	agents          map[u64]&NativeAgent
	requests        []HostRequest
	events          []NativeEvent
	logs            []string
	errors          []string
	notifications   []u64
	tasks           map[u64]TaskHandle
	cancelled_tasks []u64
	catalog_host    CatalogHost
	execution_host  ExecutionHost
	protocol_host   ProtocolHost
}

pub fn (mut cx NativeContext) allocate_id() u64 {
	id := cx.next_id
	cx.next_id++
	return id
}

pub fn (mut cx NativeContext) request(input HostRequest) u64 {
	mut request := input.clone()
	if request.id == 0 { request.id = cx.allocate_id() }
	id := request.id
	cx.requests << request.clone()
	return id
}

pub fn (mut cx NativeContext) emit(event NativeEvent) { cx.events << event.clone() }

pub fn (mut cx NativeContext) notify(agent_id u64) { cx.notifications << agent_id }

pub fn (mut cx NativeContext) cancel_task(task_id u64) {
	if task_id != 0 { cx.cancelled_tasks << task_id }
}

pub fn (mut cx NativeContext) pending_task() TaskHandle {
	task := TaskHandle{ id: cx.allocate_id() }
	cx.tasks[task.id] = task.clone()
	return task
}

pub fn (mut cx NativeContext) ready_task() TaskHandle {
	task := TaskHandle{ id: cx.allocate_id(), state: .succeeded }
	cx.tasks[task.id] = task.clone()
	return task
}

pub fn (mut cx NativeContext) failed_task(message string) TaskHandle {
	task := TaskHandle{ id: cx.allocate_id(), state: .failed, error: message.clone() }
	cx.tasks[task.id] = task.clone()
	return task
}

pub fn (mut cx NativeContext) complete_task(task &TaskHandle) { cx.tasks[task.id] = task.clone() }

pub fn (cx &NativeContext) task(id u64) ?TaskHandle {
	if task := cx.tasks[id] { return task.clone() }
	return none
}

pub fn agent_handle(cx &NativeContext, id u64) !&NativeAgent {
	if agent := cx.agents[id] { return agent }
	return error('Native agent has been released')
}

pub fn (connection &NativeAgentConnection) agent(cx &NativeContext) !&NativeAgent {
	return agent_handle(cx, connection.agent_id)
}
