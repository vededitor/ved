module replsessionsui

import sync.arc

struct TestState implements Drop {
	store     arc.Arc[ReplStore]
	cancelled arc.Atomic[int]
mut:
	workspace_observers []WorkspaceObserver
	editor_observers    []EditorObserver
	workspace_actions   []WorkspaceActions
	deferred            []DeferredEditorSetup
	buffer_listeners    []BufferLanguageListener
	run_bindings        []RunBinding
	focus_listeners     []FocusListener
	focus_events        []FocusEvent
	refreshed           []u64
	generic_refreshes   uint
	runs                []bool
	enabled             bool = true
	added               []arc.Arc[ReplSessionsPage]
	activated           []arc.Arc[ReplSessionsPage]
	notifications       uint
	ensured             uint
	urls                []string
}

fn (mut state TestState) drop() {
	state.store.drop()
	for state.workspace_observers.len > 0 { drop_owned(state.workspace_observers.pop()) }
	for state.editor_observers.len > 0 { drop_owned(state.editor_observers.pop()) }
	for state.workspace_actions.len > 0 { drop_owned(state.workspace_actions.pop()) }
	for state.deferred.len > 0 { drop_owned(state.deferred.pop()) }
	for state.buffer_listeners.len > 0 { drop_owned(state.buffer_listeners.pop()) }
	for state.run_bindings.len > 0 { drop_owned(state.run_bindings.pop()) }
	for state.focus_listeners.len > 0 { drop_owned(state.focus_listeners.pop()) }
	for state.added.len > 0 {
		mut page := state.added.pop()
		page.drop()
	}
	for state.activated.len > 0 {
		mut page := state.activated.pop()
		page.drop()
	}
	unsafe {
		state.workspace_observers.free()
		state.editor_observers.free()
		state.workspace_actions.free()
		state.deferred.free()
		state.buffer_listeners.free()
		state.run_bindings.free()
		state.focus_listeners.free()
		state.focus_events.free()
		state.refreshed.free()
		state.runs.free()
		state.added.free()
		state.activated.free()
		state.urls.free()
	}
	state.cancelled.drop()
}

struct TestHost {
	state arc.Arc[TestState]
}

fn new_host() TestHost {
	return TestHost{ state: arc.new(TestState{ store: arc.new(ReplStore{}), cancelled: arc.new_atomic(0) }) }
}

struct CancelCounter {
	count arc.Atomic[int]
}

fn (mut counter CancelCounter) cancel() { counter.count.add(1) }

fn (host &TestHost) observe_workspaces(observer WorkspaceObserver) ! {
	mut state := unsafe { host.state.get() }
	state.workspace_observers << observer
}

fn (host &TestHost) observe_editors(observer EditorObserver) ! {
	mut state := unsafe { host.state.get() }
	state.editor_observers << observer
}

fn (host &TestHost) install_workspace_actions(_ &arc.Arc[Workspace], actions WorkspaceActions) ! {
	mut state := unsafe { host.state.get() }
	state.workspace_actions << actions
}

fn (host &TestHost) defer_editor_setup(setup DeferredEditorSetup) ! {
	mut state := unsafe { host.state.get() }
	state.deferred << setup
}

fn (host &TestHost) subscribe_buffer(_ &arc.Arc[Buffer], listener BufferLanguageListener) ! {
	mut state := unsafe { host.state.get() }
	state.buffer_listeners << listener
}

fn (host &TestHost) install_editor_action(_ &arc.Arc[Editor], binding RunBinding) ! {
	mut state := unsafe { host.state.get() }
	state.run_bindings << binding
}

fn (host &TestHost) global_store() !arc.Arc[ReplStore] { return host.state.get().store.clone() }

fn (host &TestHost) refresh_python_and_log(_ &arc.Arc[ReplStore], worktree_id u64, project arc.Arc[Project]) ! {
	mut state := unsafe { host.state.get() }
	state.refreshed << worktree_id
	assert project.get().id > 0
}

fn (host &TestHost) refresh_kernelspecs_and_detach(_ &arc.Arc[ReplStore]) ! {
	mut state := unsafe { host.state.get() }
	state.generic_refreshes++
}

fn (host &TestHost) jupyter_enabled() !bool { return host.state.get().enabled }

fn (host &TestHost) run_and_log(request RunRequest) ! {
	mut state := unsafe { host.state.get() }
	state.runs << request.advance
	drop_owned(request)
}

fn (_ &TestHost) new_focus_handle() !arc.Arc[FocusState] { return arc.new(FocusState{ id: 77 }) }

fn (host &TestHost) subscribe_focus(listener FocusListener, event FocusEvent) !Subscription {
	mut state := unsafe { host.state.get() }
	state.focus_listeners << listener
	state.focus_events << event
	return subscription(CancelCounter{ count: state.cancelled.clone() })
}

fn (host &TestHost) notify_page(_ &arc.Arc[ReplSessionsPage]) ! {
	mut state := unsafe { host.state.get() }
	state.notifications++
}

fn (host &TestHost) activate_page(_ &arc.Arc[Workspace], page arc.Arc[ReplSessionsPage], local bool, focus bool) ! {
	assert local && focus
	mut state := unsafe { host.state.get() }
	state.activated << page
}

fn (host &TestHost) add_page(workspace &arc.Arc[Workspace], page arc.Arc[ReplSessionsPage], activate bool) ! {
	assert activate
	mut state := unsafe { host.state.get() }
	state.added << page.clone()
	mut ws := unsafe { workspace.get() }
	ws.active_items << ReplPageItem{ page: page }
}

fn (host &TestHost) ensure_kernelspecs(_ &arc.Arc[ReplStore]) ! {
	mut state := unsafe { host.state.get() }
	state.ensured++
}

fn (host &TestHost) open_url(url string) ! {
	mut state := unsafe { host.state.get() }
	state.urls << url
}

fn (_ &TestHost) render(node Node) ! { drop_owned(node) }

fn test_language_changed_after_editor_observation_refreshes_python() {
	host := new_host()
	init(&host) or { panic(err) }
	assert host.state.get().workspace_observers.len == 1 && host.state.get().editor_observers.len == 1
	project := arc.new(Project{ id: 1 })
	buffer := arc.new(Buffer{ project_path: ProjectPath{ worktree_id: 19 } })
	editor := arc.new(Editor{ id: 7, use_modal_editing: true, singleton: true, projects: [project.clone()], buffers: [buffer.clone()] })
	assert host.state.get().editor_observers[0].observe(&editor, true, &host) or { panic(err) }
	mut state := unsafe { host.state.get() }
	setup := state.deferred.pop()
	assert setup.run(&host) or { panic(err) }
	assert host.state.get().refreshed.len == 0
	assert host.state.get().buffer_listeners.len == 1 && host.state.get().run_bindings.len == 2
	mut buf := unsafe { buffer.get() }
	buf.language = [arc.new('Python'.to_owned())]
	assert host.state.get().buffer_listeners[0].invoke(&buffer, .language_changed, &host) or { panic(err) }
	assert host.state.get().refreshed == [u64(19)]
	assert host.state.get().buffer_listeners[0].invoke(&buffer, .other, &host) or { panic(err) }
	assert host.state.get().refreshed.len == 1
}

fn test_observer_gates_and_python_path_checks() {
	host := new_host()
	observer := EditorObserver{}
	editor := arc.new(Editor{ id: 1, use_modal_editing: true, singleton: true })
	assert !(observer.observe(&editor, false, &host) or { panic(err) })
	plain := arc.new(Editor{ id: 2, use_modal_editing: false, singleton: true })
	assert !(observer.observe(&plain, true, &host) or { panic(err) })
	multiple := arc.new(Editor{ id: 3, use_modal_editing: true, singleton: false })
	assert !(observer.observe(&multiple, true, &host) or { panic(err) })
	assert observer.observe(&editor, true, &host) or { panic(err) }
	mut state := unsafe { host.state.get() }
	assert !(state.deferred.pop().run(&host) or { panic(err) })
	project := arc.new(Project{ id: 4, via_collab: true })
	collab := arc.new(Editor{ id: 4, use_modal_editing: true, singleton: true, projects: [project.clone()] })
	assert observer.observe(&collab, true, &host) or { panic(err) }
	assert !(state.deferred.pop().run(&host) or { panic(err) })
	assert state.run_bindings.len == 0
	python := arc.new(Buffer{ language: [arc.new('Python'.to_owned())] })
	refresh_python_kernelspecs_for_buffer(&python, &project, &host) or { panic(err) }
	assert state.refreshed.len == 0
}

fn test_run_actions_preserve_advance_flag_and_settings_gate() {
	host := new_host()
	project := arc.new(Project{ id: 1 })
	editor := arc.new(Editor{ id: 1, use_modal_editing: true, singleton: true, projects: [project] })
	setup := DeferredEditorSetup{ editor: editor.downgrade() }
	assert setup.run(&host) or { panic(err) }
	assert host.state.get().buffer_listeners.len == 0
	assert host.state.get().run_bindings[0].invoke(&host) or { panic(err) }
	assert host.state.get().run_bindings[1].invoke(&host) or { panic(err) }
	assert host.state.get().runs == [true, false]
	mut state := unsafe { host.state.get() }
	state.enabled = false
	assert !(state.run_bindings[0].invoke(&host) or { panic(err) })
	assert state.runs.len == 2
}

fn test_sessions_reuse_existing_page_and_refresh_action() {
	host := new_host()
	workspace := arc.new(Workspace{ id: 9 })
	observer := WorkspaceObserver{}
	observer.observe(&workspace, &host) or { panic(err) }
	assert host.state.get().workspace_actions[0].sessions(&host) or { panic(err) }
	assert host.state.get().added.len == 1
	assert host.state.get().workspace_actions[0].sessions(&host) or { panic(err) }
	assert host.state.get().added.len == 1 && host.state.get().activated.len == 1
	host.state.get().workspace_actions[0].refresh_kernelspecs(&host) or { panic(err) }
	assert host.state.get().generic_refreshes == 1
}

fn test_page_focus_subscriptions_release_and_callbacks_expire() {
	host := new_host()
	page := new_page(&host) or { panic(err) }
	weak := page.downgrade()
	assert host.state.get().focus_events == [FocusEvent.entered, .exited]
	assert host.state.get().focus_listeners[0].invoke(&host) or { panic(err) }
	assert host.state.get().notifications == 1
	assert page.get().tab_content_text() == 'REPL Sessions'
	assert (page.get().telemetry_event_text() or { panic('telemetry') }) == 'REPL Session Started'
	assert !page.get().show_toolbar()
	focus := page.get().focus_handle()
	assert focus.get().id == 77
	drop_owned(page)
	assert weak.upgrade() == none
	assert host.state.get().cancelled.load() == 2
	assert !(host.state.get().focus_listeners[1].invoke(&host) or { panic(err) })
}

fn test_page_rendering_all_three_branches() {
	host := new_host()
	rendered_page := new_page(&host) or { panic(err) }
	no_specs := rendered_page.get().render(&host) or { panic(err) }
	assert *no_specs.children[0].text[0].get() == 'No Jupyter Kernels Available'
	assert no_specs.children[2].children[0].urls[0] == 'https://zed.dev/docs/repl#language-specific-instructions'
	mut store := unsafe { host.state.get().store.get() }
	store.pure_jupyter_specs << arc.new(KernelSpecification{ name: 'Python' })
	empty := rendered_page.get().render(&host) or { panic(err) }
	assert *empty.children[0].text[0].get() == 'No Jupyter Kernel Sessions'
	assert empty.children[1].children[1].actions == [Action.run]
	store.sessions << arc.new(Session{ id: 3 })
	full := rendered_page.get().render(&host) or { panic(err) }
	assert *full.children[0].text[0].get() == 'Jupyter Kernel Sessions'
	assert full.children[1].sessions[0].get().id == 3
	assert host.state.get().ensured == 3
	open_install_instructions(&host) or { panic(err) }
	assert host.state.get().urls == ['https://zed.dev/docs/repl#language-specific-instructions']
}

struct EventCollector {
mut:
	values []u32
}

fn (mut sink EventCollector) emit(event ItemEvent) { sink.values << event.native_id }

fn test_item_event_forwarding_and_missing_host() {
	mut sink := EventCollector{}
	to_item_events(&ItemEvent{ native_id: 5 }, mut sink)
	assert sink.values == [u32(5)]
	host := MissingHost{}
	if _ := new_page(&host) {
		assert false
	} else {
		assert err.msg().contains('unavailable')
	}
}

fn test_captured_project_and_rendered_session_release_actual_owners() {
	mut host := new_host()
	project := arc.new(Project{ id: 44 })
	project_weak := project.downgrade()
	buffer := arc.new(Buffer{})
	editor := arc.new(Editor{ id: 44, use_modal_editing: true, singleton: true, projects: [project], buffers: [buffer] })
	setup := DeferredEditorSetup{ editor: editor.downgrade() }
	assert setup.run(&host) or { panic(err) }
	drop_owned(editor)
	mut retained := project_weak.upgrade() or { panic('listener must retain project') }
	retained.drop()
	host.state.drop()
	assert project_weak.upgrade() == none
	session := arc.new(Session{ id: 9 })
	session_weak := session.downgrade()
	mut node := Node{ kind: 'session', sessions: [session] }
	node.drop()
	assert session_weak.upgrade() == none
}
