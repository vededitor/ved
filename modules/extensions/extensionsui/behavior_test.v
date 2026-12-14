module extensionsui

import modules.settings.settingscontent
import sync.arc

struct OperationRecord implements Copy {
mut:
	kind          RequestKind
	request_index int
	pending       int
}

struct DetachedSubscription {
mut:
	parent u64
	owners []arc.Arc[Entity]
}

struct ExtensionFixture {
mut:
	next_entity            u64
	next_operation         u64
	live_entities          map[u64]EntityKind
	released_entities      []u64
	active_operations      map[u64]OperationRecord
	released_operations    []u64
	canceled_operations    []u64
	requests               []Request
	effects                []Effect
	installed              []ExtensionIndexEntry
	remote                 []ExtensionMetadata
	versions               []ExtensionMetadata
	fuzzy_override         bool
	fuzzy_matches          []StringMatch
	pending_polls          int
	fetch_error            string
	error_payload          []arc.Arc[SharedText]
	prompt_error           string
	install_error          string
	prompt_present         bool
	paths                  []string
	queries                map[u64]string
	themes                 map[string][]string
	icons                  map[string][]string
	icon_reads             int
	existing_page          ?u64
	pages                  []ExtensionsPage
	pickers                []DevExtensionRebuildPickerDelegate
	detached               []DetachedTask
	detached_subscriptions []DetachedSubscription
	writes                 []SettingsWrite
	hold_writes            bool
	write_count            int
	settings               settingscontent.SettingsContent
	completion_calls       int
	wakes                  int
	read_only              bool
}

__global (
	extension_fixture ExtensionFixture
)

struct FixtureHost {
	payload []arc.Arc[SharedText]
}

struct FixtureError implements Drop {
mut:
	message string
	payload []arc.Arc[SharedText]
}

fn (failure &FixtureError) msg() string { return failure.message }

fn (_ &FixtureError) code() int { return 0 }

@[markused]
fn (mut failure FixtureError) drop() {
	failure.message = ''
	failure.payload = []arc.Arc[SharedText]{}
}

fn (_ FixtureHost) acquire_entity(kind EntityKind, _ u64) u64 {
	extension_fixture.next_entity++
	id := extension_fixture.next_entity
	extension_fixture.live_entities[id] = kind
	return id
}

fn (_ FixtureHost) release_entity(kind EntityKind, id u64) {
	assert id in extension_fixture.live_entities
	assert extension_fixture.live_entities[id] == kind
	extension_fixture.live_entities.delete(id)
	extension_fixture.released_entities << id
	if kind == .editor {
		for index in 0 .. extension_fixture.detached_subscriptions.len {
			if extension_fixture.detached_subscriptions[index].parent == id {
				extension_fixture.detached_subscriptions[index].owners = []arc.Arc[Entity]{}
			}
		}
	}
}

fn (host FixtureHost) subscribe(_ SubscriptionKind, _ u64, _ u64) u64 {
	return host.acquire_entity(.subscription, 0)
}

fn (_ FixtureHost) store_snapshot(store u64) StoreSnapshot {
	assert store in extension_fixture.live_entities && extension_fixture.live_entities[store] == .store
	return StoreSnapshot{ installed: extension_fixture.installed.clone() }
}

fn (_ FixtureHost) extension_themes(_ u64, id &string, icons bool) []string {
	if icons {
		extension_fixture.icon_reads++
		return extension_fixture.icons[*id].clone()
	}
	return extension_fixture.themes[*id].clone()
}

fn (_ FixtureHost) query_text(editor u64) string {
	return extension_fixture.queries[editor].clone()
}

fn (_ FixtureHost) query_read_only(_ u64) bool { return extension_fixture.read_only }

fn (_ FixtureHost) set_query_text(editor u64, text &string) {
	extension_fixture.queries[editor] = text.clone()
}

fn (_ FixtureHost) existing_page(_ u64) ?u64 { return extension_fixture.existing_page }

fn (_ FixtureHost) add_page(workspace u64, page ExtensionsPage) {
	extension_fixture.effects << Effect{ kind: .add_page, target: workspace, related: page.id() }
	extension_fixture.pages << page
}

fn (_ FixtureHost) show_dev_picker(workspace u64, picker DevExtensionRebuildPickerDelegate) {
	extension_fixture.effects << Effect{ kind: .show_dev_picker, target: workspace }
	extension_fixture.pickers << picker
}

fn (_ FixtureHost) repository_icon(_ u64, url &string) ?string {
	if url.contains('github.com') { return 'GitHub'.clone() }
	return none
}

fn (_ FixtureHost) text_input_defaults() TextInputDefaults {
	return TextInputDefaults{ font_family: 'UI font'.clone(), font_features: ['liga'.clone()], font_fallbacks: ['fallback'.clone()], font_weight: 500, local_player: 'player'.clone() }
}

fn (_ FixtureHost) vim_enabled() bool { return extension_fixture.settings.vim_mode or { false } }

fn (_ FixtureHost) category_label(value ExtensionProvides) string { return value.str() }

fn (_ FixtureHost) provides_values() []ExtensionProvides {
	return [.themes, .icon_themes, .languages, .grammars, .language_servers, .context_servers,
		.snippets, .debug_adapters, .agent_servers, .indexed_docs_providers, .slash_commands]
}

fn (_ FixtureHost) platform_os() string { return 'linux' }

fn (_ FixtureHost) render_cards(page u64, start int, end int) []ExtensionCard {
	for index in 0 .. extension_fixture.pages.len {
		if extension_fixture.pages[index].id() == page {
			return extension_fixture.pages[index].render_extensions(start, end)
		}
	}
	return []ExtensionCard{}
}

fn (_ FixtureHost) start(request Request) !u64 {
	if request.store != 0 {
		assert request.store in extension_fixture.live_entities && extension_fixture.live_entities[request.store] == .store
	}
	extension_fixture.next_operation++
	id := extension_fixture.next_operation
	extension_fixture.active_operations[id] = OperationRecord{ kind: request.kind, request_index: extension_fixture.requests.len, pending: extension_fixture.pending_polls }
	extension_fixture.requests << request
	return id
}

fn fixture_fuzzy(request &Request) []StringMatch {
	assert !request.case_sensitive && request.smart_case
	if extension_fixture.fuzzy_override { return extension_fixture.fuzzy_matches.clone() }
	mut matches := []StringMatch{}
	for candidate in &request.candidates {
		if candidate.text.to_lower().contains(request.text.to_lower()) && matches.len < request.limit {
			matches << StringMatch{ candidate_id: candidate.id, text: candidate.text.clone(), positions: [0], score: 1 }
		}
	}
	return matches
}

fn (_ FixtureHost) poll(operation u64) !NativePoll {
	mut state := extension_fixture.active_operations[operation] or { panic('poll after release') }
	if state.pending > 0 {
		state.pending--
		extension_fixture.active_operations[operation] = state
		return NativePoll{ pending: true }
	}
	match state.kind {
		.timer { return NativePoll{} }
		.fuzzy {
			return NativePoll{ matches: fixture_fuzzy(&extension_fixture.requests[state.request_index]) }
		}
		.extensions, .versions {
			if extension_fixture.fetch_error.len > 0 {
				return FixtureError{ message: extension_fixture.fetch_error.clone(), payload: extension_fixture.error_payload.clone() }
			}
			return NativePoll{ extensions: if state.kind == .extensions {
				extension_fixture.remote.clone()
			} else {
				extension_fixture.versions.clone()
			} }
		}
		.prompt_directory {
			if extension_fixture.prompt_error.len > 0 {
				return error(extension_fixture.prompt_error.clone())
			}
			return NativePoll{ present: extension_fixture.prompt_present, paths: extension_fixture.paths.clone() }
		}
		.install_dev {
			if extension_fixture.install_error.len > 0 {
				return error(extension_fixture.install_error.clone())
			}
			return NativePoll{}
		}
	}
}

fn (_ FixtureHost) release_operation(operation u64, cancel bool) {
	assert operation in extension_fixture.active_operations
	extension_fixture.active_operations.delete(operation)
	extension_fixture.released_operations << operation
	if cancel { extension_fixture.canceled_operations << operation }
}

fn (_ FixtureHost) register_wake(_ u64) { extension_fixture.wakes++ }

fn (_ FixtureHost) effect(effect Effect) {
	mut value := effect
	if value.kind == .detach_subscription {
		mut owners := []arc.Arc[Entity]{}
		for value.entities.len > 0 { owners << value.entities.pop() }
		extension_fixture.detached_subscriptions << DetachedSubscription{ parent: value.target, owners: owners }
	} else {
		extension_fixture.effects << value
	}
}

fn (_ FixtureHost) detach(task DetachedTask) { extension_fixture.detached << task }

fn (_ FixtureHost) write_settings(write SettingsWrite) {
	extension_fixture.write_count++
	if extension_fixture.hold_writes {
		extension_fixture.writes << write
	} else {
		mut owner := write
		owner.apply(mut extension_fixture.settings)
		owner.drop()
	}
}

fn reset_fixture() {
	extension_fixture.pages = []ExtensionsPage{}
	extension_fixture.pickers = []DevExtensionRebuildPickerDelegate{}
	extension_fixture.detached = []DetachedTask{}
	extension_fixture.writes = []SettingsWrite{}
	extension_fixture.effects = []Effect{}
	extension_fixture.detached_subscriptions = []DetachedSubscription{}
	assert extension_fixture.live_entities.len == 0
	assert extension_fixture.active_operations.len == 0
	extension_fixture.installed = []ExtensionIndexEntry{}
	extension_fixture.remote = []ExtensionMetadata{}
	extension_fixture.versions = []ExtensionMetadata{}
	extension_fixture.fuzzy_matches = []StringMatch{}
	extension_fixture.fuzzy_override = false
	extension_fixture.requests = []Request{}
	extension_fixture.released_entities = []u64{}
	extension_fixture.released_operations = []u64{}
	extension_fixture.canceled_operations = []u64{}
	extension_fixture.pending_polls = 0
	extension_fixture.fetch_error = ''
	extension_fixture.error_payload = []arc.Arc[SharedText]{}
	extension_fixture.prompt_error = ''
	extension_fixture.install_error = ''
	extension_fixture.prompt_present = true
	extension_fixture.paths = []string{}
	extension_fixture.queries = map[u64]string{}
	extension_fixture.themes = map[string][]string{}
	extension_fixture.icons = map[string][]string{}
	extension_fixture.icon_reads = 0
	extension_fixture.existing_page = none
	extension_fixture.hold_writes = false
	extension_fixture.write_count = 0
	extension_fixture.settings = settingscontent.SettingsContent{}
	extension_fixture.completion_calls = 0
	extension_fixture.wakes = 0
	extension_fixture.read_only = false
}

fn fixture_workspace(runtime &arc.Arc[Runtime]) arc.Arc[Entity] {
	return own_entity(runtime, runtime.get().api.acquire_entity(.workspace, 0), .workspace)
}

fn fixture_entry(id string, name string, dev bool, provides []ExtensionProvides) ExtensionIndexEntry {
	return extension_entry(ExtensionManifest{ id: id, name: name, version: '1.0'.clone(), provides: provides, repository: 'https://github.com/example/repo'.clone() }, dev)
}

fn remote(id string, provides []ExtensionProvides, published i64) ExtensionMetadata {
	return ExtensionMetadata{ id: id.clone(), name: id, version: '${published}', provides: provides, published_at: published, repository: 'https://github.com/example/repo'.clone(), authors: 'Author'.clone() }
}

fn effects(kind EffectKind) int {
	mut count := 0
	for effect in &extension_fixture.effects { if effect.kind == kind { count++ } }
	return count
}

fn poll_detached() {
	mut pending := []DetachedTask{}
	for extension_fixture.detached.len > 0 {
		mut task := extension_fixture.detached.pop()
		if task.poll() { task.drop() } else { pending << task }
	}
	pending.reverse_in_place()
	extension_fixture.detached = pending
}

fn finish_page(mut page ExtensionsPage) {
	for _ in 0 .. 4 { page.poll() }
}

fn last_page_action() PageAction {
	for index := extension_fixture.effects.len - 1; index >= 0; index-- {
		if extension_fixture.effects[index].kind == .page_action {
			return extension_fixture.effects[index].page_action.clone()
		}
	}
	panic('missing page action')
}

fn has_text(node &UiNode, text &string) bool {
	if node.text == *text { return true }
	for child in &node.children { if has_text(child, text) { return true } }
	return false
}

fn find_node['a](node &'a UiNode, id &string) ?&'a UiNode {
	if node.id == *id { return node }
	for child in &node.children { if found := find_node(child, id) { return found } }
	return none
}

fn test_native_entities_callbacks_and_snapshots_release() {
	reset_fixture()
	runtime := runtime(FixtureHost{})
	mut workspace := fixture_workspace(&runtime)
	extension_fixture.installed = [fixture_entry('one'.clone(), 'One'.clone(), false, [.themes])]
	manifest_weak := extension_fixture.installed[0].manifest.downgrade()
	mut page := new_extensions_page(&runtime, &workspace, none, none)
	page_weak := page.weak_identity()
	finish_page(mut page)
	assert page.fetch_state == .succeeded
	assert page.installed_search_results.len == 1
	page.filter = .installed
	page.rebuild_displayed_extensions()
	mut cards := page.render_extensions(0, 1)
	mut tree := page.render()
	page.drop()
	assert page_weak.upgrade() == none
	assert cards[0].manifests[0].get().id == 'one'
	extension_fixture.installed = []ExtensionIndexEntry{}
	cards = []ExtensionCard{}
	assert manifest_weak.upgrade() == none
	assert extension_fixture.live_entities.len > 1
	tree = UiNode{}
	assert extension_fixture.live_entities.len == 1
	workspace.drop()
	assert extension_fixture.live_entities.len == 0
}

fn test_local_search_sort_exact_id_fuzzy_and_displayed_filters() {
	reset_fixture()
	runtime := runtime(FixtureHost{})
	mut workspace := fixture_workspace(&runtime)
	extension_fixture.installed = [
		fixture_entry('b'.clone(), 'Zulu'.clone(), false, [.themes]),
		fixture_entry('dev'.clone(), 'alpha'.clone(), true, [.languages]),
		fixture_entry('a'.clone(), 'Alpha'.clone(), false, [.themes]),
	]
	extension_fixture.remote = [remote('b'.clone(), [.themes], 1),
		remote('new'.clone(), [.languages], 2)]
	mut page := new_extensions_page(&runtime, &workspace, none, none)
	finish_page(mut page)
	assert page.installed_search_results.map(it.manifest.get().id) == ['dev', 'a', 'b']
	assert page.displayed_extensions.len == 3
	assert page.displayed_extensions[0].installed
	page.filter = .installed
	page.rebuild_displayed_extensions()
	assert page.displayed_extensions.len == 3
	assert page.displayed_extensions[2].remote_index or { -1 } == 0
	page.filter = .not_installed
	page.rebuild_displayed_extensions()
	assert page.displayed_extensions.len == 1 && page.displayed_extensions[0].index == 1
	page.provides_filter = .themes
	page.rebuild_displayed_extensions()
	assert page.displayed_extensions.len == 0
	page.filter = .all
	page.fetch_state = .failed
	page.rebuild_displayed_extensions()
	assert page.displayed_extensions.len == 2 && page.displayed_extensions.all(it.installed)
	id := 'a'
	page.focus_extension(&id)
	finish_page(mut page)
	assert page.installed_search_results.len == 1 && page.installed_search_results[0].manifest.get().id == 'a'
	query := 'alpha'
	runtime.get().api.set_query_text(page.query_editor_id(), &query)
	page.update_local_search_results()
	finish_page(mut page)
	assert page.installed_search_results.len == 2
	page.drop()
	workspace.drop()
}

struct CompletionCounter implements Drop {
mut:
	owner arc.Arc[Entity] @[required]
}

fn (_ &CompletionCounter) run(mut page ExtensionsPage) {
	extension_fixture.completion_calls++
	page.scroll_to_top()
}

@[markused]
fn (mut callback CompletionCounter) drop() { callback.owner.drop() }

fn test_fetch_cancels_stale_task_and_releases_once_callback() {
	reset_fixture()
	runtime := runtime(FixtureHost{})
	mut workspace := fixture_workspace(&runtime)
	mut capture := own_entity(&runtime, runtime.get().api.acquire_entity(.project, 0), .project)
	mut page := new_extensions_page(&runtime, &workspace, none, none)
	extension_fixture.pending_polls = 1
	query := 'query'
	runtime.get().api.set_query_text(page.query_editor_id(), &query)
	page.fetch_extensions(.when_searching, [FetchCompletion(CompletionCounter{ owner: capture.clone() })])
	page.poll()
	assert extension_fixture.requests.last().kind == .timer
	assert extension_fixture.requests.last().delay_ms == 250
	assert capture.strong_count() == 2
	page.fetch_extensions(.immediate, []FetchCompletion{})
	assert capture.strong_count() == 1
	assert extension_fixture.canceled_operations.len == 1
	assert extension_fixture.completion_calls == 0
	extension_fixture.pending_polls = 0
	page.fetch_extensions(.immediate, [FetchCompletion(CompletionCounter{ owner: capture.clone() })])
	finish_page(mut page)
	assert extension_fixture.completion_calls == 1
	assert capture.strong_count() == 1
	page.poll()
	assert extension_fixture.completion_calls == 1
	blank := ' \t'
	runtime.get().api.set_query_text(page.query_editor_id(), &blank)
	previous := extension_fixture.requests.len
	page.fetch_extensions(.when_searching, []FetchCompletion{})
	page.poll()
	assert extension_fixture.requests[previous].kind == .extensions
	assert extension_fixture.requests[previous].search == none
	page.drop()
	capture.drop()
	workspace.drop()
}

fn test_version_id_fetch_chooses_latest_tie_and_failure_retains_local_fallback() {
	reset_fixture()
	runtime := runtime(FixtureHost{})
	mut workspace := fixture_workspace(&runtime)
	extension_fixture.installed = [fixture_entry('found'.clone(), 'Local'.clone(), false, [.themes])]
	extension_fixture.versions = [remote('old'.clone(), [.themes], 2),
		remote('latest'.clone(), [.themes], 9), remote('tie-last'.clone(), [.themes], 9)]
	focus := 'found'
	mut page := new_extensions_page(&runtime, &workspace, .themes, &focus)
	finish_page(mut page)
	assert extension_fixture.requests[0].kind == .versions
	assert extension_fixture.requests[0].text == 'found'
	assert page.remote_extensions.len == 1 && page.remote_extensions[0].id == 'tie-last'
	extension_fixture.versions = []ExtensionMetadata{}
	page.fetch_extensions(.immediate, []FetchCompletion{})
	finish_page(mut page)
	assert page.fetch_state == .failed && page.remote_extensions.len == 0
	assert page.displayed_extensions.len == 1 && page.displayed_extensions[0].installed
	assert extension_fixture.effects.any(it.kind == .log_error && it.text.contains('no extension found'))
	mut error_payload := arc.new(SharedText{ text: 'transport error'.clone() })
	error_weak := error_payload.downgrade()
	extension_fixture.error_payload = [error_payload.clone()]
	error_payload.drop()
	extension_fixture.fetch_error = 'offline'.clone()
	page.fetch_extensions(.immediate, []FetchCompletion{})
	finish_page(mut page)
	assert page.fetch_state == .failed
	assert extension_fixture.error_payload[0].strong_count() == 1
	extension_fixture.error_payload = []arc.Arc[SharedText]{}
	assert error_weak.upgrade() == none
	page.drop()
	workspace.drop()
}

fn test_themes_priority_and_expired_workspace_does_not_leak_upgrade() {
	reset_fixture()
	runtime := runtime(FixtureHost{})
	mut workspace := fixture_workspace(&runtime)
	weak := workspace.downgrade()
	mut page := new_extensions_page(&runtime, &workspace, none, none)
	extension_fixture.themes['one'] = ['Theme'.clone()]
	extension_fixture.icons['one'] = ['Icon'.clone()]
	id := 'one'
	page.on_extension_installed(&id)
	assert effects(.theme_selector) == 1 && extension_fixture.icon_reads == 0
	assert workspace.strong_count() == 1
	extension_fixture.themes = map[string][]string{}
	page.on_extension_installed(&id)
	assert effects(.icon_theme_selector) == 1 && extension_fixture.icon_reads == 1
	workspace.drop()
	assert weak.upgrade() == none
	page.on_extension_installed(&id)
	assert effects(.icon_theme_selector) == 1
	page.update_settings(.selected, VimMutation{})
	assert extension_fixture.write_count == 0
	page.drop()
}

fn test_upsell_exact_keywords_id_special_cases_and_settings_callback_owner() {
	reset_fixture()
	runtime := runtime(FixtureHost{})
	mut workspace := fixture_workspace(&runtime)
	mut page := new_extensions_page(&runtime, &workspace, none, none)
	query := 'RUST\u2003vim clang'
	runtime.get().api.set_query_text(page.query_editor_id(), &query)
	page.refresh_feature_upsells()
	assert page.upsells == [.language_c, .language_cpp, .language_rust, .vim]
	open := 'open in'
	runtime.get().api.set_query_text(page.query_editor_id(), &open)
	page.refresh_feature_upsells()
	assert page.upsells.len == 0
	id := 'id:RUFF'
	page.focus_extension(&id)
	assert page.upsells.len == 0
	raw := 'id:RUFF'
	runtime.get().api.set_query_text(page.query_editor_id(), &raw)
	page.refresh_feature_upsells()
	assert page.upsells == [.extension_ruff]
	extension_fixture.hold_writes = true
	page.update_settings(.selected, VimMutation{})
	assert extension_fixture.writes.len == 1
	assert extension_fixture.settings.vim_mode == none
	mut write := extension_fixture.writes.pop()
	write.apply(mut extension_fixture.settings)
	write.drop()
	assert extension_fixture.settings.vim_mode or { false }
	page.update_settings(.indeterminate, VimMutation{})
	mut mixed := extension_fixture.writes.pop()
	mixed.apply(mut extension_fixture.settings)
	mixed.drop()
	assert extension_fixture.settings.vim_mode or { false }
	page.drop()
	workspace.drop()
}

fn test_rendered_tree_filters_empty_states_input_and_weak_callbacks() {
	reset_fixture()
	runtime := runtime(FixtureHost{})
	mut workspace := fixture_workspace(&runtime)
	mut page := new_extensions_page(&runtime, &workspace, none, none)
	extension_fixture.read_only = true
	mut tree := page.render()
	search := page.render_search()
	assert search.key_context_os == 'linux' && search.key_contexts == ['BufferSearchBar']
	input := page.render_text_input()
	assert input.text_styles[0].color == .disabled
	assert input.text_styles[0].font_size_rem == 0.875 && input.text_styles[0].line_height_relative == 1.3
	assert tree.children[1].children.len == 8
	assert !tree.children[1].children.any(it.id.contains('grammars'))
	page.filter = .installed
	state := page.render_empty_state()
	text := 'No installed extensions.'
	assert has_text(&state, &text)
	assert state.children[0].children.len == 1
	page.filter = .all
	page.fetch_state = .failed
	failure := page.render_empty_state()
	retry_id := 'retry-fetch-extensions'
	retry := find_node(&failure, &retry_id) or { panic('retry missing') }
	retry.callbacks[0].invoke(.unselected)
	action := last_page_action()
	page.handle_action(&action)
	assert page.fetch_state == .fetching
	page.drop()
	before := effects(.page_action)
	retry.callbacks[0].invoke(.unselected)
	assert effects(.page_action) == before
	tree = UiNode{}
	workspace.drop()
}

fn test_remote_context_menu_copies_and_version_callback_retains_only_weak_page() {
	reset_fixture()
	runtime := runtime(FixtureHost{})
	mut workspace := fixture_workspace(&runtime)
	extension_fixture.remote = [remote('remote'.clone(), [.themes], 1)]
	mut page := new_extensions_page(&runtime, &workspace, none, none)
	finish_page(mut page)
	card := page.render_extension(DisplayedExtension{}) or { panic('remote card missing') }
	assert card.kind == .remote && card.repository_icon or { '' } == 'GitHub'
	menu := card.context_openers[0].open('remote'.clone(), 'Writer'.clone()) or { panic('context menu missing') }
	menu.children[1].callbacks[0].invoke(.unselected)
	menu.children[2].callbacks[0].invoke(.unselected)
	assert extension_fixture.effects[extension_fixture.effects.len - 2].text == 'remote'
	assert extension_fixture.effects.last().text == 'Writer'
	menu.children[0].callbacks[0].invoke(.unselected)
	assert last_page_action().kind == .version
	page.drop()
	assert card.context_openers[0].open('remote'.clone(), 'Writer'.clone()) == none
	workspace.drop()
}

fn test_detached_versions_retain_workspace_only_through_completion() {
	reset_fixture()
	runtime := runtime(FixtureHost{})
	mut workspace := fixture_workspace(&runtime)
	weak := workspace.downgrade()
	mut page := new_extensions_page(&runtime, &workspace, none, none)
	extension_fixture.pending_polls = 1
	extension_fixture.versions = [remote('version'.clone(), [.themes], 1)]
	page.show_extension_version_list('version'.clone())
	assert workspace.strong_count() == 2
	poll_detached()
	page.drop()
	workspace.drop()
	mut retained := weak.upgrade() or { panic('detached task lost workspace') }
	retained.drop()
	poll_detached()
	assert effects(.version_selector) == 1
	assert weak.upgrade() == none
	extension_fixture.effects = []Effect{}
	assert extension_fixture.live_entities.len == 0
}

fn test_registration_actions_rebuild_selection_and_action_serde() {
	reset_fixture()
	runtime := runtime(FixtureHost{})
	mut workspace := fixture_workspace(&runtime)
	mut registration := init(&runtime)
	assert effects(.hide_rebuild) == 1 && effects(.init_suggestions) == 1
	registration.on_workspace_created(&workspace, false)
	assert effects(.register_action) == 0
	registration.on_workspace_created(&workspace, true)
	assert effects(.register_action) == 3
	empty := Action{ kind: .rebuild_dev_extension }
	registration.dispatch(&workspace, &empty)
	assert extension_fixture.effects.last().text == 'No dev extensions are installed.'
	extension_fixture.installed = [fixture_entry('one'.clone(), 'One'.clone(), true, [.themes])]
	manifest_weak := extension_fixture.installed[0].manifest.downgrade()
	registration.on_store_changed()
	assert effects(.show_rebuild) == 1
	registration.dispatch(&workspace, &empty)
	assert extension_fixture.effects.last().kind == .rebuild_dev
	extension_fixture.installed << fixture_entry('two'.clone(), 'Two'.clone(), true, [.themes])
	registration.dispatch(&workspace, &empty)
	assert extension_fixture.pickers.len == 1 && extension_fixture.pickers[0].match_count() == 2
	missing := Action{ kind: .rebuild_dev_extension, extension_id: 'missing'.clone() }
	registration.dispatch(&workspace, &missing)
	assert extension_fixture.effects.last().text == "Dev extension 'missing' is not installed."
	extension_fixture.existing_page = 900
	open := Action{ kind: .extensions, category_filter: .themes, extension_id: 'one'.clone() }
	registration.dispatch(&workspace, &open)
	assert effects(.page_action) == 2 && effects(.activate_page) == 1
	for raw in ['{"nope":1}', '{"extension_id":1}', '{"extension_id":"a","extension_id":"b"}'] {
		if _ := rebuild_dev_extension_from_json(&raw) {
			assert false
		}
	}
	valid := '{"extension_id":"id"}'
	assert rebuild_dev_extension_from_json(&valid)!.extension_id or { '' } == 'id'
	positional := '[]'
	assert rebuild_dev_extension_from_json(&positional)!.extension_id == none
	extension_fixture.pickers = []DevExtensionRebuildPickerDelegate{}
	extension_fixture.installed = []ExtensionIndexEntry{}
	assert manifest_weak.upgrade() == none
	registration.drop()
	workspace.drop()
}

fn test_detached_install_prompt_cancel_failure_and_workspace_expiry() {
	reset_fixture()
	runtime := runtime(FixtureHost{})
	mut workspace := fixture_workspace(&runtime)
	weak := workspace.downgrade()
	mut registration := init(&runtime)
	install := Action{ kind: .install_dev_extension }
	extension_fixture.paths = ['first'.clone(), 'chosen'.clone()]
	registration.dispatch(&workspace, &install)
	request := &extension_fixture.requests[extension_fixture.requests.len - 1]
	assert request.kind == .prompt_directory && request.directories && !request.files && !request.multiple && request.select_path
	poll_detached()
	assert extension_fixture.requests.last().kind == .install_dev && extension_fixture.requests.last().text == 'chosen'
	extension_fixture.install_error = 'broken build'.clone()
	poll_detached()
	assert extension_fixture.effects.any(it.kind == .error && it.text == 'Failed to install dev extension: broken build')
	extension_fixture.install_error = ''
	extension_fixture.prompt_error = 'portal failed'.clone()
	registration.dispatch(&workspace, &install)
	poll_detached()
	assert extension_fixture.effects.last().detail == 'portal'
	extension_fixture.prompt_error = ''
	extension_fixture.prompt_present = false
	registration.dispatch(&workspace, &install)
	workspace.drop()
	assert weak.upgrade() == none
	poll_detached()
	assert extension_fixture.detached.len == 0
	registration.drop()
}

fn test_picker_async_and_manifest_ownership() {
	reset_fixture()
	runtime := runtime(FixtureHost{})
	mut context := own_entity(&runtime, runtime.get().api.acquire_entity(.picker, 0), .picker)
	mut manifest := arc.new(ExtensionManifest{ id: 'id'.clone(), name: 'Name'.clone(), version: '2.0'.clone() })
	weak := manifest.downgrade()
	mut picker := new_dev_extension_rebuild_picker_delegate([manifest.clone()])
	assert picker.match_count() == 1 && picker.selected_index() == 0
	assert dev_extension_rebuild_picker_name() == 'dev-extension-rebuild'
	picker.set_selected_index(20)
	mut empty_task := picker.update_matches(''.clone(), &runtime, &context)
	assert empty_task.poll(mut picker) && picker.selected_index() == 0
	empty_task.drop()
	row := picker.render_match(0, true) or { panic('missing row') }
	assert row.id_index or { -1 } == 0
	assert row.children[0].children[1].text == 'id • v2.0'
	picker.confirm(false, &runtime, &context)
	assert effects(.rebuild_dev) == 1 && effects(.dismiss_picker) == 1
	extension_fixture.pending_polls = 1
	mut task := picker.update_matches('Name'.clone(), &runtime, &context)
	assert !task.poll(mut picker)
	assert extension_fixture.requests.last().limit == 100
	context.drop()
	assert task.poll(mut picker)
	assert effects(.log_error) == 1
	task.drop()
	picker.drop()
	manifest.drop()
	assert weak.upgrade() == none
}

fn test_new_page_list_render_and_host_interface_payload_release() {
	reset_fixture()
	mut payload := arc.new(SharedText{ text: 'host capture'.clone() })
	weak_payload := payload.downgrade()
	mut runtime := runtime(FixtureHost{ payload: [payload.clone()] })
	payload.drop()
	mut workspace := fixture_workspace(&runtime)
	mut registration := init(&runtime)
	extension_fixture.remote = [remote('remote'.clone(), [.themes], 3)]
	open := Action{ kind: .extensions }
	registration.dispatch(&workspace, &open)
	assert extension_fixture.pages.len == 1 && effects(.add_page) == 1
	for _ in 0 .. 4 { extension_fixture.pages[0].poll() }
	weak_page := extension_fixture.pages[0].weak_identity()
	mut tree := extension_fixture.pages[0].render()
	list_id := 'entries'
	list := find_node(&tree, &list_id) or { panic('list missing') }
	mut cards := list.processors[0].render(0, 1)
	assert cards.len == 1 && cards[0].metadata[0].id == 'remote'
	extension_fixture.pages = []ExtensionsPage{}
	assert weak_page.upgrade() == none
	assert list.processors[0].render(0, 1).len == 0
	registration.drop()
	workspace.drop()
	runtime.drop()
	mut retained := weak_payload.upgrade() or { panic('render tree lost native host') }
	retained.drop()
	cards = []ExtensionCard{}
	tree = UiNode{}
	assert extension_fixture.live_entities.len == 0
	assert weak_payload.upgrade() == none
}

struct CapturedSettingsMutation implements Drop {
mut:
	capture []arc.Arc[SharedText]
}

fn (_ &CapturedSettingsMutation) apply(mut settings settingscontent.SettingsContent, enabled bool) {
	settings.vim_mode = enabled
}

@[markused]
fn (mut callback CapturedSettingsMutation) drop() { callback.capture = []arc.Arc[SharedText]{} }

fn test_upsell_callbacks_and_canceled_settings_write_drop_payloads() {
	reset_fixture()
	runtime := runtime(FixtureHost{})
	mut workspace := fixture_workspace(&runtime)
	mut page := new_extensions_page(&runtime, &workspace, none, none)
	page.upsells = [.vim, .language_rust]
	mut tree := page.render_feature_upsells()
	docs_id := 'open_docs'
	docs := find_node(&tree, &docs_id) or { panic('docs missing') }
	docs.callbacks[0].invoke(.unselected)
	assert extension_fixture.effects[extension_fixture.effects.len - 2].kind == .telemetry
	assert extension_fixture.effects.last().kind == .open_url
	assert extension_fixture.effects.last().text == 'https://zed.dev/docs/vim'
	switch_id := 'enable-vim'
	switch_ := find_node(&tree, &switch_id) or { panic('Vim switch missing') }
	switch_.callbacks[0].invoke(.selected)
	action := last_page_action()
	page.handle_action(&action)
	assert extension_fixture.settings.vim_mode or { false }
	assert extension_fixture.effects.any(it.kind == .telemetry && it.text == 'Vim Mode Toggled')
	mut capture := arc.new(SharedText{ text: 'settings callback'.clone() })
	weak_capture := capture.downgrade()
	extension_fixture.hold_writes = true
	page.update_settings(.unselected, CapturedSettingsMutation{ capture: [capture.clone()] })
	capture.drop()
	mut retained := weak_capture.upgrade() or { panic('settings task lost callback') }
	retained.drop()
	extension_fixture.writes = []SettingsWrite{}
	assert weak_capture.upgrade() == none
	mut expired_capture := arc.new(SharedText{ text: 'expired callback'.clone() })
	expired_weak := expired_capture.downgrade()
	workspace.drop()
	page.update_settings(.selected, CapturedSettingsMutation{ capture: [expired_capture.clone()] })
	expired_capture.drop()
	assert expired_weak.upgrade() == none
	page.drop()
	before := effects(.page_action)
	switch_.callbacks[0].invoke(.selected)
	assert effects(.page_action) == before
	tree = UiNode{}
	workspace.drop()
	assert extension_fixture.live_entities.len == 0
}

fn (_ FixtureHost) is_version_compatible(version &ExtensionMetadata) bool {
	return (version.schema_version or { 0 }) <= 1
}

fn version_effect(services &arc.Arc[Runtime]) Effect {
	fs := own_entity(services, services.get().api.acquire_entity(.file_system, 0), .file_system)
	return Effect{kind: .version_selector, entities: [fs], versions: [
		ExtensionMetadata{id: 'sample', version: '1.2.0', published_at: 86400},
		ExtensionMetadata{id: 'sample', version: '1.10.0-rc.1', published_at: 0, schema_version: 2},
		ExtensionMetadata{id: 'sample', version: '1.10.0', published_at: 172800},
	]}
}

fn test_version_selector_order_render_and_pin_before_filtering() {
	reset_fixture()
	services := runtime(FixtureHost{})
	modal := fixture_workspace(&services)
	effect := version_effect(&services)
	mut view := effect.open_version_selector(&modal)!
	mut focus := view.focus_handle()
	assert focus.get().kind == .focus
	focus.drop()
	tree := view.render()
	assert tree.children[0].kind == .uniform_picker && tree.children[0].list_count == 3
	mut placeholder := view.delegate.placeholder_text()
	assert placeholder.get().text == 'Select extension version...'
	placeholder.drop()
	assert view.delegate.render_match(0, false)?.children[0].text == 'v1.10.0'
	row := view.delegate.render_match(1, true)?
	assert row.disabled && row.selected && row.children[0].color == .muted
	assert row.children[1].children[0].text == 'Incompatible'
	assert row.children[1].children[1].text == '1970-01-01'
	view.delegate.set_selected_index(1)
	view.delegate.confirm(false)
	assert extension_fixture.write_count == 0 && effects(.install_extension) == 0
	view.delegate.set_selected_index(2)
	extension_fixture.settings.extension.value = settingscontent.ExternalValue{
		kind: .extension_settings_content
		default_requested: false
		raw: '{"auto_update_extensions":{"other":true,"sample":true},"keep":7}'
	}
	view.delegate.confirm(true)
	assert extension_fixture.write_count == 1
	assert extension_fixture.effects.last().kind == .install_extension
	assert extension_fixture.effects.last().text == 'sample'
	assert extension_fixture.effects.last().detail == '1.2.0'
	assert extension_fixture.settings.extension.value.raw == '{"auto_update_extensions":{"other":true,"sample":false},"keep":7}'
	assert effects(.dismiss_picker) == 0
}

fn test_version_selector_async_filter_reset_and_dismiss() {
	reset_fixture()
	services := runtime(FixtureHost{})
	modal := fixture_workspace(&services)
	effect := version_effect(&services)
	mut view := effect.open_version_selector(&modal)!
	view.delegate.set_selected_index(2)
	extension_fixture.pending_polls = 1
	mut task := view.update_matches('1.2')
	assert !task.poll_versions(mut view.delegate)
	assert extension_fixture.requests.last().limit == 100
	assert task.poll_versions(mut view.delegate)
	assert view.delegate.match_count() == 1 && view.delegate.selected_index() == 0
	row := view.delegate.render_match(0, false)?
	assert row.children[0].positions == [0]
	assert row.children[1].children[0].text == '1970-01-02'
	view.delegate.confirm(false)
	assert extension_fixture.effects.last().detail == '1.2.0'
	assert extension_fixture.settings.extension.value.raw == '{"auto_update_extensions":{"sample":false}}'
	mut reset := view.update_matches('')
	assert reset.poll_versions(mut view.delegate)
	assert view.delegate.match_count() == 3
	assert view.delegate.render_match(2, false)?.children[0].positions.len == 0
	extension_fixture.pending_polls = 0
	mut empty := view.update_matches('missing')
	assert empty.poll_versions(mut view.delegate)
	assert view.delegate.selected_index() == 0 && view.delegate.match_count() == 0
	assert view.delegate.render_match(0, false) == none
	view.delegate.confirm(false)
	assert effects(.dismiss_picker) == 1 && extension_fixture.effects.last().target == modal.get().id
}

fn test_version_selector_date_fallback_and_expired_modal() {
	reset_fixture()
	services := runtime(FixtureHost{})
	mut modal := fixture_workspace(&services)
	mut effect := version_effect(&services)
	effect.versions = [ExtensionMetadata{id: 'sample', version: 'legacy', published_at: 20},
		ExtensionMetadata{id: 'sample', version: '2.0.0', published_at: 10}]
	view := effect.open_version_selector(&modal)!
	assert view.delegate.render_match(0, false)?.children[0].text == 'vlegacy'
	modal.drop()
	view.delegate.dismissed()
	assert effects(.dismiss_picker) == 0
}
