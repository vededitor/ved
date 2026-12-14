// SPDX-License-Identifier: GPL-3.0-or-later
module replsessionsui

import sync.arc

pub struct FocusState implements Owned {
pub:
	id u64
}

pub struct Project implements Owned {
pub:
	id         u64
	via_collab bool
}

pub struct ProjectPath implements Owned {
pub:
	worktree_id u64
}

pub struct Buffer implements Drop {
pub mut:
	language     []arc.Arc[string]
	project_path ?ProjectPath
}

pub struct Editor implements Drop {
pub:
	id                u64
	use_modal_editing bool
	singleton         bool
pub mut:
	projects []arc.Arc[Project]
	buffers  []arc.Arc[Buffer]
}

pub struct KernelSpecification {
pub:
	name string
}

pub struct Session implements Owned {
pub:
	id u64
}

pub struct ReplStore implements Drop {
pub mut:
	pure_jupyter_specs []arc.Arc[KernelSpecification]
	sessions           []arc.Arc[Session]
}

pub fn (mut store ReplStore) drop() {
	for store.pure_jupyter_specs.len > 0 {
		mut spec := store.pure_jupyter_specs.pop()
		spec.drop()
	}
	for store.sessions.len > 0 {
		mut session := store.sessions.pop()
		session.drop()
	}
	unsafe {
		store.pure_jupyter_specs.free()
		store.sessions.free()
	}
}

pub interface OtherItemValue {
	native_id() u64
}

pub struct OtherItem implements Drop {
pub:
	owner arc.Arc[OtherItemValue]
}

pub struct ReplPageItem implements Drop {
pub:
	page arc.Arc[ReplSessionsPage]
}

pub type WorkspaceItem = OtherItem | ReplPageItem

pub struct Workspace implements Drop {
pub:
	id u64
pub mut:
	active_items []WorkspaceItem
}

pub enum BufferEvent {
	language_changed
	other
}

pub struct ItemEvent implements Copy {
pub:
	native_id u32
}

pub interface ItemEventSink {
mut:
	emit(event ItemEvent)
}

pub enum FocusEvent {
	entered
	exited
}

pub interface SubscriptionResource {
mut:
	cancel()
}

pub struct Subscription implements Drop {
mut:
	resources []SubscriptionResource
}

pub fn subscription(resource SubscriptionResource) Subscription {
	return Subscription{ resources: [resource] }
}

pub fn (mut lease Subscription) drop() {
	for lease.resources.len > 0 {
		mut resource := lease.resources.pop()
		resource.cancel()
		drop_owned(resource)
	}
	unsafe { lease.resources.free() }
}

pub struct Node implements Drop {
pub mut:
	kind     string
	id       string
	text     []arc.Arc[string]
	styles   []string
	children []Node
	sessions []arc.Arc[Session]
	actions  []Action
	urls     []string
}

// Detached observers and actions are owned by the native registry. Each typed
// callback below retains the same strong/weak captures as its Rust closure.
pub interface Host {
	observe_workspaces(observer WorkspaceObserver) !
	observe_editors(observer EditorObserver) !
	install_workspace_actions(workspace &arc.Arc[Workspace], actions WorkspaceActions) !
	defer_editor_setup(setup DeferredEditorSetup) !
	subscribe_buffer(buffer &arc.Arc[Buffer], listener BufferLanguageListener) !
	install_editor_action(editor &arc.Arc[Editor], binding RunBinding) !
	global_store() !arc.Arc[ReplStore]
	refresh_python_and_log(store &arc.Arc[ReplStore], worktree_id u64, project arc.Arc[Project]) !
	refresh_kernelspecs_and_detach(store &arc.Arc[ReplStore]) !
	jupyter_enabled() !bool
	run_and_log(request RunRequest) !
	new_focus_handle() !arc.Arc[FocusState]
	subscribe_focus(listener FocusListener, event FocusEvent) !Subscription
	notify_page(page &arc.Arc[ReplSessionsPage]) !
	activate_page(workspace &arc.Arc[Workspace], page arc.Arc[ReplSessionsPage], local bool, focus bool) !
	add_page(workspace &arc.Arc[Workspace], page arc.Arc[ReplSessionsPage], activate bool) !
	ensure_kernelspecs(store &arc.Arc[ReplStore]) !
	open_url(url string) !
	render(node Node) !
}

pub struct MissingHost {}

pub fn (_ &MissingHost) observe_workspaces(_ WorkspaceObserver) ! {
	return error('workspace observer adapter unavailable')
}

pub fn (_ &MissingHost) observe_editors(_ EditorObserver) ! {
	return error('editor observer adapter unavailable')
}

pub fn (_ &MissingHost) install_workspace_actions(_ &arc.Arc[Workspace], _ WorkspaceActions) ! {
	return error('workspace action registry adapter unavailable')
}

pub fn (_ &MissingHost) defer_editor_setup(_ DeferredEditorSetup) ! {
	return error('deferred editor update adapter unavailable')
}

pub fn (_ &MissingHost) subscribe_buffer(_ &arc.Arc[Buffer], _ BufferLanguageListener) ! {
	return error('buffer event subscription adapter unavailable')
}

pub fn (_ &MissingHost) install_editor_action(_ &arc.Arc[Editor], _ RunBinding) ! {
	return error('editor action registry adapter unavailable')
}

pub fn (_ &MissingHost) global_store() !arc.Arc[ReplStore] {
	return error('global ReplStore adapter unavailable')
}

pub fn (_ &MissingHost) refresh_python_and_log(_ &arc.Arc[ReplStore], _ u64, _ arc.Arc[Project]) ! {
	return error('Python kernelspec refresh task adapter unavailable')
}

pub fn (_ &MissingHost) refresh_kernelspecs_and_detach(_ &arc.Arc[ReplStore]) ! {
	return error('kernelspec refresh task adapter unavailable')
}

pub fn (_ &MissingHost) jupyter_enabled() !bool {
	return error('JupyterSettings adapter unavailable')
}

pub fn (_ &MissingHost) run_and_log(_ RunRequest) ! {
	return error('REPL run task adapter unavailable')
}

pub fn (_ &MissingHost) new_focus_handle() !arc.Arc[FocusState] {
	return error('GPUI focus adapter unavailable')
}

pub fn (_ &MissingHost) subscribe_focus(_ FocusListener, _ FocusEvent) !Subscription {
	return error('focus subscription adapter unavailable')
}

pub fn (_ &MissingHost) notify_page(_ &arc.Arc[ReplSessionsPage]) ! {
	return error('GPUI page notification adapter unavailable')
}

pub fn (_ &MissingHost) activate_page(_ &arc.Arc[Workspace], _ arc.Arc[ReplSessionsPage], _ bool, _ bool) ! {
	return error('workspace item activation adapter unavailable')
}

pub fn (_ &MissingHost) add_page(_ &arc.Arc[Workspace], _ arc.Arc[ReplSessionsPage], _ bool) ! {
	return error('workspace pane insertion adapter unavailable')
}

pub fn (_ &MissingHost) ensure_kernelspecs(_ &arc.Arc[ReplStore]) ! {
	return error('kernelspec discovery adapter unavailable')
}

pub fn (_ &MissingHost) open_url(_ string) ! { return error('native URL opener unavailable') }

pub fn (_ &MissingHost) render(_ Node) ! { return error('GPUI REPL renderer unavailable') }

pub fn (mut buffer Buffer) drop() {
	for buffer.language.len > 0 {
		mut name := buffer.language.pop()
		name.drop()
	}
	unsafe { buffer.language.free() }
}

pub fn (mut editor Editor) drop() {
	for editor.projects.len > 0 {
		mut owner := editor.projects.pop()
		owner.drop()
	}
	for editor.buffers.len > 0 {
		mut owner := editor.buffers.pop()
		owner.drop()
	}
	unsafe {
		editor.projects.free()
		editor.buffers.free()
	}
}

pub fn (mut item OtherItem) drop() { item.owner.drop() }

pub fn (mut item ReplPageItem) drop() { item.page.drop() }

pub fn (mut workspace Workspace) drop() {
	for workspace.active_items.len > 0 { drop_owned(workspace.active_items.pop()) }
	unsafe { workspace.active_items.free() }
}

pub fn (mut node Node) drop() {
	for node.text.len > 0 {
		mut value := node.text.pop()
		value.drop()
	}
	for node.sessions.len > 0 {
		mut value := node.sessions.pop()
		value.drop()
	}
	for node.children.len > 0 { drop_owned(node.children.pop()) }
	unsafe {
		node.text.free()
		node.sessions.free()
		node.children.free()
	}
}
