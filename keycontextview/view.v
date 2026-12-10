// SPDX-License-Identifier: GPL-3.0-or-later
// crates/language_tools/src/key_context_view.rs at 1ee5d079, rank 839.
module keycontextview

import json2
import sync.arc

pub struct Resource implements Drop {
pub:
	id u64
	release fn (u64) @[required]
}
pub fn (mut resource Resource) drop() { resource.release(resource.id) }
pub fn resource(id u64, release fn (u64)) arc.Arc[Resource] { return arc.new(Resource{id: id, release: release}) }
pub struct Action implements IClone { pub: name string payload string }
pub struct Keystroke implements IClone { pub: unparsed string }
pub struct ContextEntry implements IClone { pub: key string value ?string }
pub struct KeyContext implements IClone { pub: primary string secondary []ContextEntry }
pub struct Binding implements IClone { pub: action Action predicate ?string }
pub struct MatchDepth { pub: depth ?int }
pub struct KeystrokeEvent { pub: keystroke Keystroke context_stack []KeyContext action []Action }
pub enum Observer { keystrokes pending_input }
pub enum MouseButton { left right }
pub enum MatchState { matched low_precedence no_match }
pub struct Possibility { pub: name string predicate string state MatchState }
pub struct KeyEquivalent { pub: key string equivalent string }

// UI2 installs the observers and routes their owned event snapshots back into
// observe_keystrokes/observe_pending_input. Required services fail explicitly
// until a native keymap/workspace host is connected.
pub interface Ui2Host {
mut:
	register_open_action(action &string, split_direction &string) !
	create_focus() !arc.Arc[Resource]
	create_scroll() !arc.Arc[Resource]
	subscribe(observer Observer) !arc.Arc[Resource]
	bindings_for_input(pending &[]Keystroke) ![]Binding
	predicate_depth(predicate &string, stack &[]KeyContext) !MatchDepth
	notify()
	defer_context_refresh() !
	open_url(url &string) !
	dispatch_action(action &string) !
}

pub struct KeyContextView {
mut:
	pending []Keystroke
	pending_active bool
	last_keystrokes []string
	last_possibilities []Possibility
	context_stack []KeyContext
	focus arc.Arc[Resource]
	scroll arc.Arc[Resource]
	subscriptions []arc.Arc[Resource]
}

pub fn init(mut host Ui2Host) ! {
	action := 'dev::OpenKeyContextView'
	direction := 'right'
	host.register_open_action(&action, &direction)!
}

pub fn new(mut host Ui2Host) !KeyContextView {
	return KeyContextView{focus: host.create_focus()!, scroll: host.create_scroll()!,
		subscriptions: [host.subscribe(.keystrokes)!, host.subscribe(.pending_input)!]}
}

pub fn (view &KeyContextView) focus_handle() arc.Arc[Resource] { return view.focus.clone() }
pub fn (mut view KeyContextView) set_context_stack(stack []KeyContext, mut host Ui2Host) {
	view.context_stack = stack
	host.notify()
}
pub fn (view &KeyContextView) matches(predicate &string, mut host Ui2Host) !bool {
	return host.predicate_depth(predicate, &view.context_stack)!.depth != none
}
pub fn (view &KeyContextView) action_matches(actions &[]Action, binding &Action) bool {
	if actions.len == 0 { return binding.name == 'zed::NoAction' }
	return actions[0] == *binding
}

// These bodies translate the two callbacks installed by Rust's constructor.
pub fn (mut view KeyContextView) observe_keystrokes(event KeystrokeEvent, mut host Ui2Host) ! {
	mut pending := view.pending.clone()
	view.pending = []
	view.pending_active = false
	pending << event.keystroke.clone()
	mut bindings := host.bindings_for_input(&pending)!
	bindings.reverse_in_place()
	mut keys := []string{}
	for stroke in pending { keys << stroke.unparsed.clone() }
	view.last_keystrokes = [json2.encode(keys.join(' '))]
	view.context_stack = event.context_stack.clone()
	mut possibilities := []Possibility{}
	for binding in bindings {
		mut state := MatchState.no_match
		mut predicate := ''.to_owned()
		if p := binding.predicate {
			predicate = p.clone()
			if view.matches(&p, mut host)! {
				state = if view.action_matches(&event.action, &binding.action) { .matched } else { .low_precedence }
			}
		} else {
			state = if view.action_matches(&event.action, &binding.action) { .matched } else { .low_precedence }
		}
		possibilities << Possibility{name: if binding.action.name == 'zed::NoAction' { '(null)' } else { binding.action.name.clone() },
			predicate: json2.encode(predicate), state: state}
	}
	view.last_possibilities = possibilities
	host.notify()
}

pub fn (mut view KeyContextView) observe_pending_input(present bool, pending []Keystroke, mut host Ui2Host) {
	view.pending_active = present
	view.pending = pending
	if present { view.last_keystrokes = [] }
	host.notify()
}

pub fn (mut view KeyContextView) mouse_up_out(button MouseButton, stack []KeyContext, mut host Ui2Host) ! {
	if button == .right {
		// The native UI2 host calls deferred_context_refresh after the context
		// menu event has completed, using the then-current context stack.
		host.defer_context_refresh()!
		return
	}
	view.deferred_context_refresh(stack, mut host)
}
pub fn (mut view KeyContextView) deferred_context_refresh(stack []KeyContext, mut host Ui2Host) {
	view.last_keystrokes = []
	view.set_context_stack(stack, mut host)
}
pub fn (view &KeyContextView) to_item_events() []string { return [] }
pub fn (view &KeyContextView) tab_content_text() string { return 'Keyboard Context' }
pub fn (view &KeyContextView) telemetry_event_text() ?string { return none }
pub fn (view &KeyContextView) can_split() bool { return true }
pub fn (view &KeyContextView) clone_on_split(mut host Ui2Host) !KeyContextView { return new(mut host) }

pub struct RenderedContext { pub: text string indent_px f32 }
pub struct RenderedPossibility { pub: name string predicate string status string color string name_min_width_px f32 = 200 single_line bool = true }
pub struct Button { pub: id string label string action string url string filled bool = true }
pub struct RenderedView {
pub:
	id string = 'key-context-view'
	key_context string = 'KeyContextView'
	title string = 'Keyboard Context'
	description string = 'This view lets you determine the current context stack for creating custom key bindings in Zed. When a keyboard shortcut is triggered, it also shows all the possible contexts it could have triggered in, and which one matched.'
	context_title string = 'Current Context Stack'
	keystroke_title string = 'Last Keystroke'
	key_equivalents_title string = 'Key Equivalents'
	key_equivalents_help string = 'Shortcuts defined using some characters have been remapped so that shortcuts can be typed without holding option.'
	padding_top_rems f32 = 1
	padding_left_rems f32 = 1
	size_full bool = true
	max_height_full bool = true
	vertical_scroll bool = true
	horizontal_scroll bool = true
	possibilities_id string = 'key-context-possibilities'
	possibilities_padding_left_rems f32 = 2
	possibilities_padding_bottom_rems f32 = 1
	focus arc.Arc[Resource]
	scroll arc.Arc[Resource]
	buttons []Button
	contexts []RenderedContext
	input_line string
	possibilities []RenderedPossibility
	key_equivalents []string
	has_key_equivalents bool
}
pub fn (view &KeyContextView) render(equivalents &[]KeyEquivalent, has_key_equivalents bool) RenderedView {
	mut contexts := []RenderedContext{}
	for i, context in view.context_stack {
		mut entries := []string{}
		for entry in context.secondary { entries << if value := entry.value { '${entry.key}=${value}' } else { entry.key.clone() } }
		contexts << RenderedContext{text: '${context.primary} ${entries.join(' ')}', indent_px: f32(12 * (i + 1))}
	}
	mut input_line := ''.to_owned()
	mut possibilities := []RenderedPossibility{}
	if view.pending_active {
		mut keys := []string{}
		for stroke in view.pending { keys << stroke.unparsed.clone() }
		input_line = 'Waiting for more input: ${keys.join(' ')}'
	}
	if view.last_keystrokes.len > 0 {
		input_line = 'Typed: ${view.last_keystrokes[0]}'
		for item in view.last_possibilities {
			status, color := match item.state { .matched { '(match)', 'success' } .low_precedence { '(low precedence)', 'hint' } .no_match { '(no match)', 'error' } }
			possibilities << RenderedPossibility{name: item.name.clone(), predicate: item.predicate.clone(), status: status, color: color}
		}
	}
	mut sorted_keys := []string{}
	for entry in equivalents { sorted_keys << entry.key.clone() }
	sorted_keys.sort()
	mut key_equivalents := []string{}
	if has_key_equivalents {
		for key in sorted_keys { for entry in equivalents { if key == entry.key { key_equivalents << 'cmd-${key} => cmd-${entry.equivalent}' } } }
	}
	return RenderedView{focus: view.focus.clone(), scroll: view.scroll.clone(), contexts: contexts, input_line: input_line,
		possibilities: possibilities, key_equivalents: key_equivalents, has_key_equivalents: has_key_equivalents,
		buttons: [Button{id: 'open_documentation', label: 'Open Documentation', url: 'https://zed.dev/docs/key-bindings'},
			Button{id: 'view_default_keymap', label: 'View Default Keymap', action: 'zed::OpenDefaultKeymap'},
			Button{id: 'edit_your_keymap', label: 'Edit Keymap File', action: 'zed::OpenKeymapFile'}]}
}
pub fn (button &Button) click(mut host Ui2Host) ! {
	if button.url != '' { host.open_url(&button.url)! } else { host.dispatch_action(&button.action)! }
}

pub struct MissingUi2Host {}
pub fn (mut _ MissingUi2Host) register_open_action(_ &string, _ &string) ! { return error('UI2 workspace action registration is not connected') }
pub fn (mut _ MissingUi2Host) create_focus() !arc.Arc[Resource] { return error('UI2 focus service is not connected') }
pub fn (mut _ MissingUi2Host) create_scroll() !arc.Arc[Resource] { return error('UI2 scroll service is not connected') }
pub fn (mut _ MissingUi2Host) subscribe(_ Observer) !arc.Arc[Resource] { return error('UI2 key input observer is not connected') }
pub fn (mut _ MissingUi2Host) bindings_for_input(_ &[]Keystroke) ![]Binding { return error('UI2 keymap lookup is not connected') }
pub fn (mut _ MissingUi2Host) predicate_depth(_ &string, _ &[]KeyContext) !MatchDepth { return error('UI2 key predicate evaluator is not connected') }
pub fn (mut _ MissingUi2Host) notify() { panic('UI2 notifications are not connected') }
pub fn (mut _ MissingUi2Host) defer_context_refresh() ! { return error('UI2 deferred events are not connected') }
pub fn (mut _ MissingUi2Host) open_url(_ &string) ! { return error('UI2 URL handler is not connected') }
pub fn (mut _ MissingUi2Host) dispatch_action(_ &string) ! { return error('UI2 action dispatch is not connected') }
