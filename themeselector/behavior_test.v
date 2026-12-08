module themeselector

import sync.arc

fn sample_runtime() Runtime {
	return Runtime{
		settings:          ThemeSettings{ theme: ThemeSelection{ kind: .dynamic, mode: .system, light: 'Light', dark: 'Dark A' } }
		system_appearance: .dark
		registry:          [
			arc.new(Theme{ name: 'Light', appearance: .light }),
			arc.new(Theme{ name: 'Dark B', appearance: .dark }),
			arc.new(Theme{ name: 'Dark A', appearance: .dark }),
		]
	}
}

fn create_delegate(owner &arc.Arc[SelectorToken], runtime &Runtime) ThemeSelectorDelegate {
	initial := original_theme(runtime)
	return new_delegate(owner.downgrade(), arc.new(FileSystem{}), none, initial, runtime)
}

fn test_initial_sorting_filter_and_original_marker() {
	runtime := sample_runtime()
	owner := arc.new(SelectorToken{ id: 1 })
	delegate := create_delegate(&owner, &runtime)
	assert delegate.match_count() == 3
	assert delegate.selected_index() == 0
	assert (delegate.render_match(0, false) or { panic('row') }).text == 'Dark A'
	assert (delegate.render_match(1, false) or { panic('row') }).text == 'Dark B'
	assert (delegate.render_match(2, false) or { panic('row') }).text == 'Light'
	assert delegate.is_original_theme(0)
	filtered := new_delegate(owner.downgrade(), arc.new(FileSystem{}), ['Light'], original_theme(&runtime), &runtime)
	assert filtered.match_count() == 1
	assert !filtered.is_original_theme(0)
}

fn test_dynamic_preview_retains_original_opposing_theme() {
	mut runtime := sample_runtime()
	owner := arc.new(SelectorToken{ id: 1 })
	mut delegate := create_delegate(&owner, &runtime)
	delegate.set_selected_index(2, mut runtime)
	assert runtime.settings.theme.light == 'Light'
	assert runtime.settings.theme.dark == 'Dark A'
	assert runtime.settings.theme.mode == .light
	delegate.set_selected_index(1, mut runtime)
	assert runtime.settings.theme.dark == 'Dark B'
	assert runtime.settings.theme.light == 'Light'
	assert runtime.settings.theme.mode == .system
	delegate.dismissed(mut runtime)
	assert owner.strong_count() == 1
	assert runtime.settings.theme.dark == 'Dark A'
	assert runtime.dismiss_events == [u64(1)]
}

fn test_empty_filter_preserves_selected_theme() {
	mut runtime := sample_runtime()
	owner := arc.new(SelectorToken{ id: 1 })
	mut delegate := create_delegate(&owner, &runtime)
	delegate.set_selected_index(2, mut runtime)
	delegate.apply_matches(delegate.update_matches('zzz').run(), mut runtime)
	assert delegate.match_count() == 0
	assert delegate.selected_theme != none
	assert runtime.settings.theme.mode == .light
	delegate.apply_matches(delegate.update_matches('').run(), mut runtime)
	assert delegate.selected_index() == 2
	assert (delegate.render_match(delegate.selected_index(), true) or { panic('selected') }).text == 'Light'
	delegate.apply_matches(delegate.update_matches('DaB').run(), mut runtime)
	assert delegate.match_count() == 1
	assert (delegate.render_match(0, true) or { panic('fuzzy') }).text == 'Dark B'
}

fn accept_save(id u64, request SaveRequest) ! {
	assert id == 42
	assert request.theme_name == 'Dark B'
	assert request.appearance == .dark
	assert request.system_appearance == .dark
}

fn test_confirm_persists_and_prevents_revert() {
	mut runtime := sample_runtime()
	owner := arc.new(SelectorToken{ id: 1 })
	filesystem := arc.new(FileSystem{ id: 42, write: accept_save })
	mut delegate := new_delegate(owner.downgrade(), filesystem.clone(), none, original_theme(&runtime), &runtime)
	delegate.set_selected_index(1, mut runtime)
	delegate.confirm(mut runtime)
	assert owner.strong_count() == 1
	assert runtime.pending_saves.len == 1
	assert filesystem.strong_count() == 3
	runtime.run_pending_saves()
	assert filesystem.strong_count() == 2
	assert runtime.logs.len == 0
	assert runtime.telemetry_values == ['Dark B']
	assert runtime.telemetry_events[0].name == 'Settings Changed'
	assert runtime.telemetry_events[0].setting == 'theme'
	assert runtime.telemetry_events[0].value == 'Dark B'
	assert runtime.dismiss_events == [u64(1)]
	delegate.revert_theme(mut runtime)
	assert runtime.settings.theme.dark == 'Dark B'
}

fn test_mode_changes_during_selection_are_respected() {
	mut runtime := sample_runtime()
	original := runtime.settings.theme.clone()
	runtime.settings = ThemeSettings{ theme: ThemeSelection{ kind: .static_, name: 'External' } }
	theme := Theme{ name: 'New', appearance: .light }
	override_global_theme(mut runtime, &theme, &original, .dark)
	assert runtime.settings.theme.name == 'External'
	assert update_mode_if_new_appearance_is_different_from_system(.system, .light, .light) == .system
	assert update_mode_if_new_appearance_is_different_from_system(.dark, .light, .light) == .light
}

fn orphaned_delegate(runtime &Runtime) ThemeSelectorDelegate {
	owner := arc.new(SelectorToken{ id: 91 })
	return create_delegate(&owner, runtime)
}

fn test_weak_dismiss_and_registration_footer() {
	mut runtime := sample_runtime()
	mut delegate := orphaned_delegate(&runtime)
	delegate.dismissed(mut runtime)
	assert runtime.dismiss_events.len == 0
	init(mut runtime)
	toggle := Toggle{ themes_filter: ['Light'] }
	filesystem := arc.new(FileSystem{})
	toggle_theme_selector(&toggle, &filesystem, mut runtime)
	toggle_icon_theme_selector(&toggle, &filesystem, mut runtime)
	assert runtime.registered_actions.len == 2
	assert runtime.modal_toggles == ['theme_selector', 'icon_theme_selector']
	assert runtime.modal_requests.len == 2
	assert filesystem.strong_count() == 3
	assert runtime.modal_requests[0].ensure_workspace
	assert runtime.modal_requests[1].kind == .icon_theme
	assert runtime.modal_requests[0].themes_filter != none
	icon_request := runtime.modal_requests.pop()
	assert icon_request.kind == .icon_theme
	theme_request := runtime.modal_requests.pop()
	selector := theme_request.build_theme_selector(arc.new(SelectorToken{ id: 8 }), original_theme(&runtime), &runtime) or { panic(err) }
	assert selector.delegate.match_count() == 1
	assert (selector.delegate.render_match(0, false) or { panic('filtered') }).text == 'Light'
	footer := delegate.render_footer() or { panic('footer') }
	assert footer.docs_url == 'https://zed.dev/docs/themes'
	assert footer.extension_category == 'Themes'
	assert footer.border_top_px == 1
	mut host := TestFooterHost{}
	footer.open_docs(mut host)
	footer.install_themes(mut host)
	assert host.url == footer.docs_url
	assert host.category == 'Themes'
	assert !host.had_id
}

struct TestFooterHost {
mut:
	url      string
	category string
	had_id   bool
}

fn (mut host TestFooterHost) open_url(url &string) { host.url = url.clone() }

fn (mut host TestFooterHost) dispatch_extensions(action ExtensionsAction) {
	host.category = action.category_filter or { '' }
	host.had_id = action.id != none
}

fn original_theme(runtime &Runtime) arc.Arc[Theme] {
	theme_name := 'Dark A'
	return runtime.get_theme(&theme_name) or { panic(err) }
}
