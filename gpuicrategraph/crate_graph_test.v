// vtest vflags: -ownership
module gpuicrategraph

fn fixture() PackageGraph {
	return PackageGraph{
		packages: [
			Package{ name: 'gpui', workspace: true },
			Package{ name: 'gpui_platform', workspace: true },
			Package{ name: 'gpui_macros', workspace: true },
			Package{ name: 'collections', workspace: true },
			Package{ name: 'build_helper', workspace: true },
			Package{ name: 'optional_helper', workspace: true },
			Package{ name: 'test_helper', workspace: true },
			Package{ name: 'zed', workspace: true },
			Package{ name: 'local_dependency', source: PackageSource{ kind: .path } },
			Package{ name: 'registry', source: PackageSource{ kind: .registry } },
			Package{ name: 'fork', source: PackageSource{ kind: .git, repository: 'https://github.com/zed-industries/fork?rev=abc#abc' } },
			Package{ name: 'upstream', source: PackageSource{ kind: .git, repository: 'https://github.com/other/upstream' } },
			Package{ name: 'gpui_unrelated', source: PackageSource{ kind: .git, repository: 'https://github.com/zed-industries/unrelated' } },
		]
		links:    [
			Dependency{ from: 0, to: 1, dev_only: true },
			Dependency{ from: 0, to: 2 },
			Dependency{ from: 0, to: 3 },
			Dependency{ from: 0, to: 4 },
			Dependency{ from: 0, to: 5 },
			Dependency{ from: 0, to: 6, dev_only: true },
			Dependency{ from: 0, to: 8 },
			Dependency{ from: 0, to: 9 },
			Dependency{ from: 0, to: 11 },
			Dependency{ from: 1, to: 0 },
			Dependency{ from: 2, to: 0, dev_only: true },
			Dependency{ from: 7, to: 0 },
			Dependency{ from: 9, to: 10 },
			Dependency{ from: 10, to: 3 },
		]
	}
}

fn test_release_dependencies_and_transitive_order() {
	graph := fixture()
	crates := gpui_crates(&graph) or { panic(err) }
	names := crates.names(.reverse)
	assert names.len == 7
	for name in ['gpui', 'gpui_platform', 'gpui_macros', 'collections', 'build_helper',
		'optional_helper', 'fork'] {
		assert name in names
	}
	for pair in [['gpui', 'gpui_platform'], ['gpui_macros', 'gpui'], ['collections', 'fork'],
		['fork', 'gpui'], ['build_helper', 'gpui'], ['optional_helper', 'gpui']] {
		assert names.index(pair[0]) < names.index(pair[1])
	}
	assert crates.package(0).name.len > 0
}

fn test_explain_keeps_intermediate_registry_and_excludes_unrelated_dependents() {
	graph := fixture()
	name := 'fork'
	explanation := explain_crate(&graph, &name) or { panic(err) }
	assert explanation.names(.forward) == ['gpui_platform', 'gpui', 'registry', 'fork']
	root_name := 'gpui_platform'
	root := explain_crate(&graph, &root_name) or { panic(err) }
	assert root.len() == 1
	for excluded in ['zed', 'test_helper', 'registry', 'missing'] {
		if _ := explain_crate(&graph, &excluded) {
			assert false
		}
	}
}

fn test_requires_workspace_gpui_roots() {
	graph := PackageGraph{ packages: [Package{ name: 'zed', workspace: true }] }
	gpui_crates(&graph) or {
		assert err.msg() == 'no GPUI crates found in the workspace'
		return
	}
	assert false
}

fn test_git_source_url_checks() {
	for repository in ['https://github.com/zed-industries/fork?rev=abc#abc',
		'https://github.com/zed-industries/fork.git?branch=main#abc',
		'ssh://git@github.com/zed-industries/fork?tag=v1#abc',
		'https://GITHUB.COM/Zed-Industries/fork#abc'] {
		assert is_zed_fork(&PackageSource{ kind: .git, repository: repository.clone() })
	}
	for repository in ['https://github.com/other/fork', 'https://github.com/zed-industries-other/fork',
		'https://github.com.example.org/zed-industries/fork',
		'https://example.org/github.com/zed-industries/fork', 'https://github.com/zed-industries/',
		'not a url'] {
		assert !is_zed_fork(&PackageSource{ kind: .git, repository: repository.clone() })
	}
	assert !is_zed_fork(&PackageSource{ kind: .registry, repository: 'https://github.com/zed-industries/fork' })
}

fn test_missing_metadata_adapter_propagates_context() {
	adapter := MetadataCommand(MissingMetadataCommand{})
	load_workspace_graph(&adapter) or {
		assert err.msg().starts_with('failed to load the workspace crate graph: ')
		return
	}
	assert false
}

fn test_query_rejects_invalid_ids() {
	graph := PackageGraph{ packages: [Package{ name: 'gpui', workspace: true }], links: [Dependency{ from: 0, to: 9 }] }
	gpui_crates(&graph) or {
		assert err.msg() == 'unknown package ID 9'
		return
	}
	assert false
}

fn test_rust_url_dot_segments_escapes_and_special_scheme_backslashes() {
	for repository in ['https://github.com/zed-industries/../other/repo',
		'https://github.com/zed-industries/%2e%2e/other/repo',
		'https://github.com/zed-industries/.%2E/other/repo', 'https://github.com/zed%2dindustries/repo',
		'https://github.com/zed-industries%2frepo', 'https://github.com:65536/zed-industries/repo'] {
		assert !is_zed_fork(&PackageSource{ kind: .git, repository: repository.clone() })
	}
	for repository in ['https://github.com/other/../zed-industries/repo',
		'https://github.com/other/%2e%2E/zed-industries/repo',
		'https://github.com/zed-industries/./repo', 'https://github.com/zed-industries/%2e/repo',
		'https:\\github.com\\zed-industries\\repo', 'https:/github.com/zed-industries/repo'] {
		assert is_zed_fork(&PackageSource{ kind: .git, repository: repository.clone() })
	}
}
