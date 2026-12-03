// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Translated from conversation_view/elicitation.rs.
module elicitation

import sync.arc

pub enum PropertyKind {
	string
	number
	integer
	boolean
	array
	unknown
}

pub enum ItemsKind {
	strings
	titled
	unknown
}

pub enum StringFormat {
	unknown
	email
	uri
	date
	date_time
}

pub struct ElicitationOption implements IClone {
pub:
	value       string
	label       string
	description ?string
}

// Typed boundary for agent_client_protocol's non-exhaustive schema variants.
// Optional values stay optional: an absent default differs from false or zero.
pub struct PropertySchema implements IClone {
pub:
	kind            PropertyKind
	title           ?string
	description     ?string
	renderable      bool = true
	string_default  ?string
	number_default  ?f64
	integer_default ?i64
	boolean_default ?bool
	array_default   ?[]string
	one_of          ?[]ElicitationOption
	enum_values     []string
	items_kind      ItemsKind
	items           []ElicitationOption
	min_length      ?u64
	max_length      ?u64
	minimum         ?f64
	maximum         ?f64
	integer_minimum ?i64
	integer_maximum ?i64
	min_items       ?u64
	max_items       ?u64
	format          StringFormat
}

pub struct Property implements IClone {
pub:
	name   string
	schema PropertySchema
}

pub struct ElicitationSchema implements IClone {
pub:
	title       ?string
	description ?string
	properties  []Property
	required    []string
}

// GPUI owns native text/focus state. This contract retains an editor until its
// final Arc owner disappears, including owners captured by rendered elements.
pub interface EditorApi {
	text() string
	set_text(value &string)
	focus_id() u64
	close()
}

pub interface EditorFactory {
	single_line(initial &string) !EditorApi
}

struct EditorResource implements Drop {
mut:
	apis []EditorApi
}

@[markused]
fn (mut resource EditorResource) drop() {
	resource.apis[0].close()
	unsafe { resource.apis.free() }
}

pub struct TextEditor implements IClone {
	resource arc.Arc[EditorResource]
}

fn new_text_editor(factory &EditorFactory, initial &string) !TextEditor {
	return TextEditor{ resource: arc.new(EditorResource{ apis: [factory.single_line(initial)!] }) }
}

pub fn (editor &TextEditor) clone() TextEditor {
	return TextEditor{ resource: editor.resource.clone() }
}

pub fn (editor &TextEditor) text() string { return editor.resource.get().apis[0].text() }

pub fn (editor &TextEditor) set_text(value &string) {
	editor.resource.get().apis[0].set_text(value)
}

pub fn (editor &TextEditor) focus_id() u64 { return editor.resource.get().apis[0].focus_id() }

pub enum FieldKind {
	text
	boolean
	single_select
	multi_select
}

struct FieldState {
	name string
	kind FieldKind
mut:
	editors  []TextEditor
	boolean  bool
	selected ?string
	values   []string
}

pub struct FieldValue implements IClone {
pub:
	name     string
	kind     FieldKind
	text     string
	boolean  bool
	selected ?string
	values   []string
}

struct PatternMap {
	values map[string]string
}

pub struct ElicitationFormSubmission {
pub:
	fields   []FieldValue
	patterns arc.Arc[PatternMap]
}

pub struct ElicitationFormState {
mut:
	fields       []FieldState
	field_errors map[string]string
pub mut:
	is_submitting bool
pub:
	patterns arc.Arc[PatternMap]
}

pub enum ContentKind {
	string
	number
	integer
	boolean
	array
}

pub struct ContentValue implements IClone {
pub:
	kind    ContentKind
	text    string
	number  f64
	integer i64
	boolean bool
	values  []string
}

pub struct ContentEntry implements IClone {
pub:
	name  string
	value ContentValue
}

pub struct ValidationResult {
pub:
	content []ContentEntry
	errors  map[string]string
}

pub fn (result &ValidationResult) is_ok() bool { return result.errors.len == 0 }

pub enum PatternOutcome {
	valid
	invalid
	build_error
	backtrack_limit
}

pub struct PatternOptions {
pub:
	validate_formats    bool = true
	fancy_regex         bool = true
	backtrack_limit     u64  = 10000
	compiled_size_limit u64  = 1024 * 1024
	dfa_size_limit      u64  = 1024 * 1024
}

// The jsonschema/fancy_regex implementation is an external dependency. It must
// compile the pattern and format together and distinguish a build error from
// a failed match and from exhaustion of the bounded backtracking budget.
pub interface PatternValidator {
	validate(pattern &string, has_pattern bool, format &string, value &string, options PatternOptions) PatternOutcome
}

pub enum Status {
	pending
	accepted
	declined
	canceled
	completed
}

pub enum Mode {
	form
	url
	unknown
}

pub struct Elicitation implements IClone {
pub:
	id            string
	message       string
	mode          Mode
	status        Status
	schema        ElicitationSchema
	url           string
	request_scope i64
	url_id        string
}

pub struct HostScan {
pub:
	decoded_host string
	suspicious   bool
}

pub interface UrlServices {
	parse_host(url &string) ?string
	scan_host(host &string) HostScan
}

pub struct UrlHostPresentation {
pub:
	host                    string
	suspicious_decoded_host ?string
}

// Window/App are borrowed per invocation, never captured by an owned handler.
pub struct Window {
pub mut:
	native_id u64
}

pub struct App {
pub mut:
	native_id u64
}

pub enum EventKind {
	submit
	decline
	cancel
	dismiss_url
	open_url
	boolean_change
	single_select_change
	multi_select_change
}

pub struct HandlerEvent {
pub:
	kind           EventKind
	elicitation_id string
	field_name     string
	value          string
	selected       bool
}

pub interface HandlerApi {
	call(event &HandlerEvent, mut window Window, mut app App) !
}

struct HandlerOwner implements Drop {
mut:
	apis []HandlerApi
}

@[markused]
fn (mut owner HandlerOwner) drop() {
	unsafe { owner.apis.free() }
}

pub struct Handler implements IClone {
	owner arc.Arc[HandlerOwner]
}

pub fn new_handler(api HandlerApi) Handler {
	return Handler{ owner: arc.new(HandlerOwner{ apis: [api] }) }
}

pub fn (handler &Handler) clone() Handler { return Handler{ owner: handler.owner.clone() } }

fn (handler &Handler) call(event HandlerEvent, mut window Window, mut app App) ! {
	dispatch_handler(handler, event, mut window, mut app)!
}

fn dispatch_handler(handler &Handler, event HandlerEvent, mut window Window, mut app App) ! {
	handler.owner.get().apis[0].call(&event, mut window, mut app)!
}

pub struct ElicitationCardHandlers implements IClone {
pub:
	on_submit               Handler
	on_decline              Handler
	on_cancel               Handler
	on_dismiss_url          Handler
	on_open_url             Handler
	on_boolean_change       Handler
	on_single_select_change Handler
	on_multi_select_change  Handler
}

pub fn new_handlers(on_submit Handler, on_decline Handler, on_cancel Handler, on_dismiss_url Handler,
	on_open_url Handler, on_boolean_change Handler, on_single_select_change Handler,
	on_multi_select_change Handler) ElicitationCardHandlers {
	return ElicitationCardHandlers{on_submit, on_decline, on_cancel, on_dismiss_url, on_open_url, on_boolean_change, on_single_select_change, on_multi_select_change}
}

pub fn (handlers &ElicitationCardHandlers) clone() ElicitationCardHandlers {
	return new_handlers(handlers.on_submit.clone(), handlers.on_decline.clone(), handlers.on_cancel.clone(),
		handlers.on_dismiss_url.clone(), handlers.on_open_url.clone(), handlers.on_boolean_change.clone(),
		handlers.on_single_select_change.clone(), handlers.on_multi_select_change.clone())
}

struct NoopHandler {}

fn (_ &NoopHandler) call(_ &HandlerEvent, mut _ Window, mut _ App) ! {}

pub fn noop_handlers() ElicitationCardHandlers {
	return new_handlers(new_handler(NoopHandler{}), new_handler(NoopHandler{}), new_handler(NoopHandler{}),
		new_handler(NoopHandler{}), new_handler(NoopHandler{}), new_handler(NoopHandler{}),
		new_handler(NoopHandler{}), new_handler(NoopHandler{}))
}

// Placeholders fail explicitly when a missing module is actually invoked.
pub struct MissingEditorFactory {}

pub fn (_ &MissingEditorFactory) single_line(_ &string) !EditorApi {
	return error('missing GPUI/Editor single_line adapter')
}

pub struct MissingPatternValidator {}

pub fn (_ &MissingPatternValidator) validate(_ &string, _ bool, _ &string, _ &string, _ PatternOptions) PatternOutcome {
	return .build_error
}

pub struct MissingUrlServices {}

pub fn (_ &MissingUrlServices) parse_host(_ &string) ?string { panic('missing url::Url adapter') }

pub fn (_ &MissingUrlServices) scan_host(_ &string) HostScan {
	panic('missing unicode_confusables::scan_host adapter')
}
