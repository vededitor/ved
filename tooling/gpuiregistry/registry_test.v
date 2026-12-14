module gpuiregistry

struct Record {
mut:
	krate RegistryCrate
	team bool
	owners []Owner
	configs []GitHubConfig
}
struct FakeRegistry {
mut:
	records []Record
	invited []string
	writes []string
	fail bool
}
fn (mut fake FakeRegistry) list_crates(_ u64) ![]RegistryCrate {
	if fake.fail { return error('permission denied') }
	mut result := []RegistryCrate{}
	for record in fake.records { if record.team { result << record.krate.clone() } }
	return result
}
fn (mut fake FakeRegistry) get_crate(name &string) !CrateLookup {
	if fake.fail { return error('permission denied') }
	for record in fake.records { if record.krate.name == *name { return CrateLookup{found: true, krate: record.krate.clone()} } }
	return CrateLookup{}
}
fn (mut fake FakeRegistry) list_owners(name &string) ![]Owner {
	for record in fake.records {
		if record.krate.name == *name {
			mut owners := []Owner{}
			for owner in record.owners { owners << owner.clone() }
			return owners
		}
	}
	return error('not found')
}
fn (mut fake FakeRegistry) list_github_configs(name &string) ![]GitHubConfig {
	for record in fake.records {
		if record.krate.name == *name {
			mut configs := []GitHubConfig{}
			for config in record.configs { configs << config.clone() }
			return configs
		}
	}
	return error('not found')
}
fn (mut fake FakeRegistry) add_owners(name &string, owners &[]OwnerLogin) ![]string {
	for owner in *owners { fake.invited << owner.login.clone() }
	fake.writes << 'owners:${*name}'
	return ['invited']
}
fn (mut fake FakeRegistry) create_github_config(config &GitHubConfig) ! {
	for index, record in fake.records {
		if record.krate.name == config.crate_name { fake.records[index].configs << config.clone() }
	}
	fake.writes << 'workflow:${config.crate_name}'
}
fn (mut fake FakeRegistry) update_crate(name &string, trusted bool) ! {
	for index, record in fake.records {
		if record.krate.name == *name { fake.records[index].krate = RegistryCrate{name: name.clone(), trustpub_only: trusted} }
	}
	fake.writes << 'trusted:${*name}'
}

fn test_fallback_updates_and_invitations_remain_missing() {
	mut client := FakeRegistry{records: [
		Record{krate: RegistryCrate{name: 'taken'}, owners: [Owner{login: 'unrelated'}]},
		Record{krate: RegistryCrate{name: 'zed-taken'}, owners: [Owner{is_team: true, login: 'github:zed-industries:crates-io'}]},
	]}
	checked := check_crates(mut client, ['taken', 'new'], team_id) or { panic(err) }
	assert checked[0].name == 'zed-taken'
	assert checked[0].state.missing_owners.len == 3
	assert checked[1].state.kind == .not_published
	assert checked[1].state.target_crate_name == 'new'
	update_crates(mut client, &checked) or { panic(err) }
	assert client.writes == ['owners:zed-taken', 'workflow:zed-taken', 'trusted:zed-taken']
	assert client.invited.len == 3
	again := check_crates(mut client, ['taken'], team_id) or { panic(err) }
	assert again[0].state.missing_owners.len == 3
	assert !again[0].state.missing_workflow
	assert !again[0].state.enable_trusted_only
}

fn test_individual_owner_resolution_and_ready_state() {
	name := 'gpui'
	mut client := FakeRegistry{records: [Record{krate: RegistryCrate{name: name.clone(), trustpub_only: true},
		owners: [Owner{login: 'maxbrunsfeld'}, Owner{login: 'mikayla-maki'}, Owner{login: 'MrSubidubi'},
		Owner{is_team: true, login: 'github:zed-industries:crates-io'}], configs: [expected_workflow(&name)]}]}
	checked := check_crates(mut client, [name.clone()], team_id) or { panic(err) }
	assert checked[0].state.kind == .ready_for_update
	update_crates(mut client, &checked) or { panic(err) }
	assert client.writes.len == 0
	assert owner_matches(&OwnerLogin{kind: .github_user, login: 'name'}, &Owner{login: 'name'})
	assert !owner_matches(&OwnerLogin{kind: .github_team, organization: 'a', team: 'b'}, &Owner{login: 'github:a:b'})
}

fn test_normalized_duplicates_taken_prefixes_and_errors() {
	mut client := FakeRegistry{}
	if _ := check_crates(mut client, ['A_B', 'a-b'], team_id) { assert false } else { assert err.msg().contains('multiple planned crates') }
	client.records << Record{krate: RegistryCrate{name: 'Zed_taken'}, owners: [Owner{login: 'someone'}]}
	name := 'Zed_taken'
	if _ := resolve_target_crate_name(mut client, &name) { assert false } else { assert err.msg().contains('already has a zed prefix') }
	client.fail = true
	if _ := check_crates(mut client, ['new'], team_id) { assert false } else { assert err.msg().contains('failed to list crates') }
}
