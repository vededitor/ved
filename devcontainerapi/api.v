module devcontainerapi

import sync.arc
import json2

pub struct Config implements IClone {
pub:
	name        string
	config_path string
}

pub fn default_config() Config {
	return Config{ name: 'default', config_path: '.devcontainer/devcontainer.json' }
}

pub fn root_config() Config {
	return Config{ name: 'root', config_path: '.devcontainer.json' }
}

pub enum ErrorKind {
	command_failed
	docker_not_available
	container_not_valid
	template_apply_failed
	scripts_failed
	up_failed
	not_found
	parse_failed
	validation_failed
	filesystem
	resource_fetch
	not_in_project
	multiple_containers
}

pub struct ContainerError {
pub:
	kind   ErrorKind
	detail string
	ids    []string
}

pub fn (e &ContainerError) code() int { return int(e.kind) + 1000 }

pub fn (e &ContainerError) msg() string {
	return match e.kind {
		.command_failed { 'Failure running external program ${e.detail}' }
		.docker_not_available { 'docker CLI not found on \$PATH' }
		.container_not_valid {
			'docker image ${e.detail} did not have expected configuration for a dev container'
		}
		.template_apply_failed { 'DevContainer template apply failed' }
		.scripts_failed { 'lifecycle scripts could not execute for dev container' }
		.up_failed { 'DevContainer creation failed' }
		.not_found { 'No valid dev container definition found in project' }
		.parse_failed { 'Failed to parse file .devcontainer/devcontainer.json' }
		.validation_failed { e.detail.clone() }
		.filesystem { 'Error downloading resources locally' }
		.resource_fetch { 'Failed to fetch resources from template or feature repository' }
		.not_in_project { 'Not within a valid project' }
		.multiple_containers {
			"Multiple containers match this project's dev container labels (${e.ids.join(', ')}). Zed can't decide which to connect to. Stop and remove the stale one(s) with `docker stop <id>` and `docker rm <id>`, then try again."
		}
	}
}

pub struct Entry implements IClone {
pub:
	path   string
	is_dir bool
}

pub struct Snapshot implements IClone {
pub:
	root_is_dir bool = true
	visible     bool = true
	entries     []Entry
}

pub struct Workspace {
pub:
	worktrees []Snapshot
}

fn (snapshot &Snapshot) entry(path &string) ?Entry {
	for value in snapshot.entries {
		if value.path == *path { return value.clone() }
	}
	return none
}

pub fn find_devcontainer_configs(workspace &Workspace) []Config {
	for snapshot in workspace.worktrees {
		if snapshot.visible && snapshot.root_is_dir { return find_configs_in_snapshot(&snapshot) }
	}
	return []Config{}
}

pub fn find_configs_in_snapshot(snapshot &Snapshot) []Config {
	borrowed_literal_0 := '.devcontainer'

	borrowed_literal_1 := '.devcontainer.json'

	mut configs := []Config{}
	if directory := snapshot.entry(&borrowed_literal_0) {
		if directory.is_dir {
			for entry in snapshot.entries {
				if !entry.path.starts_with('.devcontainer/') { continue }
				rest := entry.path.all_after('.devcontainer/')
				if rest.contains('/') { continue }
				if !entry.is_dir && entry.path == '.devcontainer/devcontainer.json' {
					configs << default_config()
				} else if entry.is_dir {
					config_path := '${entry.path}/devcontainer.json'
					if _ := snapshot.entry(&config_path) {
						configs << Config{ name: rest.clone(), config_path: config_path.clone() }
					}
				}
			}
		}
	}
	// Always include `.devcontainer.json` so the user can pick it from the UI
	// even when `.devcontainer/devcontainer.json` also exists.
	if root := snapshot.entry(&borrowed_literal_1) {
		if !root.is_dir { configs << root_config() }
	}
	configs.sort_with_compare(fn (a &Config, b &Config) int {
		a_primary := a.name in ['default', 'root']
		b_primary := b.name in ['default', 'root']
		if a_primary != b_primary { return if a_primary { -1 } else { 1 } }
		return compare_strings(&a.name, &b.name)
	})
	return configs
}

pub struct Context {
pub:
	project_directory string
	use_podman        bool
}

pub struct Configuration {
pub:
	name ?string
}

pub struct Up {
pub:
	container_id            string
	remote_user             string
	remote_workspace_folder string
	extension_ids           []string
	remote_env              map[string]string
	started_at              ?string
}

pub struct Connection {
pub:
	name          string
	container_id  string
	use_podman    bool
	remote_user   string
	extension_ids []string
	remote_env    map[string]string
}

pub struct Started {
pub:
	connection              Connection
	remote_workspace_folder string
}

// ContainerHost contains only functions supplied by the command and manifest modules.
pub interface ContainerHost {
mut:
	command_output(program &string, args &[]string) !
	read_configuration(config &Config, context &Context, environment &map[string]string) !Configuration
	spawn_container(context &Context, environment &map[string]string, config &Config) !Up
}

pub struct UnavailableContainerHost {}

pub fn (mut h UnavailableContainerHost) command_output(_ &string, _ &[]string) ! {
	return error('command adapter is not connected')
}

pub fn (mut h UnavailableContainerHost) read_configuration(_ &Config, _ &Context, _ &map[string]string) !Configuration {
	return error('manifest reader is not connected')
}

pub fn (mut h UnavailableContainerHost) spawn_container(_ &Context, _ &map[string]string, _ &Config) !Up {
	return error('container spawner is not connected')
}

pub fn read_default_devcontainer_configuration(context &Context, environment map[string]string, mut host ContainerHost) !Configuration {
	config := default_config()
	return host.read_configuration(&config, context, &environment) or { return ContainerError{ kind: .not_found } }
}

pub fn check_for_docker(use_podman bool, mut host ContainerHost) ! {
	program := if use_podman { 'podman' } else { 'docker' }
	// Rust only tests that the process can be launched; a nonzero exit is not rejected here.
	host.command_output(&program, &['--version']) or { return ContainerError{ kind: .docker_not_available } }
}

pub fn start_dev_container_with_config(context Context, config ?Config, environment map[string]string, mut host ContainerHost) !Started {
	check_for_docker(context.use_podman, mut host)!
	actual_config := config or { return ContainerError{ kind: .not_in_project } }
	up := host.spawn_container(&context, &environment, &actual_config) or {
		if err.code() == int(ErrorKind.multiple_containers) + 1000 { return err }
		return ContainerError{ kind: .up_failed, detail: 'Failed with nested error: ${err.msg()}' }
	}
	mut project_name := get_backup_project_name(&up.remote_workspace_folder, &up.container_id)
	if parsed := host.read_configuration(&actual_config, &context, &environment) {
		if name := parsed.name { project_name = name.clone() }
	}
	return Started{
		connection:              Connection{
			name:          project_name
			container_id:  up.container_id.clone()
			use_podman:    context.use_podman
			remote_user:   up.remote_user.clone()
			extension_ids: up.extension_ids.clone()
			remote_env:    up.remote_env.clone()
		}
		remote_workspace_folder: up.remote_workspace_folder.clone()
	}
}

pub struct Feature {
pub:
	source_repository ?string
	id                string
	major_version     string
}

pub struct Template {
pub:
	id string
}

pub struct Manifest {
pub:
	layer_digests []string
}

pub struct WalkEntry {
pub:
	path       string
	is_file    bool
	walk_error bool
}

pub struct RelativePath {
pub:
	value string
}

pub struct Applied {
pub:
	project_files []arc.Arc[RelativePath]
}

// SettingsJsonEdit borrows JSONC source and receives the complete replacement value.
// The settings module owns JSONC parsing, indentation inference and text-range replacement.
pub type SettingsJsonEdit = fn (content &string, features_json &string) !string

pub fn unavailable_json_edit(_ &string, _ &string) !string {
	return error('settings JSONC edit adapter is not connected')
}

pub interface TemplateHost {
mut:
	oci_token() !string
	oci_manifest(token &string, template_id &string) !Manifest
	temp_directory() string
	timestamp_millis() u64
	create_dir(path &string) !
	download_tarball(token &string, digest &string, destination &string, template_id &string) !
	walk(directory &string) []WalkEntry
	load(path &string) !string
	create_entry(relative_path &string, content &[]u8) !
}

pub struct UnavailableTemplateHost {}

pub fn (mut h UnavailableTemplateHost) oci_token() !string {
	return error('OCI token adapter is not connected')
}

pub fn (mut h UnavailableTemplateHost) oci_manifest(_ &string, _ &string) !Manifest {
	return error('OCI manifest adapter is not connected')
}

pub fn (mut h UnavailableTemplateHost) temp_directory() string { return '/tmp' }

pub fn (mut h UnavailableTemplateHost) timestamp_millis() u64 { return 0 }

pub fn (mut h UnavailableTemplateHost) create_dir(_ &string) ! {
	return error('filesystem adapter is not connected')
}

pub fn (mut h UnavailableTemplateHost) download_tarball(_ &string, _ &string, _ &string, _ &string) ! {
	return error('OCI download adapter is not connected')
}

pub fn (mut h UnavailableTemplateHost) walk(_ &string) []WalkEntry { return []WalkEntry{} }

pub fn (mut h UnavailableTemplateHost) load(_ &string) !string {
	return error('filesystem adapter is not connected')
}

pub fn (mut h UnavailableTemplateHost) create_entry(_ &string, _ &[]u8) ! {
	return error('worktree adapter is not connected')
}

pub fn apply_devcontainer_template(template &Template, options &map[string]string, features &[]Feature, edit_json SettingsJsonEdit, mut host TemplateHost) !Applied {
	token := host.oci_token() or { return ContainerError{ kind: .resource_fetch } }
	manifest := host.oci_manifest(&token, &template.id) or { return ContainerError{ kind: .resource_fetch } }
	if manifest.layer_digests.len == 0 { return ContainerError{ kind: .resource_fetch } }
	temporary := host.temp_directory()
	timestamp := host.timestamp_millis()
	extract_dir := '${temporary.trim_right('/')}/${template.id}/extracted-${timestamp}'
	host.create_dir(&extract_dir) or { return ContainerError{ kind: .filesystem } }
	host.download_tarball(&token, &manifest.layer_digests[0], &extract_dir, &template.id) or { return ContainerError{ kind: .resource_fetch } }
	folder := '${extract_dir}/.devcontainer/'
	entries := host.walk(&folder)
	mut project_files := []arc.Arc[RelativePath]{}
	for entry in entries {
		if entry.walk_error || !entry.is_file { continue }
		prefix := '${extract_dir}/'
		if !entry.path.starts_with(prefix) { return ContainerError{ kind: .filesystem } }
		relative := entry.path[prefix.len..]
		if relative.starts_with('/') || relative.split('/').any(it == '..') || relative.contains('\\') {
			return ContainerError{ kind: .filesystem }
		}
		loaded := host.load(&entry.path) or { return ContainerError{ kind: .filesystem } }
		mut content := expand_template_options(loaded, options)
		if relative.all_after_last('/') == 'devcontainer.json' {
			content = insert_features_into_devcontainer_json(&content, features, edit_json)!
		}
		bytes := content.bytes()
		host.create_entry(&relative, &bytes) or { return ContainerError{ kind: .not_in_project } }
		project_files << arc.new(RelativePath{ value: relative.clone() })
	}
	return Applied{ project_files: project_files }
}

pub fn insert_features_into_devcontainer_json(content &string, features &[]Feature, edit_json SettingsJsonEdit) !string {
	if features.len == 0 { return content.clone() }
	mut values := map[string]bool{}
	for feature in features {
		repository := feature.source_repository or { '' }
		values['${repository}/${feature.id}:${feature.major_version}'] = true
	}
	mut keys := values.keys()
	keys.sort()
	mut pairs := []string{}
	for key in keys { pairs << '${json2.encode(key)}:{}' }
	features_json := '{${pairs.join(',')}}'
	return edit_json(content, &features_json)
}

pub fn expand_template_options(content string, options &map[string]string) string {
	mut result := content.clone()
	for key, value in options { result = result.replace('\${templateOption:' + key + '}', value) }
	return result
}

pub fn get_backup_project_name(remote_workspace_folder &string, container_id &string) string {
	mut path := remote_workspace_folder.trim_right('/')
	for path.ends_with('/.') { path = path[..path.len - 2].trim_right('/') }
	if path.len == 0 { return container_id.clone() }
	name := path.all_after_last('/')
	if name in ['.', '..'] { return container_id.clone() }
	return name.clone()
}
