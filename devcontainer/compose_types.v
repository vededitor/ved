// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainer

// Owned adapter snapshots of docker.rs preserve omission separately from
// explicit empty collections, false values, and absent configuration.
pub struct DockerComposeResources implements IClone {
pub mut:
	files  []string
	config DockerComposeConfig
}

pub enum ComposeUpBehavior {
	resume
	create
}

pub struct DockerComposeServiceBuild implements IClone {
pub mut:
	context             ?string
	dockerfile          ?string
	target              ?string
	args                ?map[string]string
	additional_contexts ?map[string]string
}

pub struct DockerComposeServicePort implements IClone {
pub mut:
	target       string
	published    string
	mode         ?string
	protocol     ?string
	host_ip      ?string
	app_protocol ?string
	name         ?string
}

pub struct DockerComposeService implements IClone {
pub mut:
	image        ?string
	entrypoint   ?[]string
	cap_add      ?[]string
	security_opt ?[]string
	labels       ?map[string]string
	build        ?DockerComposeServiceBuild
	privileged   ?bool
	init         ?bool
	volumes      []MountDefinition
	env_file     ?[]string
	ports        []DockerComposeServicePort
	network_mode ?string
	command      []string
	environment  ?map[string]string
}

pub struct DockerComposeVolume implements IClone {
pub mut:
	name ?string
}

pub struct DockerComposeConfig implements IClone {
pub mut:
	name     ?string
	services map[string]DockerComposeService
	volumes  map[string]DockerComposeVolume
}

// Rust Result<Option<T>> maps to an explicit optional-result wrapper because V
// does not support a combined !? return type.
pub struct DockerComposeConfigOption implements IClone {
pub mut:
	value ?DockerComposeConfig
}

pub struct DockerPsOption implements IClone {
pub mut:
	value ?DockerPs
}

pub struct DevContainerUpOption implements IClone {
pub mut:
	value ?DevContainerUp
}
