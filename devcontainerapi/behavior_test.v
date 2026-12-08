module devcontainerapi

fn test_configuration_discovery_primary_order_and_one_level() {
	snapshot := Snapshot{
		entries: [
			Entry{ path: '.devcontainer', is_dir: true },
			Entry{ path: '.devcontainer/devcontainer.json' },
			Entry{ path: '.devcontainer/zeta', is_dir: true },
			Entry{ path: '.devcontainer/zeta/devcontainer.json' },
			Entry{ path: '.devcontainer/alpha', is_dir: true },
			Entry{ path: '.devcontainer/alpha/devcontainer.json' },
			Entry{ path: '.devcontainer/no-config', is_dir: true },
			Entry{ path: '.devcontainer.json' },
		]
	}
	configs := find_configs_in_snapshot(&snapshot)
	assert configs.map(it.name) == ['default', 'root', 'alpha', 'zeta']
	assert configs[2].config_path == '.devcontainer/alpha/devcontainer.json'
}

fn test_first_visible_directory_worktree_and_file_root() {
	workspace := Workspace{
		worktrees: [
			Snapshot{ visible: false, entries: [Entry{ path: '.devcontainer.json' }] },
			Snapshot{ root_is_dir: false, entries: [Entry{ path: '.devcontainer.json' }] },
			Snapshot{ entries: []Entry{} },
			Snapshot{ entries: [Entry{ path: '.devcontainer.json' }] },
		]
	}
	assert find_devcontainer_configs(&workspace).len == 0
	assert find_configs_in_snapshot(&Snapshot{ entries: [Entry{ path: '.devcontainer.json', is_dir: true }] }).len == 0
}

struct MockContainer {
mut:
	program      string
	missing      bool
	duplicate    bool
	read_failure bool
}

fn (mut h MockContainer) command_output(program &string, args &[]string) ! {
	h.program = program.clone()
	assert *args == ['--version']
	if h.missing { return error('absent') }
}

fn (mut h MockContainer) read_configuration(_ &Config, _ &Context, _ &map[string]string) !Configuration {
	if h.read_failure { return error('bad JSON') }
	return Configuration{ name: 'Chosen name' }
}

fn (mut h MockContainer) spawn_container(_ &Context, _ &map[string]string, _ &Config) !Up {
	if h.duplicate { return ContainerError{ kind: .multiple_containers, ids: ['one', 'two'] } }
	return Up{
		container_id:            'container'
		remote_user:             'zed'
		remote_workspace_folder: '/work/project'
		extension_ids:           ['extension']
		remote_env:              {
			'A': 'B'
		}
	}
}

fn test_container_start_environment_name_and_fallback() {
	borrowed_literal_0 := '/'

	borrowed_literal_1 := 'id'

	mut host := MockContainer{}
	started := start_dev_container_with_config(Context{ use_podman: true }, default_config(), {
		'A': 'B'
	}, mut host) or { panic(err) }
	assert host.program == 'podman'
	assert started.connection.name == 'Chosen name'
	assert started.connection.remote_env['A'] == 'B'
	assert started.remote_workspace_folder == '/work/project'
	host.read_failure = true
	fallback := start_dev_container_with_config(Context{}, root_config(), map[string]string{}, mut host) or { panic(err) }
	assert fallback.connection.name == 'project'
	assert get_backup_project_name(&borrowed_literal_0, &borrowed_literal_1) == 'id'
	dotted := '/work/project/.'
	assert get_backup_project_name(&dotted, &borrowed_literal_1) == 'project'
}

fn test_duplicate_container_error_survives_and_docker_precedes_config() {
	mut host := MockContainer{ duplicate: true }
	start_dev_container_with_config(Context{}, default_config(), map[string]string{}, mut host) or {
		assert err.code() == 1012
		assert err.msg().contains('one, two')
	}
	host.missing = true
	start_dev_container_with_config(Context{}, none, map[string]string{}, mut host) or {
		assert err.code() == 1001
	}
	host.missing = false
	start_dev_container_with_config(Context{}, none, map[string]string{}, mut host) or {
		assert err.code() == 1011
	}
}

fn edit_features(content &string, replacement &string) !string {
	assert content.contains('// keep this comment')
	return content.replace('"features": {}', '"features": ' + *replacement)
}

fn test_template_substitution_and_feature_keys() {
	options := {
		'image': 'ubuntu'
	}
	assert expand_template_options('\${templateOption:image} \${templateOption:missing}', &options) == 'ubuntu \${templateOption:missing}'
	content := '// keep this comment\n{"features": {}}'
	features := [Feature{ source_repository: 'ghcr.io/devcontainers/features', id: 'node', major_version: '2' }]
	updated := insert_features_into_devcontainer_json(&content, &features, edit_features) or { panic(err) }
	assert updated.contains('"ghcr.io/devcontainers/features/node:2":{}')
	assert updated.starts_with('// keep this comment')
	assert insert_features_into_devcontainer_json(&content, &[]Feature{}, unavailable_json_edit) or { panic(err) } == content
}

struct MockTemplate {
mut:
	created  []string
	contents []string
}

fn (mut h MockTemplate) oci_token() !string { return 'token' }

fn (mut h MockTemplate) oci_manifest(_ &string, _ &string) !Manifest {
	return Manifest{ layer_digests: ['digest'] }
}

fn (mut h MockTemplate) temp_directory() string { return '/tmp' }

fn (mut h MockTemplate) timestamp_millis() u64 { return 12 }

fn (mut h MockTemplate) create_dir(path &string) ! {
	assert *path == '/tmp/basic/extracted-12'
}

fn (mut h MockTemplate) download_tarball(token &string, digest &string, destination &string, id &string) ! {
	assert *token == 'token' && *digest == 'digest' && *destination == '/tmp/basic/extracted-12' && *id == 'basic'
}

fn (mut h MockTemplate) walk(directory &string) []WalkEntry {
	return [WalkEntry{ path: directory.clone(), is_file: false },
		WalkEntry{ path: directory.clone() + 'devcontainer.json', is_file: true },
		WalkEntry{ path: 'invalid', walk_error: true }]
}

fn (mut h MockTemplate) load(_ &string) !string {
	return '// keep this comment\n{"image":"\${templateOption:image}","features": {}}'
}

fn (mut h MockTemplate) create_entry(path &string, content &[]u8) ! {
	h.created << path.clone()
	h.contents << content.bytestr()
}

fn test_template_apply_retains_shared_paths_and_skips_walk_errors() {
	mut host := MockTemplate{}
	applied := apply_devcontainer_template(&Template{ id: 'basic' }, &{
		'image': 'ubuntu'
	}, &[]Feature{}, unavailable_json_edit, mut host) or { panic(err) }
	assert applied.project_files.len == 1
	assert applied.project_files[0].get().value == '.devcontainer/devcontainer.json'
	assert host.created == ['.devcontainer/devcontainer.json']
	assert host.contents[0].contains('"image":"ubuntu"')
	retained := applied.project_files[0].clone()
	assert retained.strong_count() == 2
}
