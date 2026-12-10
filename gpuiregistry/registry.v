// SPDX-License-Identifier: GPL-3.0-or-later
// Source: tooling/xtask/src/tasks/gpui/registry.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module gpuiregistry

$if !ownership ? { $compile_error('gpuiregistry requires V -ownership') }

pub const team_id = u64(12586)
pub const workflow = 'publish_gpui.yml'

pub enum OwnerKind { username crates_io_user github_user github_team }
pub struct OwnerLogin implements IClone {
pub:
	kind OwnerKind
	login string
	organization string
	team string
}
pub struct Owner implements IClone { pub: is_team bool login string }
pub struct RegistryCrate implements IClone { pub: name string trustpub_only bool }
pub struct CrateLookup { pub: found bool krate RegistryCrate }
pub struct GitHubConfig implements IClone {
pub:
	crate_name string
	repository_owner string
	repository_name string
	workflow_filename string
	environment ?string
}
pub struct PublishPlanEntry { pub: target_name string }
pub enum PublishStateKind { not_published requires_crates_io_updates ready_for_update }
pub struct PublishState {
pub:
	kind PublishStateKind
	target_crate_name string
	missing_owners []OwnerLogin
	missing_workflow bool
	enable_trusted_only bool
}
pub struct CheckedCrate { pub: name string state PublishState }
pub struct CheckedTarget { pub: value ?PublishTarget }
pub struct PublishTarget { pub: is_new bool target_crate_name string krate RegistryCrate owners []Owner }

// Missing crates.io sibling operations are an explicit fallible service boundary.
// get_crate reports only HTTP 404 as found=false; all other errors propagate.
pub interface RegistryClient {
mut:
	list_crates(team u64) ![]RegistryCrate
	get_crate(name &string) !CrateLookup
	list_owners(name &string) ![]Owner
	list_github_configs(name &string) ![]GitHubConfig
	add_owners(name &string, owners &[]OwnerLogin) ![]string
	create_github_config(config &GitHubConfig) !
	update_crate(name &string, trustpub_only bool) !
}

pub fn required_owners() []OwnerLogin {
	return [OwnerLogin{kind: .crates_io_user, login: 'maxbrunsfeld'},
		OwnerLogin{kind: .crates_io_user, login: 'mikayla-maki'},
		OwnerLogin{kind: .crates_io_user, login: 'MrSubidubi'},
		OwnerLogin{kind: .github_team, organization: 'zed-industries', team: 'crates-io'}]
}

pub fn owner_matches(required &OwnerLogin, owner &Owner) bool {
	if required.kind == .github_team {
		return owner.is_team && owner.login == 'github:${required.organization}:${required.team}'
	}
	return !owner.is_team && owner.login == required.login
}

pub fn expected_workflow(name &string) GitHubConfig {
	return GitHubConfig{crate_name: name.clone(), repository_owner: 'zed-industries',
		repository_name: 'zed', workflow_filename: workflow}
}

pub fn check_plan(mut client RegistryClient, plan &[]PublishPlanEntry) ![]CheckedCrate {
	mut names := []string{cap: plan.len}
	for entry in *plan { names << entry.target_name.clone() }
	return check_crates(mut client, names, team_id)
}

pub fn check_crates(mut client RegistryClient, names []string, team u64) ![]CheckedCrate {
	team_crates := client.list_crates(team) or {
		return error('failed to list crates owned by the Zed crates.io team: ${err}')
	}
	required := required_owners()
	mut checked := []CheckedCrate{}
	for name in names {
		mut resolved := PublishTarget{}
		mut has_resolved := false
		for krate in team_crates {
			if krate.name == name {
				owners := client.list_owners(&name) or { return error('failed to list owners of ${name}: ${err}') }
				resolved = PublishTarget{krate: krate.clone(), owners: owners}
				has_resolved = true
				break
			}
		}
		if !has_resolved { resolved = resolve_target_crate_name(mut client, &name)! }
		target := resolved
		if target.is_new {
			checked << CheckedCrate{name: name.clone(), state: PublishState{kind: .not_published,
				target_crate_name: target.target_crate_name}}
			continue
		}
		mut missing := []OwnerLogin{}
		for need in required {
			mut present := false
			for owner in target.owners { if owner_matches(&need, &owner) { present = true; break } }
			if !present { missing << need.clone() }
		}
		expected := expected_workflow(&target.krate.name)
		configs := client.list_github_configs(&target.krate.name) or {
			return error('failed to list trusted publishers for ${target.krate.name}: ${err}')
		}
		mut missing_workflow := true
		for config in configs {
			if config.repository_owner == expected.repository_owner && config.repository_name == expected.repository_name
				&& config.workflow_filename == expected.workflow_filename && config.environment == expected.environment {
				missing_workflow = false
				break
			}
		}
		state := if missing.len == 0 && !missing_workflow && target.krate.trustpub_only {
			PublishState{kind: .ready_for_update}
		} else {
			PublishState{kind: .requires_crates_io_updates, missing_owners: missing,
				missing_workflow: missing_workflow, enable_trusted_only: !target.krate.trustpub_only}
		}
		checked << CheckedCrate{name: target.krate.name, state: state}
	}
	mut targets := map[string]bool{}
	for krate in checked {
		target := if krate.state.kind == .not_published { krate.state.target_crate_name.clone() } else { krate.name.clone() }
		normalized := target.to_lower().replace('_', '-')
		if normalized in targets { return error('multiple planned crates resolve to crates.io name ${target}') }
		targets[normalized] = true
	}
	return checked
}

pub fn resolve_target_crate_name(mut client RegistryClient, planned_name &string) !PublishTarget {
	checked := check_crate_name(mut client, planned_name)!
	if resolved := checked.value { return resolved }
	normalized := planned_name.to_lower().replace('_', '-')
	if normalized.starts_with('zed-') {
		return error('planned crates.io name ${*planned_name} is already taken and already has a zed prefix')
	}
	prefixed := 'zed-${*planned_name}'
	fallback := check_crate_name(mut client, &prefixed)!
	if resolved := fallback.value { return resolved }
	return error('neither planned crates.io name ${*planned_name} nor fallback ${prefixed} is available')
}

pub fn check_crate_name(mut client RegistryClient, name &string) !CheckedTarget {
	details := client.get_crate(name) or { return error('failed to check crates.io name availability for ${*name}: ${err}') }
	if !details.found { return CheckedTarget{value: PublishTarget{is_new: true, target_crate_name: name.clone()}} }
	owners := client.list_owners(&details.krate.name) or { return error('failed to list owners of ${*name}: ${err}') }
	required := required_owners()
	for owner in owners {
		for need in required {
			if owner_matches(&need, &owner) { return CheckedTarget{value: PublishTarget{krate: details.krate, owners: owners}} }
		}
	}
	return CheckedTarget{}
}

pub fn update_crates(mut client RegistryClient, checked &[]CheckedCrate) ! {
	for krate in *checked {
		if krate.state.kind != .requires_crates_io_updates { continue }
		if krate.state.missing_owners.len > 0 {
			outcomes := client.add_owners(&krate.name, &krate.state.missing_owners) or {
				return error('failed to add owners to ${krate.name}: ${err}')
			}
			println('${krate.name}: ${outcomes}')
		}
		if krate.state.missing_workflow {
			config := expected_workflow(&krate.name)
			client.create_github_config(&config) or { return error('failed to configure trusted publishing for ${krate.name}: ${err}') }
		}
		if krate.state.enable_trusted_only {
			client.update_crate(&krate.name, true) or { return error('failed to enable trusted-only publishing for ${krate.name}: ${err}') }
		}
	}
}
