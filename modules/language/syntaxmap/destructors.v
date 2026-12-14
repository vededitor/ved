// SPDX-License-Identifier: GPL-3.0-or-later
// Destructors release stored fields and are safe after explicit early cleanup.
module syntaxmap

@[markused]
pub fn (mut value Tree) drop() {
	value.native.drop()
}

@[markused]
pub fn (mut value Node) drop() {
	value.native.drop()
	value.parent_kind.clear()
	unsafe { value.parent_kind.free() }
}

@[markused]
pub fn (mut value Capture) drop() {
	value.node.drop()
}

@[markused]
pub fn (mut value Query) drop() {
	value.native.drop()
	value.patterns.clear()
	unsafe { value.patterns.free() }
}

@[markused]
pub fn (mut value QueryMatch) drop() {
	value.captures.clear()
	unsafe { value.captures.free() }
}

@[markused]
pub fn (mut value Grammar) drop() {
	value.native.drop()
	value.injections.clear()
	unsafe { value.injections.free() }
	value.overrides.clear()
	unsafe { value.overrides.free() }
	value.queries.clear()
	unsafe { value.queries.free() }
}

@[markused]
pub fn (mut value Language) drop() {
	unsafe { value.name.free() }
	value.grammars.clear()
	unsafe { value.grammars.free() }
	value.native.drop()
}

@[markused]
pub fn (mut value BufferSnapshot) drop() {
	value.native.drop()
	value.version.drop()
	value.bytes.clear()
	unsafe { value.bytes.free() }
}

@[markused]
pub fn (mut value LayerEntry) drop() {
	value.parsed_tree.drop()
	value.languages.clear()
	unsafe { value.languages.free() }
	unsafe { value.pending_name.free() }
	value.included_sub_ranges.clear()
	unsafe { value.included_sub_ranges.free() }
}

@[markused]
pub fn (mut value OwnedSyntaxLayer) drop() {
	value.language.drop()
	value.tree.drop()
	value.host.drop()
}

@[markused]
pub fn (mut value ParseStep) drop() {
	value.languages.clear()
	unsafe { value.languages.free() }
	unsafe { value.pending_name.free() }
	value.included_ranges.clear()
	unsafe { value.included_ranges.free() }
	value.parent_layer_changed_ranges.clear()
	unsafe { value.parent_layer_changed_ranges.free() }
}

@[markused]
pub fn (mut value InjectionGroup) drop() {
	value.language.drop()
	value.ranges.clear()
	unsafe { value.ranges.free() }
}

@[markused]
pub fn (mut value Host) drop() {
	value.context.drop()
}

@[markused]
pub fn (mut value BufferRequest) drop() {
	value.version.drop()
}

@[markused]
pub fn (mut value BufferReply) drop() {
	unsafe { value.text.free() }
	value.edits.clear()
	unsafe { value.edits.free() }
}

@[markused]
pub fn (mut value TreeRequest) drop() {
	value.tree.drop()
	value.other_tree.drop()
	value.parser.drop()
	value.grammar.drop()
	value.ranges.clear()
	unsafe { value.ranges.free() }
}

@[markused]
pub fn (mut value TreeReply) drop() {
	unsafe { value.text.free() }
	value.trees.clear()
	unsafe { value.trees.free() }
	value.handles.clear()
	unsafe { value.handles.free() }
	value.nodes.clear()
	unsafe { value.nodes.free() }
	value.ranges.clear()
	unsafe { value.ranges.free() }
}

@[markused]
pub fn (mut value QueryRequest) drop() {
	value.cursor.drop()
	value.query.drop()
	value.node.drop()
	value.buffer.drop()
	value.bytes.clear()
	unsafe { value.bytes.free() }
}

@[markused]
pub fn (mut value QueryReply) drop() {
	value.handles.clear()
	unsafe { value.handles.free() }
	value.captures.clear()
	unsafe { value.captures.free() }
	value.matches.clear()
	unsafe { value.matches.free() }
}

@[markused]
pub fn (mut value ParseRequest) drop() {
	value.parser.drop()
	value.text.clear()
	unsafe { value.text.free() }
	value.old_trees.clear()
	unsafe { value.old_trees.free() }
}

@[markused]
pub fn (mut value MapCapture) drop() {
	value.node.drop()
}

@[markused]
pub fn (mut value MapMatch) drop() {
	value.language.drop()
	value.captures.clear()
	unsafe { value.captures.free() }
}

@[markused]
pub fn (mut value InjectionConfig) drop() {
	value.query.drop()
	value.patterns.clear()
	unsafe { value.patterns.free() }
}

@[markused]
pub fn (mut value OverrideConfig) drop() {
	value.query.drop()
	value.values.clear()
	unsafe { value.values.free() }
}
