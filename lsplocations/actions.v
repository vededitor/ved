// SPDX-License-Identifier: GPL-3.0-or-later
module lsplocations

import sync.arc

pub fn initialize(mut host Host) { host.detach(host.observe_new_editors()) }
pub fn register(editor &arc.Arc[NativeEntity], mut host Host) {
	if !host.editor_is_full(editor.get().id) { return }
	host.detach(host.register_action_renderer(editor.get().id))
	handle := editor.downgrade()
	for kind in [PickerKind.definition, .declaration, .implementation, .type_definition, .references] {
		host.detach(host.register_navigation(editor.get().id, kind, handle.clone()))
	}
}
pub fn render_actions(editor &arc.Arc[NativeEntity], mut host Host) {
	if host.editor_lsp_enabled(editor.get().id) { host.register_definition_listener(editor.get().id) }
}
pub fn dispatch_definition_action(action &DefinitionAction, phase DispatchPhase, mut host Host) {
	if phase == .bubble { handle_definition_locations(action, mut host) }
}
pub fn handle_nav_action(open_results_in ?OpenResultsIn, kind PickerKind, editor &arc.Weak[NativeEntity], mut host Host) {
	location := open_results_in or { host.open_results_setting() }
	if location != .picker { host.propagate(); return }
	open_for_editor(kind, editor.clone(), mut host)
}
pub fn open_for_editor(kind PickerKind, weak arc.Weak[NativeEntity], mut host Host) {
	mut editor := weak.upgrade() or { return }
	defer { editor.drop() }
	mut workspaces := host.workspace(editor.get().id)
	defer { unsafe { workspaces.free() } }
	if workspaces.len == 0 { return }
	assert workspaces.len == 1
	open(kind, editor.clone(), owner_at(&workspaces, 0), mut host)
}
pub fn handle_definition_locations(action &DefinitionAction, mut host Host) {
	mut editor := action.editor.upgrade() or { return }
	defer { editor.drop() }
	if !host.editor_lsp_enabled(editor.get().id) || !host.can_resolve(editor.get().id, action.position) { return }
	mut workspaces := host.workspace(editor.get().id)
	defer { unsafe { workspaces.free() } }
	if workspaces.len == 0 { host.propagate(); return }
	assert workspaces.len == 1
	if host.open_results_setting() != .picker { host.propagate(); return }
	for index in 0 .. action.locations.len {
		if !host.buffer_has_file(action.locations[index].buffer.get().id) { host.propagate(); return }
	}
	mut matches := build_location_matches(&action.locations, mut host)
	defer { unsafe { matches.free() } }
	if matches.len < 2 { host.propagate(); return }
	kind := match action.kind { .symbol { PickerKind.definition } .typ { PickerKind.type_definition } .declaration { PickerKind.declaration } .implementation { PickerKind.implementation } }
	workspace := owner_at(&workspaces, 0)
	project := host.project(workspace.get().id)
	host.toggle_modal(workspace.get().id, kind, matches.clone(), project, action.editor.clone(), action.origin.clone())
}
pub fn new_picker(kind PickerKind, matches []LocationMatch, project arc.Arc[NativeEntity], editor arc.Weak[NativeEntity], origin []NavigationEntry, mut host Host) LspLocationsPicker {
	preview := host.create_preview(project.clone())
	delegate := new_delegate(kind, matches, project, editor, origin)
	picker := host.create_picker(delegate, preview)
	subscription := host.subscribe_dismiss(picker.get().id)
	return LspLocationsPicker{picker: picker, subscription: subscription}
}
pub fn (picker &LspLocationsPicker) focus_handle(mut host Host) arc.Arc[NativeEntity] { return host.focus_handle(picker.picker.get().id) }
pub fn (picker &LspLocationsPicker) render() PickerRender { return PickerRender{child: picker.picker.clone()} }
pub fn picker_dismissed(mut host Host) { host.emit_dismiss() }

fn owner_at['a](owners &'a []arc.Arc[NativeEntity], index int) &'a arc.Arc[NativeEntity] { return &(*owners)[index] }
