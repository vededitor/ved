// SPDX-License-Identifier: GPL-3.0-or-later
module extensionsui

import encoding.utf8
import sync.arc

struct IndexedName implements IClone {
	key   string
	index int
}

fn compare_names(left &IndexedName, right &IndexedName) int {
	if left.key < right.key { return -1 }
	if left.key > right.key { return 1 }
	return if left.index < right.index {
		-1
	} else if left.index > right.index {
		1
	} else {
		0
	}
}

struct LocalSearchTask implements Drop {
mut:
	runtime   arc.Arc[Runtime] @[required]
	installed []ExtensionIndexEntry
	query     ?string
	operation []Operation
	started   bool
}

fn local_search_query['a](task &'a LocalSearchTask) ?&'a string { return &task.query? }

fn (mut task LocalSearchTask) poll(mut page ExtensionsPage) bool {
	if !task.started {
		task.started = true
		if query := local_search_query(&task) {
			if query.starts_with('id:') {
				id := (*query)[3..]
				defer { drop_owned(id) }
				mut results := []ExtensionIndexEntry{}
				for entry in &task.installed {
					if entry.manifest.get().id == id { results << entry.clone() }
				}
				page.installed_search_results = results
				page.rebuild_displayed_extensions()
				return true
			}
			mut candidates := []StringCandidate{}
			for index, entry in &task.installed {
				candidates << StringCandidate{ id: index, text: entry.manifest.get().name.clone() }
			}
			operation := start_operation(&task.runtime, Request{ kind: .fuzzy, text: query.clone(), candidates: candidates, limit: task.installed.len }) or {
				task.runtime.get().api.effect(Effect{ kind: .log_error, text: owned_error_message(err) })
				return true
			}
			task.operation = [operation]
		} else {
			mut names := []IndexedName{}
			for index, entry in &task.installed {
				names << IndexedName{ key: utf8.to_lower(entry.manifest.get().name), index: index }
			}
			names.sort_with_compare(compare_names)
			mut results := []ExtensionIndexEntry{}
			for entry in names { results << task.installed[entry.index].clone() }
			drop_owned(names)
			page.installed_search_results = results
			page.rebuild_displayed_extensions()
			return true
		}
	}
	mut response := task.operation[0].poll() or {
		task.runtime.get().api.effect(Effect{ kind: .log_error, text: owned_error_message(err) })
		return true
	}
	defer { response.drop() }
	if response.pending { return false }
	task.operation = []Operation{}
	mut matches := take_matches(mut response)
	mut results := []ExtensionIndexEntry{}
	for matched in &matches {
		if matched.candidate_id >= 0 && matched.candidate_id < task.installed.len {
			results << task.installed[matched.candidate_id].clone()
		}
	}
	drop_owned(matches)
	page.installed_search_results = results
	page.rebuild_displayed_extensions()
	return true
}

@[markused]
fn (mut task LocalSearchTask) drop() {
	task.operation = []Operation{}
	task.installed = []ExtensionIndexEntry{}
	task.query = none
	task.runtime.drop()
}

struct FetchTask implements Drop {
mut:
	runtime     arc.Arc[Runtime] @[required]
	search      ?string
	provides    ?ExtensionProvides
	store       u64
	debounce    FetchDebounce
	on_complete []FetchCompletion
	operation   []Operation
	stage       int
	by_id       bool
}

fn fetch_search(task &FetchTask) ?string {
	if search := task.search { return search.clone() }
	return none
}

fn fetch_search_ref['a](task &'a FetchTask) ?&'a string { return &task.search? }

fn (mut task FetchTask) fail(mut page ExtensionsPage, message string) bool {
	task.runtime.get().api.effect(Effect{ kind: .log_error, text: 'failed to fetch extensions: ${message}' })
	drop_owned(message)
	page.fetch_state = .failed
	page.remote_extensions = []ExtensionMetadata{}
	page.rebuild_displayed_extensions()
	return true
}

fn (mut task FetchTask) poll(mut page ExtensionsPage) bool {
	if task.stage == 0 {
		if task.debounce == .when_searching && task.search != none {
			operation := start_operation(&task.runtime, Request{ kind: .timer, delay_ms: 250 }) or { return task.fail(mut page, owned_error_message(err)) }
			task.operation = [operation]
			task.stage = 1
		} else {
			task.stage = 2
		}
	}
	if task.stage == 1 {
		mut response := task.operation[0].poll() or { return task.fail(mut page, owned_error_message(err)) }
		pending := response.pending
		response.drop()
		if pending { return false }
		task.operation = []Operation{}
		task.stage = 2
	}
	if task.stage == 2 {
		mut provides := []ExtensionProvides{}
		if category := task.provides { provides << category }
		mut request := Request{ kind: .extensions, store: task.store, search: fetch_search(&task), provides: provides }
		if search := fetch_search_ref(&task) {
			if search.starts_with('id:') {
				task.by_id = true
				request = Request{ kind: .versions, store: task.store, text: (*search)[3..] }
			}
		}
		operation := start_operation(&task.runtime, request) or { return task.fail(mut page, owned_error_message(err)) }
		task.operation = [operation]
		task.stage = 3
	}
	mut response := task.operation[0].poll() or { return task.fail(mut page, owned_error_message(err)) }
	defer { response.drop() }
	if response.pending { return false }
	task.operation = []Operation{}
	mut extensions := take_extensions(mut response)
	if task.by_id {
		if extensions.len == 0 {
			drop_owned(extensions)
			return task.fail(mut page, 'no extension found')
		}
		mut latest := 0
		for index in 1 .. extensions.len {
			if extensions[index].published_at >= extensions[latest].published_at { latest = index }
		}
		page.remote_extensions = [extensions[latest].clone()]
		drop_owned(extensions)
	} else {
		page.remote_extensions = extensions
	}
	page.fetch_state = .succeeded
	page.rebuild_displayed_extensions()
	if task.on_complete.len > 0 {
		callback := task.on_complete.pop()
		callback.run(mut page)
		drop_owned(callback)
	}
	return true
}

@[markused]
fn (mut task FetchTask) drop() {
	task.operation = []Operation{}
	task.on_complete = []FetchCompletion{}
	task.search = none
	task.runtime.drop()
}

pub enum DetachedKind {
	install
	versions
}

pub struct DetachedTask implements Drop {
mut:
	kind           DetachedKind
	runtime        arc.Arc[Runtime] @[required]
	workspace      []arc.Arc[Entity]
	weak_workspace []arc.Weak[Entity]
	page           []arc.Weak[Entity]
	retained       []arc.Arc[Entity]
	store          []arc.Arc[Entity]
	operation      []Operation
	store_id       u64
	text           string
	stage          int
	done           bool
}

fn (task &DetachedTask) install_error(message &string, portal bool) {
	if task.weak_workspace.len == 0 { return }
	mut workspace := task.weak_workspace[0].upgrade() or { return }
	defer { workspace.drop() }
	task.runtime.get().api.effect(Effect{ kind: .error, target: workspace.get().id, text: message.clone(), detail: if portal {
		'portal'
	} else {
		'message'
	} })
}

pub fn (mut task DetachedTask) poll() bool {
	if task.done { return true }
	task.done = if task.kind == .install { task.poll_install() } else { task.poll_versions() }
	if task.done {
		task.operation = []Operation{}
		task.retained = []arc.Arc[Entity]{}
		task.store = []arc.Arc[Entity]{}
		task.workspace = []arc.Arc[Entity]{}
	}
	return task.done
}

fn (mut task DetachedTask) poll_install() bool {
	mut response := task.operation[0].poll() or {
		detail := owned_error_message(err)
		if task.stage == 0 {
			task.install_error(&detail, true)
		} else {
			message := 'Failed to install dev extension: ${detail}'
			task.runtime.get().api.effect(Effect{ kind: .log_error, text: message.clone() })
			task.install_error(&message, false)
			drop_owned(message)
		}
		drop_owned(detail)
		return true
	}
	defer { response.drop() }
	if response.pending { return false }
	task.operation = []Operation{}
	if task.stage == 1 { return true }
	if !response.present || response.paths.len == 0 { return true }
	task.retained = []arc.Arc[Entity]{}
	path := response.paths.pop()
	operation := start_operation(&task.runtime, Request{ kind: .install_dev, store: task.store_id, text: path }) or {
		detail := owned_error_message(err)
		message := 'Failed to install dev extension: ${detail}'
		drop_owned(detail)
		task.runtime.get().api.effect(Effect{ kind: .log_error, text: message.clone() })
		task.install_error(&message, false)
		drop_owned(message)
		return true
	}
	task.operation = [operation]
	task.stage = 1
	return false
}

fn (mut task DetachedTask) poll_versions() bool {
	if task.stage == 0 {
		mut page := task.page[0].upgrade() or {
			task.runtime.get().api.effect(Effect{ kind: .log_error, text: 'extensions page was released' })
			return true
		}
		page.drop()
		operation := start_operation(&task.runtime, Request{ kind: .versions, store: task.store_id, text: task.text.clone() }) or {
			task.runtime.get().api.effect(Effect{ kind: .log_error, text: owned_error_message(err) })
			return true
		}
		task.operation = [operation]
		task.stage = 1
	}
	mut response := task.operation[0].poll() or {
		task.runtime.get().api.effect(Effect{ kind: .log_error, text: owned_error_message(err) })
		return true
	}
	defer { response.drop() }
	if response.pending { return false }
	task.operation = []Operation{}
	workspace := &task.workspace[0]
	fs := own_entity(&task.runtime, task.runtime.get().api.acquire_entity(.file_system, workspace.get().id), .file_system)
	task.runtime.get().api.effect(Effect{
		kind:          .version_selector
		target:        workspace.get().id
		entities:      [fs]
		weak_entities: [workspace.downgrade()]
		versions:      take_extensions(mut response)
	})
	return true
}

@[markused]
pub fn (mut task DetachedTask) drop() {
	task.operation = []Operation{}
	task.workspace = []arc.Arc[Entity]{}
	task.weak_workspace = []arc.Weak[Entity]{}
	task.page = []arc.Weak[Entity]{}
	task.retained = []arc.Arc[Entity]{}
	task.store = []arc.Arc[Entity]{}
	task.text = ''
	task.runtime.drop()
}
