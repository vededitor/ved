// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module keycontextview

import sync.arc

fn release_test_resource(_ u64) {}
struct TestHost {
mut:
	notifications int
	deferred int
	bindings []Binding
	calls []string
}
fn (mut host TestHost) register_open_action(action &string, direction &string) ! { host.calls << '${*action}:${*direction}' }
fn (mut host TestHost) create_focus() !arc.Arc[Resource] { return resource(1, release_test_resource) }
fn (mut host TestHost) create_scroll() !arc.Arc[Resource] { return resource(2, release_test_resource) }
fn (mut host TestHost) subscribe(observer Observer) !arc.Arc[Resource] { return resource(u64(int(observer) + 3), release_test_resource) }
fn (mut host TestHost) bindings_for_input(pending &[]Keystroke) ![]Binding { assert pending.len > 0; return host.bindings.clone() }
fn (mut host TestHost) predicate_depth(predicate &string, stack &[]KeyContext) !MatchDepth {
	return MatchDepth{depth: if *predicate == 'Editor' && stack.len > 0 { ?int(0) } else { none }}
}
fn (mut host TestHost) notify() { host.notifications++ }
fn (mut host TestHost) defer_context_refresh() ! { host.deferred++ }
fn (mut host TestHost) open_url(url &string) ! { host.calls << url.clone() }
fn (mut host TestHost) dispatch_action(action &string) ! { host.calls << action.clone() }

fn test_event_precedence_predicates_and_json_quoting() {
	mut host := TestHost{bindings: [
		Binding{action: Action{name: 'zed::NoAction'}},
		Binding{action: Action{name: 'editor::Copy'}, predicate: 'Terminal'},
		Binding{action: Action{name: 'editor::Copy'}, predicate: 'Editor'},
	]}
	mut view := new(mut host) or { panic(err) }
	view.observe_pending_input(true, [Keystroke{unparsed: 'ctrl-k'}], mut host)
	waiting := view.render(&[]KeyEquivalent{}, false)
	assert waiting.input_line == 'Waiting for more input: ctrl-k'
	view.observe_keystrokes(KeystrokeEvent{keystroke: Keystroke{unparsed: 'ctrl-c'},
		context_stack: [KeyContext{primary: 'Editor', secondary: [ContextEntry{key: 'mode', value: 'full'}]}],
		action: [Action{name: 'editor::Copy'}]}, mut host) or { panic(err) }
	rendered := view.render(&[KeyEquivalent{key: 'z', equivalent: 'я'}, KeyEquivalent{key: 'a', equivalent: 'ф'}], true)
	assert rendered.input_line == 'Typed: "ctrl-k ctrl-c"'
	assert rendered.contexts[0].text == 'Editor mode=full'
	assert rendered.contexts[0].indent_px == 12
	assert rendered.possibilities.len == 3
	assert rendered.possibilities[0].status == '(match)'
	assert rendered.possibilities[1].status == '(no match)'
	assert rendered.possibilities[2].status == '(low precedence)'
	assert rendered.possibilities[2].name == '(null)'
	assert rendered.key_equivalents == ['cmd-a => cmd-ф', 'cmd-z => cmd-я']
	assert view.action_matches(&[]Action{}, &Action{name: 'zed::NoAction'})
}

fn test_deferred_mouse_refresh_buttons_and_split_lifetimes() {
	mut host := TestHost{}
	init(mut host) or { panic(err) }
	mut view := new(mut host) or { panic(err) }
	view.mouse_up_out(.right, [], mut host) or { panic(err) }
	assert host.deferred == 1
	view.deferred_context_refresh([KeyContext{primary: 'Menu'}], mut host)
	rendered := view.render(&[]KeyEquivalent{}, false)
	assert rendered.contexts[0].text == 'Menu '
	rendered.buttons[0].click(mut host) or { panic(err) }
	rendered.buttons[1].click(mut host) or { panic(err) }
	assert host.calls == ['dev::OpenKeyContextView:right', 'https://zed.dev/docs/key-bindings', 'zed::OpenDefaultKeymap']
	split := view.clone_on_split(mut host) or { panic(err) }
	assert split.render(&[]KeyEquivalent{}, false).contexts.len == 0
	assert view.can_split()
	assert view.tab_content_text() == 'Keyboard Context'
	assert view.telemetry_event_text() == none
	assert view.to_item_events().len == 0
	assert rendered.focus.strong_count() >= 2
}

fn retired_focus() arc.Weak[Resource] {
	mut host := TestHost{}
	view := new(mut host) or { panic(err) }
	return view.focus.downgrade()
}
fn test_focus_resource_does_not_escape_as_live_owner() {
	weak := retired_focus()
	assert weak.upgrade() == none
}
