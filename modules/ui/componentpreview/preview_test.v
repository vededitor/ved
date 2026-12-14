module componentpreview

import sync.arc

fn fixture_dependencies(workspace &arc.Arc[Workspace]) Dependencies {
	return Dependencies{ workspace: workspace.downgrade(), project: arc.new(Project{ id: 1 }), languages: arc.new(LanguageRegistry{ id: 2 }), users: arc.new(UserStore{ id: 3 }) }
}

fn fixture_registry() Registry {
	return Registry{
		components: [
			ComponentMetadata{ id: 'button', name: 'Button', scopeless_name: 'Button', sort_name: 'Button', scope: 'Input', description: 'Press to activate' },
			ComponentMetadata{ id: 'label', name: 'Label', scopeless_name: 'Label', sort_name: 'Label', scope: 'Text', description: 'Unicode café' },
			ComponentMetadata{ id: 'other', name: 'Other', scopeless_name: 'Other', sort_name: 'Other', scope: 'None' },
		]
	}
}

fn test_grouping_filter_selection_highlighting_and_reset() {
	workspace := arc.new(Workspace{ id: 1 })
	mut host := Host{}
	reg := fixture_registry()
	mut preview := new(&reg, fixture_dependencies(&workspace), 2, PreviewPage{ all_components: false, component_id: 'button' }, mut host) or { panic(err) }
	assert preview.entries[0].kind == .all_components
	assert preview.entries[2].title == 'Input'
	assert preview.entries[8].title == 'Uncategorized'
	assert preview.cursor_index == 2 && host.focused == preview.filter_focus
	preview.filter_editor_text = 'CAFÉ'.to_owned()
	_ = preview.render(mut host)
	assert preview.active_page.component_id == 'label'
	preview.set_active_page(PreviewPage{ all_components: false, component_id: 'label' }, mut host)
	assert preview.reset_key == 1
	preview.filter_editor_text = 'no matching component'
	_ = preview.render(mut host)
	assert preview.active_page.all_components
	preview.filter_editor_text = 'but'
	_ = preview.render(mut host)
	entry := preview.entries[3].clone()
	sidebar := preview.render_sidebar_entry(3, &entry)
	assert sidebar.highlights == [0, 1, 2]
}

fn test_persistence_tasks_fallback_split_and_weak_toast() {
	workspace := arc.new(Workspace{ id: 1, database_id: 12 })
	mut host := Host{}
	reg := fixture_registry()
	mut preview := new(&reg, fixture_dependencies(&workspace), none, PreviewPage{ all_components: false, component_id: 'button' }, mut host) or { panic(err) }
	assert preview.serialize(7) == none
	preview.added_to_workspace(workspace.get(), mut host)
	mut database := Database{}
	task := preview.serialize(7) or { panic('task') }
	assert database.rows.len == 0
	task.run(mut database, &PersistenceAdapters{}) or { panic(err) }
	assert database.rows['12:7'] == 'button'
	load := deserialize(&reg, fixture_dependencies(&workspace), 12, 7, &database, &PersistenceAdapters{})
	restored := load.run(mut host) or { panic(err) }
	assert restored.active_page.component_id == 'button'
	preview.test_status_toast(mut host)
	assert host.toasts.len == 1
	clone := preview.clone_on_split(mut host) or { panic('clone') }
	assert clone.active_page.component_id == 'button' && clone.workspace_id == none
	database.rows['12:8'] = 'obsolete'
	cleanup(12, [u64(7)]).run(mut database, &PersistenceAdapters{}) or { panic(err) }
	assert database.rows.len == 1
	database.fail_reads = true
	fallback := deserialize(&reg, fixture_dependencies(&workspace), 12, 7, &database, &PersistenceAdapters{}).run(mut host) or { panic(err) }
	assert fallback.active_page.all_components
}

fn test_page_status_and_registration_lifecycle() {
	workspace := arc.new(Workspace{ id: 42 })
	mut host := Host{}
	app := arc.new(AppState{ registry: fixture_registry(), languages: arc.new(LanguageRegistry{}), users: arc.new(UserStore{}) })
	init(app, mut host)
	observe_workspace(workspace.get(), mut host)
	open_component_preview(workspace.clone(), arc.new(Project{}), mut host) or { panic(err) }
	assert host.added_items.len == 1 && host.registered_kind == 'ComponentPreview'
	page := new_page(ComponentMetadata{ status: .deprecated, status_description: 'Use another component' }, 3)
	status := page.render_component_status() or { panic('status') }
	assert status.text == 'Deprecated' && status.properties['color'] == 'error'
	live := new_page(ComponentMetadata{}, 0)
	assert live.render_component_status() == none
}

fn render_registered(mut _ Host) Node {
	return Node{kind: 'registered'}
}

fn test_registry_snapshot_groups_by_scope_and_sorts_by_override() ! {
	data := init_components([]ComponentFn{})
	data.register_component(Component{name: 'Alpha', sort_name: 'Z', scope: .editor, description: '', preview: render_registered})
	data.register_component(Component{name: 'Zulu', sort_name: 'A', scope: .editor, description: '', preview: render_registered})
	data.register_component(Component{name: 'Other', description: '', preview: render_registered})
	reg := data.snapshot()
	workspace := arc.new(Workspace{id: 12})
	mut host := Host{}
	preview := new(&reg, fixture_dependencies(&workspace), none, none, mut host)!
	assert preview.entries[2].title == 'Editor'
	assert preview.entries[3].component.name == 'Zulu'
	assert preview.entries[4].component.name == 'Alpha'
	assert preview.entries[6].title == 'Uncategorized'
	assert preview.entries[7].component.name == 'Other'
}
