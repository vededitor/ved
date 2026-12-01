// SPDX-License-Identifier: GPL-3.0-or-later
// From crates/agent/src/tools/edit_file_tool.rs, Zed 1ee5d079e0c70319134f3579db345be210b808bb.
module editfiletool

import sync.arc

pub const name = 'edit_file'
pub const default_ui_text = 'Editing file'

pub enum ToolKind {
	edit
}

pub enum SessionMode {
	edit
}

// Native leaves carry real Arc owners. The numeric ID is only a dispatch key.
pub enum NativeKind {
	service
	project
	thread
	action_log
	language_registry
	input_stream
	event_stream
	session
	receiver
}

pub struct Native implements Owned, IClone, Drop {
	owner   arc.Arc[NativeResource]
	parents []Native
pub:
	id   u64
	kind NativeKind
}

struct NativeResource implements Owned, Drop {
	id      u64
	release fn (u64) @[required]
}

pub struct WeakNative implements Owned, IClone, Drop {
	owner   arc.Weak[NativeResource]
	parents []Native
pub:
	id   u64
	kind NativeKind
}

pub struct Natives implements Owned {
pub:
	values []Native
}

pub struct Text implements Owned, IClone {
pub:
	present bool
	value   string
}

pub struct Edit implements Owned, IClone {
pub:
	old_text string
	new_text string
}

pub struct PartialEdit implements Owned, IClone {
pub:
	old_text Text
	new_text Text
}

pub struct Input implements Owned, IClone {
pub:
	// Native PathBuf encoding: Unix OsStr bytes or Windows WTF-8. JSON supplies
	// valid UTF-8; the typed native path leaves handle the wider native domain.
	path  string
	edits []Edit
}

pub struct PartialInput implements Owned, IClone {
pub:
	path      Text
	has_edits bool
	edits     []PartialEdit
}

pub struct Edits implements Owned {
pub:
	values []Edit
}

pub struct PartialEdits implements Owned {
pub:
	present bool
	values  []PartialEdit
}

pub struct SharedText implements Owned, IClone {
	owner arc.Arc[TextStorage]
}

struct TextStorage implements Owned {
	value string
}

pub enum OutputKind {
	success
	failure
}

// Typed sibling EditSessionOutput carrier. Only the active variant is observed.
pub struct Output implements Owned, IClone {
pub:
	kind       OutputKind = .failure
	input_path Text
	new_text   string
	old_text   []SharedText
	diff       string
	error      string
}

pub struct RunResult implements Owned {
pub:
	ready  bool
	ok     bool
	output Output
}

pub struct TitleInput implements Owned {
pub:
	parsed bool
	input  Input
	raw    string
}

pub struct Tool implements Owned, IClone {
	context arc.Arc[Context]
}

struct Context implements Owned, Drop {
mut:
	project           []Native
	thread            []WeakNative
	action_log        []Native
	language_registry []Native
	host              Host
}

pub struct ContextSnapshot implements Owned {
pub:
	project           []Native
	thread            []WeakNative
	action_log        []Native
	language_registry []Native
}

pub enum Op {
	select_next
	new_session
	process_edit
	finalize_edit
	run_session
	title_from_path
	replay_output
	log_error
	rust_debug_string
	rust_debug_path
}

pub enum ReplyState {
	ready
	pending
	failed
}

pub enum PayloadKind {
	none
	partial
	full
	invalid_json
	input_error
	cancelled
}

pub struct Request implements Owned, IClone {
pub:
	op            Op
	contexts      []Tool
	input_streams []Native
	event_streams []Native
	sessions      []Native
	path          string
	tool_name     string      = name
	mode          SessionMode = .edit
	default_title string      = default_ui_text
	partial       PartialInput
	edits         []Edit
	completed     bool
	error         string
	text          string
	output        Output
}

pub struct Reply implements Owned, IClone {
pub:
	state     ReplyState
	payload   PayloadKind
	text      string
	input     Input
	handles   []Native
	output    Output
	output_ok bool
}

pub struct Host implements Owned, IClone {
pub:
	owners         []Native
	context_id     u64
	static_context bool
	request        fn (u64, &Request) !Reply = missing_request
	poll           fn (u64, &Native) !Reply  = missing_poll
}

enum Phase {
	streaming
	create_partial
	create_full
	finalize
	finish
	await_output
	done
}

// The foreground executor owns this future. Dropping it cancels its receivers.
pub struct Task implements Owned, Drop {
mut:
	tools         []Tool
	input_streams []Native
	event_streams []Native
	sessions      []Native
	last_path     Text
	partial       PartialInput
	full          Input
	phase         Phase
	completed     bool
	error         string
	receivers     []Native
	requests      []Request
}

pub struct TaskSnapshot implements Owned {
pub:
	phase       string
	has_session bool
	last_path   Text
	completed   bool
	error       string
	pending     bool
}

pub struct FieldSchema implements Owned, IClone {
pub:
	name           string
	type_name      string
	description    string
	required       bool
	item_reference string
}

pub struct Schema implements Owned {
pub:
	name             string
	description      string
	fields           []FieldSchema
	edit_description string
	edit_fields      []FieldSchema
}
