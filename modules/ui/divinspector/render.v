// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/inspector_ui/src/div_inspector.rs.
module divinspector

fn label(text string, large bool) Node {
 return Node{kind: 'label', text: text, properties: {'size': if large { 'large' } else { 'default' }}}
}
fn error_node(text string) Node {
 return Node{kind: 'div', properties: {'width': 'full', 'border': '1', 'border_color': 'error'}, children: [label(text, false)]}
}

pub fn (inspector &DivInspector) render() Node {
 mut children := []Node{}
 if state := inspector.inspector_state_value {
  children << Node{kind: 'v_flex', children: [label('Layout', true), render_layout_state(&state)]}
 }
 match inspector.state_value {
  .loading, .buffers_loaded { children << label('Loading...', false) }
  .load_error { children << error_node(inspector.load_error.clone()) }
  .ready {
   mut rust := inspector.editor_owner(true) or { return Node{kind: 'v_flex', children: children} }
   defer { rust.release() }
   mut json_editor := inspector.editor_owner(false) or { return Node{kind: 'v_flex', children: children} }
   defer { json_editor.release() }
   children << Node{kind: 'v_flex', properties: {'gap': '2'}, children: [
    Node{kind: 'h_flex', properties: {'justify': 'between'}, children: [label('Rust Style', true),
     Node{kind: 'icon_button', id: 'reset-style', properties: {'icon': 'eraser'}, tooltip: 'Reset style', action: .reset_style, listener: inspector.downgrade()}]},
    Node{kind: 'div', properties: {'height': '64'}, children: [Node{kind: 'editor', entity_id: rust.id(), entity: rust.clone()}]}]}
   mut json_children := [label('JSON Style', true), Node{kind: 'div', properties: {'height': '128'}, children: [Node{kind: 'editor', entity_id: json_editor.id(), entity: json_editor.clone()}]}]
   if message := inspector.json_style_error { json_children << error_node(message.clone()) }
   children << Node{kind: 'v_flex', properties: {'gap': '2'}, children: json_children}
  }
 }
 return Node{kind: 'v_flex', properties: {'size': 'full', 'gap': '2'}, children: children}
}

pub fn (mut inspector DivInspector) dispatch(action Action, codec &StyleCodec, mut host Host) {
 if action == .reset_style { inspector.reset_style(codec, mut host) }
}

pub fn (node &Node) dispatch_listener(mut inspector DivInspector, codec &StyleCodec, mut host Host) bool {
 listener := node.listener or { return false }
 mut owner := listener.upgrade() or { return false }
 defer { owner.release() }
 if owner.id() != inspector.identity.id() { return false }
 inspector.dispatch(node.action, codec, mut host)
 return true
}

pub fn render_layout_state(state &InspectorState) Node {
 bounds := state.bounds
 bottom := Point{x: bounds.origin.x + bounds.size.width, y: bounds.origin.y + bounds.size.height}
 content_text := if state.content_size != bounds.size { 'Content size: (${state.content_size.width}, ${state.content_size.height})' } else { '' }
 return Node{kind: 'v_flex', children: [
  Node{kind: 'div', properties: {'text': 'ui'}, children: [
   Node{kind: 'text', text: 'Bounds: ⌜(${bounds.origin.x}, ${bounds.origin.y}) - (${bottom.x}, ${bottom.y})⌟'},
   Node{kind: 'text', text: 'Size: (${bounds.size.width}, ${bounds.size.height})'}]},
  Node{kind: 'div', id: 'content-size', properties: {'text': 'ui'}, tooltip: "Size of the element's children", text: content_text}]}
}

pub fn (node &Node) retained_entity() ?Entity {
 if entity := node.entity { return entity.clone() }
 return none
}

pub fn (node &Node) listener_alive() bool {
 listener := node.listener or { return false }
 mut owner := listener.upgrade() or { return false }
 owner.release()
 return true
}
