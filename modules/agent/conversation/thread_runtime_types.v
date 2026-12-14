// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread

pub const unsettled_submission_reveal_delay_ms = i64(1000)
pub const data_retention_learn_more_url = 'https://support.claude.com/en/articles/15425996-data-retention-practices-for-mythos-class-models'

pub enum AcpThreadViewEvent {
	interacted
}

pub enum ToolCallLayout {
	standalone
	embedded
	floating
}

// thread_view.rs:876
pub fn (layout ToolCallLayout) id_str() string { return layout.str() }

pub enum ThreadControlsPositionKind {
	turn_end
	thread_bottom
}

pub struct ThreadControlsPosition implements IClone {
pub mut:
	kind               ThreadControlsPositionKind
	user_message_index ?int
	is_thread_bottom   bool
}

pub struct ThreadPending[T] {
pub:
	value ?T
}

pub struct ThreadViewOptions {
pub mut:
	root_thread_id               string
	thread                       &acpthread.AcpThread = &acpthread.AcpThread{}
	conversation                 &Conversation        = &Conversation{}
	connection                   &AgentConnection     = &AgentConnection{}
	server_view_id               string
	agent_icon                   string
	agent_icon_from_external_svg ?string
	agent_id                     string
	agent_display_name           string
	workspace                    string
	project_id                   string
	project_available            bool = true
	project_local                bool = true
	workspace_available          bool = true
	entry_view_state_id          string
	entry_view_state             EntryViewState
	config_options_view          bool
	mode_selector                bool
	model_selector               bool
	profile_selector             bool
	list_state                   ListState
	session_capabilities         SessionCapabilities
	resumed_without_history      bool
	code_span_resolver           AgentCodeSpanResolver
	thread_store                 ?ThreadStore
	initial_content              ?AgentInitialContent
	subscriptions                []string
	active_model_name            ?string
}

pub struct ThreadConstructorSettings implements IClone {
pub mut:
	message_editor_min_lines int = 1
	message_editor_max_lines int = 12
	windows                  bool
	config_options_handled   map[string]bool
}

pub struct ThreadHostRequest implements IClone {
pub mut:
	id        u64
	kind      string
	payload   map[string]string
	content   []acpthread.AcpContentBlock
	complete  bool
	cancelled bool
	result    string
	error     ?string
}

pub struct ThreadFeedbackState implements IClone {
pub mut:
	feedback        ?ThreadFeedback
	comments_editor ?&MessageEditor
}

pub enum ThreadFeedbackStage {
	thread_data
	submit
	complete
}

pub struct ThreadFeedbackOperation implements IClone {
pub mut:
	id                u64
	request_id        u64
	stage             ThreadFeedbackStage
	organization_id   ?string
	agent             string
	session_id        string
	parent_session_id ?string
	rating            string
	comments          ?string
	error             ?string
}

pub enum ThreadMarkdownStage {
	language
	buffer
	open
	complete
}

pub struct ThreadMarkdownOperation implements IClone {
pub mut:
	id         u64
	request_id u64
	stage      ThreadMarkdownStage
	workspace  string
	project_id string
	window_id  string
	title      string
	markdown   string
	buffer_id  string
	error      ?string
}

pub struct ThreadFileSnapshot implements IClone {
pub mut:
	path       string
	full_path  string
	path_style acpthread.PathStyle
}

pub struct ParsedCatNumberedCode implements IClone {
pub mut:
	code         string
	first_number u32
	line_count   int
}

pub struct FencedCodeBlock implements IClone {
pub mut:
	tag  string
	code string
}

pub struct NumberedCodeLine implements IClone {
pub mut:
	number u32
	text   string
}

pub struct CodeHighlight implements IClone {
pub mut:
	start     int
	end       int
	highlight string
}

pub struct CodeTextRun implements IClone {
pub mut:
	length int
	style  map[string]string
}

pub enum GeneratingSpinnerVariant {
	dots
	sand
	other
}

pub struct GeneratingSpinner implements IClone {
pub mut:
	variant GeneratingSpinnerVariant
}

pub struct GeneratingSpinnerElement implements IClone {
pub mut:
	variant GeneratingSpinnerVariant
}

pub struct CatNumberedCodeBlock {
pub mut:
	markdown       &acpthread.Markdown = &acpthread.Markdown{}
	parsed         ParsedCatNumberedCode
	markdown_style MarkdownStyle
	copy_button_id string
}

pub struct ThreadDraftResolution implements IClone {
pub mut:
	request_id u64
	generation u64
	ready      bool
	content    ?[]acpthread.AcpContentBlock
	failure    ?string
}

pub struct ThreadRuntimeContext {
pub mut:
	// Registry entries model GPUI weak upgrades. Release removes an identity;
	// a continuation must check the registry again after an external wait.
	parents                map[string]&ConversationView
	requests               map[u64]ThreadHostRequest
	feedback_operations    map[u64]ThreadFeedbackOperation
	markdown_operations    map[u64]ThreadMarkdownOperation
	link_operations        map[u64]ThreadLinkOperation
	link_workspaces        map[string]ThreadLinkWorkspace
	draft_resolutions      map[string]ThreadDraftResolution
	deferred_scroll        map[string]bool
	draft_generation       u64
	constructor_settings   ThreadConstructorSettings
	organization_id        ?string
	markdown_languages     map[u64]string
	markdown_parse_sources map[u64]string
	highlights             map[string][]CodeHighlight
	syntax_styles          map[string]map[string]string
	spinner_instances      map[string]GeneratingSpinner
}

pub fn (mut cx ViewContext) begin_thread_request(kind string, payload map[string]string) u64 {
	id := cx.allocate_task_id()
	cx.thread_runtime.requests[id] = ThreadHostRequest{ id: id, kind: kind.clone(), payload: payload.clone() }
	cx.effect(HostEffect{ kind: kind, task_id: id, payload: payload })
	return id
}

pub fn (mut cx ViewContext) complete_thread_request(id u64, result string, failure ?string) ! {
	mut request := cx.thread_runtime.requests[id] or { return error('Thread-view host request no longer exists') }
	if request.complete || request.cancelled {
		return error('Thread-view host request is stale or already complete')
	}
	request.complete = true
	request.result = result
	request.error = failure
	cx.thread_runtime.requests[id] = request
}

pub fn (cx &ViewContext) thread_request_result(id u64) !ThreadPending[string] {
	request := cx.thread_runtime.requests[id] or { return error('Thread-view host request no longer exists') }
	if request.cancelled { return error('Thread-view host request was cancelled') }
	if !request.complete { return ThreadPending[string]{} }
	if failure := request.error { return error(failure) }
	return ThreadPending[string]{ value: request.result.clone() }
}

pub fn (mut cx ViewContext) cancel_thread_request(id u64) {
	mut request := cx.thread_runtime.requests[id] or { return }
	if request.complete || request.cancelled { return }
	request.cancelled = true
	cx.thread_runtime.requests[id] = request
	cx.effect(HostEffect{ kind: 'cancel_thread_request', task_id: id })
}
