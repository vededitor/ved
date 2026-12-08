module extensioncard

import sync.arc

struct RecordedEvent {
	name   string
	fields map[string]string
}

struct TestStore {
mut:
	dev            bool
	status         ExtensionStatus
	compatible     bool = true
	loaded         []arc.Arc[Manifest]
	events_enabled bool = true
	calls          []string
	events         []RecordedEvent
	configured     []arc.Arc[Manifest]
}

fn (s &TestStore) is_dev_extension(_ &string) bool { return s.dev }

fn (s &TestStore) extension_status(_ &string) ExtensionStatus {
	assert !s.dev
	return s.status.clone()
}

fn (s &TestStore) is_version_compatible(_ &Metadata) bool { return s.compatible }

fn (s &TestStore) extension_manifest(_ &string) ?arc.Arc[Manifest] {
	if s.loaded.len == 0 { return none }
	return s.loaded[0].clone()
}

fn (s &TestStore) events_available() bool { return s.events_enabled }

fn (mut s TestStore) telemetry(name string, fields map[string]string) {
	s.events << RecordedEvent{ name: name, fields: fields }
}

fn (mut s TestStore) uninstall_detached_and_log(id arc.Arc[string]) {
	record_operation(&id, 'uninstall', mut s)
}

fn (mut s TestStore) rebuild_dev_extension(id arc.Arc[string]) {
	record_operation(&id, 'rebuild', mut s)
}

fn (mut s TestStore) install_latest_extension(id arc.Arc[string]) {
	record_operation(&id, 'install', mut s)
}

fn (mut s TestStore) upgrade_detached_and_log(id arc.Arc[string], version arc.Arc[string]) {
	s.calls << 'upgrade:${*id.get()}:${*version.get()}'
}

fn (mut s TestStore) configure_requested(value arc.Arc[Manifest]) { s.configured << value }

fn (mut s TestStore) open_url(url string) { s.calls << 'url:${url}' }

fn record_operation(id &arc.Arc[string], operation string, mut store TestStore) {
	store.calls << '${operation}:${*id.get()}'
}

fn local_manifest(configurable bool) arc.Arc[Manifest] {
	return arc.new(Manifest{
		id:              arc.new('lang'.clone())
		name:            'Language'
		version:         arc.new('2.0'.clone())
		description:     'Language support'
		authors:         [
			'A',
			'B',
		]
		repository:      'https://example.test/lang'
		context_servers: if configurable {
			['mcp']
		} else {
			[]string{}
		}
		features:        [Feature{ kind: .languages }, Feature{ kind: .context_servers },
			Feature{ kind: .slash_commands, deprecated: true }]
	})
}

fn metadata() Metadata {
	return Metadata{ id: arc.new('lang'.clone()), manifest: local_manifest(true), download_count: 1000001 }
}

fn button_labels(card &ExtensionCard) []string {
	mut result := []string{}
	for button in card.actions { result << button.label.clone() }
	return result
}

fn test_override_bypasses_store_status_and_blocks_all_mouse_actions() {
	mut store := TestStore{ dev: true }
	value := metadata()
	card := for_remote(&value, &store)
	assert card.details.source.is_overridden()
	assert button_labels(&card) == ['Install'] && card.actions[0].disabled
	rendered := render(card)
	assert rendered.tree.children[0].children.last().kind == 'Overlay'
	activate_rendered(&rendered, .install, 0, mut store)
	activate_rendered(&rendered, .repository, -1, mut store)
	assert store.calls.len == 0 && store.events.len == 0
}

fn test_local_action_order_and_busy_states() {
	installed := ExtensionStatus{ kind: .installed, version: '2.0' }
	dev := manifest(local_manifest(true), &installed, .dev)
	assert button_labels(&dev) == ['Rebuild', 'Uninstall', 'Configure']
	for button in dev.actions {
		assert button.color == 'Accent' && !button.disabled
	}
	local := manifest(local_manifest(true), &installed, .installed)
	assert button_labels(&local) == ['Configure', 'Uninstall']
	for button in local.actions {
		assert button.style == 'OutlinedGhost'
	}
	busy := manifest(local_manifest(false), &ExtensionStatus{ kind: .removing }, .dev)
	assert button_labels(&busy) == ['Rebuild', 'Uninstall']
	for button in busy.actions {
		assert button.disabled
	}
}

fn test_remote_operation_matrix_and_compatibility() {
	store := TestStore{}
	value := metadata()
	for kind in [StatusKind.not_installed, .installing, .upgrading, .removing, .installed] {
		card := remote(&value, PublishedExtensionState{ status: ExtensionStatus{ kind: kind, version: '2.0' } }, &store)
		if kind in [.not_installed, .installing] {
			assert button_labels(&card) == ['Install']
			assert card.actions[0].disabled == (kind == .installing)
		}
		if kind == .upgrading {
			assert button_labels(&card) == ['Upgrade', 'Configure', 'Uninstall']
			assert card.actions[0].command.kind == .none
		}
		if kind == .removing {
			assert button_labels(&card) == ['Configure', 'Uninstall']
		}
		if kind in [.upgrading, .removing] {
			for button in card.actions {
				assert button.disabled
			}
		}
		if kind == .installed {
			assert button_labels(&card) == ['Configure', 'Uninstall']
		}
	}
	incompatible := TestStore{ compatible: false }
	card := remote(&value, PublishedExtensionState{ status: ExtensionStatus{ kind: .installed, version: '3.0' } }, &incompatible)
	assert button_labels(&card) == ['Upgrade', 'Configure', 'Uninstall']
	assert card.actions[0].disabled
	assert (card.actions[0].tooltip or { '' }) == 'v2.0 is not compatible with this version of Zed.'
	installed_version := card.details.source.installed_version(&card.details.version) or { panic('missing installed version') }
	assert *installed_version.get() == '3.0'
}

fn test_telemetry_install_upgrade_and_development_uninstall() {
	mut store := TestStore{}
	id := arc.new('lang'.clone())
	install := install_button(&id)
	activate(&install, mut store)
	assert store.events[0].name == 'Extension Installed' && store.events[0].fields.len == 0
	dev_uninstall := uninstall_button(&id, true)
	activate(&dev_uninstall, mut store)
	assert store.events.len == 1
	normal := uninstall_button(&id, false)
	activate(&normal, mut store)
	assert store.events[1].name == 'Extension Uninstalled' && store.events[1].fields['extension_id'] == 'lang'
	value := metadata()
	card := remote(&value, PublishedExtensionState{ status: ExtensionStatus{ kind: .installed, version: '1.0' } }, &store)
	activate(&card.actions[0], mut store)
	assert store.events[2].fields == {
		'extension_id': 'lang'
		'version':      '2.0'
	}
	assert store.calls == ['install:lang', 'uninstall:lang', 'uninstall:lang', 'upgrade:lang:2.0']
}

fn test_configuration_captured_manifest_precedes_fresh_lookup() {
	mut store := TestStore{}
	owned := local_manifest(true)
	button := configure_button(&owned.get().id, &owned)
	activate(&button, mut store)
	assert store.configured.len == 1 && store.configured[0].get().name == 'Language'
	lookup := configure_button(&owned.get().id, none)
	activate(&lookup, mut store)
	assert store.configured.len == 1
	store.loaded << owned.clone()
	activate(&lookup, mut store)
	assert store.configured.len == 2
	store.events_enabled = false
	activate(&button, mut store)
	activate(&lookup, mut store)
	assert store.configured.len == 2
}

fn menu_factory(owner &MenuOwner, id arc.Arc[string], authors string, mut store Store) ?Menu {
	assert *id.get() == 'lang' && authors == 'A, B'
	store.open_url(owner.data.clone())
	return Menu{ id: owner.id }
}

fn test_render_preserves_details_features_repository_and_callback_owner() {
	mut store := TestStore{}
	value := metadata()
	menu_owner := arc.new(MenuOwner{ id: 88, data: 'menu'.clone() })
	card := context_menu(repository_icon(remote(&value, PublishedExtensionState{ status: ExtensionStatus{ kind: .installed, version: '1.0' } }, &store), 'GitHub'), MenuFactory{ owner: menu_owner.clone(), build: menu_factory })
	assert card.details.provided_features == ['Languages', 'MCP Servers']
	rendered := render(card)
	assert menu_owner.strong_count() == 2
	column := &rendered.tree.children[0]
	assert column.children[0].children[0].children[2].text == '(v1.0 installed)'
	assert column.children[1].children[1].text == 'Downloads: 1,000,001'
	assert column.children[2].children[1].children[0].style.contains('GitHub')
	activate_rendered(&rendered, .repository, -1, mut store)
	menu := activate_rendered(&rendered, .menu, -1, mut store) or { panic('menu missing') }
	assert menu.id == 88
	assert store.calls == ['url:https://example.test/lang', 'url:menu']
}

fn retained_weak() arc.Weak[MenuOwner] {
	owner := arc.new(MenuOwner{ id: 1 })
	weak := owner.downgrade()
	card := context_menu(manifest(local_manifest(false), &ExtensionStatus{}, .installed), MenuFactory{ owner: owner.clone(), build: menu_factory })
	rendered := render(card)
	assert rendered.card.context.len == 1
	assert owner.strong_count() == 2
	return weak
}

fn test_consumed_render_drops_owners_and_preview_states() {
	weak := retained_weak()
	assert weak.upgrade() == none
	store := TestStore{}
	examples := preview(&store)
	assert examples.style == 'w-128 example-group' && examples.examples.len == 5
	assert examples.examples[0].card.details.source.downloads == 482391
	assert button_labels(&examples.examples[2].card) == ['Upgrade', 'Uninstall']
	assert examples.examples[3].card.details.source.is_dev()
	assert examples.examples[4].card.details.source.is_overridden()
}
