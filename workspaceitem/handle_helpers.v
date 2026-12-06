// SPDX-License-Identifier: GPL-3.0-or-later
module workspaceitem

pub fn (handle &ItemHandle) dragged_tab_content(params TabContentParams, window &Window, cx &App) Element {
	return handle.tab_content(TabContentParams{ ...params, selected: true }, window, cx)
}

pub fn (handle &ItemHandle) workspace_settings['a](cx &'a App) &'a WorkspaceSettings {
	paths := handle.project_path(cx)
	return cx.settings_for(&paths)
}

enum CollectionKind {
	entry_ids
	paths
	model_ids
}

struct ProjectCollector implements Drop {
	kind CollectionKind
mut:
	ids   []u64
	paths []ProjectPath
}

fn (mut collector ProjectCollector) visit(id u64, model &ProjectModel, cx &App) {
	match collector.kind {
		.entry_ids {
			if entry := model.entry_id(cx) { collector.ids << entry }
		}
		.paths {
			paths := model.project_path(cx)
			if paths.len > 0 { collector.paths << paths[0].clone() }
		}
		.model_ids { collector.ids << id }
	}
}

@[markused]
fn (mut collector ProjectCollector) drop() {
	collector.ids = []u64{}
	collector.paths = []ProjectPath{}
}

pub fn (handle &ItemHandle) project_entry_ids(cx &App) []u64 {
	mut collectors := [ProjectCollector{ kind: .entry_ids }]
	handle.for_each_project_item(cx, mut collectors[0])
	result := collectors[0].ids.clone()
	collectors = []ProjectCollector{}
	return result
}

pub fn (handle &ItemHandle) project_paths(cx &App) []ProjectPath {
	mut collectors := [ProjectCollector{ kind: .paths }]
	handle.for_each_project_item(cx, mut collectors[0])
	result := collectors[0].paths.clone()
	collectors = []ProjectCollector{}
	return result
}

pub fn (handle &ItemHandle) project_item_model_ids(cx &App) []u64 {
	mut collectors := [ProjectCollector{ kind: .model_ids }]
	handle.for_each_project_item(cx, mut collectors[0])
	result := collectors[0].ids.clone()
	collectors = []ProjectCollector{}
	return result
}

pub fn (handle &ItemHandle) for_each_project_item(cx &App, mut visitor ProjectItemVisitor) {
	mut guard := read_recover(&handle.owner.get().value)
	defer { guard.drop() }
	guard.get().values[0].for_each_project_item(cx, mut visitor)
}

pub fn (handle &ItemHandle) clone_on_split(workspace_id ?u64, window &Window, cx &App) Task {
	mut guard := write_recover(&handle.owner.get().value)
	mut context := cx.for_item(handle)
	mut boxed := unsafe { guard.get() }
	task := boxed.values[0].clone_on_split(workspace_id, window, &context)
	context.drop()
	guard.drop()
	return cx.host().background_spawn(task)
}

pub fn (handle &ItemHandle) downcast(type_id u64) ?ItemHandle {
	if handle.type_id() == type_id { return handle.clone() }
	return none
}

pub fn (handle &ItemHandle) act_as(type_id u64, cx &App) []AnyEntity {
	mut entities := handle.act_as_type(type_id, cx)
	defer { entities = []AnyEntity{} }
	if entities.len > 0 {
		if entity := entities[0].downcast(type_id) { return [entity] }
	}
	return []AnyEntity{}
}

pub fn (handle &ItemHandle) single_file_project_path(invalid_item_type_id u64, cx &App) []ProjectPath {
	if handle.buffer_kind(cx) == .singleton || handle.type_id() == invalid_item_type_id {
		return handle.project_path(cx)
	}
	return []ProjectPath{}
}

pub fn (handle &ItemHandle) can_autosave(cx &App) bool {
	entries := handle.project_entry_ids(cx)
	is_deleted := entries.len == 0
	return handle.is_dirty(cx) && !handle.has_conflict(cx) && handle.can_save(cx) && !is_deleted
}

pub fn (handle &ItemHandle) toggle_read_only(window &Window, cx &App) {
	mut buffers := handle.read_only_toggle_buffer(cx)
	defer { buffers = []Entity{} }
	if buffers.len == 0 { return }
	id := buffers[0].id()
	capability := cx.host().buffer_capability(id)
	cx.host().set_buffer_capability(id, match capability {
		.read_write { Capability.read }
		.read { Capability.read_write }
		.read_only { Capability.read_only }
	})
	cx.host().refresh_window(window)
}

pub fn (handle &ItemHandle) relay_action(action Action, window &Window, cx &App) {
	mut focus := handle.item_focus_handle(cx)
	cx.host().focus(focus.id(), window)
	focus.drop()
	cx.host().dispatch_action(action, window)
}

struct EventCollector {
mut:
	events []ItemEvent
}

fn (mut collector EventCollector) emit(value ItemEvent) { collector.events << value }

fn (handle &ItemHandle) item_events(event &Event) []ItemEvent {
	if event.type_id() != handle.event_type_id() { return []ItemEvent{} }
	mut guard := read_recover(&handle.owner.get().value)
	mut collectors := [EventCollector{}]
	guard.get().values[0].to_item_events(event, mut collectors[0])
	result := collectors[0].events.clone()
	collectors = []EventCollector{}
	guard.drop()
	return result
}

struct MappedEventCallback implements Drop {
mut:
	item     WeakItemHandle @[required]
	handlers []ItemEventHandler
}

fn (callback &MappedEventCallback) fire(event &Event, window &Window, cx &App) {
	mut item := callback.item.upgrade() or { return }
	defer { item.drop() }
	events := item.item_events(event)
	for mapped in events { callback.handlers[0].handle(mapped, window, cx) }
}

@[markused]
fn (mut callback MappedEventCallback) drop() {
	callback.item.drop()
	for callback.handlers.len > 0 {
		value := callback.handlers.pop()
		drop_owned(value)
	}
	callback.handlers = []ItemEventHandler{}
}

pub fn (handle &ItemHandle) subscribe_to_item_events(_window &Window, cx &App, handler ItemEventHandler) Entity {
	id := cx.host().register_item_events(handle.item_id(), 0, MappedEventCallback{ item: handle.downgrade_item(), handlers: [handler] })
	return own_entity(&cx.runtime, .subscription, id, 0)
}

struct UserReleaseObserver implements Drop {
mut:
	handlers []ReleaseHandler
}

fn (mut callback UserReleaseObserver) fire(_window &Window, cx &App) {
	for callback.handlers.len > 0 {
		handler := callback.handlers.pop()
		handler.fire(cx)
		drop_owned(handler)
	}
	callback.handlers = []ReleaseHandler{}
}

@[markused]
fn (mut callback UserReleaseObserver) drop() {
	for callback.handlers.len > 0 {
		handler := callback.handlers.pop()
		drop_owned(handler)
	}
	callback.handlers = []ReleaseHandler{}
}

pub fn (handle &ItemHandle) on_release(cx &App, callback ReleaseHandler) Entity {
	id := cx.host().register_release(handle.item_id(), 0, UserReleaseObserver{ handlers: [callback] })
	return own_entity(&cx.runtime, .subscription, id, 0)
}
