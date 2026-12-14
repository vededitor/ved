// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainerjson

pub fn (config &DevContainer) build_type() DevContainerBuildType {
	if image := config.image { return DevContainerBuildType{ kind: .image, image: image.clone() } }
	if config.docker_compose_file != none { return DevContainerBuildType{ kind: .docker_compose } }
	if build := config.build {
		return DevContainerBuildType{ kind: .dockerfile, build: build.clone() }
	}
	return DevContainerBuildType{}
}

pub fn (config &DevContainer) override_command() bool {
	if value := config.override_command_value { return value }
	return config.build_type().kind != .docker_compose
}

pub fn (config &DevContainer) validate_environment_names() ! {
	if values := config.container_env {
		for name, _ in values {
			if !valid_environment_name(&name) {
				return error('DevContainerValidationFailed: containerEnv contains an invalid environment variable name')
			}
		}
	}
	if values := config.remote_env {
		for name, _ in values {
			if !valid_environment_name(&name) {
				return error('DevContainerValidationFailed: remoteEnv contains an invalid environment variable name')
			}
		}
	}
}

// util.redact's missing predicate is represented here with its exact source
// contract: nonempty, no equals signs or Unicode C0/C1 control characters.
fn valid_environment_name(name &string) bool {
	if name.len == 0 { return false }
	for c in name.runes() { if c == `=` || c < 0x20 || (c >= 0x7f && c <= 0x9f) { return false } }
	return true
}

pub fn (config &DevContainer) validate_devcontainer_contents() ! {
	config.validate_environment_names()!
	match config.build_type().kind {
		.dockerfile {
			if (config.workspace_folder != none) != (config.workspace_mount != none) {
				return error('DevContainerValidationFailed: workspaceMount and workspaceFolder must both be defined, or neither defined')
			}
		}
		.docker_compose {
			if config.service == none {
				return error('DevContainerValidationFailed: must specify a connecting service for docker-compose')
			}
		}
		else {}
	}
}
