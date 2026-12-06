// SPDX-License-Identifier: GPL-3.0-or-later
module extensionsui

import encoding.utf8
import sync.arc

pub struct DisplayedExtension implements Copy {
pub:
	installed    bool
	index        int
	remote_index ?int
}

pub interface FetchCompletion {
	run(mut page ExtensionsPage)
}

pub struct ScrollOnFetch {}

pub fn (_ ScrollOnFetch) run(mut page ExtensionsPage) { page.scroll_to_top() }

pub struct ExtensionsPage implements Drop {
pub mut:
	fetch_state              ExtensionFetchState = .fetching
	filter                   ExtensionFilter
	installed_search_results []ExtensionIndexEntry
	remote_extensions        []ExtensionMetadata
	displayed_extensions     []DisplayedExtension
	query_contains_error     bool
	provides_filter          ?ExtensionProvides
	upsells                  []Feature
mut:
	runtime       arc.Arc[Runtime] @[required]
	workspace     arc.Weak[Entity] @[required]
	store         arc.Arc[Entity]  @[required]
	registry      arc.Arc[Entity]  @[required]
	query_editor  arc.Arc[Entity]  @[required]
	list          arc.Arc[Entity]  @[required]
	identity      arc.Arc[Entity]  @[required]
	subscriptions []arc.Arc[Entity]
	fetch_task    []FetchTask
	local_task    []LocalSearchTask
	dropped       bool
}

pub fn new_extensions_page(runtime &arc.Arc[Runtime], workspace &arc.Arc[Entity], provides ?ExtensionProvides, focus_id ?&string) ExtensionsPage {
	api := &runtime.get().api
	store := own_entity(runtime, api.acquire_entity(.store, 0), .store)
	identity := own_entity(runtime, api.acquire_entity(.page, workspace.get().id), .page)
	query := own_entity(runtime, api.acquire_entity(.editor, identity.get().id), .editor)
	api.effect(Effect{ kind: .set_query, target: query.get().id, text: 'Search extensions...', flag: true })
	if id := focus_id {
		text := 'id:${*id}'
		api.set_query_text(query.get().id, &text)
		drop_owned(text)
	}
	mut subscriptions := []arc.Arc[Entity]{}
	for kind in [SubscriptionKind.store_observer, .store_events] {
		subscriptions << own_entity(runtime, api.subscribe(kind, store.get().id, identity.get().id), .subscription)
	}
	// The query subscription is detached into the query editor's native lifetime.
	query_subscription := own_entity(runtime, api.subscribe(.query_edited, query.get().id, identity.get().id), .subscription)
	api.effect(Effect{ kind: .detach_subscription, target: query.get().id, entities: [query_subscription] })
	mut page := ExtensionsPage{
		runtime:         runtime.clone()
		workspace:       workspace.downgrade()
		store:           store
		registry:        own_entity(runtime, api.acquire_entity(.registry, 0), .registry)
		query_editor:    query
		list:            own_entity(runtime, api.acquire_entity(.list, identity.get().id), .list)
		identity:        identity
		subscriptions:   subscriptions
		provides_filter: provides
	}
	page.update_local_search_results()
	page.fetch_extensions(.immediate, []FetchCompletion{})
	return page
}

pub fn (page &ExtensionsPage) id() u64 { return page.identity.get().id }

pub fn (page &ExtensionsPage) query_editor_id() u64 { return page.query_editor.get().id }

pub fn (page &ExtensionsPage) weak_identity() arc.Weak[Entity] { return page.identity.downgrade() }

pub fn (page &ExtensionsPage) notify() {
	page.runtime.get().api.effect(Effect{ kind: .notify, target: page.id() })
}

pub fn (page &ExtensionsPage) get_repository_icon(url &string) string {
	return page.runtime.get().api.repository_icon(page.registry.get().id, url) or { 'Link' }
}

pub fn (mut page ExtensionsPage) on_extension_installed(extension_id &string) {
	mut themes := page.runtime.get().api.extension_themes(page.store.get().id, extension_id, false)
	defer { themes = []string{} }
	if themes.len > 0 {
		mut workspace := page.workspace.upgrade() or { return }
		defer { workspace.drop() }
		page.runtime.get().api.effect(Effect{ kind: .theme_selector, target: workspace.get().id, strings: take_strings(mut themes) })
		return
	}
	mut icons := page.runtime.get().api.extension_themes(page.store.get().id, extension_id, true)
	defer { icons = []string{} }
	if icons.len > 0 {
		mut workspace := page.workspace.upgrade() or { return }
		defer { workspace.drop() }
		page.runtime.get().api.effect(Effect{ kind: .icon_theme_selector, target: workspace.get().id, strings: take_strings(mut icons) })
	}
}

pub fn (mut page ExtensionsPage) update_local_search_results() {
	search := page.search_query()
	mut snapshot := page.runtime.get().api.store_snapshot(page.store.get().id)
	mut installed := []ExtensionIndexEntry{}
	defer { snapshot.installed = []ExtensionIndexEntry{} }
	for snapshot.installed.len > 0 { installed << snapshot.installed.pop() }
	installed.reverse_in_place()
	page.local_task = [LocalSearchTask{ runtime: page.runtime.clone(), installed: installed, query: search }]
}

pub fn (mut page ExtensionsPage) rebuild_displayed_extensions() {
	mut snapshot := page.runtime.get().api.store_snapshot(page.store.get().id)
	defer { snapshot.installed = []ExtensionIndexEntry{} }
	mut installed_rows := []DisplayedExtension{}
	for index, extension in &page.installed_search_results {
		manifest := extension.manifest.get()
		if provides := page.provides_filter {
			if provides !in manifest.provides { continue }
		}
		mut remote_index := ?int(none)
		if !extension.dev {
			for remote_ix, remote in &page.remote_extensions {
				if remote.id == manifest.id {
					remote_index = remote_ix
					break
				}
			}
		}
		installed_rows << DisplayedExtension{ installed: true, index: index, remote_index: remote_index }
	}
	mut remote_rows := []DisplayedExtension{}
	for index, extension in &page.remote_extensions {
		if provides := page.provides_filter {
			if provides !in extension.provides { continue }
		}
		if page.filter == .not_installed {
			mut installed := false
			for entry in &snapshot.installed {
				if entry.manifest.get().id == extension.id {
					installed = true
					break
				}
			}
			if installed { continue }
		}
		remote_rows << DisplayedExtension{ index: index }
	}
	mut displayed := []DisplayedExtension{}
	match page.filter {
		.installed { displayed = installed_rows.clone() }
		.not_installed { displayed = remote_rows.clone() }
		.all {
			if page.fetch_state == .failed {
				displayed = installed_rows.clone()
			} else {
				for row in installed_rows {
					if page.installed_search_results[row.index].dev { displayed << row }
				}
				for row in remote_rows { displayed << row }
			}
		}
	}
	drop_owned(installed_rows)
	drop_owned(remote_rows)
	page.displayed_extensions = displayed
	page.notify()
}

pub fn (mut page ExtensionsPage) scroll_to_top() {
	page.runtime.get().api.effect(Effect{ kind: .scroll_to_top, target: page.list.get().id })
	page.notify()
}

pub fn (mut page ExtensionsPage) fetch_extensions(debounce FetchDebounce, on_complete []FetchCompletion) {
	page.fetch_state = .fetching
	page.notify()
	page.fetch_task = [FetchTask{
		runtime:     page.runtime.clone()
		search:      page.search_query()
		provides:    page.provides_filter
		store:       page.store.get().id
		debounce:    debounce
		on_complete: on_complete
	}]
}

pub fn (mut page ExtensionsPage) poll() {
	if page.local_task.len > 0 {
		mut task := page.local_task.pop()
		if !task.poll(mut page) { page.local_task << task } else { task.drop() }
	}
	if page.fetch_task.len > 0 {
		mut task := page.fetch_task.pop()
		if !task.poll(mut page) { page.fetch_task << task } else { task.drop() }
	}
}

pub fn (mut page ExtensionsPage) on_query_change(edited bool) {
	if edited {
		page.query_contains_error = false
		page.refresh_search()
	}
}

pub fn (mut page ExtensionsPage) refresh_search() {
	page.update_local_search_results()
	page.fetch_extensions(.when_searching, [FetchCompletion(ScrollOnFetch{})])
	page.refresh_feature_upsells()
}

pub fn (mut page ExtensionsPage) focus_extension(id &string) {
	text := 'id:${*id}'
	page.runtime.get().api.set_query_text(page.query_editor.get().id, &text)
	drop_owned(text)
	page.refresh_search()
}

pub fn (mut page ExtensionsPage) change_provides_filter(provides ?ExtensionProvides) {
	page.provides_filter = provides
	page.refresh_search()
}

pub fn (page &ExtensionsPage) search_query() ?string {
	search := page.runtime.get().api.query_text(page.query_editor.get().id)
	if search.runes().all(utf8.is_space(it)) {
		drop_owned(search)
		return none
	}
	return search
}

pub fn (mut page ExtensionsPage) update_settings(selection ToggleState, callback SettingsMutation) {
	mut workspace := page.workspace.upgrade() or {
		drop_owned(callback)
		return
	}
	defer { workspace.drop() }
	fs := own_entity(&page.runtime, page.runtime.get().api.acquire_entity(.file_system, workspace.get().id), .file_system)
	page.runtime.get().api.write_settings(SettingsWrite{ selection: selection, file_system: [fs], callbacks: [callback] })
}

pub fn (mut page ExtensionsPage) show_extension_version_list(extension_id string) {
	mut workspace := page.workspace.upgrade() or {
		drop_owned(extension_id)
		return
	}
	page.runtime.get().api.detach(DetachedTask{
		kind:      .versions
		runtime:   page.runtime.clone()
		page:      [page.identity.downgrade()]
		workspace: [workspace]
		store_id:  page.store.get().id
		text:      extension_id
	})
}

pub fn (page &ExtensionsPage) focus_handle() arc.Arc[Entity] {
	return own_entity(&page.runtime, page.runtime.get().api.acquire_entity(.focus, page.query_editor.get().id), .focus)
}

pub fn (_ &ExtensionsPage) tab_content_text(_ int) string { return 'Extensions' }

pub fn (_ &ExtensionsPage) telemetry_event_text() ?string { return 'Extensions Page Opened' }

pub fn (_ &ExtensionsPage) show_toolbar() bool { return false }

pub struct ItemEvent implements Copy {
pub:
	code int
}

pub fn to_item_events(event ItemEvent, callback fn (ItemEvent)) { callback(event) }

@[markused]
pub fn (mut page ExtensionsPage) drop() {
	if page.dropped { return }
	page.dropped = true
	page.fetch_task = []FetchTask{}
	page.local_task = []LocalSearchTask{}
	page.subscriptions = []arc.Arc[Entity]{}
	page.installed_search_results = []ExtensionIndexEntry{}
	page.remote_extensions = []ExtensionMetadata{}
	page.displayed_extensions = []DisplayedExtension{}
	page.upsells = []Feature{}
	page.identity.drop()
	page.query_editor.drop()
	page.list.drop()
	page.registry.drop()
	page.store.drop()
	page.workspace.drop()
	page.runtime.drop()
}
