// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainer

pub fn (mut manifest DevContainerManifest) project_name(mut host Host) !string {
	manifest.bind_host(mut host)
	fallback := manifest.local_workspace_base_name() or { manifest.local_workspace_folder() }
	mut resources := ?DockerComposeResources(none)
	if value := manifest.docker_compose_manifest(mut host) { resources = value.clone() }
	mut first_file := ?string(none)
	mut config_name := ?string(none)
	mut explicitly_declared := false
	if value := resources {
		if value.files.len > 0 { first_file = value.files[0].clone() }
		if name := value.config.name { config_name = name.clone() }
		for file in value.files {
			// The CLI's fragment read+parse catch swallows every failure,
			// including custom YAML tags; continue scanning other fragments.
			contents := host.load(file.clone()) or {
				host.warnings << 'Ignoring unreadable compose fragment `${file}` while deriving project name: ${err.msg()}'
				continue
			}
			if compose_fragment_declares_name(contents, mut host) {
				explicitly_declared = true
				break
			}
		}
	}
	dotenv_path := path_join(manifest.local_project_directory.clone(), '.env')
	mut dotenv_contents := ?string(none)
	if contents := host.load(dotenv_path.clone()) {
		dotenv_contents = contents.clone()
	} else {
		// .env has the narrower catch: only ENOENT/EISDIR are ignored.
		// Permission and other I/O failures must surface, preventing fallback
		// to a second, noncanonical compose project for the same workspace.
		if !is_missing_file_error(err) {
			host.logs << 'Failed to read workspace .env `${dotenv_path}` while deriving project name: ${err.msg()}'
			return dc_error(.filesystem, '')
		}
	}
	return derive_project_name(&manifest.local_environment, dotenv_contents, config_name,
		explicitly_declared, first_file, manifest.local_project_directory.clone(), fallback)
}
