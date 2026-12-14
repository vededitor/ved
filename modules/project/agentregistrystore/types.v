module agentregistrystore

import sync.arc

pub const registry_url = 'https://cdn.agentclientprotocol.com/registry/v1/latest/registry.json'
pub const refresh_throttle_ms = i64(60 * 60 * 1000)
// Bound the full request lifecycle, including response body reads; the shared
// HTTP client only has a connect timeout.
pub const registry_fetch_timeout_ms = i64(30_000)
pub const registry_icon_fetch_timeout_ms = i64(10_000)

pub struct OptionalText implements IClone {
pub:
	values []string
}

pub fn optional_text(value ?string) OptionalText {
	if text := value { return OptionalText{values: [text]} }
	return OptionalText{}
}

pub struct RegistryAgentMetadata implements IClone {
pub:
	id string
	name string
	description string
	version string
	repository OptionalText
	website OptionalText
	license_url OptionalText
	icon_path OptionalText
}

pub struct RegistryBinaryAgent implements IClone {
pub:
	metadata_value RegistryAgentMetadata
	targets map[string]RegistryTargetConfig
	supported bool
}

pub struct RegistryNpxAgent implements IClone {
pub:
	metadata_value RegistryAgentMetadata
	package string
	args []string
	env map[string]string
}

pub type RegistryAgent = RegistryBinaryAgent | RegistryNpxAgent

pub fn (agent &'a RegistryAgent) metadata['a]() &'a RegistryAgentMetadata {
	return match agent {
		RegistryBinaryAgent { &agent.metadata_value }
		RegistryNpxAgent { &agent.metadata_value }
	}
}

pub fn (agent &'a RegistryAgent) id['a]() &'a string { return &agent.metadata().id }
pub fn (agent &'a RegistryAgent) name['a]() &'a string { return &agent.metadata().name }
pub fn (agent &'a RegistryAgent) description['a]() &'a string { return &agent.metadata().description }
pub fn (agent &'a RegistryAgent) version['a]() &'a string { return &agent.metadata().version }
pub fn (agent &'a RegistryAgent) repository['a]() ?&'a string {
	if agent.metadata().repository.values.len > 0 { return &agent.metadata().repository.values[0] }
	return none
}
pub fn (agent &'a RegistryAgent) website['a]() ?&'a string {
	if agent.metadata().website.values.len > 0 { return &agent.metadata().website.values[0] }
	return none
}
pub fn (agent &'a RegistryAgent) license_url['a]() ?&'a string {
	if agent.metadata().license_url.values.len > 0 { return &agent.metadata().license_url.values[0] }
	return none
}
pub fn (agent &'a RegistryAgent) icon_path['a]() ?&'a string {
	if agent.metadata().icon_path.values.len > 0 { return &agent.metadata().icon_path.values[0] }
	return none
}
pub fn (agent &RegistryAgent) supports_current_platform() bool {
	return match agent {
		RegistryBinaryAgent { agent.supported }
		RegistryNpxAgent { true }
	}
}

pub fn (agent &RegistryAgent) clone() RegistryAgent {
	return match agent {
		RegistryBinaryAgent {
			RegistryAgent(RegistryBinaryAgent{metadata_value: agent.metadata_value.clone(),
				targets: agent.targets.clone(), supported: agent.supported})
		}
		RegistryNpxAgent {
			RegistryAgent(RegistryNpxAgent{metadata_value: agent.metadata_value.clone(),
				package: agent.package.clone(), args: agent.args.clone(), env: agent.env.clone()})
		}
	}
}

pub struct RegistryTargetConfig implements IClone {
pub:
	archive string
	cmd string
	args []string
	sha256 ?string
	env map[string]string
}

pub struct RegistryIndex {
pub:
	version string @[required]
	agents []RegistryEntry @[required]
}

pub struct RegistryEntry implements IClone {
pub:
	id string @[required]
	name string @[required]
	version string @[required]
	description string @[required]
	repository ?string
	website ?string
	license_url ?string
	icon ?string
	distribution RegistryDistribution @[required]
}

pub struct RegistryDistribution implements IClone {
pub:
	binary ?map[string]RegistryBinaryTarget
	npx ?RegistryNpxDistribution
}

pub struct RegistryBinaryTarget implements IClone {
pub:
	archive string @[required]
	cmd string @[required]
	args []string
	sha256 ?string
	env map[string]string
}

pub struct RegistryNpxDistribution implements IClone {
pub:
	package string @[required]
	args []string
	env map[string]string
}

// Native services are released by their owner once, after the last Arc is dropped.
pub struct NativeResource implements Drop {
pub:
	id u64
	release fn (u64) = missing_native_release
}

fn missing_native_release(id u64) {
	if id != 0 { panic('missing agentregistrystore native resource release') }
}

pub fn (mut resource NativeResource) drop() { resource.release(resource.id) }

pub struct Fs { pub: resource NativeResource }
pub struct HttpClient { pub: resource NativeResource }

pub enum LogLevel { error warn }
pub struct Platform { pub: os string arch string }

// A response head owns the transport's response token until read_body consumes it.
// Native adapters must cancel/release it if either deadline-bound operation fails.
pub struct ResponseHead implements Owned {
pub:
	status int
	resource NativeResource
}

pub struct HttpBody {
pub:
	status int
	body []u8
}

pub struct RegistryFetchResult {
pub:
	index RegistryIndex
	raw_body []u8
}

// All OS/GPUI services are explicit integration boundaries. The absolute deadline
// covers both request headers and body reads; adapters must interrupt blocked I/O.
pub interface Host {
mut:
	now_ms() i64
	external_agents_dir() !string
	platform() !Platform
	is_musl() !bool
	is_file(fs &Fs, path &string) !bool
	load_bytes(fs &Fs, path &string) ![]u8
	create_dir(fs &Fs, path &string) !
	write(fs &Fs, path &string, bytes &[]u8) !
	get(http &HttpClient, url &string, follow_redirects bool, deadline_ms i64) !ResponseHead
	read_body(response ResponseHead, deadline_ms i64) ![]u8
	join_icon_jobs(jobs []IconJob) ![]IconResult
	log(level LogLevel, message string)
}

pub struct IconJob implements Owned {
pub:
	index int
	entry RegistryEntry
	icons_dir string
	update_cache bool
	fs arc.Arc[Fs]
	http arc.Arc[HttpClient]
}

pub struct IconResult {
pub:
	index int
	path ?string
	error_text ?string
	error_logged bool
}

pub enum JobKind { cached refresh }

// Owns the service clones captured by the Rust async move closures.
pub struct RegistryJob implements Owned {
pub:
	entity_generation u64
	serial u64
	kind JobKind
	fs arc.Arc[Fs]
	http arc.Arc[HttpClient]
	test_mode bool
	target []arc.Weak[RegistryEntity]
}

pub struct JobCompletion {
pub:
	entity_generation u64
	serial u64
	kind JobKind
	agents []RegistryAgent
	error_text ?string
	cache_found bool = true
	target []arc.Weak[RegistryEntity]
}

pub struct RegistryEntity {
pub:
	generation u64
mut:
	data AgentRegistryStore
	mutex NativeMutex
}

pub struct RegistrySnapshot {
pub:
	agents []RegistryAgent
	is_fetching bool
	fetch_error ?string
	notifications u64
	last_refresh ?i64
}

pub struct AgentRegistryStore {
	fs arc.Arc[Fs]
	http arc.Arc[HttpClient]
	entity_generation u64
	test_mode bool
mut:
	agents_value []RegistryAgent
	fetching bool
	error_value ?string
	pending_refresh ?u64
	last_refresh ?i64
	next_serial u64
	notifications u64
}

// The global is one owner of the shared mutable entity. Replacing the global
// leaves old entity handles and their complete store state alive.
pub struct RegistryApp {
mut:
	global_entity []arc.Arc[RegistryEntity]
	jobs []RegistryJob
	next_generation u64
}
