// SPDX-License-Identifier: GPL-3.0-or-later
module replsessionsui

import sync.arc

pub fn refresh_python_kernelspecs_for_buffer(buffer &arc.Arc[Buffer], project &arc.Arc[Project], host &Host) ! {
	current := buffer.get()
	if current.language.len == 0 || *current.language[0].get() != 'Python' { return }
	path := current.project_path or { return }
	mut store := host.global_store()!
	defer { store.drop() }
	host.refresh_python_and_log(&store, path.worktree_id, project.clone())!
}

pub enum Action {
	/// Runs the current cell and advances to the next one.
	run
	/// Runs the current cell without advancing.
	run_in_place
	/// Clears all outputs in the REPL.
	clear_outputs
	/// Clears the output of the cell at the current cursor position.
	clear_current_output
	/// Opens the REPL sessions panel.
	sessions
	/// Interrupts the currently running kernel.
	interrupt
	/// Shuts down the current kernel.
	shutdown
	/// Restarts the current kernel.
	restart
	/// Refreshes the list of available kernelspecs.
	refresh_kernelspecs
}

pub fn init(host &Host) ! {
	host.observe_workspaces(WorkspaceObserver{})!
	host.observe_editors(EditorObserver{})!
}

pub struct WorkspaceObserver implements Owned {}

pub fn (_ &WorkspaceObserver) observe(workspace &arc.Arc[Workspace], host &Host) ! {
	host.install_workspace_actions(workspace, WorkspaceActions{ workspace: workspace.downgrade() })!
}

pub struct WorkspaceActions implements Drop {
	workspace arc.Weak[Workspace]
}

pub fn (mut actions WorkspaceActions) drop() { actions.workspace.drop() }

pub fn (actions &WorkspaceActions) sessions(host &Host) !bool {
	mut workspace := actions.workspace.upgrade() or { return false }
	defer { workspace.drop() }
	for index in 0 .. workspace.get().active_items.len {
		item := &workspace.get().active_items[index]
		if item is ReplPageItem {
			host.activate_page(&workspace, item.page.clone(), true, true)!
			return true
		}
	}
	page := new_page(host)!
	host.add_page(&workspace, page, true)!
	return true
}

pub fn (_ &WorkspaceActions) refresh_kernelspecs(host &Host) ! {
	mut store := host.global_store()!
	defer { store.drop() }
	host.refresh_kernelspecs_and_detach(&store)!
}

pub struct EditorObserver implements Owned {}

pub fn (_ &EditorObserver) observe(editor &arc.Arc[Editor], has_window bool, host &Host) !bool {
	if !has_window || !editor.get().use_modal_editing || !editor.get().singleton { return false }
	host.defer_editor_setup(DeferredEditorSetup{ editor: editor.downgrade() })!
	return true
}

pub struct DeferredEditorSetup implements Owned, Drop {
	editor arc.Weak[Editor]
}

pub fn (mut setup DeferredEditorSetup) drop() { setup.editor.drop() }

pub fn (setup DeferredEditorSetup) run(host &Host) !bool {
	mut owned_setup := setup
	defer { owned_setup.drop() }
	mut editor := owned_setup.editor.upgrade() or { return false }
	defer { editor.drop() }
	if editor.get().projects.len == 0 || editor.get().projects[0].get().via_collab { return false }
	mut project := editor.get().projects[0].clone()
	defer { project.drop() }
	// Subscribe to the buffer's `LanguageChanged` events so remote projects,
	// where language detection can complete after the editor is observed,
	// still trigger a kernelspec refresh. Without this the REPL UI stays
	// hidden until something else populates the global kernel list.
	if editor.get().buffers.len > 0 {
		mut buffer := editor.get().buffers[0].clone()
		defer { buffer.drop() }
		refresh_python_kernelspecs_for_buffer(&buffer, &project, host)!
		host.subscribe_buffer(&buffer, BufferLanguageListener{ editor: editor.downgrade(), project: project.clone() })!
	}
	host.install_editor_action(&editor, RunBinding{ editor: editor.downgrade(), advance: true })!
	host.install_editor_action(&editor, RunBinding{ editor: editor.downgrade(), advance: false })!
	return true
}

pub struct BufferLanguageListener implements Drop {
	editor  arc.Weak[Editor]
	project arc.Arc[Project]
}

pub fn (mut listener BufferLanguageListener) drop() {
	listener.editor.drop()
	listener.project.drop()
}

pub fn (listener &BufferLanguageListener) invoke(buffer &arc.Arc[Buffer], event BufferEvent, host &Host) !bool {
	mut owner := listener.editor.upgrade() or { return false }
	defer { owner.drop() }
	if event == .language_changed {
		refresh_python_kernelspecs_for_buffer(buffer, &listener.project, host)!
	}
	return true
}

pub struct RunBinding implements Drop {
	editor arc.Weak[Editor]
pub:
	advance bool
}

pub fn (mut binding RunBinding) drop() { binding.editor.drop() }

pub struct RunRequest implements Drop {
pub:
	editor  arc.Weak[Editor]
	advance bool
}

pub fn (mut request RunRequest) drop() { request.editor.drop() }

pub fn (binding &RunBinding) invoke(host &Host) !bool {
	if !host.jupyter_enabled()! { return false }
	host.run_and_log(RunRequest{ editor: binding.editor.clone(), advance: binding.advance })!
	return true
}

pub struct ReplSessionsPage implements Drop {
	focus arc.Arc[FocusState]
mut:
	subscriptions []Subscription
}

pub fn (mut page ReplSessionsPage) drop() {
	page.focus.drop()
	for page.subscriptions.len > 0 { drop_owned(page.subscriptions.pop()) }
	unsafe { page.subscriptions.free() }
}

pub fn new_page(host &Host) !arc.Arc[ReplSessionsPage] {
	focus := host.new_focus_handle()!
	page := arc.new(ReplSessionsPage{ focus: focus })
	entered := host.subscribe_focus(FocusListener{ owner: page.downgrade() }, .entered)!
	mut state := unsafe { page.get() }
	state.subscriptions << entered
	exited := host.subscribe_focus(FocusListener{ owner: page.downgrade() }, .exited)!
	state.subscriptions << exited
	return page
}

pub struct FocusListener implements Drop {
	owner arc.Weak[ReplSessionsPage]
}

pub fn (mut listener FocusListener) drop() { listener.owner.drop() }

pub fn (listener &FocusListener) invoke(host &Host) !bool {
	mut page := listener.owner.upgrade() or { return false }
	defer { page.drop() }
	host.notify_page(&page)!
	return true
}

pub fn (page &ReplSessionsPage) focus_handle() arc.Arc[FocusState] { return page.focus.clone() }

pub fn (_ &ReplSessionsPage) tab_content_text() string { return 'REPL Sessions' }

pub fn (_ &ReplSessionsPage) telemetry_event_text() ?string { return 'REPL Session Started' }

pub fn (_ &ReplSessionsPage) show_toolbar() bool { return false }

pub fn to_item_events(event &ItemEvent, mut sink ItemEventSink) {
	sink.emit(ItemEvent{ native_id: event.native_id })
}

pub fn (_ &ReplSessionsPage) render(host &Host) !Node {
	mut store := host.global_store()!
	defer { store.drop() }
	host.ensure_kernelspecs(&store)!
	mut kernel_specifications := []arc.Arc[KernelSpecification]{}
	for i in 0 .. store.get().pure_jupyter_specs.len {
		kernel_specifications << store.get().pure_jupyter_specs[i].clone()
	}
	mut sessions := []arc.Arc[Session]{}
	for i in 0 .. store.get().sessions.len { sessions << store.get().sessions[i].clone() }
	// When there are no kernel specifications, show a link to the Zed docs explaining how to
	// install kernels. It can be assumed they don't have a running kernel if we have no
	// specifications.
	if kernel_specifications.len == 0 {
		instructions := 'To start interactively running code in your editor, you need to install and configure Jupyter kernels.'
		mut container := new_container('No Jupyter Kernels Available')
		container.extend([Node{ kind: 'label', text: [arc.new(instructions)] }, Node{
			kind:     'h_flex'
			styles:   ['w_full', 'p_4', 'justify_center', 'gap_2']
			children: [Node{
				kind:   'button'
				id:     'install-kernels'
				styles: [
					'filled',
					'size_large',
					'modal_surface',
				]
				text:   [arc.new('Install Kernels'.to_owned())]
				urls:   ['https://zed.dev/docs/repl#language-specific-instructions']
			}]
		}])
		return container.render()
	}
	// When there are no sessions, show the command to run code in an editor
	if sessions.len == 0 {
		instructions := "To run code in a Jupyter kernel, select some code and use the 'repl::Run' command."
		mut container := new_container('No Jupyter Kernel Sessions')
		container.extend([Node{
			kind:     'v_flex'
			children: [
				Node{ kind: 'label', text: [arc.new(instructions)] },
				Node{ kind: 'key_binding', actions: [.run] },
			]
		}])
		return container.render()
	}
	mut container := new_container('Jupyter Kernel Sessions')
	for sessions.len > 0 {
		container.extend([Node{ kind: 'session', sessions: [sessions.pop_left()] }])
	}
	return container.render()
}

pub fn open_install_instructions(host &Host) ! {
	host.open_url('https://zed.dev/docs/repl#language-specific-instructions')!
}

pub struct ReplSessionsContainer implements Drop {
	title arc.Arc[string]
mut:
	children []Node
}

pub fn (mut container ReplSessionsContainer) drop() {
	container.title.drop()
	for container.children.len > 0 { drop_owned(container.children.pop()) }
	unsafe { container.children.free() }
}

pub fn new_container(title string) ReplSessionsContainer {
	return ReplSessionsContainer{ title: arc.new(title) }
}

struct NodeBatch {
mut:
	values []Node
}

pub fn (mut container ReplSessionsContainer) extend(elements []Node) {
	mut incoming := NodeBatch{ values: elements }
	for incoming.values.len > 0 { container.children << incoming.values.pop_left() }
}

pub fn (container ReplSessionsContainer) render() Node {
	mut owned := container
	mut children := [Node{ kind: 'label', styles: ['size_large'], text: [owned.title.clone()] }]
	for owned.children.len > 0 { children << owned.children.pop_left() }
	drop_owned(owned)
	return Node{ kind: 'v_flex', styles: ['p_4', 'gap_2', 'size_full'], children: children }
}
