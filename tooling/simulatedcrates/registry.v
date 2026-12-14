// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of tooling/crates_io_client/src/simulated_crates_io_client.rs.
module simulatedcrates

import sync
import sync.arc
import modules.text.textcase

pub const max_github_configs_per_crate = 5

pub enum ErrorKind {
	upstream
	permission_denied
	not_found
}

pub struct RegistryError {
pub:
	kind    ErrorKind
	status  int
	message string
}

pub fn (err &RegistryError) msg() string { return err.message.clone() }

pub fn (err &RegistryError) code() int { return err.status }

pub struct SiteMetadata implements IClone {
pub:
	deployed_sha   string
	commit         string
	cdn_base       string
	read_only      bool
	banner_message ?string
}

pub struct Crate implements IClone {
pub mut:
	name             string
	description      ?string
	homepage         ?string
	documentation    ?string
	repository       ?string
	created_at       i64
	updated_at       i64
	downloads        u64
	recent_downloads ?u64
	default_version  ?string
	num_versions     u32
	yanked           bool
	trustpub_only    bool
	keywords         ?[]string
	categories       ?[]string
}

pub struct User implements IClone {
pub:
	id    i32
	login string
	name  ?string
}

pub struct Team implements IClone {
pub:
	id    i32
	login string
	name  ?string
}

pub enum OwnerKind {
	user
	team
}

pub struct Owner implements IClone {
pub:
	kind OwnerKind
	user User
	team Team
}

pub enum LoginKind {
	username
	crates_io_user
	github_user
	github_team
}

pub struct OwnerLogin implements IClone {
pub:
	kind         LoginKind
	username     string
	organization string
	team         string
}

pub fn (login &OwnerLogin) str() string {
	return match login.kind {
		.username { login.username.clone() }
		.crates_io_user { 'crates.io:${login.username}' }
		.github_user { 'github:${login.username}' }
		.github_team { 'github:${login.organization}:${login.team}' }
	}
}

pub enum AdditionKind {
	user_invited
	user_already_invited
	team_added
	other
}

pub struct OwnerAddition implements IClone {
pub:
	kind     AdditionKind
	username string
	login    string
}

pub struct Version implements IClone {
pub:
	id           i32
	crate_name   string
	num          string
	created_at   i64
	updated_at   i64
	downloads    u64
	yanked       bool
	yank_message ?string
	license      ?string
	rust_version ?string
	edition      ?string
	crate_size   u64
	checksum     string
	published_by ?User
}

pub struct CrateDetails implements IClone {
pub:
	krate    Crate
	versions []Version
}

pub struct CrateUpdate {
pub:
	trustpub_only ?bool
}

pub struct CrateListQuery {
pub:
	search         ?string
	category       ?string
	keyword        ?string
	user_id        ?i32
	team_id        ?i32
	exclude_yanked bool
}

pub struct NewGitHubConfig {
pub:
	crate_name        string
	repository_owner  string
	repository_name   string
	workflow_filename string
	environment       ?string
}

pub struct GitHubConfig implements IClone {
pub:
	id                  i32
	crate_name          string
	repository_owner    string
	repository_owner_id i32
	repository_name     string
	workflow_filename   string
	environment         ?string
	created_at          i64
}

pub struct SimulatedCrate {
pub mut:
	krate          Crate
	owners         []i32
	team_owners    []Team
	invited_owners []OwnerLogin
	versions       []Version
}

pub fn (krate &SimulatedCrate) require_owner_rights(user i32) ! {
	if user in krate.owners { return }
	return RegistryError{ kind: .permission_denied, status: 403, message: 'only owners have permission to modify owners'.to_owned() }
}

pub fn matches(login &OwnerLogin, owner &Owner) bool {
	if login.kind != .github_team && owner.kind == .user {
		return ascii_equal(&owner.user.login, &login.username)
	}
	if login.kind == .github_team && owner.kind == .team {
		return matching_team(login, &owner.team)
	}
	return false
}

pub fn (krate &SimulatedCrate) all_owners() []Owner {
	mut owners := []Owner{}
	for id in krate.owners { owners << Owner{ kind: .user, user: simulated_user(id) } }
	for team in krate.team_owners { owners << Owner{ kind: .team, team: team.clone() } }
	return owners
}

pub fn bad_request(message string) RegistryError {
	return RegistryError{ kind: .upstream, status: 400, message: message }
}

struct MutexOwner implements Drop {
mut:
	mutex &sync.Mutex = sync.new_mutex()
}

fn (mut owner MutexOwner) drop() {
	owner.mutex.destroy()
	unsafe { free(owner.mutex) }
}

struct CratesIoState {
mut:
	guard          MutexOwner
	site_metadata  SiteMetadata
	token_user     i32
	crates         map[string]SimulatedCrate
	team_ids       map[string]i32
	github_configs map[i32]GitHubConfig
	latest_id      i32
}

fn (mut state CratesIoState) next_id() i32 {
	state.latest_id++
	return state.latest_id
}

fn (mut state CratesIoState) team_id(login &string) i32 {
	key := login.to_lower_ascii()
	if key in state.team_ids { return state.team_ids[key] }
	id := state.next_id()
	state.team_ids[key] = id
	return id
}

// This private map projection is used only while the client's mutex is held.
// No caller inserts into the crate map while this projection is in use.
fn (mut state CratesIoState) simulated_crate(name &string) !&SimulatedCrate {
	if *name !in state.crates {
		return RegistryError{ kind: .not_found, status: 404, message: 'crate `${*name}` does not exist' }
	}
	return unsafe { &state.crates[*name] }
}

fn (mut state CratesIoState) require_token_user_owns(name &string) ! {
	token := state.token_user
	krate := state.simulated_crate(name)!
	if token in krate.owners { return }
	return bad_request('You are not an owner of this crate'.to_owned())
}

pub fn listed(krate &Crate) Crate {
	mut result := krate.clone()
	result.keywords = none
	result.categories = none
	return result
}

pub fn simulated_user(id i32) User { return User{ id: id, login: 'user-${id}' } }

pub fn test_timestamp() i64 { return i64(1767225600) }

pub struct SimulatedCratesIoClient implements IClone {
	state arc.Arc[CratesIoState]
}

pub fn new_client() SimulatedCratesIoClient {
	return SimulatedCratesIoClient{
		state: arc.new(CratesIoState{
			site_metadata: SiteMetadata{ deployed_sha: 'unknown'.to_owned(), commit: 'unknown'.to_owned(), cdn_base: 'https://static.example.com'.to_owned() }
			token_user:    1
			latest_id:     1
		})
	}
}

pub fn (client &SimulatedCratesIoClient) token_user() i32 {
	mut state := unsafe { client.state.get() }
	state.guard.mutex.lock()
	defer { state.guard.mutex.unlock() }
	return state.token_user
}

pub fn (client &SimulatedCratesIoClient) test_user() i32 {
	mut state := unsafe { client.state.get() }
	state.guard.mutex.lock()
	defer { state.guard.mutex.unlock() }
	return state.next_id()
}

pub fn (client &SimulatedCratesIoClient) test_site_metadata(metadata SiteMetadata) {
	mut state := unsafe { client.state.get() }
	state.guard.mutex.lock()
	defer { state.guard.mutex.unlock() }
	state.site_metadata = metadata
}

pub fn (client &SimulatedCratesIoClient) test_crate(name &string, owner i32) string {
	mut state := unsafe { client.state.get() }
	state.guard.mutex.lock()
	defer { state.guard.mutex.unlock() }
	state.crates[*name] = SimulatedCrate{
		krate:  Crate{ name: name.clone(), created_at: test_timestamp(), updated_at: test_timestamp(), recent_downloads: u64(0), keywords: []string{}, categories: []string{} }
		owners: [owner]
	}
	return name.clone()
}

pub fn (client &SimulatedCratesIoClient) test_owner(name &string, owner i32) ! {
	mut state := unsafe { client.state.get() }
	state.guard.mutex.lock()
	defer { state.guard.mutex.unlock() }
	mut krate := state.simulated_crate(name)!
	krate.owners << owner
}

pub fn (client &SimulatedCratesIoClient) test_team_owner(name &string, login &string) !i32 {
	mut state := unsafe { client.state.get() }
	state.guard.mutex.lock()
	defer { state.guard.mutex.unlock() }
	id := state.team_id(login)
	mut krate := state.simulated_crate(name)!
	krate.team_owners << Team{ id: id, login: login.clone() }
	return id
}

pub fn (client &SimulatedCratesIoClient) invited_owners(name &string) ![]OwnerLogin {
	mut state := unsafe { client.state.get() }
	state.guard.mutex.lock()
	defer { state.guard.mutex.unlock() }
	krate := state.simulated_crate(name)!
	return krate.invited_owners.clone()
}

pub type CrateUpdater = fn (mut Crate)

pub fn (client &SimulatedCratesIoClient) update_test_crate(name &string, update CrateUpdater) ! {
	mut state := unsafe { client.state.get() }
	state.guard.mutex.lock()
	defer { state.guard.mutex.unlock() }
	mut krate := state.simulated_crate(name)!
	update(mut krate.krate)
}

pub fn (client &SimulatedCratesIoClient) test_version(name &string, num string) !i32 {
	mut state := unsafe { client.state.get() }
	state.guard.mutex.lock()
	defer { state.guard.mutex.unlock() }
	id := state.next_id()
	publisher := state.token_user
	mut krate := state.simulated_crate(name)!
	krate.versions.insert(0, Version{ id: id, crate_name: name.clone(), num: num.clone(), created_at: test_timestamp(), updated_at: test_timestamp(), published_by: simulated_user(publisher) })
	krate.krate.default_version = num
	krate.krate.num_versions++
	return id
}

pub fn (client &SimulatedCratesIoClient) get_site_metadata() SiteMetadata {
	mut state := unsafe { client.state.get() }
	state.guard.mutex.lock()
	defer { state.guard.mutex.unlock() }
	return state.site_metadata.clone()
}

fn search_lowercase(value &string) string {
	if value.is_pure_ascii() { return value.to_lower_ascii() }
	return textcase.lowercase(value)
}

pub fn (client &SimulatedCratesIoClient) list_crates(query &CrateListQuery) []Crate {
	mut state := unsafe { client.state.get() }
	state.guard.mutex.lock()
	defer { state.guard.mutex.unlock() }
	mut names := state.crates.keys()
	names.sort()
	keyword := (query.keyword or { '' }).clone()
	search := (query.search or { '' }).clone()
	lower_search := search_lowercase(&search)
	category := (query.category or { '' }).clone()
	mut results := []Crate{}
	for name in names {
		krate := unsafe { &state.crates[name] }
		mut matches_owner := true
		if keyword.len > 0 {
			matches_owner = keyword in (krate.krate.keywords or { []string{} })
		} else if user := query.user_id {
			matches_owner = user in krate.owners
		} else if team_id := query.team_id {
			matches_owner = false
			for team in krate.team_owners {
				if team.id == team_id {
					matches_owner = true
					break
				}
			}
		}
		if !matches_owner { continue }
		if query.search != none && !search_lowercase(&krate.krate.name).contains(lower_search) {
			continue
		}
		if query.category != none && category !in (krate.krate.categories or { []string{} }) {
			continue
		}
		if query.exclude_yanked && krate.krate.yanked { continue }
		if query.search != none && krate.krate.name == search {
			results.insert(0, listed(&krate.krate))
		} else {
			results << listed(&krate.krate)
		}
	}
	return results
}

pub fn (client &SimulatedCratesIoClient) get_crate(name &string) !CrateDetails {
	mut state := unsafe { client.state.get() }
	state.guard.mutex.lock()
	defer { state.guard.mutex.unlock() }
	krate := state.simulated_crate(name)!
	return CrateDetails{ krate: krate.krate.clone(), versions: krate.versions.clone() }
}

pub fn (client &SimulatedCratesIoClient) update_crate(name &string, update &CrateUpdate) !Crate {
	mut state := unsafe { client.state.get() }
	state.guard.mutex.lock()
	defer { state.guard.mutex.unlock() }
	token := state.token_user
	mut krate := state.simulated_crate(name)!
	if token !in krate.owners {
		return RegistryError{ kind: .permission_denied, status: 403, message: 'only owners have permission to modify crate settings'.to_owned() }
	}
	if trustpub_only := update.trustpub_only { krate.krate.trustpub_only = trustpub_only }
	return listed(&krate.krate)
}

pub fn (client &SimulatedCratesIoClient) list_owners(name &string) ![]Owner {
	mut state := unsafe { client.state.get() }
	state.guard.mutex.lock()
	defer { state.guard.mutex.unlock() }
	krate := state.simulated_crate(name)!
	return krate.all_owners()
}

pub fn (client &SimulatedCratesIoClient) add_owners(name &string, owners &[]OwnerLogin) ![]OwnerAddition {
	mut state := unsafe { client.state.get() }
	state.guard.mutex.lock()
	defer { state.guard.mutex.unlock() }
	token := state.token_user
	mut krate := state.simulated_crate(name)!
	krate.require_owner_rights(token)!
	if owners.len > 10 {
		return bad_request('too many invites for this request - maximum 10'.to_owned())
	}
	existing := krate.all_owners()
	for login in *owners {
		for owner in existing {
			if matches(&login, &owner) {
				return bad_request('`${login.str()}` is already an owner')
			}
		}
	}
	mut additions := []OwnerAddition{}
	for login in *owners {
		if login.kind == .github_team {
			text := login.str()
			id := state.team_id(&text)
			krate.team_owners << Team{ id: id, login: text.clone() }
			additions << OwnerAddition{ kind: .team_added, login: text }
		} else if login in krate.invited_owners {
			additions << OwnerAddition{ kind: .user_already_invited, username: login.username.clone() }
		} else {
			krate.invited_owners << login.clone()
			additions << OwnerAddition{ kind: .user_invited, username: login.username.clone() }
		}
	}
	return additions
}

pub fn (client &SimulatedCratesIoClient) remove_owners(name &string, owners &[]OwnerLogin) ! {
	mut state := unsafe { client.state.get() }
	state.guard.mutex.lock()
	defer { state.guard.mutex.unlock() }
	token := state.token_user
	mut krate := state.simulated_crate(name)!
	krate.require_owner_rights(token)!
	mut removed_users := []i32{}
	mut removed_teams := []Team{}
	existing := krate.all_owners()
	for login in *owners {
		mut found := false
		for owner in existing {
			if matches(&login, &owner) {
				found = true
				if owner.kind == .user {
					removed_users << owner.user.id
				} else {
					removed_teams << owner.team.clone()
				}
			}
		}
		if !found { return bad_request('could not find owner with login `${login.str()}`') }
	}
	mut has_remaining_user := false
	for id in krate.owners {
		if id !in removed_users {
			has_remaining_user = true
			break
		}
	}
	if !has_remaining_user {
		return bad_request("cannot remove all individual owners of a crate. Team member don't have permission to modify owners, so at least one individual owner is required.".to_owned())
	}
	for i := krate.owners.len - 1; i >= 0; i-- {
		if krate.owners[i] in removed_users { krate.owners.delete(i) }
	}
	for i := krate.team_owners.len - 1; i >= 0; i-- {
		if krate.team_owners[i] in removed_teams { krate.team_owners.delete(i) }
	}
}

pub fn (client &SimulatedCratesIoClient) list_github_configs(name &string) ![]GitHubConfig {
	mut state := unsafe { client.state.get() }
	state.guard.mutex.lock()
	defer { state.guard.mutex.unlock() }
	state.require_token_user_owns(name)!
	mut ids := state.github_configs.keys()
	ids.sort()
	mut configs := []GitHubConfig{}
	for id in ids {
		if state.github_configs[id].crate_name == *name {
			configs << state.github_configs[id].clone()
		}
	}
	return configs
}

pub fn (client &SimulatedCratesIoClient) create_github_config(config &NewGitHubConfig) !GitHubConfig {
	mut state := unsafe { client.state.get() }
	state.guard.mutex.lock()
	defer { state.guard.mutex.unlock() }
	state.require_token_user_owns(&config.crate_name)!
	mut count := 0
	for _, existing in state.github_configs {
		if existing.crate_name == config.crate_name { count++ }
	}
	if count >= max_github_configs_per_crate {
		return RegistryError{ kind: .upstream, status: 409, message: 'This crate already has the maximum number of GitHub Trusted Publishing configurations (${max_github_configs_per_crate})' }
	}
	id := state.next_id()
	owner_id := state.next_id()
	value := GitHubConfig{ id: id, crate_name: config.crate_name.clone(), repository_owner: config.repository_owner.clone(), repository_owner_id: owner_id, repository_name: config.repository_name.clone(), workflow_filename: config.workflow_filename.clone(), environment: if config.environment != none {
		?string((config.environment or { '' }).clone())
	} else {
		none
	}, created_at: test_timestamp() }
	state.github_configs[id] = value.clone()
	return value
}

pub fn (client &SimulatedCratesIoClient) delete_github_config(id i32) ! {
	mut state := unsafe { client.state.get() }
	state.guard.mutex.lock()
	defer { state.guard.mutex.unlock() }
	if id !in state.github_configs {
		return RegistryError{ kind: .not_found, status: 404, message: 'Not Found'.to_owned() }
	}
	name := state.github_configs[id].crate_name.clone()
	state.require_token_user_owns(&name)!
	state.github_configs.delete(id)
}

fn ascii_equal(left &string, right &string) bool {
	return left.to_lower_ascii() == right.to_lower_ascii()
}

fn matching_team(login &OwnerLogin, team &Team) bool {
	text := login.str()
	return ascii_equal(&team.login, &text)
}
