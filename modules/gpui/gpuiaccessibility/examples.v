// SPDX-License-Identifier: GPL-3.0-or-later
// Executable V counterparts of the examples in gpui/src/_accessibility.rs.
// The ranked Rust file is documentation-only and declares no production API.
// See docs/gpuiaccessibility_guide.md for the translated guide and source_comments.v
// for the exact upstream comment ledger.
module gpuiaccessibility

pub const guide_title = 'Accessibility in GPUI'

pub enum Role { button label document slider text_input text_run }
pub enum AccessibleAction { click increment }

pub struct Element {
pub:
	id ?string
	role ?Role
	text string
	children []Element
}

pub fn div(id ?string, role ?Role, children []Element) Element { return Element{id: id, role: role, children: children} }
pub fn text_at(file &string, line int, column int, text string) Element {
	return Element{id: '${*file}:${line}:${column}', role: .label, text: text}
}
pub fn inaccessible_text(text string) Element { return Element{text: text} }
pub fn (element Element) with_id(id string) Element {
	return Element{id: id, role: element.role, text: element.text, children: element.children}
}

pub struct AccessibleNode {
pub:
	global_id []string
	role Role
	text string
}

fn global_key(parts &[]string) string {
	mut result := ''.to_owned()
	for part in parts { result += '${part.len}:${part}' }
	return result
}

fn collect(element &Element, parent_ids &[]string, mut seen map[string]bool, mut out []AccessibleNode) ! {
	mut path := parent_ids.clone()
	if id := element.id {
		path << id.clone()
		key := global_key(&path)
		if key in seen { return error('duplicate global element ID') }
		seen[key] = true
		if role := element.role { out << AccessibleNode{global_id: path.clone(), role: role, text: element.text.clone()} }
	}
	for child in element.children { collect(&child, &path, mut seen, mut out)! }
}

// A checked teaching model of the guide's ID composition. Native GPUI owns
// its real render walk and AccessKit IDs; this is not a replacement backend.
pub fn accessible_nodes(root &Element) ![]AccessibleNode {
	mut seen := map[string]bool{}
	mut out := []AccessibleNode{}
	collect(root, &[]string{}, mut seen, mut out)!
	return out
}

pub struct ExampleState { pub mut: position int notifications int }
pub struct ActionHandler {
pub:
	action AccessibleAction
	payload []int
	invoke fn (&[]int, mut ExampleState) @[required]
}
pub fn (handler &ActionHandler) dispatch(action AccessibleAction, mut state ExampleState) bool {
	if handler.action != action { return false }
	handler.invoke(&handler.payload, mut state)
	return true
}
pub fn increment_action(_ &[]int, mut state ExampleState) { state.position++; state.notifications++ }
pub fn slider_handler() ActionHandler { return ActionHandler{action: .increment, invoke: increment_action} }
pub fn click_handler(callback fn (&[]int, mut ExampleState), payload []int) ActionHandler {
	return ActionHandler{action: .click, payload: payload, invoke: callback}
}

pub struct TextPosition { pub: node_id u64 character_index int }
pub struct TextSelection { pub: anchor TextPosition focus TextPosition }
pub struct TextRun {
pub:
	id u64
	role Role = .text_run
	value string
	character_lengths []u8
}
pub struct SyntheticTree {
pub:
	parent_role Role = .text_input
	children []TextRun
	selection TextSelection
}

pub fn synthetic_text(text string, cursor int) SyntheticTree {
	mut lengths := []u8{}
	for character in text.runes() { lengths << u8(character.str().len) }
	caret := TextPosition{node_id: 0, character_index: cursor}
	return SyntheticTree{children: [TextRun{id: 0, value: text, character_lengths: lengths}],
		selection: TextSelection{anchor: caret, focus: caret}}
}

pub interface AccessibilityBackend { publish([]AccessibleNode) ! }
pub struct MissingBackend {}
pub fn (_ MissingBackend) publish(_ []AccessibleNode) ! { return error('missing native GPUI/AccessKit accessibility backend') }
