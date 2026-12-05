// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/inspector_ui/src/div_inspector.rs.
module divinspector

import sync.arc

pub enum State { loading buffers_loaded ready load_error }
enum InitializationStep { worktree open_path language finished }

struct InitializationTask {
mut:
 project Entity @[required]
 operation ?Entity
 step InitializationStep
 path string
 json_buffer ?Entity
 json_error ?string
}

pub struct DivInspector {
mut:
 identity Entity @[required]
 project Entity @[required]
 catalog arc.Arc[MethodCatalog] @[required]
 initialization ?InitializationTask
 state_value State
 inspector_id ?string
 inspector_state_value ?InspectorState
 initial_style Style
 unconvertible_style Style
 json_style_overrides Style
 json_style_error ?string
 rust_completion ?string
 rust_completion_replace_range ?Range
 rust_buffer ?Entity
 json_buffer ?Entity
 rust_editor ?Entity
 json_editor ?Entity
 subscriptions []Entity
 load_error string
}

pub fn new_inspector(project Entity, catalog arc.Arc[MethodCatalog], windows bool, mut host Host) DivInspector {
 // Open the buffers once, so they can then be used for each editor.
 path := style_json_path(windows)
 operation := create_buffer_in_project(&path, &project, mut host)
 return DivInspector{
  identity: host.resource('inspector', 0)
  project: project.clone()
  catalog: catalog
  initialization: InitializationTask{project: project, operation: operation, path: path}
 }
}

pub fn (inspector &DivInspector) state() State { return inspector.state_value }
pub fn (inspector &DivInspector) downgrade() WeakEntity { return inspector.identity.downgrade() }
pub fn (inspector &DivInspector) error_message() ?string {
 if message := inspector.json_style_error { return message.clone() }
 return none
}
pub fn (inspector &DivInspector) rust_buffer_id() ?u64 {
 if buffer := inspector.rust_buffer { return buffer.id() }
 return none
}
pub fn (inspector &DivInspector) json_buffer_id() ?u64 {
 if buffer := inspector.json_buffer { return buffer.id() }
 return none
}

// Resume points replace the awaited imported GPUI tasks. The task owns a clone
// of Project and its current native request. Dropping the inspector drops both.
pub fn (mut inspector DivInspector) poll_initialization(codec &StyleCodec, mut host Host) {
 mut task := inspector.initialization or { return }
 inspector.initialization = none
 operation := task.operation or { return }
 language_name := 'Rust'
 empty_path := ''
 result := host.poll(&operation)
 if result.state == .pending {
  inspector.initialization = task
  return
 }
 task.operation = none
 match task.step {
  .worktree {
   if result.state == .failed {
    task.json_error = result.message.clone()
    task.step = .language
    task.operation = host.begin(.rust_language, &task.project, &language_name, 0)
   } else {
    task.step = .open_path
    task.operation = host.begin(.open_path, &task.project, &empty_path, result.id)
   }
   inspector.initialization = task
  }
  .open_path {
   if result.state == .failed { task.json_error = result.message.clone() }
   else { task.json_buffer = host.resource('buffer', result.id) }
   task.step = .language
   task.operation = host.begin(.rust_language, &task.project, &language_name, 0)
   inspector.initialization = task
  }
  .language {
   task.step = .finished
   defer { task.project.release() }
   // Create Rust style buffer without adding it to the project / buffer_store, so that
   // Rust Analyzer doesn't get started for it.
   mut rust_buffer := ?Entity(none)
   if result.state == .ready { rust_buffer = host.local_rust_buffer(result.id) }
   if message := task.json_error {
    release_entity_option(rust_buffer)
    release_entity_option(task.json_buffer)
    inspector.load_error = 'Failed to create buffers for style editing: ${message}'
    inspector.state_value = .load_error
    return
   }
   if result.state == .failed {
    release_entity_option(task.json_buffer)
    inspector.load_error = 'Failed to create buffers for style editing: ${result.message}'
    inspector.state_value = .load_error
    return
   }
   inspector.json_buffer = task.json_buffer
   inspector.rust_buffer = rust_buffer
   inspector.state_value = .buffers_loaded
   // Initialize editors immediately instead of waiting for
   // `update_inspected_element`. This avoids continuing to show
   // "Loading..." until the user moves the mouse to a different element.
   if id := inspector.inspector_id {
    retained_id := id.clone()
    inspector.inspector_id = none
    if state := host.inspector_state(&retained_id) {
     inspector.update_inspected_element(&retained_id, state, codec, mut host)
     host.notify()
    }
   }
  }
  .finished {}
 }
}

pub fn create_buffer_in_project(path &string, project &Entity, mut host Host) Entity {
 // Open the JSON style buffer in the inspector-specific project, so that it runs the
 // JSON language server.
 return host.begin(.worktree, project, path, 0)
}

pub fn (inspector &DivInspector) create_editor(buffer &Entity, mut host Host) Entity {
 return host.create_editor(&inspector.project, buffer, &EditorOptions{})
}

pub fn (mut inspector DivInspector) update_inspected_element(id &string, state InspectorState, codec &StyleCodec, mut host Host) {
 style := state.base_style.clone()
 inspector.inspector_state_value = state
 if old_id := inspector.inspector_id { if old_id == *id { return } }
 inspector.inspector_id = id.clone()
 inspector.initial_style = style.clone()
 if inspector.state_value !in [.buffers_loaded, .ready] { return }
 mut rust := inspector.buffer_owner(true) or { return }
 defer { rust.release() }
 mut json_buffer := inspector.buffer_owner(false) or { return }
 defer { json_buffer.release() }
 mut json_editor := inspector.create_editor(&json_buffer, mut host)
 defer { json_editor.release() }
 mut rust_editor := inspector.create_editor(&rust, mut host)
 defer { rust_editor.release() }
 host.install_completion_provider(&rust_editor, inspector.downgrade())
 rust_style := inspector.reset_style_editors(&rust, &json_buffer, codec, mut host) or {
  inspector.json_style_error = err.msg()
  return
 }
 inspector.json_style_error = none
 inspector.subscriptions = [host.subscribe(&json_editor, .json_edited), host.subscribe(&rust_editor, .rust_edited)]
 inspector.unconvertible_style = style.subtract(&rust_style)
 inspector.json_style_overrides = Style{}
 inspector.rust_editor = rust_editor.clone()
 inspector.json_editor = json_editor.clone()
 inspector.state_value = .ready
}

pub fn (mut inspector DivInspector) reset_style(codec &StyleCodec, mut host Host) {
 if inspector.state_value != .ready { return }
 mut rust := inspector.buffer_owner(true) or { return }
 defer { rust.release() }
 mut json_buffer := inspector.buffer_owner(false) or { return }
 defer { json_buffer.release() }
 inspector.reset_style_editors(&rust, &json_buffer, codec, mut host) or {
  inspector.json_style_error = err.msg()
  return
 }
 inspector.json_style_error = none
}

pub fn (inspector &DivInspector) reset_style_editors(rust &Entity, json_buffer &Entity, codec &StyleCodec, mut host Host) !Style {
 json_text := codec.serialize(&inspector.initial_style, true) or {
  return error('Failed to convert style to JSON: ${err.msg()}')
 }
 code, rust_style := guess_rust_code_from_style(&inspector.initial_style, inspector.catalog.get())
 host.set_buffer_text(rust, code)
 snapshot := host.buffer_text(rust)
 _, unrecognized := inspector.style_from_rust_buffer_snapshot(&snapshot)
 set_rust_buffer_diagnostics(unrecognized, rust, mut host)
 host.set_buffer_text(json_buffer, json_text)
 return rust_style
}

pub fn (mut inspector DivInspector) json_buffer_edited(codec &StyleCodec, mut host Host) {
 if inspector.state_value != .ready { return }
 mut json_buffer := inspector.buffer_owner(false) or { return }
 defer { json_buffer.release() }
 mut rust := inspector.buffer_owner(true) or { return }
 defer { rust.release() }
 style_json := host.buffer_text(&json_buffer)
 new_style := codec.parse(&style_json) or { inspector.json_style_error = err.msg(); return }
 snapshot := host.buffer_text(&rust)
 rust_style, _ := inspector.style_from_rust_buffer_snapshot(&snapshot)
 mut combined := inspector.unconvertible_style.clone()
 combined.refine(&rust_style)
 // The serialization of `DefiniteLength::Fraction` does not perfectly
 // roundtrip because with f32, `(x / 100.0 * 100.0) == x` is not always
 // true (such as for `p_1_3`). This can cause these values to
 // erroneously appear in `json_style_overrides` since they are not
 // perfectly equal. Roundtripping before `subtract` fixes this.
 if encoded := codec.serialize(&combined, false) {
  if roundtrip := codec.parse(&encoded) { combined = roundtrip }
 }
 inspector.json_style_overrides = new_style.subtract(&combined)
 if id := inspector.inspector_id { host.set_inspector_style(&id, new_style) }
 host.refresh()
 inspector.json_style_error = none
}

pub fn (mut inspector DivInspector) handle_rust_completion_selection_change(completion ?string, codec &StyleCodec, mut host Host) {
 inspector.rust_completion = completion
 if inspector.state_value == .ready { inspector.update_json_style_from_rust(codec, mut host) }
}

pub fn (mut inspector DivInspector) update_json_style_from_rust(codec &StyleCodec, mut host Host) {
 mut rust := inspector.buffer_owner(true) or { return }
 defer { rust.release() }
 mut json_buffer := inspector.buffer_owner(false) or { return }
 defer { json_buffer.release() }
 snapshot := host.buffer_text(&rust)
 rust_style, unrecognized := inspector.style_from_rust_buffer_snapshot(&snapshot)
 set_rust_buffer_diagnostics(unrecognized, &rust, mut host)
 // Preserve parts of the json style which do not come from the unconvertible style or rust
 // style. This way user edits to the json style are preserved when they are not overridden
 // by the rust style.
 //
 // This results in a behavior where user changes to the json style that do overlap with the
 // rust style will get set to the rust style when the user edits the rust style. It would be
 // possible to update the rust style when the json style changes, but this is undesirable
 // as the user may be working on the actual code in the rust style.
 mut new_style := inspector.unconvertible_style.clone()
 new_style.refine(&inspector.json_style_overrides)
 new_style.refine(&rust_style)
 text := codec.serialize(&new_style, true) or { inspector.json_style_error = err.msg(); return }
 host.set_buffer_text(&json_buffer, text)
}

pub fn (inspector &DivInspector) style_from_rust_buffer_snapshot(snapshot &string) (Style, []Range) {
 mut names := []NameRange{}
 if completion := inspector.rust_completion {
  if range := inspector.rust_completion_replace_range {
   before := (*snapshot)[..range.start]
   after := (*snapshot)[range.end..]
   names = split_names(&before)
   names << NameRange{name: completion.clone()}
   // Rust deliberately leaves suffix ranges relative to the suffix snapshot.
   mut suffix := split_names(&after)
   for suffix.len > 0 { names << suffix.pop_left() }
  } else { names = split_names(snapshot) }
 } else { names = split_names(snapshot) }
 mut style := Style{}
 mut unknown := []Range{}
 catalog := inspector.catalog.get()
 for entry in names {
  mut recognized := false
  for method in catalog.methods {
   if method.name == entry.name {
    style = method.invoke(&style)
    recognized = true
    break
   }
  }
  if !recognized { if range := entry.range { unknown << range } }
 }
 return style, unknown
}

pub fn set_rust_buffer_diagnostics(ranges []Range, buffer &Entity, mut host Host) {
 mut entries := []Diagnostic{}
 for index, range in ranges { entries << Diagnostic{range: range, group_id: index} }
 host.set_diagnostics(buffer, 0, entries)
}

fn (inspector &DivInspector) buffer_owner(rust bool) ?Entity {
 if rust { if entity := inspector.rust_buffer { return entity.clone() } }
 else { if entity := inspector.json_buffer { return entity.clone() } }
 return none
}

fn (inspector &DivInspector) editor_owner(rust bool) ?Entity {
 if rust { if entity := inspector.rust_editor { return entity.clone() } }
 else { if entity := inspector.json_editor { return entity.clone() } }
 return none
}

fn release_entity_option(value ?Entity) {
 mut entity := value or { return }
 entity.release()
}
