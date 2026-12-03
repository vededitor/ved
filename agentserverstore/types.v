// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc.
module agentserverstore

import sync.arc

pub const source_commit = '1ee5d079e0c70319134f3579db345be210b808bb'
pub const versioned_archive_cache_dir_prefix = 'v_'
pub const retired_archive_cache_dir_prefix = 'retired_'
pub const installation_leases_lock_file_name = 'leases.lock'
pub const installation_lease_file_suffix = '.lease'
pub const installation_lock_file_name = 'install.lock'

pub struct OptionalString implements IClone {
pub:
	present bool
	value   string
}

pub fn some_string(value string) OptionalString {
	return OptionalString{ present: true, value: value }
}

pub struct AgentId implements IClone {
	value string
}

pub fn new_agent_id(value string) AgentId { return AgentId{ value: value } }

pub fn agent_id_from_static(value &string) AgentId { return new_agent_id(value.clone()) }

pub fn (id &AgentId) str() string { return id.value.clone() }

pub fn agent_id_into_string(id AgentId) string { return id.value }

// The pinned compiler accepts a raw reference escaping this local string field.
// Keep the field private and return independent projection snapshots. &AgentId
// remains the nonescaping borrowed argument used throughout this module.
pub fn (id &AgentId) as_ref() string { return id.value.clone() }

pub fn (id &AgentId) borrow() string { return id.value.clone() }

pub struct AgentServerCommand implements IClone {
pub mut:
	path    string
	args    []string
	has_env bool
	env     map[string]string
}

pub enum ExternalAgentSource {
	custom
	registry
}

pub enum AgentKind {
	custom
	archive
	npx
	remote
}

pub enum StoreKind {
	local
	remote
	collab
}

pub enum ResourceKind {
	async_mutex
	directory_stream
	environment_task
	remote_request_task
	filesystem
	http
	node_runtime
	environment
	remote_client
	worktree_store
	subscription
	watch_sender
	watch_receiver
	file_lock
	npx_install_mutex
	command_task
	store
}

// These leases are Arc owners of one native allocation, not copied numeric IDs.
// A weak entity does not keep the underlying service alive across an await.
pub struct Native implements Owned, IClone, Drop {
	core arc.Arc[NativeCore]
}

struct NativeCore implements Drop {
	host Host
	id   u64
	kind ResourceKind
}

pub struct WeakNative implements Owned, IClone, Drop {
	core arc.Arc[WeakNativeCore]
}

struct WeakNativeCore implements Drop {
	host  Host
	token u64
	kind  ResourceKind
}

pub struct Host implements Owned, IClone, Drop {
	core arc.Arc[HostCore]
}

struct HostCore implements Drop {
	id  u64
	api NativeApi
}

// Keep the shared file lock alive while the resolved agent process is running.
// The native lock is shared across processes and the OS releases it on a crash.
pub struct AgentInstallationLease implements Owned, IClone {
pub:
	path string
pub mut:
	locks []Native
}

// A zero-or-one array owns the optional lease without an escaping borrowed value.
pub struct ResolvedAgentServerCommand implements Owned, IClone {
pub mut:
	command             AgentServerCommand
	installation_leases []AgentInstallationLease
}

// BEGIN agent_server_store comment L119
// An AgentServerCommand together with the lease on the installation it runs from.
// END agent_server_store comment
// BEGIN agent_server_store comment L123
// Must be held for as long as the agent launched with `command` is running.
// END agent_server_store comment
// BEGIN agent_server_store comment L128
// For a command that doesn't run from an installation that Zed removes.
// END agent_server_store comment
pub fn without_installation_lease(command AgentServerCommand) ResolvedAgentServerCommand {
	return ResolvedAgentServerCommand{ command: command }
}

pub struct RegistryTargetConfig implements IClone {
pub:
	archive string
	sha256  OptionalString
	cmd     string
	args    []string
	env     map[string]string
}

pub struct RegistryAgent implements IClone {
pub:
	id                        string
	kind                      AgentKind
	version                   string
	name                      string
	icon                      OptionalString
	supports_current_platform bool
	targets                   map[string]RegistryTargetConfig
	package                   string
	args                      []string
	env                       map[string]string
}

pub struct ConfigOptionValue implements IClone {
pub:
	is_boolean bool
	boolean    bool
	value_id   string
}

pub struct CustomAgentServerSettings implements IClone {
pub:
	source         ExternalAgentSource
	custom_command AgentServerCommand
	env            map[string]string
	// Not every agent supports modes; absence leaves selection to that agent.
	mode OptionalString
	// Config IDs select defaults; favorite IDs preserve the user's list order.
	config_options  map[string]ConfigOptionValue
	favorite_values map[string][]string
}

pub struct SettingsEntry implements IClone {
pub:
	name     string
	settings CustomAgentServerSettings
}

pub struct AllAgentServersSettings implements IClone {
pub mut:
	values map[string]CustomAgentServerSettings
}

// One tagged owner translates the four sealed implementations of the Rust trait.
// Its concrete payload is visible through as_any, while mutation remains exclusive.
pub struct ExternalAgentServer implements Owned, IClone {
pub mut:
	kind                   AgentKind
	name                   string
	custom_command         AgentServerCommand
	version_value          string
	installation_dir       string
	targets                map[string]RegistryTargetConfig
	settings_env           map[string]string
	distribution_env       map[string]string
	package                string
	args                   []string
	project_id             u64
	services               []Native
	new_version_senders    []Native
	loading_status_senders []Native
}

pub struct ExternalAgentEntry implements Owned, IClone {
pub mut:
	server       ExternalAgentServer
	icon         OptionalString
	display_name OptionalString
	source       ExternalAgentSource
}

pub fn new_external_agent_entry(server ExternalAgentServer, source ExternalAgentSource, icon OptionalString, display_name OptionalString) ExternalAgentEntry {
	return ExternalAgentEntry{ server: server, source: source, icon: icon, display_name: display_name }
}

pub struct AgentServerStore implements Owned {
	host     Host
	lifetime arc.Arc[StoreLifetime]
pub mut:
	kind               StoreKind
	id                 u64
	project_id         u64
	services           []Native
	subscriptions      []Native
	downstream_clients []Native
	old_settings       []AllAgentServersSettings
	external_agents    map[string]ExternalAgentEntry
	// Remote clients launch processes themselves. Retain every resolved version
	// until the store dies, because it cannot observe those processes exiting.
	remote_client_installation_leases map[string]AgentInstallationLease
}

pub struct Metadata implements Copy {
pub:
	present            bool
	is_dir             bool
	mtime_seconds      u64
	mtime_nanos        u32
	mtime_before_epoch bool
}

pub struct StaleArchiveCacheEntries implements IClone {
pub mut:
	// Installed versions older than the current version's directory mtime.
	version_dirs []string
	// Left by failed installation or by an older Zed without installation leases.
	orphaned_lease_paths []string
	// Interrupted cleanup has already moved these away from installed names.
	retired_dirs []string
}

pub enum ArchiveKind {
	zip
	tar_gz
	tar_bz2
	raw_binary
}

pub struct RegistryArchiveKind implements IClone {
pub:
	kind      ArchiveKind
	file_name string
}

pub struct GithubReleaseArchive implements IClone {
pub:
	repo_name_with_owner string
	tag                  string
	asset_name           string
}

pub struct ReleaseAsset implements IClone {
pub:
	name   string
	digest OptionalString
}

pub struct NpmPackageSpec implements IClone {
pub:
	package_name string
	package_spec string
}

pub struct ProtoCommand implements IClone {
pub:
	path     string
	args     []string
	env      map[string]string
	root_dir string
	login    OptionalString
}

// Spawn captures are owned snapshots. The host must schedule run_command on its
// executor immediately; each external call below resolves its own Rust await.
pub struct CommandJob implements Owned {
pub:
	host              Host
	agent             ExternalAgentServer
	extra_args        []string
	extra_env         map[string]string
	weak_dependencies []WeakNative
}

pub struct CommandTask implements Owned {
	host  Host
	lease Native
}

pub struct CleanupJob implements Owned {
pub:
	host                Host
	filesystem          Native
	base_dir            string
	current_version_dir string
}

pub struct SharedNotification implements Owned {
	lifetime arc.Weak[StoreLifetime]
pub:
	store_id           u64
	project_id         u64
	client             Native
	delay_milliseconds int = 1000
}

pub struct WatchForwardJob implements Owned {
pub:
	host         Host
	client       Native
	receiver     Native
	project_id   u64
	name         string
	version_only bool
}

// The url::Url parser returns a normalized scheme/host and a percent-encoded path.
// Opaque URLs have no path-segment iterator.
pub struct ParsedUrl implements IClone {
pub:
	scheme            string
	host              string
	path              string
	has_path_segments bool
}

// Each store value has one stable V lifetime allocation. A delayed notification
// weakly refers to that allocation and cannot revive a later store with the ID.
struct StoreLifetime {
	id u64
}
