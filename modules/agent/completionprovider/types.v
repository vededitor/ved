// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Modified V translation of completion_provider.rs.
module completionprovider

import sync.arc

pub enum PromptContextType {
	file
	symbol
	fetch
	thread
	skill
	diagnostics
	branch_diff
}

pub enum PromptContextAction {
	add_selections
}

// Local slash commands emit conversation UI actions. They never become prompt text;
// the conversation's ThreadView handles the actual feedback operation.
pub enum PromptLocalCommand {
	thumbs_up
	thumbs_down
}

pub enum EntryKind {
	mode
	action
}

pub enum ContextSourceKind {
	editor
	terminal_view
	terminal_panel
}

pub enum MatchKind {
	file
	symbol
	thread
	recent_thread
	fetch
	skill
	entry
	branch_diff
}

pub enum SlashKind {
	skill
	command
	local_command
}

pub enum CommandCategory {
	native
	mcp
	acp
}

pub enum CompletionIntent {
	complete
	complete_with_insert
	complete_with_replace
	compose
}

pub enum PromptKind {
	slash_command
	mention
}

pub enum HandleKind {
	editor
	terminal_view
	workspace
	mention_set
	buffer
	project
	snapshot
	repository
}

pub enum Bias {
	before
	after
}

pub enum PathStyle {
	unix
	windows
}

pub enum PollKind {
	pending
	ready
}

pub enum TaskKind {
	strings
	paths
	symbols
	branch
}

pub enum SearchKind {
	ready
	files
	symbols
	sessions
	skills
	slash
	mixed
}

pub enum ConfirmKind {
	keep_open
	mention
	editor_selections
	terminal_selections
	command
	local_command
}

pub enum MentionKind {
	file
	directory
	symbol
	thread
	skill
	fetch
	diagnostics
	git_diff
	terminal_selection
}

pub struct OffsetRange implements Copy {
pub:
	start int
	end   int
}

pub struct Anchor implements Copy {
pub:
	buffer_id u64
	version   u64
	offset    int
	bias      Bias
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end   Anchor
}

pub struct Point implements Copy {
pub:
	row    int
	column int
}

pub struct PointRange implements Copy {
pub:
	start Point
	end   Point
}

pub struct DiagnosticSummary implements Copy {
pub:
	error_count   int
	warning_count int
}

pub struct PromptContextEntry implements Copy {
pub:
	kind   EntryKind
	mode   PromptContextType
	action PromptContextAction
}

pub struct OptionalText implements IClone {
pub:
	present bool
	value   string
}

pub fn some_text(value string) OptionalText { return OptionalText{ present: true, value: value } }

pub struct OptionalMode implements Copy {
pub:
	present bool
	value   PromptContextType
}

pub struct SlashCommandCompletion implements IClone {
pub:
	source_range OffsetRange
	command      OptionalText
	argument     OptionalText
}

pub struct MentionCompletion implements IClone {
pub:
	source_range OffsetRange
	mode         OptionalMode
	argument     OptionalText
}

pub struct PromptCompletion implements IClone {
pub:
	kind    PromptKind
	slash   SlashCommandCompletion
	mention MentionCompletion
}

pub struct CodeLabel implements IClone {
pub:
	text         string
	filter_range OffsetRange
	highlights   []Highlight
}

pub struct Highlight implements Copy {
pub:
	range OffsetRange
	id    int
}

pub struct CompletionGroup implements IClone {
pub:
	key   string
	label OptionalText
}

pub struct Documentation implements IClone {
pub:
	text      string
	multiline bool = true
}

pub struct Style implements Copy {
pub:
	highlight_id   int = -1
	warning_color  Hsla
	base06         f32 = 6
	icon_rems      f32 = 0.75
	rem_size       f32 = 16
	menu_max_width f32 = 600
	em_width       f32 = 10
}

pub struct AvailableSkill implements IClone {
pub:
	name        string
	description string
	// Empty source identifies a global skill; project skills use the root name.
	source          string
	skill_file_path string
	warning         OptionalText
}

pub struct AvailableCommand implements IClone {
pub:
	name              string
	documentation     Documentation
	requires_argument bool
	source            OptionalText
	// ACP means the Rust None category: supplied by an external ACP agent.
	category CommandCategory = .acp
}

pub struct SlashCompletionCandidate implements IClone {
pub:
	kind          SlashKind
	skill         AvailableSkill
	command       AvailableCommand
	local_command PromptLocalCommand
}

pub struct SessionMatch implements IClone {
pub:
	session_id string
	title      string
}

pub struct ThreadMetadata implements IClone {
pub:
	session_id string
	title      OptionalText
	agent_id   string
	archived   bool
	updated_at i64
}

pub struct BranchDiffMatch implements IClone {
pub:
	base_ref string
}

pub struct StringCandidate implements IClone {
pub:
	id   int
	text string
}

pub struct StringMatch implements IClone {
pub:
	candidate_id int
	score        f64
	positions    []int
}

pub struct PathMatch implements IClone {
pub:
	score                         f64
	positions                     []int
	worktree_id                   u64
	path                          string
	path_prefix                   string
	is_dir                        bool
	distance_to_relative_ancestor int
}

pub struct FileMatch implements IClone {
pub:
	mat       PathMatch
	is_recent bool
}

pub struct EntryMatch implements IClone {
pub:
	mat   ?StringMatch
	entry PromptContextEntry
}

pub struct ProjectPath implements IClone {
pub:
	worktree_id u64
	path        string
}

pub struct Symbol implements IClone {
pub:
	name          string
	label         CodeLabel
	in_project    bool
	project_path  ProjectPath
	absolute_path string
	// Project.entry_for_path result: absent/ignored candidates belong to external.
	entry_exists  bool
	entry_ignored bool
	range         PointRange
}

pub struct SymbolMatch implements IClone {
pub:
	symbol Symbol
}

pub struct Match implements IClone {
pub:
	kind        MatchKind
	file        FileMatch
	symbol      SymbolMatch
	session     SessionMatch
	fetch       string
	skill       AvailableSkill
	entry       EntryMatch
	branch_diff BranchDiffMatch
}

pub struct MentionUri implements IClone {
pub:
	kind             MentionKind
	absolute_path    string
	name             string
	source           string
	skill_file_path  string
	session_id       string
	url              string
	start_row        int
	end_row          int
	include_errors   bool
	include_warnings bool
	base_ref         string
	line_count       int
}

pub struct WorktreeEntry implements IClone {
pub:
	path    string
	is_dir  bool
	ignored bool
}

pub struct Worktree implements IClone {
pub:
	id           u64
	root_name    string
	root_ignored bool
	entries      []WorktreeEntry
}

pub struct PathCandidateSet implements IClone {
pub:
	worktree          Worktree
	include_ignored   bool
	include_root_name bool
}

pub struct HistoryEntry implements IClone {
pub:
	path          ProjectPath
	absolute_path OptionalText
}

pub struct WorkspaceSnapshot implements IClone {
pub:
	project                  Handle
	active_editor            ?Handle
	active_terminal          ?Handle
	editor_focused           bool
	terminal_focused         bool
	agent_panel_focused      bool
	terminal_panel_present   bool
	terminal_panel_focused   bool
	terminal_panel_dock_open bool
	terminal_selections      []string
	visible_worktrees        []Worktree
	worktrees                []Worktree
	history                  []HistoryEntry
	active_thread            ?SessionMatch
	diagnostics              DiagnosticSummary
	path_style               PathStyle
}

pub struct SelectionPoint implements Copy {
pub:
	start Point
	end   Point
}

pub struct BufferLocation implements IClone {
pub:
	buffer Handle
	anchor Anchor
	point  Point
}

pub struct EditorSelection implements IClone {
pub:
	buffer Handle
	range  AnchorRange
}

pub struct AgentContextSelection implements IClone {
pub:
	kind     ContextSourceKind
	editor   []EditorSelection
	terminal []string
}

pub struct AgentContextSource implements IClone {
pub:
	kind   ContextSourceKind
	handle WeakHandle
}

pub struct EditorCapture implements IClone {
pub:
	selection   EditorSelection
	placeholder OffsetRange
}

pub struct TerminalCapture implements IClone {
pub:
	text        string
	placeholder OffsetRange
}

pub struct StringPoll implements IClone {
pub:
	kind    PollKind
	matches []StringMatch
}

pub struct PathPoll implements IClone {
pub:
	kind    PollKind
	matches []PathMatch
}

pub struct SymbolPoll implements IClone {
pub:
	kind    PollKind
	symbols []Symbol
}

pub struct BranchPoll implements IClone {
pub:
	kind     PollKind
	base_ref OptionalText
}

pub struct Host implements IClone, Drop {
	core arc.Arc[HostCore] = arc.new(HostCore{})
}

struct HostCore implements Drop {
	id  u64
	api NativeApi
}

pub struct Handle implements IClone, Drop {
	core arc.Arc[HandleCore] = arc.new(HandleCore{})
}

struct HandleCore implements Drop {
	host       Host
	kind       HandleKind
	id         u64
	generation u64
}

pub struct WeakHandle implements IClone, Drop {
	core arc.Arc[WeakCore] = arc.new(WeakCore{})
}

pub struct Delegate implements IClone, Drop {
	core arc.Arc[DelegateCore] = arc.new(DelegateCore{})
}

struct DelegateCore implements Drop {
	id  u64
	api DelegateApi
}

pub struct NativeTask implements Owned, Drop {
	host Host
	kind TaskKind
mut:
	id       u64
	finished bool
}

pub struct PromptCompletionProvider implements Owned {
	host        Host
	source      Delegate
	editor      WeakHandle
	mention_set Handle
	workspace   WeakHandle
}

pub struct Confirm implements IClone, Drop {
	core arc.Arc[Confirmation] = arc.new(Confirmation{})
}

struct Confirmation {
	kind                ConfirmKind
	source              Delegate
	editor              WeakHandle
	mention_set         WeakHandle
	workspace           Handle
	weak_workspace      WeakHandle
	crease_text         string
	start               Anchor
	content_len         int
	uri                 MentionUri
	range               AnchorRange
	editor_selections   []EditorCapture
	terminal_selections []TerminalCapture
	missing_argument    bool
	local_command       PromptLocalCommand
}

pub struct Deferred implements Owned {
	confirmation Confirm
	intent       CompletionIntent
}

pub struct Completion implements IClone {
pub:
	replace_range AnchorRange
	new_text      string
	label         CodeLabel
	documentation ?Documentation
	icon_path     OptionalText
	icon_color    ?Hsla
	confirm       Confirm
pub mut:
	group ?CompletionGroup
}

pub struct CompletionResponse implements IClone {
pub:
	completions   []Completion
	dynamic_width bool
	is_incomplete bool
}

pub struct SearchTask implements Owned {
	host      Host
	workspace Handle
	source    Delegate
	cancel    arc.Atomic[bool] = arc.new_atomic(false)
	kind      SearchKind
	query     string
mut:
	phase            int
	job              NativeTask
	branch_job       NativeTask
	children         []SearchTask
	matches          []Match
	slash_candidates []SlashCompletionCandidate
	sessions         []SessionMatch
	skills           []AvailableSkill
	symbols          []Symbol
	visible          []StringMatch
	external         []StringCandidate
	entries          []PromptContextEntry
	want_branch      bool
	branch_relevant  bool
	finished         bool
}

pub struct SearchPoll implements IClone {
pub:
	kind    PollKind
	matches []Match
	slash   []SlashCompletionCandidate
}

pub struct CompletionTask implements Owned {
	provider  PromptCompletionProvider
	workspace Handle
	snapshot  WorkspaceSnapshot
	state     PromptCompletion
	range     AnchorRange
	style     Style
mut:
	search    SearchTask
	finished  bool
	ready     []CompletionResponse
	immediate bool
}

pub struct CompletionPoll implements IClone {
pub:
	kind      PollKind
	responses []CompletionResponse
}

pub struct NativeIdentity implements Copy {
pub:
	id         u64
	generation u64
}

struct WeakCore implements Drop {
	host  Host
	kind  HandleKind
	token u64
}

pub struct LocationResult implements IClone {
pub:
	found bool
	value BufferLocation
}

pub struct SelectionResult implements IClone {
pub:
	found bool
	value AgentContextSelection
}

pub struct NumberResult implements Copy {
pub:
	found bool
	value u64
}

pub struct CompletionResult implements IClone {
pub:
	found bool
	value Completion
}

pub struct LinePrefix implements IClone {
pub:
	present bool
	text    string
	offset  int
	column  int
}

pub struct Hsla implements Copy {
pub:
	h f32
	s f32
	l f32
	a f32
}
