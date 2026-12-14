// vtest vflags: -ownership -gc none
module themeregistrycore

import sync.arc

fn test_shared_registry_globals_and_removal_keep_existing_owners() {
	mut app := App{}
	assert try_global(&app) == none
	registry := default_global(mut app)
	other := global(&app)
	registry.insert_themes([Theme{name: 'Zebra', appearance: .light}, Theme{name: 'Alpha', appearance: .dark}])
	assert other.list_names() == ['Alpha', 'One Dark', 'Zebra']
	name := 'Alpha'
	owner := other.get(&name)!
	second := registry.get(&name)!
	assert arc.ptr_eq(&owner, &second)
	names := ['Alpha']
	registry.remove_user_themes(&names)
	assert owner.get().name == 'Alpha'
	registry.get(&name) or { assert err.msg() == 'theme not found: Alpha' }
	registry.clear()
	assert other.list_names().len == 0
	assert other.default_icon_theme()!.get().name == default_icon_theme_name
}

fn test_icon_merge_resolution_and_pre_extension_cache() {
	defaults := Defaults{icon_theme: IconTheme{
		name: default_icon_theme_name
		file_stems: {'Makefile': 'make', 'README': 'default'}
		file_suffixes: {'rs': 'rust'}
		named_directory_icons: {'vendor': DirectoryIcons{collapsed: 'bundled/vendor.svg'}}
		file_icons: {'not_inherited': IconDefinition{path: 'bundled.svg'}}
	}}
	registry := new_with_defaults(AssetSource{}, defaults)
	path := 'theme.json'
	root := '/icons'
	contents := '{"themes":[{"name":"Custom","appearance":"light","file_stems":{"README":"custom"},"file_suffixes":{"v":"vlang"},"directory_icons":{"collapsed":"folder.svg"},"named_directory_icons":{"src":{"expanded":"/absolute/src.svg"}},"chevron_icons":{"expanded":"down.svg"},"file_icons":{"vlang":{"path":"v.svg"}}}]}'.bytes()
	registry.load_icon_theme(&path, &root, contents.clone())!
	name := 'Custom'
	first := registry.get_icon_theme(&name)!
	assert first.get().appearance == .light
	assert first.get().file_stems['Makefile'] == 'make'
	assert first.get().file_stems['README'] == 'custom'
	assert first.get().file_suffixes['rs'] == 'rust'
	assert first.get().file_suffixes['v'] == 'vlang'
	assert first.get().file_icons['vlang'].path == '/icons/v.svg'
	assert 'not_inherited' !in first.get().file_icons
	assert (first.get().directory_icons.collapsed or { '' }) == '/icons/folder.svg'
	assert (first.get().named_directory_icons['src'].expanded or { '' }) == '/absolute/src.svg'
	registry.load_icon_theme(&path, &root, contents.clone())!
	second := registry.get_icon_theme(&name)!
	assert arc.ptr_eq(&first, &second)
	registry.set_extensions_loaded()
	assert registry.extensions_loaded()
	registry.load_icon_theme(&path, &root, contents.clone())!
	third := registry.get_icon_theme(&name)!
	assert !arc.ptr_eq(&first, &third)
	registry.load_icon_theme(&path, &root, contents)!
	fourth := registry.get_icon_theme(&name)!
	assert !arc.ptr_eq(&third, &fourth)
}

fn test_nonempty_icon_removal_invalidates_cached_family() {
	registry := default_registry()
	path := 'theme.json'
	root := '/icons'
	contents := '{"themes":[{"name":"Custom","appearance":"dark"}]}'.bytes()
	registry.load_icon_theme(&path, &root, contents.clone())!
	names := ['Custom']
	registry.remove_icon_themes(&names)
	registry.load_icon_theme(&path, &root, contents)!
	name := 'Custom'
	assert registry.get_icon_theme(&name)!.get().name == 'Custom'
	registry.load_icon_theme(&path, &root, 'invalid'.bytes()) or { return }
	assert false
}

fn expired_theme() arc.Weak[Theme] {
	registry := default_registry()
	name := 'One Dark'
	owner := registry.get(&name) or { panic(err) }
	return owner.downgrade()
}

fn test_final_registry_owner_releases_themes() {
	weak := expired_theme()
	assert weak.upgrade() == none
}

fn test_rust_path_join_and_component_cache_equality() {
	registry := default_registry()
	path := '/themes/./icons.json'
	root := '/icons//pack'
	contents := '{"themes":[{"name":"Literal","appearance":"dark","file_icons":{"literal":{"path":"a\\\\b.svg"}}}]}'.bytes()
	registry.load_icon_theme(&path, &root, contents.clone())!
	name := 'Literal'
	first := registry.get_icon_theme(&name)!
	$if !windows {
		assert first.get().file_icons['literal'].path == '/icons//pack/a\\b.svg'
	}
	equivalent_path := '/themes/icons.json'
	equivalent_root := '/icons/pack/'
	registry.load_icon_theme(&equivalent_path, &equivalent_root, contents)!
	second := registry.get_icon_theme(&name)!
	assert arc.ptr_eq(&first, &second)
	$if !windows {
		empty := ''
		assert resolve_path(&empty, 'a\\b.svg') == 'a\\b.svg'
		assert resolve_path(&root, '../a.svg') == '/icons//pack/../a.svg'
	}
}
