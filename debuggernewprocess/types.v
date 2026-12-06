// SPDX-License-Identifier: GPL-3.0-or-later
// crates/debugger_ui/src/new_process_modal.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module debuggernewprocess

import sync.arc

pub enum NativeKind {
	modal
	workspace
	panel
	project
	task_store
	languages
	picker
	attach_picker
	task_modal
	input
	focus
	subscription
	adapter
	locator
	buffer
}

pub struct Native implements Drop {
pub:
	id      u64
	kind    NativeKind
	release fn (NativeKind, u64) @[required]
}

@[markused]
pub fn (mut native Native) drop() { native.release(native.kind, native.id) }

pub fn own_native(id u64, kind NativeKind, release fn (NativeKind, u64)) arc.Arc[Native] {
	return arc.new(Native{ id: id, kind: kind, release: release })
}

pub enum NewProcessMode {
	task
	debug
	attach
	launch
}

pub fn (mode NewProcessMode) str() string {
	return match mode {
		.task { 'Run' }
		.debug { 'Debug' }
		.attach { 'Attach' }
		.launch { 'Launch' }
	}
}

pub enum DebugRequestKind {
	launch
	attach
}

pub struct DebugRequest implements IClone {
pub:
	kind       DebugRequestKind
	program    string
	cwd        []string
	args       []string
	env        map[string]string
	process_id ?u32
}

pub struct ZedDebugConfig implements IClone {
pub:
	adapter       string
	label         string
	request       DebugRequest
	stop_on_entry ?bool
}

pub struct DebugScenario implements IClone {
pub:
	adapter       string
	label         string
	configuration string
}

pub struct TaskContext implements IClone {
pub:
	cwd       []string
	variables map[string]string
}

pub struct TaskContexts {
pub:
	active           []TaskContext
	worktree         ?u64
	buffer           []arc.Arc[Native]
	active_buffer    []arc.Arc[Native]
	latest_selection ?int
	lsp_sources      []string
}

pub struct ScenarioContext implements IClone {
pub:
	task_context  TaskContext
	worktree_id   ?u64
	active_buffer []arc.Arc[Native]
}

pub enum SourceKind {
	user_input
	worktree
	abs_path
	lsp
	language
}

pub struct TaskSource implements IClone {
pub:
	kind          SourceKind
	worktree_id   u64
	directory     string
	path          string
	language_name string
}

pub struct LspGroup implements IClone {
pub:
	source TaskSource
	tasks  []ResolvedTask
}

pub struct ResolvedTask implements IClone {
pub:
	source   TaskSource
	label    string
	payload  string
	location ?int
}

pub struct ScenarioRecord implements IClone {
pub:
	source   []TaskSource
	scenario DebugScenario
	context  []ScenarioContext
}

pub struct Candidate implements IClone {
pub:
	source   []TaskSource
	language []string
	scenario DebugScenario
	context  []ScenarioContext
}

pub struct Match implements IClone {
pub:
	candidate_id int
	string_value string
	positions    []int
	score        f64
}

pub struct TaskTemplate implements IClone {
pub:
	label   string
	command string
	args    []string
	env     map[string]string
}

pub struct LanguageInfo implements IClone {
pub:
	name      string
	debuggers []string
}

pub struct ProjectInfo implements IClone {
pub:
	visible_worktrees int
	root_names        map[u64]string
	windows_paths     bool
}

// Typed ports for modules not yet available in V. The native future must retain
// the references transferred in Request until it completes or is cancelled.
pub enum Call {
	new_entity
	new_focus
	focus_handle
	adapter
	subscribe
	focus
	input_text
	set_input_text
	input_empty
	focus_next
	focus_previous
	panel
	task_store
	languages
	project
	task_picker
	toggle_modal
	refresh_picker
	tasks_loaded
	enumerate_adapters
	language_info
	buffer_debuggers
	adapter_language
	language_names
	inventory
	prefer_lsp
	project_info
	locators
	icon_path
	attach_update
	attach_matches
	telemetry
	start_session
	dispatch
	prompt_error
}

pub enum AsyncCall {
	task_contexts
	lsp_tasks
	inventory_tasks
	list_scenarios
	convert_config
	save_scenario
	go_definition
	locate_scenario
	fuzzy
}

pub struct Request implements Drop {
pub mut:
	call              Call
	async_call        AsyncCall
	kind              NativeKind
	entity            u64
	other_entity      u64
	text              string
	other             string
	flag              bool
	flag2             bool
	limit             int
	tab_index         int
	worktree          ?u64
	selection         ?int
	mode              NewProcessMode
	config            []ZedDebugConfig
	scenario          []DebugScenario
	template          []TaskTemplate
	context           []TaskContext
	contexts          []arc.Arc[TaskContexts]
	source            []TaskSource
	tasks             []ResolvedTask
	other_tasks       []ResolvedTask
	third_tasks       []ResolvedTask
	matches           []Match
	texts             []string
	retained          []arc.Arc[Native]
	weak              []arc.Weak[Native]
	dismiss_listeners []DismissListener
}

@[markused]
pub fn (mut request Request) drop() {
	request.text = ''
	request.other = ''
	request.config = []
	request.scenario = []
	request.template = []
	request.context = []
	request.contexts = []
	request.source = []
	request.tasks = []
	request.other_tasks = []
	request.third_tasks = []
	request.matches = []
	request.texts = []
	request.retained = []
	request.weak = []
	request.dismiss_listeners = []
}

pub struct Reply implements Drop {
pub mut:
	handles     []arc.Arc[Native]
	contexts    []arc.Arc[TaskContexts]
	text        string
	flag        bool
	number      int
	texts       []string
	language    []LanguageInfo
	project     []ProjectInfo
	pending     bool
	lsp_groups  []LspGroup
	tasks       []ResolvedTask
	other_tasks []ResolvedTask
	recent      []ScenarioRecord
	scenarios   []ScenarioRecord
	converted   []DebugScenario
	matches     []Match
}

pub struct Operation implements Drop {
pub:
	id      u64
	release fn (u64, bool) @[required]
pub mut:
	completed bool
mut:
	released bool
}

@[markused]
pub fn (mut operation Operation) drop() {
	if operation.released { return }
	operation.released = true
	operation.release(operation.id, !operation.completed)
}

pub interface Host {
mut:
	invoke(request Request) !Reply
	start(request Request) !Operation
	poll(operation &Operation) !Reply
	split_posix(command &string) ![]string
	home_dir() string
	lowercase_unicode(value &string) string
}

pub struct PlaceholderHost {}

pub fn (mut host PlaceholderHost) invoke(request Request) !Reply {
	return error('debuggernewprocess native ${request.call} is not connected')
}

pub fn (mut host PlaceholderHost) start(request Request) !Operation {
	return error('debuggernewprocess native future ${request.async_call} is not connected')
}

pub fn (mut host PlaceholderHost) poll(_ &Operation) !Reply {
	return error('debuggernewprocess native future poll is not connected')
}

pub fn (mut host PlaceholderHost) split_posix(_ &string) ![]string {
	return error('ShellKind::Posix.split is not connected')
}

pub fn (mut host PlaceholderHost) home_dir() string { panic('paths::home_dir is not connected') }

fn allocate(request Request, mut host Host) !arc.Arc[Native] {
	mut reply := host.invoke(request)!
	if reply.handles.len == 0 { return error('native adapter returned no owning entity lease') }
	return reply.handles.pop()
}

pub struct ConfigureMode {
pub mut:
	identity           arc.Arc[Native] @[required]
	program            arc.Arc[Native] @[required]
	cwd                arc.Arc[Native] @[required]
	stop_on_entry      bool
	save_to_debug_json bool
}

pub struct AttachMode {
pub mut:
	definition    ZedDebugConfig
	attach_picker arc.Arc[Native] @[required]
}

pub struct TaskMode {
pub:
	task_modal arc.Arc[Native] @[required]
}

pub struct DebugDelegate {
pub mut:
	identity                  arc.Arc[Native] @[required]
	task_store                arc.Arc[Native] @[required]
	candidates                []Candidate
	selected_index_value      int
	matches                   []Match
	prompt                    string
	debug_panel               arc.Weak[Native] @[required]
	task_contexts             []arc.Arc[TaskContexts]
	divider_index             ?int
	last_used_candidate_index ?int
}

pub struct NewProcessModal {
pub mut:
	identity       arc.Arc[Native]  @[required]
	workspace      arc.Weak[Native] @[required]
	debug_panel    arc.Weak[Native] @[required]
	mode           NewProcessMode
	debug_picker   DebugDelegate @[required]
	attach_mode    AttachMode    @[required]
	configure_mode ConfigureMode @[required]
	task_mode      TaskMode      @[required]
	debugger       []string
	subscriptions  []arc.Arc[Native]
}

pub struct UiContext {
pub mut:
	notifications int
	dismissed     int
	focused       u64
	logs          []string
	prompts       []string
	detached      []Work
	updates       []Update
	shown         []NewProcessModal
	windows       bool
	alt           bool
}

pub struct TextBuffer {
pub mut:
	text string
}

pub enum Action {
	cancel
	next
	previous
	activate_task
	activate_debug
	activate_attach
	activate_launch
	start
	save
	secondary_confirm
	confirm
	confirm_input
	open_debug_json
	select_adapter
	stop_on_entry
	tab
	tab_previous
}

pub struct Ui {
pub mut:
	kind           string
	id             string
	label          string
	placeholder    string
	styles         []string
	children       []Ui
	clicks         []Click
	actions        []Action
	retained       []arc.Arc[Native]
	selected       bool
	selected_index int
	disabled       bool
	tab_index      int
	positions      []int
	icon           string
	indicator      string
	tooltip        string
}

pub struct Click {
pub:
	action        Action
	target        arc.Weak[Native] @[required]
	text          string
	focus         []arc.Arc[Native]
	disabled      bool
	global_action bool
}

@[markused]
pub fn (mut reply Reply) drop() {
	reply.handles = []
	reply.contexts = []
	reply.text = ''
	reply.texts = []
	reply.language = []
	reply.project = []
	reply.lsp_groups = []
	reply.tasks = []
	reply.other_tasks = []
	reply.recent = []
	reply.scenarios = []
	reply.converted = []
	reply.matches = []
}

pub struct DismissListener {
pub:
	target arc.Weak[Native] @[required]
}

pub fn (listener &DismissListener) apply(mut modal NewProcessModal, mut cx UiContext) {
	mut owner := listener.target.upgrade() or { return }
	defer { owner.drop() }
	if owner.get().id == modal.identity.get().id { modal.child_dismissed(mut cx) }
}

pub fn (mut host PlaceholderHost) lowercase_unicode(_ &string) string {
	panic('Rust Unicode full lowercase mapping is not connected')
}
