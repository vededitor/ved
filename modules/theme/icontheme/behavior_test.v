module icontheme

import sync.arc

fn test_default_shared_identity_and_content() {
	first := default_icon_theme()
	second := default_icon_theme()
	assert arc.ptr_eq(&first, &second)
	assert first.get().id == 'zed'
	assert *first.get().name.get() == default_icon_theme_name
	assert first.get().appearance == .dark
	assert first.get().named_directory_icons.len == 0
	assert first.get().file_stems['Dockerfile'] == 'docker'
	assert first.get().file_suffixes['cppm'] == 'cpp'
	assert first.get().file_suffixes['docker-compose.yml'] == 'docker'
	assert first.get().file_suffixes['RData'] == 'storage'
	assert first.get().file_suffixes['rdata'] == 'storage'
	assert first.get().file_suffixes['vsh'] == 'v'
	assert first.get().file_suffixes['yaml'] == 'yaml'
	assert 'DockerFile' !in first.get().file_stems
}

fn test_all_static_tables_expand_without_data_loss() {
	associations := file_suffix_associations()
	actual := icon_keys_by_association(&associations)
	mut total := 0
	for association in associations {
		for value in association.values {
			assert actual[value] == association.key
			total++
		}
	}
	assert actual.len == total
	assert associations.len == 90
	paths := file_icon_paths()
	theme := default_icon_theme()
	assert paths.len == theme.get().file_icons.len
	for key, path in paths {
		definition := theme.get().file_icons[key] or { panic(key) }
		assert *definition.path.get() == path
	}
}

fn test_association_last_write_wins() {
	rows := [Association{key:'first', values:['ext']}, Association{key:'last', values:['ext']}]
	result := icon_keys_by_association(&rows)
	assert result['ext'] == 'last'
	assert rows[0].key == 'first'
}

fn test_default_icon_path_uses_the_most_specific_name() {
	fixtures := {
		'main.v': 'v.svg'
		'notes.txt': 'book.svg'
		'.gitignore': 'git.svg'
		'.prettier.config.js': 'prettier.svg'
		'project.docker-compose.yml': 'docker.svg'
		'Dockerfile.prod': 'docker.svg'
		'résumé.unknown': 'file.svg'
	}
	for name, icon in fixtures {
		assert default_file_icon_path(&name) == 'icons/file_icons/${icon}'
	}
}
