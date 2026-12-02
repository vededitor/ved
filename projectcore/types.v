// SPDX-License-Identifier: GPL-3.0-or-later
// Zed project.rs at 1ee5d079e0c70319134f3579db345be210b808bb, translated to V.
module projectcore

import sync.arc

pub const max_project_search_history_size = 500
pub const remote_server_project_id = u64(0)
pub const current_project_features = ['new-style-anchors']

pub struct Number implements Copy {
pub:
	present bool
	value   u64
}

pub struct Flag implements Copy {
pub:
	present bool
	value   bool
}

pub struct Text implements Owned, IClone {
pub:
	present bool
	value   string
}

pub fn some_number(value u64) Number { return Number{true, value} }

pub fn some_text(value string) Text { return Text{true, value} }

pub enum PathStyle {
	unix
	windows
}

pub enum Capability {
	read_write
	read_only
}

pub enum Role {
	member
	admin
	guest
	talker
	banned
}

pub enum ClientKind {
	local
	shared
	collab
}

pub enum RemoteKind {
	none
	ssh
	wsl
}

pub enum SearchInputKind {
	query
	include
	exclude
}

pub enum Service {
	project
	worktree
	buffer
	image
	lsp
	git
	task
	settings
	dap
	breakpoint
	bookmark
	context_server
	agent_server
	environment
	toolchain
	snippets
	language_registry
	client
	user_store
	filesystem
	node
	manifest
	prettier
	remote
	trusted_worktrees
	search
}

pub struct LocalProjectFlags implements Copy {
pub:
	init_worktree_trust  bool = true
	watch_global_configs bool = true
}

pub fn LocalProjectFlags.default() LocalProjectFlags { return LocalProjectFlags{} }

pub struct ProjectPath implements Owned, IClone {
pub:
	worktree_id u64
	path        string
}

pub struct ProtoProjectPath implements Owned, IClone {
pub:
	worktree_id u64
	path        string
}

pub struct SettingsLocation implements Owned, IClone {
pub:
	worktree_id u64
	path        string
}

pub struct Span implements Copy {
pub:
	start int
	end   int
}

pub struct Point implements Copy {
pub:
	row    u32
	column u32
}

pub struct PointRange implements Copy {
pub:
	start Point
	end   Point
}

pub struct File implements Owned, IClone {
pub:
	worktree_id u64
	path        string
	entry_id    Number
	private     bool
	historic    bool
}

pub struct Entry implements Owned, IClone {
pub:
	id       u64
	path     string
	is_dir   bool
	ignored  bool
	char_bag []u64
}

pub struct Worktree implements Owned, IClone {
pub:
	id                   u64
	native               []Native
	root_name            string
	abs_path             string
	visible              bool
	local                bool
	root_entry_id        Number
	root_is_file         bool
	path_style           PathStyle
	entries              []Entry
	ignored_paths        []string
	main_repository_path Text
}

pub struct Buffer implements Owned, IClone {
pub:
	id       u64
	native   []Native
	file     []File
	dirty    bool
	language Text
	text     string
	version  string
}

pub struct Transaction implements Owned, IClone {
pub:
	payload string
}

pub struct CreatedEntry implements Owned, IClone {
pub:
	included bool
	entry    Entry
}

pub struct WorktreePaths implements Owned, IClone {
pub:
	paths               []string
	main_worktree_paths []string
}

pub struct Collaborator implements Copy {
pub:
	peer_id    u64
	replica_id u16
	user_id    u64
	is_host    bool
	valid      bool = true
}

pub struct RemoteConnection implements Owned, IClone {
pub:
	kind            RemoteKind
	identity        string
	display_name    string
	has_wsl_interop bool
	path_style      PathStyle
	connection_type string
	platform        string
	os_version      string
	architecture    string
}

pub struct ClientState implements Copy {
pub mut:
	kind                ClientKind
	remote_id           u64
	replica_id          u16
	sharing_has_stopped bool
	host_reconnected    bool
	capability          Capability
}

pub struct SearchHistory implements Owned, IClone {
pub mut:
	values []string
}

pub fn (mut history SearchHistory) insert(query string) {
	history.values << query
	if history.values.len > max_project_search_history_size { history.values.delete(0) }
}

pub struct AgentLocation implements Owned, IClone {
pub:
	buffer    WeakNative
	buffer_id u64
	position  int
}

pub enum EventKind {
	language_server_added
	supplementary_language_server_added
	language_server_removed
	supplementary_language_server_removed
	language_server_log
	language_server_buffer_registered
	toggle_lsp_logs
	toast
	hide_toast
	language_server_prompt
	language_server_show_document
	language_not_found
	active_entry_changed
	activate_project_panel
	worktree_added
	worktree_order_changed
	worktree_removed
	worktree_updated_entries
	worktree_updated_root_repo_common_dir
	worktree_paths_changed
	disk_based_diagnostics_started
	disk_based_diagnostics_finished
	diagnostics_updated
	remote_id_changed
	disconnected_from_host
	disconnected_from_remote
	closed
	deleted_entry
	collaborator_updated
	collaborator_joined
	collaborator_left
	host_reshared
	reshared
	rejoined
	refresh_inlay_hints
	refresh_semantic_tokens
	refresh_code_lens
	refresh_document_colors
	refresh_document_links
	refresh_document_highlights
	refresh_folding_ranges
	refresh_document_symbols
	reveal_in_project_panel
	snippet_edit
	expanded_all_for_entry
	entry_renamed
	workspace_edit_applied
	agent_location_changed
	global_skills_changed
	buffer_edited
}

pub struct ToastLink implements Owned, IClone {
pub:
	label string
	url   string
}

pub struct Event implements Owned, IClone {
pub:
	kind           EventKind
	id             u64
	id2            u64
	id3            u64
	optional_id    Number
	text           string
	text2          string
	link           []ToastLink
	paths          []ProjectPath
	worktree_paths WorktreePaths
	transaction    Transaction
	project_path   ProjectPath
	bool_value     bool
	data           string
}

pub enum BufferMessageKind {
	operation
	language_server_update
	resync
}

pub struct OperationChunk implements Owned, IClone {
pub:
	operations []Operation
}

pub struct TaskOutcome implements Owned {
pub:
	error_text string
}

pub struct Operation implements Owned, IClone {
pub:
	payload string
}

pub struct BufferOrderedMessage implements Owned, IClone {
pub:
	kind               BufferMessageKind
	buffer_id          u64
	operation          Operation
	language_server_id u64
	name               Text
	message            string
}

pub struct DownloadingFile implements Owned, IClone {
pub mut:
	worktree_id      u64
	path             string
	destination_path string
	chunks           []u8
	total_size       u64
	file_id          Number
}

pub struct ModelsState implements Owned {
pub mut:
	buffers      []Native
	worktrees    []Native
	retain_count int
}

struct ModelsCore implements Owned, Drop {
	state shared ModelsState
}

pub struct Models implements Owned, IClone, Drop {
	core arc.Arc[ModelsCore]
}

pub struct RemotelyCreatedModelGuard implements Owned, Drop {
	core arc.Weak[ModelsCore]
}

struct DownloadState implements Owned {
mut:
	files []DownloadingFile
}

struct DownloadsCore implements Owned, Drop {
	state shared DownloadState
}

pub struct Downloads implements Owned, IClone, Drop {
	core arc.Arc[DownloadsCore]
}

pub struct Project implements Owned, Drop {
	host_api Host
mut:
	services                         map[string]Native
	released                         bool
	storage_dropped                  bool
	client_state                     ClientState
	remote_options                   []RemoteConnection
	remote_disconnected              bool
	active_entry_id                  Number
	collaborator_list                []Collaborator
	subscriptions                    []Native
	search_query_history             SearchHistory
	search_include_history           SearchHistory
	search_exclude_history           SearchHistory
	last_worktree_paths              WorktreePaths
	join_project_response_message_id u32
	retained_models                  Models
	downloads                        Downloads
	ordered_messages                 []BufferOrderedMessage
	needs_resync_with_host           bool
	buffers_needing_diff             []WeakNative
	diff_buffer_ids                  []u64
	agent_position                   []AgentLocation
pub mut:
	events []Event
}

pub struct ProjectOptions implements Owned {
pub:
	// Each input is a native Entity/Arc lease. Constructors clone retained handles.
	handles        []ServiceHandle
	environment    map[string]string
	flags          LocalProjectFlags
	remote_options []RemoteConnection
}

pub struct ServiceHandle implements Owned, IClone {
pub:
	service Service
	native  Native
}

pub struct JoinResponse implements Owned, IClone {
pub:
	project_id       u64
	message_id       u32
	role             Role
	replica_id       u16
	windows_paths    bool
	worktrees        []Worktree
	collaborators    []Collaborator
	language_servers []LanguageServerStatus
	capabilities     []ServerCapabilities
}

pub struct RejoinedProject implements Owned, IClone {
pub:
	worktrees        []Worktree
	collaborators    []Collaborator
	language_servers []LanguageServerStatus
	capabilities     []ServerCapabilities
}

pub struct LanguageServerStatus implements Owned, IClone {
pub:
	id                u64
	name              string
	binary_path       Text
	arguments         []string
	configuration     Text
	workspace_folders []string
}

pub struct ServerCapabilities implements Owned, IClone {
pub:
	id              u64
	inlay_hints     bool
	semantic_tokens bool
	payload         string
}

pub struct DiagnosticSummary implements Copy {
pub:
	errors   int
	warnings int
}

pub struct DiagnosticEntry implements Owned, IClone {
pub:
	path      ProjectPath
	server_id u64
	summary   DiagnosticSummary
}

pub struct Toolchain implements Owned, IClone {
pub:
	path     string
	language string
	name     string
	payload  string
}

pub struct ToolchainScope implements Owned, IClone {
pub:
	path        string
	worktree_id u64
}

pub struct SearchQuery implements Owned, IClone {
pub:
	payload     string
	opened_only bool
}

pub struct SearchResult implements Owned, IClone {
pub:
	buffer Buffer
	data   string
}

pub struct BufferVersion implements Owned, IClone {
pub:
	id      u64
	version string
}

pub struct DirectoryItem implements Owned, IClone {
pub:
	path   string
	is_dir bool
}

pub struct DirectoryLister implements Owned {
pub:
	local bool
}

pub struct ResolvedPath implements Owned, IClone {
pub:
	absolute  bool
	path      string
	project   ProjectPath
	directory bool
}

pub struct ProjectGroupKey implements Owned, IClone {
	paths  []string
	remote []RemoteConnection
}

pub enum Candidates {
	directories
	files
	entries
}

pub struct PathMatchCandidateSet implements Owned, IClone {
pub:
	snapshot          Worktree
	include_ignored   bool
	include_root_name bool
	candidates_kind   Candidates
}

pub struct PathMatchCandidate implements Owned, IClone {
pub:
	is_dir   bool
	path     string
	char_bag []u64
}

pub struct PathMatchCandidateSetIter implements Owned {
mut:
	entries  []Entry
	position int
}

pub struct PathMatchCandidateSetNucleoIter implements Owned {
mut:
	entries  []Entry
	position int
}

pub enum InlayKind {
	edit_prediction
	debugger_value
	repl_result
	hint
	color
}

pub struct InlayId implements Copy {
pub:
	kind  InlayKind
	value u64
}

pub enum CompletionIntent {
	complete
	complete_with_insert
	complete_with_replace
	compose
}

pub enum CompletionSourceKind {
	lsp
	dap
	custom
	buffer_word
}

pub struct TextEdit implements Owned, IClone {
pub:
	range    PointRange
	new_text string
}

pub struct CompletionEdit implements Owned, IClone {
pub:
	present        bool
	insert_replace bool
	range          PointRange
	insert         PointRange
	replace        PointRange
	new_text       string
}

pub struct CompletionItem implements Owned, IClone {
pub mut:
	label                 string
	filter_text           Text
	kind                  Number
	commit_characters     []string
	has_commit_characters bool
	text_edit             CompletionEdit
	insert_text_format    Number
	insert_text_mode      Number
	sort_text             Text
	documentation         Text
	data                  string
}

pub struct CompletionDefaults implements Owned, IClone {
pub:
	commit_characters     []string
	has_commit_characters bool
	edit_range            CompletionEdit
	insert_text_format    Number
	insert_text_mode      Number
}

pub struct CompletionSource implements Owned, IClone {
pub:
	kind         CompletionSourceKind
	insert_range []Span
	server       u64
	completion   []CompletionItem
	defaults     []arc.Arc[CompletionDefaults]
	resolved     bool
	sort_text    string
	word_range   Span
}

pub struct CompletionGroup implements Owned, IClone {
pub:
	key   string
	label Text
}

pub struct Completion implements Owned, IClone {
pub:
	replace_range             Span
	new_text                  string
	code_label                string
	label_filter              string
	documentation             Text
	source                    CompletionSource
	icon_path                 Text
	icon_color                []f64
	match_start               Number
	snippet_deduplication_key []int
	insert_text_mode          Number
	confirm                   []Native
	group                     []CompletionGroup
}

pub struct CompletionDisplayOptions implements Copy {
pub mut:
	dynamic_width bool
}

pub struct CompletionResponse implements Owned, IClone {
pub:
	completions     []Completion
	display_options CompletionDisplayOptions
	is_incomplete   bool
}

pub struct CoreCompletion implements Owned, IClone {
pub:
	replace_range Span
	new_text      string
	source        CompletionSource
}

pub struct CoreCompletionResponse implements Owned, IClone {
pub:
	completions   []CoreCompletion
	is_incomplete bool
}

pub enum LspActionKind {
	action
	command
	code_lens
}

pub struct Command implements Owned, IClone {
pub:
	title     string
	command   string
	arguments string
}

pub struct LspAction implements Owned, IClone {
pub:
	kind           LspActionKind
	title_text     string
	action_type    Text
	workspace_edit Text
	commands       []Command
}

pub struct CodeAction implements Owned, IClone {
pub:
	server_id  u64
	range      Span
	lsp_action LspAction
	resolved   bool
}

pub enum ResolveKind {
	resolved
	can_resolve
	resolving
}

pub struct ResolveState implements Owned, IClone {
pub:
	kind      ResolveKind
	server_id u64
	data      Text
}

pub struct InlayHintLabelPart implements Owned, IClone {
pub:
	value    string
	tooltip  Text
	location Text
	command  []Command
}

pub struct InlayHintTextEdits implements Owned, IClone {
pub:
	edits          []TextEdit
	buffer_version string
}

pub struct InlayHint implements Owned, IClone {
pub:
	position      int
	label         string
	label_parts   []InlayHintLabelPart
	kind          Text
	padding_left  bool
	padding_right bool
	tooltip       Text
	text_edits    []InlayHintTextEdits
	resolve_state ResolveState
}

pub enum HoverBlockKind {
	plain_text
	markdown
	code
}

pub struct MarkupContent implements Owned, IClone {
pub:
	kind     HoverBlockKind
	language string
	value    string
}

pub struct HoverBlock implements Owned, IClone {
pub:
	kind     HoverBlockKind
	language string
	text     string
}

pub struct Hover implements Owned, IClone {
pub:
	contents []HoverBlock
	range    []Span
	language []Native
}

pub struct EvaluateResponse implements Owned, IClone {
pub:
	result              string
	type_name           Text
	variables_reference u64
}

pub struct DapVariable implements Owned, IClone {
pub:
	name                string
	evaluate_name       Text
	value               string
	type_name           Text
	variables_reference u64
}

pub struct DebuggerHoverVariable implements Owned, IClone {
pub:
	name                string
	evaluate_name       Text
	value               string
	type_name           Text
	variables_reference u64
}

pub struct DebuggerHoverData implements Owned, IClone {
pub:
	session_id   u64
	session_name string
	root         DebuggerHoverVariable
}

pub struct DebuggerHover implements Owned, IClone {
pub:
	range DebugAnchorRange
	data  DebuggerHoverData
}

pub struct ActiveStackFrame implements Owned, IClone {
pub:
	session_id     u64
	buffer_id      u64
	stack_frame_id u64
	session_name   string
}

pub struct ColorPresentation implements Owned, IClone {
pub:
	label                 string
	text_edit             []TextEdit
	additional_text_edits []TextEdit
}

pub struct DocumentColor implements Owned, IClone {
pub:
	lsp_range           PointRange
	red                 f64
	green               f64
	blue                f64
	alpha               f64
	resolved            bool
	color_presentations []ColorPresentation
}

pub struct DisableAiSettings implements Copy {
pub:
	disable_ai bool
}

pub struct Location implements Owned, IClone {
pub:
	buffer_id u64
	range     Span
	payload   string
}

pub struct LocationLink implements Owned, IClone {
pub:
	origin []Location
	target Location
}

pub struct DocumentHighlight implements Copy {
pub:
	range Span
	kind  int
}

pub struct DocumentSymbol implements Owned, IClone {
pub:
	name            string
	kind            int
	range           PointRange
	selection_range PointRange
	children        []DocumentSymbol
}

pub struct Symbol implements Owned, IClone {
pub:
	server_name    string
	worktree_id    u64
	server_id      u64
	path           string
	label          string
	name           string
	kind           int
	range          PointRange
	container_name Text
}

pub enum PrepareRenameKind {
	invalid_position
	success
	only_unprepared_rename_supported
}

pub struct PrepareRenameResponse implements Copy {
pub:
	kind               PrepareRenameKind
	range              Span
	language_server_id Number
}

// Rust's static ProjectItem::try_open is represented separately from the
// instance interface because V interfaces dispatch through an existing value.
pub interface ProjectItem {
	entry_id() Number
	project_path() ?ProjectPath
	is_dirty() bool
}

pub struct ProjectItemFactory {
pub:
	open fn (&Project, &ProjectPath) ![]Buffer = missing_project_item_factory
}

pub fn (factory &ProjectItemFactory) try_open(project &Project, path &ProjectPath) ![]Buffer {
	return factory.open(project, path)
}

fn missing_project_item_factory(_ &Project, _ &ProjectPath) ![]Buffer {
	return error('missing ProjectItem factory')
}

pub fn buffer_project_item_factory() ProjectItemFactory {
	return ProjectItemFactory{ open: open_buffer_project_item }
}

fn open_buffer_project_item(project &Project, path &ProjectPath) ![]Buffer {
	return [Buffer.try_open(project, path)!]
}

// LSP diagnostics retain the distinction between an absent response, an unchanged
// result token, and a changed diagnostic list. Native diagnostic payloads belong
// to the sibling LSP module and are carried losslessly in DiagnosticEntry.
pub enum PullDiagnosticKind {
	default_response
	response
}

pub enum PulledDiagnosticKind {
	unchanged
	changed
}

pub struct PulledDiagnostics implements Owned, IClone {
pub:
	kind        PulledDiagnosticKind
	result_id   Text
	diagnostics []DiagnosticEntry
}

pub struct LspPullDiagnostics implements Owned, IClone {
pub:
	kind            PullDiagnosticKind
	server_id       u64
	uri             string
	registration_id Text
	diagnostics     PulledDiagnostics
}

pub struct OptionalStrings implements Owned, IClone {
pub:
	present bool
	values  []string
}

pub struct CodeActionsResponse implements Owned, IClone {
pub:
	present bool
	values  []CodeAction
}
