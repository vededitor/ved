// SPDX-License-Identifier: Apache-2.0
module gpuilist

import sync.arc

pub fn new_host_resource(id u64, release fn (u64)) HostResource {
	$if !ownership ? {
		$compile_error('gpuilist requires V -ownership')
	}
	return HostResource{ id: id, core: arc.new(ResourceCore{ id: id, release: release }) }
}

pub fn clone_resource(resource &HostResource) HostResource {
	return HostResource{ id: resource.id, core: resource.core.clone() }
}

pub fn (resource &HostResource) clone() HostResource { return clone_resource(resource) }

@[markused]
fn (mut core ResourceCore) drop() { release_resource(mut core) }

fn release_resource(mut core ResourceCore) { core.release(core.id) }

@[markused]
pub fn (mut resource HostResource) drop() { drop_resource(mut resource) }

fn drop_resource(mut resource HostResource) { resource.core.drop() }

pub fn resource_strong_count(resource &HostResource) u64 { return resource.core.strong_count() }

pub fn downgrade_resource(resource &HostResource) WeakResource {
	return WeakResource{ id: resource.id, core: resource.core.downgrade() }
}

pub fn (weak &WeakResource) clone() WeakResource { return clone_weak_resource(weak) }

fn clone_weak_resource(weak &WeakResource) WeakResource {
	return WeakResource{ id: weak.id, core: weak.core.clone() }
}

pub fn upgrade_resource(weak &WeakResource) []HostResource {
	if core := weak.core.upgrade() { return [HostResource{ id: weak.id, core: core }] }
	return []HostResource{}
}

@[markused]
pub fn (mut weak WeakResource) drop() { drop_weak_resource(mut weak) }

fn drop_weak_resource(mut weak WeakResource) { weak.core.drop() }

pub fn (focus &FocusHandle) clone() FocusHandle { return clone_focus(focus) }

fn clone_focus(focus &FocusHandle) FocusHandle {
	return FocusHandle{ owner: clone_resource(&focus.owner), contains: focus.contains }
}

pub fn (handler &ChildScrollHandler) clone() ChildScrollHandler {
	return clone_child_handler(handler)
}

fn clone_child_handler(handler &ChildScrollHandler) ChildScrollHandler {
	return ChildScrollHandler{ owner: clone_resource(&handler.owner), call: handler.call }
}

pub fn (style &StyleRefinement) clone() StyleRefinement { return clone_style_refinement(style) }

fn clone_style_refinement(style &StyleRefinement) StyleRefinement {
	return StyleRefinement{ attachment: style.attachment.clone(), padding: style.padding, border_widths: style.border_widths, overflow_y_scroll: style.overflow_y_scroll, text_style: style.text_style.clone() }
}

fn (item &ListItem) clone() ListItem { return clone_item(item) }

fn clone_item(item &ListItem) ListItem {
	return ListItem{ measured: item.measured, size_hint: item.size_hint, focus: item.focus.clone() }
}

fn (tree &ItemTree) clone() ItemTree { return clone_tree(tree) }

fn clone_tree(tree &ItemTree) ItemTree { return ItemTree{ core: tree.core.clone() } }

@[markused]
fn (mut tree ItemTree) drop() { drop_tree(mut tree) }

fn drop_tree(mut tree ItemTree) { tree.core.drop() }

pub fn clone_state(state &ListState) ListState { return ListState{ core: state.core.clone() } }

pub fn (state &ListState) clone() ListState { return clone_state(state) }

pub fn state_strong_count(state &ListState) u64 { return state.core.strong_count() }

pub fn downgrade_state(state &ListState) WeakListState {
	return WeakListState{ core: state.core.downgrade() }
}

pub fn (weak &WeakListState) clone() WeakListState { return clone_weak_state(weak) }

fn clone_weak_state(weak &WeakListState) WeakListState {
	return WeakListState{ core: weak.core.clone() }
}

pub fn upgrade_state(weak &WeakListState) []ListState {
	if core := weak.core.upgrade() { return [ListState{ core: core }] }
	return []ListState{}
}

@[markused]
pub fn (mut state ListState) drop() { drop_state(mut state) }

fn drop_state(mut state ListState) { state.core.drop() }

@[markused]
pub fn (mut weak WeakListState) drop() { drop_weak_state(mut weak) }

fn drop_weak_state(mut weak WeakListState) { weak.core.drop() }

@[markused]
fn (mut core StateCore) drop() { drop_state_core(mut core) }

fn drop_state_core(mut core StateCore) {
	lock core.state {
		core.state.items.drop()
		core.state.scroll_handler.clear()
		core.state.item_measurement_ready.clear()
	}
	core.borrowed.drop()
}
