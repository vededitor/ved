module debuggerconsole

import sync.arc

/// Adds an expression to the watch list.
pub struct WatchExpression {}

pub struct Identity {
pub:
	id u64
}

fn no_release(_ u64) {}

pub struct Lease implements Drop {
pub:
	id      u64
	release fn (u64) = no_release
	marker  arc.Arc[Identity]
}

pub fn lease(id u64) Lease { return Lease{ id: id, marker: arc.new(Identity{ id: id }) } }

fn (mut value Lease) drop() {
	value.release(value.id)
	value.marker.drop()
}

pub struct EditorConfig {
pub:
	multiline              bool
	mode                   string
	scale_ui               bool
	active_line_background bool
	sizing                 string
	read_only              bool
	scrollbars             bool = true
	minimap                bool = true
	gutter                 bool = true
	runnables              bool = true
	bookmarks              bool = true
	breakpoints            bool = true
	code_actions           bool = true
	line_numbers           bool = true
	git_gutter             bool = true
	autoindent             bool = true
	input_enabled          bool = true
	autoclose              bool = true
	wrap_guides            bool = true
	indent_guides          bool = true
	edit_predictions       ?bool
	modal_editing          bool = true
	mouse_wheel_zoom       bool = true
	soft_wrap              string
	placeholder            string
	completion_provider    []arc.Weak[Identity]
}

pub struct Theme {
pub:
	text                u32
	text_muted          u32
	editor_background   u32
	terminal_background u32
	local_player        u32
	font_family         string
	font_features       []string
	font_size           f32
	font_weight         int
	line_height         f32
}

pub struct EditorStyle {
pub:
	text_color    u32
	background    u32
	local_player  u32
	font_family   string
	font_features []string
	font_size     f32
	font_weight   int
	line_height   f32
}

pub struct TerminalColor {
pub:
	kind string
	code u32
}

pub struct ByteRange {
pub:
	start int
	end   int
}

pub struct ColorSpan {
pub:
	range ByteRange
	color ?TerminalColor
}

pub struct AnsiOutput {
pub:
	text       string
	foreground []ColorSpan
	background []ColorSpan
}

pub struct OutputEvent {
pub:
	output string
}

pub struct OutputBatch {
pub:
	events []OutputEvent
	token  u64
}

pub struct Messages {
pub:
	text       string
	foreground []ColorSpan
	background []ColorSpan
}

pub enum Bias {
	before
	after
}

pub struct Anchor {
pub:
	offset    int
	bias      Bias
	buffer_id u64
	version   u64
}

pub struct AnchorRange {
pub:
	start Anchor
	end   Anchor
}

pub struct BackgroundColor {
pub:
	color TerminalColor
}

pub struct OutputRequest implements IClone {
pub:
	console    arc.Weak[Identity]
	session    arc.Arc[Identity]
	token      u64
	generation u64
}

pub struct Capabilities {
pub:
	supports_completions ?bool
	triggers             ?[]string
}

pub struct Variable implements IClone {
pub:
	name          string
	value         string
	evaluate_name ?string
}

pub struct Snapshot {
pub:
	text      string
	buffer_id u64
	version   u64
}

pub struct Candidate {
pub:
	id       int
	text     string
	char_bag []rune
}

pub enum CompletionType {
	field
	property
	variable
	value
	method
	function
	constructor
	class
	interface
	module_
	text
	other
}

pub struct DapCompletion {
pub:
	label     string
	text      ?string
	sort_text ?string
	kind      ?CompletionType
	detail    ?string
}

pub enum CompletionSource {
	custom
	dap
}

pub struct Completion {
pub:
	replace_range             AnchorRange
	new_text                  string
	label                     string
	documentation             ?string
	source                    CompletionSource
	sort_text                 string
	match_start               ?int
	snippet_deduplication_key ?string
	icon_path                 ?string
	icon_color                ?u32
	confirm                   ?string
	insert_text_mode          ?string
	group                     ?string
}

pub struct CompletionResponse {
pub:
	completions     []Completion
	is_incomplete   bool
	display_options string = 'default'
}

pub struct CompletionProvider {
pub:
	console arc.Weak[Identity]
}

pub struct Console {
pub:
	identity         arc.Arc[Identity]
	editor           arc.Arc[Identity]
	query_bar        arc.Arc[Identity]
	session          arc.Arc[Identity]
	variable_list    arc.Arc[Identity]
	stack_frame_list arc.Arc[Identity]
	focus            arc.Arc[Identity]
	history          arc.Arc[Identity]
	subscriptions    []Lease
pub mut:
	last_token         u64
	update_output_task []Lease
	output_generation  u64
}

pub enum StackFrameEvent {
	selected_changed
	built_entries
}

pub enum Action {
	none
	evaluate
	watch
	previous
	next
	dispatch_confirm
}

pub struct Node {
pub:
	kind              string
	id                string
	text              string
	style             string
	focus             []arc.Arc[Identity]
	key_context       string
	actions           []Action
	command           Action
	menu_enabled      bool
	keybinding_target []arc.Arc[Identity]
	retain            []arc.Arc[Identity]
	editor_style      []EditorStyle
	children          []Node
}

pub interface Host {
	session_started(session u64) bool
	session_has_new_output(session u64, token u64) bool
	opened_stack_frame(stack_frame_list u64) ?i64
	editor_read_only(editor u64) bool
	editor_text(editor u64) string
	editor_focus(editor u64) arc.Arc[Identity]
	theme() Theme
	parse_ansi_text(text &string) AnsiOutput
	convert_color(color TerminalColor, theme &Theme) u32
	is_default_background_color(color TerminalColor) bool
	snapshot(buffer u64) Snapshot
	capabilities(session u64) Capabilities
	completion_classifier_is_word(buffer u64, position Anchor, character rune) bool
mut:
	create_editor(config EditorConfig) arc.Arc[Identity]
	create_focus() arc.Arc[Identity]
	create_history(replace_previous_if_contains bool) arc.Arc[Identity]
	subscribe_stack_frame(list arc.Arc[Identity], console arc.Weak[Identity]) Lease
	subscribe_focus(focus arc.Arc[Identity], console arc.Weak[Identity]) Lease
	focus(handle arc.Arc[Identity])
	move_to_end(editor u64)
	editor_buffer_length(editor u64) !int
	prepare_editor_update(editor u64) !
	set_read_only(editor u64, value bool)
	insert(editor u64, text string)
	highlight_text(editor u64, key_start int, range AnchorRange, color u32, autoscroll bool)
	highlight_background(editor u64, key_start int, range AnchorRange, color BackgroundColor)
	notify()
	defer_clear_editor(editor arc.Arc[Identity])
	history_add(history u64, expression string)
	history_reset(history u64)
	history_previous(history u64, query &string) ?string
	history_next(history u64) ?string
	set_editor_text(editor u64, text string)
	evaluate_repl_detached(session u64, expression string, frame ?i64)
	add_watcher_detached(session u64, expression string, frame i64)
	schedule_output(request OutputRequest) Lease
	session_output(session u64, token u64) !OutputBatch
	log_error(message string)
	completion_variables(list u64) []Variable
	fuzzy_match(candidates &[]Candidate, query &string, case_sensitive bool, smart_case bool, limit int) []string
	start_client_completions(query ClientQuery) Lease
	await_client_completions(task Lease) ![]DapCompletion
	dispatch_confirm()
}

pub fn new_console(identity arc.Arc[Identity], session arc.Arc[Identity], stack_frames arc.Arc[Identity], variables arc.Arc[Identity], mut host Host) Console {
	editor := host.create_editor(EditorConfig{ multiline: true, mode: 'Full', scale_ui: true, active_line_background: true, sizing: 'ExcludeOverscrollMargin', read_only: true, scrollbars: false, minimap: false, gutter: false, runnables: false, bookmarks: false, breakpoints: false, code_actions: false, line_numbers: false, git_gutter: false, autoindent: false, input_enabled: false, autoclose: false, wrap_guides: false, indent_guides: false, edit_predictions: false, modal_editing: false, mouse_wheel_zoom: false, soft_wrap: 'EditorWidth' })
	host.move_to_end(editor.get().id)
	focus := host.create_focus()
	query_bar := host.create_editor(EditorConfig{ placeholder: 'Evaluate an expression', autoclose: false, gutter: false, wrap_guides: false, indent_guides: false, completion_provider: [identity.downgrade()] })
	subscriptions := [
		host.subscribe_stack_frame(stack_frames.clone(), identity.downgrade()),
		host.subscribe_focus(focus.clone(), identity.downgrade()),
	]
	history := host.create_history(true)
	return Console{ identity: identity, editor: editor, query_bar: query_bar, session: session, stack_frame_list: stack_frames, variable_list: variables, focus: focus, history: history, subscriptions: subscriptions }
}

pub fn is_running(console &Console, host &Host) bool {
	return host.session_started(console.session.get().id)
}

pub fn on_focus(console &Console, mut host Host) {
	if is_running(console, &host) { host.focus(host.editor_focus(console.query_bar.get().id)) }
}

pub fn handle_stack_frame_list_events(event StackFrameEvent, mut host Host) {
	if event == .selected_changed { host.notify() }
}

pub fn show_indicator(console &Console, host &Host) bool {
	return host.session_has_new_output(console.session.get().id, console.last_token)
}

pub fn add_messages(console &Console, events []OutputEvent, mut host Host) ! {
	length := host.editor_buffer_length(console.editor.get().id)!
	messages := prepare_messages(events, length, &host)
	apply_messages(console.editor.get().id, messages, mut host)!
}

pub fn prepare_messages(events []OutputEvent, initial_length int, host &Host) Messages {
	mut output := ''
	mut foreground := []ColorSpan{}
	mut background := []ColorSpan{}
	mut length := initial_length
	for event in events {
		scratch := '${trim_unicode_end(&event.output)}\n'
		parsed := host.parse_ansi_text(&scratch)
		output += parsed.text
		for span in parsed.foreground {
			foreground << ColorSpan{ range: ByteRange{ start: length + span.range.start, end: length + span.range.end }, color: span.color }
		}
		for span in parsed.background {
			background << ColorSpan{ range: ByteRange{ start: length + span.range.start, end: length + span.range.end }, color: span.color }
		}
		length += parsed.text.len
	}
	return Messages{ text: output, foreground: foreground, background: background }
}

fn trim_unicode_end(text &string) string {
	runes := text.runes()
	mut end := runes.len
	for end > 0 {
		r := runes[end - 1]
		if (r >= 9 && r <= 13) || r in [rune(32), 133, 160, 5760, 8232, 8233, 8239, 8287, 12288] || (r >= 8192 && r <= 8202) {
			end--
		} else {
			break
		}
	}
	return runes[..end].string()
}

pub fn apply_messages(editor u64, messages Messages, mut host Host) ! {
	host.prepare_editor_update(editor)!
	host.set_read_only(editor, false)
	host.move_to_end(editor)
	host.insert(editor, messages.text.clone())
	host.set_read_only(editor, true)
	snapshot := host.snapshot(editor)
	theme := host.theme()
	for span in messages.foreground {
		if color := span.color {
			host.highlight_text(editor, span.range.start, highlight_range(&snapshot, span.range), host.convert_color(color, &theme), false)
		}
	}
	for span in messages.background {
		if color := span.color {
			host.highlight_background(editor, span.range.start, highlight_range(&snapshot, span.range), background_color_fetcher(color))
		}
	}
	host.notify()
}

fn highlight_range(snapshot &Snapshot, range ByteRange) AnchorRange {
	return AnchorRange{ start: Anchor{ offset: range.start, bias: .after, buffer_id: snapshot.buffer_id, version: snapshot.version }, end: Anchor{ offset: range.end, bias: .before, buffer_id: snapshot.buffer_id, version: snapshot.version } }
}

pub fn background_color_fetcher(color TerminalColor) BackgroundColor {
	return BackgroundColor{ color: color }
}

pub fn resolve_background(fetcher BackgroundColor, theme &Theme, host &Host) u32 {
	return if host.is_default_background_color(fetcher.color) {
		theme.terminal_background
	} else {
		host.convert_color(fetcher.color, theme)
	}
}

pub fn watch_expression(console &Console, mut host Host) {
	submit_expression(console, true, mut host)
}

pub fn evaluate(console &Console, mut host Host) { submit_expression(console, false, mut host) }

fn submit_expression(console &Console, watch bool, mut host Host) {
	expression := host.editor_text(console.query_bar.get().id)
	host.defer_clear_editor(console.query_bar.clone())
	host.history_add(console.history.get().id, expression.clone())
	host.history_reset(console.history.get().id)
	host.evaluate_repl_detached(console.session.get().id, expression.clone(), host.opened_stack_frame(console.stack_frame_list.get().id))
	if watch {
		if frame := host.opened_stack_frame(console.stack_frame_list.get().id) {
			host.add_watcher_detached(console.session.get().id, expression.clone(), frame)
		}
	}
}

pub fn previous_query(console &Console, mut host Host) {
	query := host.editor_text(console.query_bar.get().id)
	if previous := host.history_previous(console.history.get().id, &query) {
		host.set_editor_text(console.query_bar.get().id, previous)
	}
}

pub fn next_query(console &Console, mut host Host) {
	next := host.history_next(console.history.get().id) or {
		host.history_reset(console.history.get().id)
		''
	}
	host.set_editor_text(console.query_bar.get().id, next)
}

pub fn render_submit_menu(console &Console, id string, target []arc.Arc[Identity], host &Host) Node {
	return Node{ kind: 'PopoverMenu', id: id, style: 'TopRight', menu_enabled: host.opened_stack_frame(console.stack_frame_list.get().id) != none, keybinding_target: target, command: .watch, children: [Node{ kind: 'ButtonLike', id: 'console-confirm-split-button-right', style: 'rounded-right ModalSurface None', children: [Node{ kind: 'Div', style: 'px-1', children: [Node{ kind: 'Icon', text: 'ChevronDown', style: 'XSmall' }] }] }] }
}

pub fn editor_style(editor &arc.Arc[Identity], host &Host) EditorStyle {
	theme := host.theme()
	return EditorStyle{
		text_color:    if host.editor_read_only(editor.get().id) {
			theme.text_muted
		} else {
			theme.text
		}
		background:    theme.editor_background
		local_player:  theme.local_player
		font_family:   theme.font_family.clone()
		font_features: theme.font_features.clone()
		font_size:     theme.font_size
		font_weight:   theme.font_weight
		line_height:   theme.line_height
	}
}

pub fn render_console(console &Console, host &Host) Node {
	return Node{ kind: 'EditorElement', retain: [console.editor.clone()], editor_style: [editor_style(&console.editor, host)] }
}

pub fn render_query_bar(console &Console, host &Host) Node {
	return Node{ kind: 'EditorElement', retain: [console.query_bar.clone()], editor_style: [editor_style(&console.query_bar, host)] }
}

pub fn update_output(mut console Console, mut host Host) {
	if console.update_output_task.len > 0 { return }
	console.output_generation++
	request := OutputRequest{ console: console.identity.downgrade(), session: console.session.clone(), token: console.last_token, generation: console.output_generation }
	console.update_output_task = [host.schedule_output(request)]
}

fn live_console(weak &arc.Weak[Identity], console &Console) bool {
	owner := weak.upgrade() or { return false }
	return arc.ptr_eq(&owner, &console.identity)
}

pub fn process_output(mut console Console, request &OutputRequest, mut host Host) {
	if !live_console(&request.console, &console) || request.generation != console.output_generation || console.update_output_task.len == 0 {
		return
	}
	batch := host.session_output(request.session.get().id, request.token) or {
		console.update_output_task = []Lease{}
		return
	}
	if batch.token == console.last_token {
		console.update_output_task = []Lease{}
		return
	}
	add_messages(&console, batch.events, mut host) or { host.log_error(err.msg()) }
	console.last_token = batch.token
	console.update_output_task = []Lease{}
}

pub fn render(mut console Console, mut host Host) Node {
	query_focus := host.editor_focus(console.query_bar.get().id)
	update_output(mut console, mut host)
	mut children := [render_console(&console, &host)]
	if is_running(&console, &host) {
		children << Node{ kind: 'Divider', style: 'horizontal' }
		children << Node{
			kind:     'Row'
			style:    'p-1 gap-1 editor-background'
			actions:  [
				.previous,
				.next,
			]
			children: [render_query_bar(&console, &host), Node{
				kind:     'SplitButton'
				children: [
					Node{ kind: 'ButtonLike', id: 'split-button-left-confirm-button', text: 'Evaluate', style: 'rounded-all ModalSurface Compact tooltip:Evaluate:Confirm', command: .dispatch_confirm, keybinding_target: [query_focus.clone()] },
					render_submit_menu(&console, 'split-button-right-confirm-button', [query_focus.clone()], &host),
				]
			}]
		}
	}
	return Node{
		kind:        'Column'
		style:       'full-size border-2 editor-background'
		focus:       [console.focus.clone()]
		key_context: 'DebugConsole'
		actions:     [
			.evaluate,
			.watch,
		]
		children:    children
	}
}

pub fn focus_handle(console &Console) arc.Arc[Identity] { return console.focus.clone() }

pub fn activate(action Action, console &Console, mut host Host) {
	match action {
		.none {}
		.evaluate { evaluate(console, mut host) }
		.watch { watch_expression(console, mut host) }
		.previous { previous_query(console, mut host) }
		.next { next_query(console, mut host) }
		.dispatch_confirm { host.dispatch_confirm() }
	}
}

pub fn completions(provider &CompletionProvider, candidate ?&Console, buffer u64, position Anchor, mut host Host) ![]CompletionResponse {
	console := candidate or { return []CompletionResponse{} }
	if !live_console(&provider.console, console) { return []CompletionResponse{} }
	if host.capabilities(console.session.get().id).supports_completions or { false } {
		return client_completions(console, buffer, position, mut host)
	}
	return variable_list_completions(console, buffer, position, mut host)
}

pub fn is_completion_trigger(provider &CompletionProvider, candidate ?&Console, buffer u64, position Anchor, text &string, trigger_in_words bool, host &Host) bool {
	chars := text.runes()
	if chars.len == 0 { return false }
	if trigger_in_words && host.completion_classifier_is_word(buffer, position, chars[0]) {
		return true
	}
	if console := candidate {
		if live_console(&provider.console, console) {
			capabilities := host.capabilities(console.session.get().id)
			if triggers := capabilities.triggers { return *text in triggers }
		}
	}
	return true
}

pub fn variable_list_completions(console &Console, buffer u64, position Anchor, mut host Host) []CompletionResponse {
	mut variables := map[string]string{}
	mut candidates := []Candidate{}
	for variable in host.completion_variables(console.variable_list.get().id) {
		if name := variable.evaluate_name {
			add_candidate(&name, &variable.value, mut variables, mut candidates)
		}
		add_candidate(&variable.name, &variable.value, mut variables, mut candidates)
	}
	snapshot := host.snapshot(buffer)
	matches := host.fuzzy_match(&candidates, &snapshot.text, true, true, 10)
	mut items := []Completion{}
	for text in matches {
		value := variables[text] or { continue }
		items << Completion{ replace_range: replace_range_for_completion(&snapshot.text, position, text.bytes(), &snapshot), new_text: text.clone(), label: text.clone(), documentation: value.clone(), source: .custom }
	}
	return [CompletionResponse{ is_incomplete: items.len >= 10, completions: items }]
}

fn add_candidate(name &string, value &string, mut values map[string]string, mut candidates []Candidate) {
	existed := *name in values
	values[name.clone()] = value.clone()
	if !existed { candidates << Candidate{ id: 0, text: name.clone(), char_bag: name.runes() } }
}

pub fn replace_range_for_completion(buffer_text &string, position Anchor, new_bytes []u8, snapshot &Snapshot) AnchorRange {
	offset := position.offset
	assert offset >= 0 && offset <= buffer_text.len
	mut prefix_length := 0
	mut index := new_bytes.len - 1
	for index >= 0 {
		if index <= offset {
			mut matches := true
			for byte_index in 0 .. index {
				if (*buffer_text)[offset - index + byte_index] != new_bytes[byte_index] {
					matches = false
					break
				}
			}
			if matches {
				prefix_length = index
				break
			}
		}
		index--
	}
	mut start := offset - prefix_length
	for start > 0 && start < snapshot.text.len && (snapshot.text[start] & 0xc0) == 0x80 { start-- }
	return AnchorRange{ start: Anchor{ offset: start, bias: .before, buffer_id: snapshot.buffer_id, version: snapshot.version }, end: position }
}

pub fn completion_type_score(kind CompletionType) int {
	return match kind {
		.field, .property { 0 }
		.variable, .value { 1 }
		.method, .function, .constructor { 2 }
		.class, .interface, .module_ { 3 }
		else { 4 }
	}
}

pub fn completion_item_sort_text(item &DapCompletion) string {
	if text := item.sort_text { return text.clone() }
	score := completion_type_score(item.kind or { CompletionType.text })
	return '00${score}_${ascii_lower(&item.label)}'
}

fn ascii_lower(text &string) string {
	mut bytes := []u8{len: text.len}
	for index in 0 .. text.len {
		value := (*text)[index]
		bytes[index] = if value >= `A` && value <= `Z` { value + 32 } else { value }
	}
	return bytes.bytestr()
}

pub fn client_completions(console &Console, buffer u64, position Anchor, mut host Host) ![]CompletionResponse {
	query := ClientQuery{ session: console.session.get().id, buffer: buffer, position: position, frame: host.opened_stack_frame(console.stack_frame_list.get().id) }
	task := host.start_client_completions(query)
	snapshot := host.snapshot(buffer)
	results := host.await_client_completions(task)!
	mut items := []Completion{}
	for item in results {
		text := item.text or { item.label.clone() }
		items << Completion{ replace_range: replace_range_for_completion(&snapshot.text, position, text.bytes(), &snapshot), new_text: text.clone(), label: item.label.clone(), documentation: item.detail, source: .dap, sort_text: completion_item_sort_text(&item) }
	}
	return [CompletionResponse{ completions: items, is_incomplete: false }]
}

pub struct ClientQuery {
pub:
	session  u64
	buffer   u64
	position Anchor
	frame    ?i64
}
