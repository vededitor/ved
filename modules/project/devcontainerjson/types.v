// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/dev_container/src/devcontainer_json.rs, Zed 1ee5d079.
module devcontainerjson

import json2
import sync.arc

pub type ForwardPort = u16 | string

pub enum PortAttributeProtocol {
	https
	http
}

pub enum OnAutoForward {
	notify
	open_browser       @[json: 'openBrowser']
	open_browser_once  @[json: 'openBrowserOnce']
	open_preview       @[json: 'openPreview']
	silent
	ignore
}

pub enum UserEnvProbe {
	none
	interactive_shell        @[json: 'interactiveShell']
	login_shell              @[json: 'loginShell']
	login_interactive_shell  @[json: 'loginInteractiveShell']
}

pub enum ShutdownAction {
	none
	stop_container  @[json: 'stopContainer']
	stop_compose    @[json: 'stopCompose']
}

pub enum LifecycleCommand {
	initialize_command      @[json: 'initializeCommand']
	on_create_command       @[json: 'onCreateCommand']
	update_content_command  @[json: 'updateContentCommand']
	post_create_command     @[json: 'postCreateCommand']
	post_start_command      @[json: 'postStartCommand']
}

pub enum BuildKind {
	image
	dockerfile
	docker_compose
	none
}

pub struct PortAttributes implements IClone {
pub mut:
	label              ?string
	on_auto_forward    OnAutoForward @[json: 'onAutoForward']
	elevate_if_needed  bool          @[json: 'elevateIfNeeded']
	require_local_port bool          @[json: 'requireLocalPort']
	protocol           ?PortAttributeProtocol
}

pub struct MountDefinition implements IClone {
pub mut:
	source     ?string
	target     string
	mount_type ?string @[json: 'type']
	read_only  bool
	// Other docker run --mount options, kept verbatim.
	options []string @[skip]
}

pub type FeatureOptions = bool | string | map[string]json2.Any

pub struct ZedCustomization implements IClone {
pub mut:
	extensions []string
}

pub struct ZedCustomizationsWrapper implements IClone {
pub mut:
	zed ZedCustomization
}

pub struct ContainerBuild implements IClone {
pub mut:
	dockerfile string
	context    ?string
	args       ?map[string]string
	options    ?[]string
	target     ?string
	cache_from ?[]string @[json: 'cacheFrom']
}

pub struct HostRequirements implements IClone {
pub mut:
	cpus    ?u16
	memory  ?string
	storage ?string
}

pub struct DevContainerBuildType implements IClone {
pub:
	kind  BuildKind = .none
	image string
	build ContainerBuild
}

pub struct LifecycleScriptInternal implements IClone {
pub:
	command ?string
	args    []string
}

pub struct LifecycleScript implements IClone {
pub:
	scripts map[string]LifecycleScriptInternal
}

pub struct DevContainer implements IClone {
pub mut:
	image                          ?string
	name                           ?string
	remote_user                    ?string                    @[json: 'remoteUser']
	forward_ports                  ?[]ForwardPort             @[json: 'forwardPorts']
	ports_attributes               ?map[string]PortAttributes @[json: 'portsAttributes']
	other_ports_attributes         ?PortAttributes            @[json: 'otherPortsAttributes']
	container_env                  ?map[string]string         @[json: 'containerEnv']
	remote_env                     ?map[string]string         @[json: 'remoteEnv']
	container_user                 ?string                    @[json: 'containerUser']
	update_remote_user_uid         ?bool                      @[json: 'updateRemoteUserUID']
	user_env_probe                 ?UserEnvProbe              @[json: 'userEnvProbe']
	override_command_value         ?bool                      @[json: 'overrideCommand']
	shutdown_action                ?ShutdownAction            @[json: 'shutdownAction']
	init                           ?bool
	privileged                     ?bool
	cap_add                        ?[]string @[json: 'capAdd']
	security_opt                   ?[]string @[json: 'securityOpt']
	mounts                         ?[]MountDefinition
	features                       ?map[string]FeatureOptions
	override_feature_install_order ?[]string @[json: 'overrideFeatureInstallOrder']
	customizations                 ?ZedCustomizationsWrapper
	build                          ?ContainerBuild
	app_port                       []string         @[json: 'appPort']
	workspace_mount                ?MountDefinition @[json: 'workspaceMount']
	workspace_folder               ?string          @[json: 'workspaceFolder']
	run_args                       ?[]string        @[json: 'runArgs']
	docker_compose_file            ?[]string        @[json: 'dockerComposeFile']
	service                        ?string
	run_services                   ?[]string         @[json: 'runServices']
	initialize_command             ?LifecycleScript  @[json: 'initializeCommand']
	on_create_command              ?LifecycleScript  @[json: 'onCreateCommand']
	update_content_command         ?LifecycleScript  @[json: 'updateContentCommand']
	post_create_command            ?LifecycleScript  @[json: 'postCreateCommand']
	post_start_command             ?LifecycleScript  @[json: 'postStartCommand']
	post_attach_command            ?LifecycleScript  @[json: 'postAttachCommand']
	wait_for                       ?LifecycleCommand @[json: 'waitFor']
	host_requirements              ?HostRequirements @[json: 'hostRequirements']
}

// The native command runner is a missing sibling service. An Arc retains its
// state exactly as the Rust Arc<dyn CommandRunner> does. Calls borrow the owner.
pub struct Command implements IClone {
pub:
	program           string
	arguments         []string
	working_directory string
}

pub struct CommandOutput implements IClone {
pub:
	success bool
	stdout  []u8
	stderr  []u8
}

pub struct RunnerNative implements Owned {
pub:
	state string
	run   fn (&string, &Command) !CommandOutput = missing_runner
}

pub struct CommandRunner implements IClone {
pub:
	native arc.Arc[RunnerNative]
}

pub fn new_runner(state string, run fn (&string, &Command) !CommandOutput) CommandRunner {
	return CommandRunner{ native: arc.new(RunnerNative{ state: state, run: run }) }
}

pub fn placeholder_runner() CommandRunner { return new_runner('', missing_runner) }

fn missing_runner(_ &string, _ &Command) !CommandOutput {
	return error('devcontainerjson CommandRunner is not connected')
}
