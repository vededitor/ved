// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainer

import log
import strconv

const update_uid_dockerfile_template = 'ARG BASE_IMAGE\nFROM \$BASE_IMAGE\n\nUSER root\n\nARG REMOTE_USER\nARG NEW_UID\nARG NEW_GID\nSHELL ["/bin/sh", "-c"]\nRUN eval \$(sed -n "s/\${REMOTE_USER}:[^:]*:\\([^:]*\\):\\([^:]*\\):[^:]*:\\([^:]*\\).*/OLD_UID=\\1;OLD_GID=\\2;HOME_FOLDER=\\3/p" /etc/passwd); \\\n\teval \$(sed -n "s/\\([^:]*\\):[^:]*:\${NEW_UID}:.*/EXISTING_USER=\\1/p" /etc/passwd); \\\n\teval \$(sed -n "s/\\([^:]*\\):[^:]*:\${NEW_GID}:.*/EXISTING_GROUP=\\1/p" /etc/group); \\\n\tif [ -z "\$OLD_UID" ]; then \\\n\t\techo "Remote user not found in /etc/passwd (\$REMOTE_USER)."; \\\n\telif [ "\$OLD_UID" = "\$NEW_UID" -a "\$OLD_GID" = "\$NEW_GID" ]; then \\\n\t\techo "UIDs and GIDs are the same (\$NEW_UID:\$NEW_GID)."; \\\n\telif [ "\$OLD_UID" != "\$NEW_UID" -a -n "\$EXISTING_USER" ]; then \\\n\t\techo "User with UID exists (\$EXISTING_USER=\$NEW_UID)."; \\\n\telse \\\n\t\tif [ "\$OLD_GID" != "\$NEW_GID" -a -n "\$EXISTING_GROUP" ]; then \\\n\t\t\tFREE_GID=65532; \\\n\t\t\twhile grep -q ":[^:]*:\${FREE_GID}:" /etc/group; do FREE_GID=\$((FREE_GID - 1)); done; \\\n\t\t\techo "Reassigning group \$EXISTING_GROUP from GID \$NEW_GID to \$FREE_GID."; \\\n\t\t\tsed -i -e "s/\\(\${EXISTING_GROUP}:[^:]*:\\)\${NEW_GID}:/\\1\${FREE_GID}:/" /etc/group; \\\n\t\tfi; \\\n\t\techo "Updating UID:GID from \$OLD_UID:\$OLD_GID to \$NEW_UID:\$NEW_GID."; \\\n\t\tsed -i -e "s/\\(\${REMOTE_USER}:[^:]*:\\)[^:]*:[^:]*/\\1\${NEW_UID}:\${NEW_GID}/" /etc/passwd; \\\n\t\tif [ "\$OLD_GID" != "\$NEW_GID" ]; then \\\n\t\t\tsed -i -e "s/\\([^:]*:[^:]*:\\)\${OLD_GID}:/\\1\${NEW_GID}:/" /etc/group; \\\n\t\tfi; \\\n\t\tchown -R \$NEW_UID:\$NEW_GID \$HOME_FOLDER; \\\n\tfi;\n\nARG IMAGE_USER\nUSER \$IMAGE_USER\n\n# Ensure that /etc/profile does not clobber the existing path\nRUN sed -i -E \'s/((^|\\s)PATH=)([^\\\$]*)\$/\\1\\\${PATH:-\\3}/g\' /etc/profile || true\n'

fn (manifest &DevContainerManifest) lifecycle_feature_info() !FeaturesBuildInfo {
	if info := manifest.features_build_info { return info.clone() }
	return dc_error(.parse_failed, 'Features build info expected, but not created')
}

pub fn (mut manifest DevContainerManifest) build_docker_image(mut host Host) !DockerInspect {
	manifest.bind_host(mut host)
	if manifest.config_status != .variable_parsed {
		log.error('Dev container has not yet been parsed for variable expansion. Cannot yet build image')
		return dc_error(.parse_failed, '')
	}
	config := manifest.dev_container()
	build := config.build_type()
	match build.kind {
		.image {
			base_image := host.inspect(build.image.clone())!
			features := (config.features or { map[string]FeatureOptions{} }).clone()
			if features.len == 0 {
				log.debug('No features to add. Using base image')
				return base_image
			}
		}
		.dockerfile {}
		.docker_compose, .none { return dc_error(.parse_failed, '') }
	}
	command := manifest.create_docker_build()!
	output := host.run_command(command.clone()) or {
		log.error('Error building docker image: ${err}')
		return dc_error(.command_failed, command.program.clone())
	}
	if !output.success {
		log.error('docker buildx build failed: ${output.stderr}')
		return dc_error(.command_failed, command.program.clone())
	}
	// Inspect the successfully tagged image so downstream merging sees its metadata.
	info := manifest.lifecycle_feature_info()!
	return host.inspect(info.image_tag.clone())!
}

// Both Rust cfg branches are retained. The host's platform snapshot selects
// Windows' no-op and the Unix UID/GID image adjustment.
pub fn (manifest &DevContainerManifest) should_update_remote_user_uid(image &DockerInspect) !bool {
	if manifest.platform == 'windows' { return false }
	if manifest.features_build_info == none { return false }
	if enabled := manifest.config.update_remote_user_uid {
		if !enabled { return false }
	}
	remote_user := get_remote_user_from_config(image, manifest)!
	mut numeric := true
	for character in remote_user {
		if character < `0` || character > `9` {
			numeric = false
			break
		}
	}
	return remote_user != 'root' && !numeric
}

pub fn (mut manifest DevContainerManifest) update_remote_user_uid(image DockerInspect, base_image string, mut host Host) !DockerInspect {
	manifest.bind_host(mut host)
	if manifest.platform == 'windows' || manifest.features_build_info == none { return image }
	if !manifest.should_update_remote_user_uid(&image)! { return image }
	info := manifest.lifecycle_feature_info()!
	remote_user := get_remote_user_from_config(&image, &manifest)!
	image_user := image.config.image_user or { 'root' }
	uid_output := host.direct_command(Command{ program: 'id', arguments: ['-u'] }) or {
		log.error('Failed to get host UID: ${err}')
		return dc_error(.command_failed, 'id -u')
	}
	host_uid := parse_host_identity(uid_output.stdout) or {
		log.error('Failed to parse host UID: ${err}')
		return dc_error(.command_failed, 'id -u')
	}
	gid_output := host.direct_command(Command{ program: 'id', arguments: ['-g'] }) or {
		log.error('Failed to get host GID: ${err}')
		return dc_error(.command_failed, 'id -g')
	}
	host_gid := parse_host_identity(gid_output.stdout) or {
		log.error('Failed to parse host GID: ${err}')
		return dc_error(.command_failed, 'id -g')
	}
	dockerfile_path := path_join(info.features_content_dir.clone(), 'updateUID.Dockerfile')
	host.write_file(dockerfile_path.clone(), manifest.generate_update_uid_dockerfile()) or {
		log.error('Failed to write updateUID Dockerfile: ${err}')
		return dc_error(.filesystem, '')
	}
	mut command := Command{ program: manifest.docker_cli.clone() }
	// Classic Docker resolves the locally built BASE_IMAGE from the daemon.
	if !manifest.supports_buildkit && manifest.docker_cli != 'podman' {
		command.set_env('DOCKER_BUILDKIT', '0')
	}
	command.add_args(['build', '-f', dockerfile_path.clone(), '-t', info.image_tag.clone(),
		'--build-arg', 'BASE_IMAGE=${base_image}', '--build-arg', 'REMOTE_USER=${remote_user}',
		'--build-arg', 'NEW_UID=${host_uid}', '--build-arg', 'NEW_GID=${host_gid}', '--build-arg',
		'IMAGE_USER=${image_user}', info.empty_context_dir.clone()])
	output := host.run_command(command.clone()) or {
		log.error('Error building UID update image: ${err}')
		return dc_error(.command_failed, command.program.clone())
	}
	if !output.success {
		log.error('UID update build failed: ${output.stderr}')
		return dc_error(.command_failed, command.program.clone())
	}
	return host.inspect(info.image_tag.clone())!
}

pub fn (manifest &DevContainerManifest) generate_update_uid_dockerfile() string {
	mut dockerfile := update_uid_dockerfile_template
	for feature in manifest.features { dockerfile += '\n' + feature.generate_dockerfile_env() }
	if environment := manifest.config.container_env {
		for key, value in environment { dockerfile += 'ENV ${key}=${value}\n' }
	}
	return dockerfile
}

pub fn (mut manifest DevContainerManifest) build_feature_content_image(mut host Host) ! {
	manifest.bind_host(mut host)
	info := manifest.lifecycle_feature_info() or {
		log.error('Features build info not available for building feature content image')
		return err
	}
	dockerfile_path := path_join(info.features_content_dir.clone(), 'Dockerfile.feature-content')
	host.write_file(dockerfile_path.clone(), 'FROM scratch\nCOPY . /tmp/build-features/\n') or {
		log.error('Failed to write feature content Dockerfile: ${err}')
		return dc_error(.filesystem, '')
	}
	mut command := Command{ program: manifest.docker_cli.clone() }
	// Later FROM references must resolve from the daemon's image store.
	if manifest.docker_cli != 'podman' { command.set_env('DOCKER_BUILDKIT', '0') }
	command.add_args(['build', '-t', 'dev_container_feature_content_temp', '-f',
		dockerfile_path.clone(), info.features_content_dir.clone()])
	output := host.run_command(command) or {
		log.error('Error building feature content image: ${err}')
		return dc_error(.command_failed, manifest.docker_cli.clone())
	}
	if !output.success {
		log.error('Feature content image build failed: ${output.stderr}')
		return dc_error(.command_failed, manifest.docker_cli.clone())
	}
}

pub fn (manifest &DevContainerManifest) create_docker_build() !Command {
	if manifest.config_status != .variable_parsed {
		log.error('Dev container has not yet been parsed for variable expansion. Cannot yet proceed with docker build')
		return dc_error(.parse_failed, '')
	}
	info := manifest.lifecycle_feature_info() or {
		log.error('Cannot create docker build command; features build info has not been constructed')
		return err
	}
	config := manifest.dev_container()
	// --load is shorthand for --output=docker and loads the build into the
	// local Docker image store.
	mut command := Command{
		program:   manifest.docker_cli.clone()
		arguments: ['buildx', 'build', '--load']
	}
	// The named BuildKit context makes the features directory available to
	// Dockerfile.extended's COPY --from=dev_containers_feature_content_source.
	command.add_args(['--build-context',
		'dev_containers_feature_content_source=${info.features_content_dir}'])
	// Match the reference CLI's getFeaturesBuildOptions build arguments.
	base_image := info.build_image or { 'dev_container_auto_added_stage_label' }
	command.add_args(['--build-arg', '_DEV_CONTAINERS_BASE_IMAGE=${base_image}'])
	mut image_user := 'root'
	if image := manifest.root_image {
		if user := image.config.image_user { image_user = user.clone() }
	}
	command.add_args(['--build-arg', '_DEV_CONTAINERS_IMAGE_USER=${image_user}', '--build-arg',
		'_DEV_CONTAINERS_FEATURE_CONTENT_SOURCE=dev_container_feature_content_temp'])
	if build := config.build {
		if arguments := build.args {
			for key, value in arguments { command.add_args(['--build-arg', '${key}=${value}']) }
		}
		if options := build.options {
			for option in options { command.arg(option.clone()) }
		}
		if cache_from := build.cache_from {
			for cached in cache_from { command.add_args(['--cache-from', cached.clone()]) }
		}
	}
	command.add_args(['--target', 'dev_containers_target_stage', '-f', info.dockerfile_path.clone(),
		'-t', info.image_tag.clone()])
	build_type := config.build_type()
	if build_type.kind == .dockerfile {
		command.arg(manifest.calculate_context_dir(build_type.build))
	} else {
		// An empty build context avoids pulling in unnecessary files; the
		// feature content already has its own named BuildKit context.
		command.arg(info.empty_context_dir.clone())
	}
	return command
}

fn parse_host_identity(output string) !u64 {
	value := dockerfile_trim(output)
	if value.starts_with('+') { return strconv.parse_uint(value[1..].clone(), 10, 32)! }
	return strconv.parse_uint(value, 10, 32)!
}
