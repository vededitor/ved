// vtest vflags: -ownership
module divinspector

import sync.arc
import json2

struct FixtureCodec {}
fn (_ &FixtureCodec) serialize(style &Style, pretty bool) !string {
 if 'serialize_error' in style.values { return error('fixture serialization') }
 if pretty { return json2.encode(style.values, prettify: true) }
 return json2.encode(style.values)
}
fn (_ &FixtureCodec) parse(text &string) !Style {
 return Style{values: json2.decode[map[string]string](*text)!}
}
fn release_fixture(_ u64) {}
struct FixtureHost {
mut:
 next u64 = 1
 releases arc.Atomic[int] = arc.new_atomic(0)
 texts map[u64]string
 operations map[u64]OperationKind
 pending bool
 fail_kind ?OperationKind
 log []string
 selected ?InspectorState
 applied Style
 options []EditorOptions
 diagnostics []Diagnostic
 refreshes int
 notifications int
}
fn (mut host FixtureHost) resource(kind string, requested u64) Entity {
 mut id := requested
 if id == 0 { id = host.next; host.next++ }
 host.log << 'resource:${kind}:${id}'
 return new_entity(id, release_fixture, host.releases.clone())
}
fn (mut host FixtureHost) begin(kind OperationKind, project &Entity, path &string, worktree u64) Entity {
 assert project.id() != 0
 if kind == .open_path { assert path.len == 0; assert worktree != 0 }
 host.log << 'begin:${kind}:${*path}'
 task := host.resource('task', 0)
 host.operations[task.id()] = kind
 return task
}
fn (mut host FixtureHost) poll(operation &Entity) PollResult {
 if host.pending { return PollResult{} }
 kind := host.operations[operation.id()]
 if fail := host.fail_kind { if kind == fail { return PollResult{state: .failed, message: 'failed ${kind}'} } }
 return PollResult{state: .ready, id: operation.id() + 100}
}
fn (mut host FixtureHost) local_rust_buffer(language u64) Entity {
 host.log << 'rust:${language}'
 return host.resource('rust_buffer', 0)
}
fn (mut host FixtureHost) create_editor(project &Entity, buffer &Entity, options &EditorOptions) Entity {
 assert project.id() != 0 && buffer.id() != 0
 host.options << *options
 return host.resource('editor', 0)
}
fn (mut host FixtureHost) subscribe(editor &Entity, kind SubscriptionKind) Entity {
 host.log << 'subscribe:${editor.id()}:${kind}'
 return host.resource('subscription', 0)
}
fn (mut host FixtureHost) install_completion_provider(editor &Entity, inspector WeakEntity) {
 mut owner := inspector.upgrade() or { panic('inspector owner') }
 assert owner.id() != 0
 owner.release()
 host.log << 'provider:${editor.id()}'
}
fn (mut host FixtureHost) buffer_text(buffer &Entity) string { return host.texts[buffer.id()].clone() }
fn (mut host FixtureHost) set_buffer_text(buffer &Entity, text string) { host.texts[buffer.id()] = text }
fn (mut host FixtureHost) set_diagnostics(buffer &Entity, server_id u64, entries []Diagnostic) {
 assert buffer.id() != 0 && server_id == 0
 host.diagnostics = entries
}
fn (mut host FixtureHost) inspector_state(id &string) ?InspectorState {
 assert id.len > 0
 if state := host.selected { return state.clone() }
 return none
}
fn (mut host FixtureHost) set_inspector_style(id &string, style Style) { assert id.len > 0; host.applied = style }
fn (mut host FixtureHost) refresh() { host.refreshes++ }
fn (mut host FixtureHost) notify() { host.notifications++ }
fn red(style &Style) Style { mut result := style.clone(); result.values['color'] = 'red'; return result }
fn blue(style &Style) Style { mut result := style.clone(); result.values['color'] = 'blue'; return result }
fn gap(style &Style) Style { mut result := style.clone(); result.values['gap'] = '2'; return result }
fn no_change(style &Style) Style { return style.clone() }
fn fixture_catalog() arc.Arc[MethodCatalog] {
 return style_methods([new_style_method('red', 'Red foreground', red), new_style_method('red', none, blue)],
  [new_style_method('gap_2', none, gap), new_style_method('empty', none, no_change)])
}
fn ready(mut host FixtureHost) DivInspector {
 project := host.resource('project', 0)
 mut inspector := new_inspector(project, fixture_catalog(), false, mut host)
 codec := FixtureCodec{}
 state := InspectorState{base_style: Style{values: {'color': 'red', 'opaque': 'true'}}, bounds: Bounds{size: Size{width: 40, height: 20}}}
 host.selected = state.clone()
 id := 'element'
 inspector.update_inspected_element(&id, state, &codec, mut host)
 inspector.poll_initialization(&codec, mut host)
 inspector.poll_initialization(&codec, mut host)
 inspector.poll_initialization(&codec, mut host)
 assert inspector.state() == .ready
 return inspector
}

fn test_initialization_order_immediate_editor_initialization_and_options() {
 mut host := FixtureHost{}
 inspector := ready(mut host)
 assert host.log.any(it.starts_with('begin:worktree:/zed-inspector-style.json'))
 assert host.log.any(it.starts_with('begin:open_path:'))
 assert host.log.any(it.starts_with('begin:rust_language:Rust'))
 assert host.notifications == 1
 assert host.options.len == 2
 assert host.options[0] == EditorOptions{}
 assert inspector.render().children.len == 3
}

fn pending_weak(mut host FixtureHost) WeakEntity {
 project := host.resource('project', 0)
 mut inspector := new_inspector(project, fixture_catalog(), true, mut host)
 codec := FixtureCodec{}
 host.pending = true
 inspector.poll_initialization(&codec, mut host)
 assert inspector.state() == .loading
 return inspector.downgrade()
}
fn test_pending_task_captures_project_and_tears_down_with_weak_expiry() {
 mut host := FixtureHost{}
 weak := pending_weak(mut host)
 assert weak.upgrade() == none
 assert host.releases.load() == 3
 assert host.log.any(it == r'begin:worktree:C:\zed-inspector-style.json')
}

fn test_json_failure_still_loads_rust_then_reports_first_error() {
 mut host := FixtureHost{fail_kind: .worktree}
 project := host.resource('project', 0)
 mut inspector := new_inspector(project, fixture_catalog(), false, mut host)
 codec := FixtureCodec{}
 inspector.poll_initialization(&codec, mut host)
 inspector.poll_initialization(&codec, mut host)
 assert inspector.state() == .load_error
 assert inspector.load_error == 'Failed to create buffers for style editing: failed worktree'
 assert host.log.any(it.starts_with('rust:'))
}

fn test_guess_uses_catalog_precedence_and_skips_unchanged_methods() {
 methods := fixture_catalog()
 goal := Style{values: {'color': 'red', 'gap': '2', 'opaque': 'true'}}
 code, style := guess_rust_code_from_style(&goal, methods.get())
 assert code == 'fn build() -> Div {\n    div()\n        .red()\n        .gap_2()\n}'
 assert style.values == {'color': 'red', 'gap': '2'}
}

fn test_rust_edits_keep_unconvertible_and_user_json_fields_with_rust_precedence() {
 mut host := FixtureHost{}
 mut inspector := ready(mut host)
 codec := FixtureCodec{}
 json_id := inspector.json_buffer_id() or { panic('missing JSON buffer') }
 rust_id := inspector.rust_buffer_id() or { panic('missing Rust buffer') }
 host.texts[json_id] = '{"color":"blue","opaque":"true","custom":"keep"}'
 inspector.json_buffer_edited(&codec, mut host)
 assert host.applied.values['color'] == 'blue'
 assert host.refreshes == 1
 host.texts[rust_id] = 'red gap_2 unknown'
 inspector.update_json_style_from_rust(&codec, mut host)
 text := host.texts[json_id].clone()
 style := codec.parse(&text) or { panic(err) }
 assert style.values == {'color': 'red', 'opaque': 'true', 'custom': 'keep', 'gap': '2'}
 assert host.diagnostics.len == 1
 assert host.diagnostics[0].range == Range{start: 10, end: 17}
 assert host.diagnostics[0].group_id == 0 && host.diagnostics[0].primary
}

fn test_parse_and_serialization_errors_and_reset_action() {
 mut host := FixtureHost{}
 mut inspector := ready(mut host)
 codec := FixtureCodec{}
 json_id := inspector.json_buffer_id() or { panic('buffer') }
 host.texts[json_id] = '{invalid'
 inspector.json_buffer_edited(&codec, mut host)
 assert inspector.error_message() != none
 inspector.dispatch(.reset_style, &codec, mut host)
 assert inspector.error_message() == none
 inspector.initial_style.values['serialize_error'] = 'true'
 inspector.reset_style(&codec, mut host)
 assert inspector.error_message() or { '' } == 'Failed to convert style to JSON: fixture serialization'
}

fn test_completion_catalog_order_weak_observer_and_deferred_selection() {
 mut host := FixtureHost{}
 mut inspector := ready(mut host)
 codec := FixtureCodec{}
 provider := new_completion_provider(&inspector)
 text := '.ga'
 responses := provider.completions(&text, text.len, mut inspector)
 assert responses.len == 1 && responses[0].completions.len == 4
 assert responses[0].completions[0].new_text == '.red()'
 assert responses[0].completions[0].documentation or { '' } == 'Red foreground'
 assert !provider.sort_completions() && provider.is_completion_trigger(&text, text.len)
 deferred := provider.selection_changed('gap_2')
 assert deferred.run(mut inspector, &codec, mut host)
 assert inspector.rust_completion or { '' } == 'gap_2'
}

fn test_completion_range_preserves_suffix_relative_offsets_and_unicode_identifiers() {
 first := '.gap_2()'
 assert completion_replace_range(&first, 4) or { panic('range') } == Range{start: 0, end: 8}
 suffix := 'abc.def() next'
 assert completion_replace_range(&suffix, 3) or { panic('range') } == Range{start: 0, end: 6}
 empty := ''
 assert completion_replace_range(&empty, 0) == none
 assert !is_not_identifier_char(`é`) && !is_not_identifier_char(`３`)
 assert is_not_identifier_char(`.`)
}

fn test_same_element_does_not_replace_editor_or_initial_style_and_layout_content_size() {
 mut host := FixtureHost{}
 mut inspector := ready(mut host)
 codec := FixtureCodec{}
 before := host.options.len
 id := 'element'
 inspector.update_inspected_element(&id, InspectorState{base_style: Style{values: {'changed': 'true'}}, content_size: Size{width: 4}}, &codec, mut host)
 assert host.options.len == before
 assert 'changed' !in inspector.initial_style.values
 tree := inspector.render()
 assert tree.children[0].children[1].children[1].text.contains('Content size:')
}

fn retained_editor_view(mut host FixtureHost) (Node, WeakEntity) {
 inspector := ready(mut host)
 assert inspector.identity.strong_count() == 1
 view := inspector.render()
 assert inspector.identity.strong_count() == 1
 return view, inspector.downgrade()
}

fn consume_retained_editor_view(mut host FixtureHost) {
 view, weak := retained_editor_view(mut host)
 assert weak.upgrade() == none
 rust := view.children[1].children[1].children[0].retained_entity() or { panic('Rust editor owner') }
 json_editor := view.children[2].children[1].children[0].retained_entity() or { panic('JSON editor owner') }
 assert rust.strong_count() >= 1 && json_editor.strong_count() >= 1
 assert !view.children[1].children[0].children[1].listener_alive()
 // Project, inspector, buffers, subscriptions and the three initialization
 // request owners are released; both editor native owners remain in the view.
 assert host.releases.load() == 9
}

fn test_render_nodes_retain_editor_owners_but_callbacks_do_not_retain_inspector() {
 mut host := FixtureHost{}
 consume_retained_editor_view(mut host)
 assert host.releases.load() == 11
}
