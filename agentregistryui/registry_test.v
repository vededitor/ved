module agentregistryui

fn agents() []RegistryAgent {
	return [RegistryAgent{id: 'zeta' name: 'Alpha' description: 'Remote coding' version: '1'}, RegistryAgent{id: 'beta' name: 'alpha' description: 'Local helper' version: '2'}, RegistryAgent{id: 'gamma' name: 'Gamma' description: 'Other' supports_platform: false}]
}

fn test_sort_search_and_status_filters() {
	mut page := new_page(agents(), {'beta': RegistryInstallStatus.installed_custom, 'zeta': .installed_registry}, []Subscription{})
	assert page.registry_agents[0].id == 'beta'
	assert page.registry_agents[1].id == 'zeta'
	page.query = 'REMOTE'
	page.on_query_change(.edited)
	assert page.filtered_registry_indices == [1]
	page.query = '  '
	page.filter = .not_installed
	page.filter_registry_agents()
	assert page.filtered_registry_indices == [2]
	page.filter = .installed
	page.filter_registry_agents()
	assert page.filtered_registry_indices == [0, 1]
}

fn test_nonempty_search_is_not_trimmed_and_events_reset_scroll_only_when_edited() {
	mut page := new_page(agents(), map[string]RegistryInstallStatus{}, []Subscription{})
	page.query = ' Alpha '
	page.scroll_y = 25
	page.on_query_change(.selection_changed)
	assert page.scroll_y == 25
	page.on_query_change(.edited)
	assert page.scroll_y == 0
	assert page.filtered_registry_indices.len == 0
}

fn test_install_and_stale_remove_preserve_custom_configuration() {
	mut page := new_page(agents(), map[string]RegistryInstallStatus{}, []Subscription{})
	actions := page.activate(&Action{kind: .install value: 'zeta'})
	assert actions[0].kind == .select_agent
	assert page.settings['zeta'] == .installed_registry
	page.settings['zeta'] = .installed_custom
	_ = page.activate(&Action{kind: .remove value: 'zeta'})
	assert page.settings['zeta'] == .installed_custom
	page.settings['zeta'] = .installed_registry
	_ = page.activate(&Action{kind: .remove value: 'zeta'})
	assert 'zeta' !in page.settings
}

fn test_install_button_states_and_virtual_missing_rows() {
	page := new_page(agents(), {'beta': RegistryInstallStatus.installed_custom}, []Subscription{})
	custom := page.install_button(&page.registry_agents[0], .installed_custom, true)
	assert custom.text == 'Installed' && custom.disabled
	unsupported := page.install_button(&page.registry_agents[2], .not_installed, false)
	assert unsupported.text == 'Unavailable' && unsupported.disabled
	rows := page.render_agents(3, 5)
	assert rows.len == 2 && rows[0].children[0].text == 'Missing registry entry.'
}

fn test_error_loading_empty_and_registry_metadata_rendering() {
	mut page := new_page([]RegistryAgent{}, map[string]RegistryInstallStatus{}, []Subscription{})
	page.fetch_error = 'offline'.to_owned()
	page.is_fetching = true
	loading := page.render_empty_state()
	assert loading.children[1].text == 'Loading registry...'
	assert loading.children.last().action.kind == .retry
	page.is_fetching = false
	error_view := page.render_empty_state()
	assert error_view.children[1].text.starts_with('Failed to load')
	page.fetch_error = none
	page.filter = .installed
	assert page.render_empty_state().children[0].text == 'No installed agents.'
	assert page.tab_content_text() == 'ACP Registry'
	assert !page.show_toolbar()
}

fn test_render_does_not_consume_page_and_filter_action_scrolls() {
	mut page := new_page(agents(), map[string]RegistryInstallStatus{}, []Subscription{})
	view := page.render('https://zed.dev/blog/acp', 0, 2)
	assert view.children[1].children.len == 2
	assert page.registry_agents.len == 3
	page.scroll_y = 40
	_ = page.activate(&Action{kind: .set_filter filter: .installed})
	assert page.filtered_registry_indices.len == 0 && page.scroll_y == 0
}
