// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. See docs/message_editor_upstream.json.
module messageeditor

import sync.arc

pub enum DescriptionFormat {
	plain_text
	markdown
}

pub enum CommandKind {
	command
	unknown
}

pub enum InputKind {
	none
	text
	unknown
}

pub enum ContextType {
	file
	symbol
	thread
	diagnostics
	fetch
	skill
	branch_diff
}

pub enum UriKind {
	file
	directory
	selection
	thread
	skill
	git_diff
	pasted_image
	other
}

pub enum MentionKind {
	link
	text
	image
}

pub enum BlockKind {
	text
	resource
	resource_link
	image
	other
}

pub enum ClipboardKind {
	text
	image
	external_paths
}

pub enum EditorMode {
	full
	single_line
	auto_height
}

pub enum PathStyle {
	posix
	windows
}

pub enum EventKind {
	send
	send_immediately
	cancel
	focus
	lost_focus
	edited
	slash_autocomplete_opened
	local_command_invoked
	input_attempted
}

pub enum EditorEventKind {
	input_handled
	input_ignored
	edited
	other
}

pub struct EditorEvent implements IClone {
pub:
	kind EditorEventKind
	text string
}

pub enum TaskKind {
	ready
	markdown
	prefix
	paste_raw
	branch_diff
	image_picker
	clipboard_context
	insert_context
	selection_mention
	join
}

pub enum NativeKind {
	host
	message_editor
	editor
	mention_set
	workspace
	project
	thread_store
	buffer
	worktree
	subscription
	task
	language_registry
	language
	crease
	sender
}

pub struct PromptCapabilities implements Copy {
pub:
	image            bool
	embedded_context bool
}

pub struct Command implements IClone {
pub:
	kind        CommandKind
	name        string
	description string
	input_kind  InputKind
	hint        string
	category    string
}

pub struct AvailableCommand implements IClone {
pub:
	name              string
	documentation     string
	format            DescriptionFormat
	requires_argument bool
	source            ?string
	category          string
}

pub struct AvailableSkill implements IClone {
pub:
	name            string
	source          string
	skill_file_path string
}

pub struct LocalCommand implements IClone {
pub:
	name   string
	action string
}

pub struct CommandCatalog implements Owned {
pub:
	values []Command
}

pub struct SkillCatalog implements Owned {
pub:
	values []AvailableSkill
}

pub struct SessionCapabilities implements IClone {
mut:
	description_format DescriptionFormat
	capabilities       PromptCapabilities
	commands           []Command
	skills             []AvailableSkill
}

struct CapabilityStorage {
mut:
	values []SessionCapabilities
}

struct CapabilityCore implements Drop {
mut:
	state shared CapabilityStorage
}

pub struct SharedSessionCapabilities implements IClone, Drop {
	core arc.Arc[CapabilityCore]
}

struct LocalStorage {
mut:
	values []LocalCommand
}

struct LocalCore implements Drop {
mut:
	state shared LocalStorage
}

pub struct SharedLocalCommands implements IClone, Drop {
	core arc.Arc[LocalCore]
}

pub struct NativeHandle implements IClone, Drop {
pub:
	id   u64
	kind NativeKind
	core arc.Arc[NativeResource]
}

struct NativeResource implements Drop {
	runtime Runtime
	id      u64
	kind    NativeKind
	release fn (NativeKind, u64) @[required]
}

pub struct WeakHandle implements IClone, Drop {
pub:
	id   u64
	kind NativeKind
	core arc.Weak[NativeResource]
}

pub struct Host implements IClone, Drop {
	core arc.Arc[HostCore]
}

pub struct Runtime implements IClone, Drop {
	core arc.Arc[RuntimeCore]
}

struct RuntimeCore implements Drop {
	id      u64
	release fn (u64) @[required]
}

struct HostCore implements Drop {
	runtime  Runtime
	id       u64
	call     fn (u64, &NativeRequest) !NativeReply @[required]
	schedule fn (u64, BackgroundTask)              @[required]
}

pub struct Range implements Copy {
pub:
	start int
	end   int
}

pub struct Anchor implements Copy {
pub:
	id     u64
	offset int
}

pub struct Selection implements Copy {
pub:
	range        Range
	start_anchor Anchor
	end_anchor   Anchor
	head         Anchor
}

pub struct Uri implements IClone {
pub:
	kind      UriKind
	uri       string
	link      string
	name      string
	icon_path string
	tooltip   string
}

pub struct Mention implements IClone {
pub:
	kind            MentionKind
	content         string
	image_data      string
	mime_type       string
	tracked_buffers []NativeHandle
}

pub struct Crease implements IClone {
pub:
	id      u64
	range   Range
	uri     []Uri
	mention []Mention
}

pub struct ContentBlock implements IClone {
pub:
	kind              BlockKind
	text              string
	uri               string
	name              string
	data              string
	mime_type         string
	has_uri           bool
	can_convert_to_v1 bool = true
	text_resource     bool = true
}

pub struct ContentResult {
pub:
	blocks          []ContentBlock
	tracked_buffers []NativeHandle
}

pub struct Image implements IClone {
pub:
	bytes  []u8
	format string
	name   string
}

pub struct ProjectPath implements IClone {
pub:
	worktree_id u64
	path        string
}

pub struct ClipboardSelection implements IClone {
pub:
	file_path  string
	has_path   bool
	start_line u32
	end_line   u32
	has_lines  bool
}

pub struct ClipboardEntry implements IClone {
pub:
	kind  ClipboardKind
	text  string
	image Image
	paths []string
	// A successful metadata decode can contain zero selections. Missing or
	// invalid metadata is distinct and permits searching later text entries.
	has_selection_metadata bool
	selections             []ClipboardSelection
}

pub struct ClipboardItem implements IClone {
pub:
	entries []ClipboardEntry
}

pub struct InputAttempt implements IClone {
pub:
	is_paste  bool
	text      string
	clipboard ClipboardItem
}

pub struct Event implements IClone {
pub:
	kind          EventKind
	local_command LocalCommand
	attempt       InputAttempt
	cursor_offset int
}

pub struct Snapshot implements IClone {
pub:
	text                string
	read_only           bool
	singleton           bool = true
	completions_visible bool
	line_mode           bool
	mode                EditorMode
	selections          []Selection
	newest_selection    int
	creases             []Crease
}

pub struct Inlay implements IClone {
pub:
	id             u64
	position       int
	label          string
	parameter_kind bool = true
	padding_left   bool
	padding_right  bool
	resolved       bool = true
}

pub struct ParsedCommand implements IClone {
pub:
	range        Range
	name         string
	has_command  bool
	has_argument bool
}

pub struct ParsedMention implements IClone {
pub:
	range Range
	uri   Uri
}

pub struct SerializedSelection {
pub:
	text   string
	ranges []Range
}

pub struct ResolvedContextItem {
pub:
	is_image bool
	image    Image
	path     ProjectPath
}

pub struct EditorConfig implements IClone {
pub:
	placeholder               string
	mode                      EditorMode
	initial_text              string
	show_indent_guides        bool
	show_wrap_guides          bool
	show_completions_on_input bool = true
	soft_wrap                 bool = true
	mouse_wheel_zoom          bool
	modal_editing             bool = true
	min_entries_visible       int  = 12
	max_entries_visible       int  = 12
	addon                     MessageEditorAddon
}

pub struct ContextMenuItem implements IClone {
pub:
	label    string
	action   string
	disabled bool
}

pub struct TextStyle implements IClone {
pub:
	color          u32
	font_family    string
	font_fallbacks []string
	font_features  []string
	font_size      f32
	font_weight    f32
	line_height    f32
}

pub struct RenderSpec implements IClone {
pub:
	key_context       string = 'MessageEditor'
	actions           []string
	captured_actions  []string
	flex_one          bool = true
	text_style        TextStyle
	editor_background u32
	local_player      string
	syntax            string
	inlay_hint_style  string
	editor            []NativeHandle
}

pub struct MessageEditorAddon implements Copy {}

pub struct MessageEditorCompletionDelegate {
pub:
	session_capabilities SharedSessionCapabilities
	has_thread_store     bool
	message_editor       WeakHandle
	local_commands       SharedLocalCommands
	host                 Host
}

pub struct MessageEditor {
pub:
	identity      NativeHandle
	editor_handle NativeHandle
	mention_set   NativeHandle
	workspace     WeakHandle
	agent_id      string
	thread_store  []NativeHandle
	host          Host
mut:
	session_capabilities SharedSessionCapabilities
	local_commands       SharedLocalCommands
	subscriptions        []NativeHandle
	has_hint             bool
}

// A unique task owns captures across suspension. Native futures are retained in
// task_handles, never bare IDs. The external foreground executor drives poll().
pub struct BackgroundTask {
pub mut:
	kind                TaskKind
	stage               int
	host                Host
	editor              []NativeHandle
	mention_set         []NativeHandle
	workspace           []WeakHandle
	project             []NativeHandle
	task_handles        []NativeHandle
	joined_tasks        []NativeHandle
	added_worktrees     []NativeHandle
	entries             []ClipboardEntry
	items               []ResolvedContextItem
	paths               []string
	path                ProjectPath
	range               Range
	sender              []NativeHandle
	text                string
	entry_index         int
	path_index          int
	item_index          int
	supports_images     bool
	project_is_local    bool
	has_clipboard_image bool
	done                bool
}

pub struct ContentTask {
mut:
	host                      Host
	editor                    NativeHandle
	pending                   []NativeHandle
	text                      string
	commands                  []Command
	skills                    []AvailableSkill
	agent_id                  string
	validate                  bool
	draft_only                bool
	supports_embedded_context bool
	checked                   bool
	done                      bool
}
