// vtest vflags: -ownership
module simulatedcrates

fn annotate(mut krate Crate) {
	krate.keywords = ['editor']
	krate.categories = ['development-tools']
	krate.downloads = 42
}

fn yank(mut krate Crate) { krate.yanked = true }

fn test_shared_registry_metadata_and_independent_response_snapshots() {
	client := new_client()
	other := client.clone()
	assert client.token_user() == 1
	assert client.test_user() == 2 && other.test_user() == 3
	other.test_site_metadata(SiteMetadata{ deployed_sha: 'sha'.to_owned(), commit: 'commit'.to_owned(), cdn_base: 'https://cdn.example', read_only: true })
	metadata := client.get_site_metadata()
	assert metadata.deployed_sha == 'sha' && metadata.read_only
	name := 'demo'
	_ = client.test_crate(&name, 1)
	client.update_test_crate(&name, annotate)!
	details := client.get_crate(&name)!
	assert details.krate.downloads == 42 && details.krate.keywords? == ['editor']
	listing := client.list_crates(&CrateListQuery{})
	assert listing.len == 1 && listing[0].keywords == none && listing[0].categories == none
}

fn test_versions_prepend_and_id_sequence_is_shared() {
	client := new_client()
	name := 'versions'
	_ = client.test_crate(&name, 1)
	assert client.test_version(&name, '1.0.0'.to_owned())! == 2
	assert client.test_version(&name, '1.1.0'.to_owned())! == 3
	details := client.get_crate(&name)!
	assert details.versions[0].num == '1.1.0' && details.versions[1].num == '1.0.0'
	assert details.krate.default_version? == '1.1.0' && details.krate.num_versions == 2
	assert details.versions[0].published_by?.login == 'user-1'
	assert details.versions[0].created_at == 1767225600
}

fn test_filter_priority_relevance_and_yanked_exclusion() {
	client := new_client()
	for name in ['alpha', 'Beta', 'beta-extra'] { _ = client.test_crate(&name, 1) }
	alpha := 'alpha'
	beta := 'Beta'
	extra := 'beta-extra'
	client.update_test_crate(&alpha, annotate)!
	client.update_test_crate(&extra, yank)!
	priority := client.list_crates(&CrateListQuery{ keyword: 'editor', user_id: 999 })
	assert priority.len == 1 && priority[0].name == 'alpha'
	case_insensitive := client.list_crates(&CrateListQuery{ search: 'bEtA' })
	assert case_insensitive.len == 2 && case_insensitive[0].name == 'Beta'
	exact := client.list_crates(&CrateListQuery{ search: 'beta-extra' })
	assert exact.len == 1 && exact[0].name == 'beta-extra'
	assert client.list_crates(&CrateListQuery{ exclude_yanked: true }).len == 2
	team_login := 'github:org:team'
	team_id := client.test_team_owner(&beta, &team_login)!
	assert client.list_crates(&CrateListQuery{ team_id: team_id }).len == 1
	assert client.list_crates(&CrateListQuery{ keyword: '', user_id: 999, team_id: team_id }).len == 0
}

fn test_owner_invitation_variants_and_team_case_identity() {
	client := new_client()
	name := 'owners'
	_ = client.test_crate(&name, 1)
	logins := [OwnerLogin{ kind: .username, username: 'friend' },
		OwnerLogin{ kind: .github_team, organization: 'Org', team: 'Team' }]
	added := client.add_owners(&name, &logins)!
	assert added[0].kind == .user_invited && added[1].kind == .team_added
	assert added[1].login == 'github:Org:Team'
	assert client.invited_owners(&name)!.len == 1
	only_user := [OwnerLogin{ kind: .username, username: 'friend' }]
	assert client.add_owners(&name, &only_user)![0].kind == .user_already_invited
	team_lower := 'github:org:team'
	assert client.test_team_owner(&name, &team_lower)! == 2
	duplicates := [OwnerLogin{ kind: .github_user, username: 'USER-1' }]
	if _ := client.add_owners(&name, &duplicates) {
		assert false
	} else {
		assert err.code() == 400 && err.msg().contains('already an owner')
	}
}

fn test_owner_removal_is_atomic_and_never_removes_last_individual() {
	client := new_client()
	name := 'owners'
	_ = client.test_crate(&name, 1)
	last := [OwnerLogin{ username: 'user-1' }]
	if _ := client.remove_owners(&name, &last) {
		assert false
	} else {
		assert err.code() == 400 && err.msg().contains('cannot remove all')
	}
	client.test_owner(&name, 2)!
	invalid := [OwnerLogin{ username: 'user-2' }, OwnerLogin{ username: 'missing' }]
	if _ := client.remove_owners(&name, &invalid) {
		assert false
	} else {
		assert err.msg().contains('could not find owner')
	}
	assert client.list_owners(&name)!.len == 2
	client.remove_owners(&name, &last)!
	assert client.list_owners(&name)![0].user.id == 2
	if _ := client.remove_owners(&name, &last) {
		assert false
	} else {
		assert err.code() == 403
	}
}

fn test_owner_limits_and_distinct_permission_error_classes() {
	client := new_client()
	name := 'foreign'
	_ = client.test_crate(&name, 99)
	if _ := client.update_crate(&name, &CrateUpdate{ trustpub_only: true }) {
		assert false
	} else {
		assert err.code() == 403
	}
	if _ := client.list_github_configs(&name) {
		assert false
	} else {
		assert err.code() == 400
	}
	own := 'owned'
	_ = client.test_crate(&own, 1)
	logins := []OwnerLogin{len: 11, init: OwnerLogin{ username: 'invite' }}
	if _ := client.add_owners(&own, &logins) {
		assert false
	} else {
		assert err.code() == 400 && err.msg().contains('maximum 10')
	}
	assert client.invited_owners(&own)!.len == 0
	updated := client.update_crate(&own, &CrateUpdate{ trustpub_only: true })!
	assert updated.trustpub_only && updated.keywords == none
}

fn test_trusted_publishing_limit_order_and_delete_permissions() {
	client := new_client()
	name := 'published'
	_ = client.test_crate(&name, 1)
	input := NewGitHubConfig{ crate_name: name.clone(), repository_owner: 'owner', repository_name: 'repo', workflow_filename: 'release.yml', environment: 'release' }
	for i in 0 .. 5 {
		config := client.create_github_config(&input)!
		assert config.id == i32(2 + i * 2)
		assert config.repository_owner_id == config.id + 1
		assert config.environment? == 'release'
	}
	if _ := client.create_github_config(&input) {
		assert false
	} else {
		assert err.code() == 409
	}
	configs := client.list_github_configs(&name)!
	assert configs.len == 5 && configs[0].id == 2 && configs[4].id == 10
	client.delete_github_config(6)!
	assert client.list_github_configs(&name)!.len == 4
	if _ := client.delete_github_config(6) {
		assert false
	} else {
		assert err.code() == 404
	}
	assert client.create_github_config(&input)!.id == 12
}

fn test_registry_owner_releases_payload_after_last_clone() {
	client := new_client()
	{
		retained := client.clone()
		assert retained.token_user() == 1
		assert retained.state.strong_count() == 2
	}
	assert client.state.strong_count() == 1
}

fn test_search_expands_dotted_i_and_preserves_exact_match_priority() {
	client := new_client()
	for name in ['z-İ', 'a-i\u0307', 'İ', 'plain-i'] {
		_ = client.test_crate(&name, 1)
	}
	results := client.list_crates(&CrateListQuery{ search: 'İ' })
	assert results.len == 3
	assert results[0].name == 'İ'
	assert results[1].name == 'a-i\u0307'
	assert results[2].name == 'z-İ'
}

fn test_search_lowercases_sigma_in_context() {
	client := new_client()
	for name in ['ΟΣ', 'ΟΣΑ'] {
		_ = client.test_crate(&name, 1)
	}
	final_matches := client.list_crates(&CrateListQuery{ search: 'ος' })
	assert final_matches.len == 1 && final_matches[0].name == 'ΟΣ'
	medial_matches := client.list_crates(&CrateListQuery{ search: 'οσ' })
	assert medial_matches.len == 1 && medial_matches[0].name == 'ΟΣΑ'
}

fn test_missing_crate_error_includes_requested_name() {
	client := new_client()
	name := 'missing-crate'.to_owned()
	if _ := client.get_crate(&name) {
		assert false
	} else {
		assert err.code() == 404
		assert err.msg() == 'crate `missing-crate` does not exist'
	}
}
