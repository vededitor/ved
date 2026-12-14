// SPDX-License-Identifier: GPL-3.0-or-later
// Typed missing GPUI, fuzzy, editor and markdown services used by this source.
module codecontextmenus

import sync.arc

pub enum CompletionOperationKind {
	notify
	scroll_to_item
	selection_changed
	stop_propagation
	set_scroll_offset
	open_url
	log_error
}

pub struct CompletionOperation implements Owned, Drop {
pub mut:
	kind     CompletionOperationKind
	item     int
	selected []StringMatch
	handles  []ActionHandle
	text     string
	offset   Offset
	nearest  bool
}

pub struct FuzzyRequest implements Owned, Drop {
pub mut:
	candidates []StringMatchCandidate
	query      string
	smart_case bool
	paths      bool
	limit      int
	cancel     Cancellation
}

pub struct FuzzyPoll implements Owned, Drop {
pub mut:
	ready   bool
	matches []StringMatch
}

pub struct ResolveRequest implements Owned, Drop {
pub mut:
	menu_id       u64
	provider      ActionHandle
	buffer        ActionHandle
	candidate_ids []u64
	completions   Shared[Completions]
}

pub struct MarkdownRequest implements Owned, Drop {
pub mut:
	source            string
	language_registry []ActionHandle
	language          []string
}

pub struct CompletionConfirmation implements Owned, Drop {
pub mut:
	tasks []ActionHandle
}

pub enum DetachedKind {
	completion_confirmation
	resolve_completions
}

pub struct CompletionHost implements Owned, IClone {
pub mut:
	styled_runs        fn (&ActionResource, &CodeLabel, &CompletionStyle) ![]Highlight = completion_missing_runs
	combine_highlights fn (&ActionResource, &[]Highlight, &[]Highlight) ![]Highlight   = completion_missing_combine
	resource           ActionHandle = action_handle(ActionResource{ kind: 'unavailable' })
	call               fn (&ActionResource, &CompletionOperation) !                = completion_missing_call
	new_scroll         fn (&ActionResource, bool) !ScrollHandle                    = completion_missing_scroll
	buffer_snapshot    fn (&ActionResource, &ActionHandle) !ActionHandle           = completion_missing_snapshot
	query_text         fn (&ActionResource, &ActionHandle, Anchor, Anchor) !string = completion_missing_query
	fuzzy_start        fn (&ActionResource, &FuzzyRequest) !ActionHandle           = completion_missing_fuzzy
	fuzzy_poll         fn (&ActionResource, &ActionHandle) !FuzzyPoll              = completion_missing_poll
	resolve            fn (&ActionResource, &ResolveRequest) !ActionHandle         = completion_missing_resolve
	detach             fn (&ActionResource, &ActionHandle, DetachedKind) !         = completion_missing_detach
	markdown_new       fn (&ActionResource, &MarkdownRequest) !ActionHandle        = completion_missing_markdown
	markdown_observe   fn (&ActionResource, &ActionHandle) !ActionHandle           = completion_missing_observe
	markdown_reset     fn (&ActionResource, &ActionHandle, &string) !MarkdownState = completion_missing_reset
	markdown_state     fn (&ActionResource, &ActionHandle) !MarkdownState          = completion_missing_markdown_state
	confirm            fn (&ActionResource, int) !CompletionConfirmation           = completion_missing_confirm
	workspace          fn (&ActionResource, &ActionHandle) ![]ActionHandle         = completion_missing_workspace
}

fn completion_missing_call(_ &ActionResource, _ &CompletionOperation) ! {
	return error('GPUI/editor operation adapter unavailable')
}

fn completion_missing_scroll(_ &ActionResource, _ bool) !ScrollHandle {
	return error('GPUI scroll handle adapter unavailable')
}

fn completion_missing_snapshot(_ &ActionResource, _ &ActionHandle) !ActionHandle {
	return error('Buffer snapshot adapter unavailable')
}

fn completion_missing_query(_ &ActionResource, _ &ActionHandle, _ Anchor, _ Anchor) !string {
	return error('BufferSnapshot.text_for_range adapter unavailable')
}

fn completion_missing_fuzzy(_ &ActionResource, _ &FuzzyRequest) !ActionHandle {
	return error('fuzzy.match_strings task adapter unavailable')
}

fn completion_missing_poll(_ &ActionResource, _ &ActionHandle) !FuzzyPoll {
	return error('fuzzy.match_strings polling adapter unavailable')
}

fn completion_missing_resolve(_ &ActionResource, _ &ResolveRequest) !ActionHandle {
	return error('CompletionProvider.resolve_completions adapter unavailable')
}

fn completion_missing_detach(_ &ActionResource, _ &ActionHandle, _ DetachedKind) ! {
	return error('GPUI detached task adapter unavailable')
}

fn completion_missing_markdown(_ &ActionResource, _ &MarkdownRequest) !ActionHandle {
	return error('Markdown.new adapter unavailable')
}

fn completion_missing_observe(_ &ActionResource, _ &ActionHandle) !ActionHandle {
	return error('Markdown notification observer adapter unavailable')
}

fn completion_missing_reset(_ &ActionResource, _ &ActionHandle, _ &string) !MarkdownState {
	return error('Markdown.reset adapter unavailable')
}

fn completion_missing_markdown_state(_ &ActionResource, _ &ActionHandle) !MarkdownState {
	return error('Markdown state/focus adapter unavailable')
}

fn completion_missing_confirm(_ &ActionResource, _ int) !CompletionConfirmation {
	return error('Editor.confirm_completion adapter unavailable')
}

fn completion_missing_workspace(_ &ActionResource, _ &ActionHandle) ![]ActionHandle {
	return error('Editor.workspace adapter unavailable')
}

fn completion_missing_runs(_ &ActionResource, _ &CodeLabel, _ &CompletionStyle) ![]Highlight {
	return error('styled_runs_for_code_label adapter unavailable')
}

fn completion_missing_combine(_ &ActionResource, _ &[]Highlight, _ &[]Highlight) ![]Highlight {
	return error('GPUI.combine_highlights adapter unavailable')
}

pub fn completion_host(value CompletionHost) arc.Arc[CompletionHost] { return arc.new(value) }

pub fn (host &CompletionHost) perform(operation CompletionOperation) ! {
	mut owned := operation
	defer { owned.drop() }
	host.call(host.resource.resource(), &owned)!
}

pub fn (host &CompletionHost) start_fuzzy(request FuzzyRequest) !ActionHandle {
	mut owned := request
	defer { owned.drop() }
	return host.fuzzy_start(host.resource.resource(), &owned)!
}

pub fn (host &CompletionHost) start_resolve(request ResolveRequest) !ActionHandle {
	mut owned := request
	defer { owned.drop() }
	return host.resolve(host.resource.resource(), &owned)!
}

pub fn (host &CompletionHost) create_markdown(request MarkdownRequest) !ActionHandle {
	mut owned := request
	defer { owned.drop() }
	return host.markdown_new(host.resource.resource(), &owned)!
}

pub fn (menu &'a CompletionsMenu) service_name['a]() &'a string {
	return &menu.host.get().resource.resource().kind
}

fn (mut menu CompletionsMenu) report(message string) { menu.errors << message }

fn (mut menu CompletionsMenu) effect(operation CompletionOperation) {
	menu.host.get().perform(operation) or { menu.report(err.msg().clone()) }
}
