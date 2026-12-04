// SPDX-License-Identifier: GPL-3.0-or-later
// serde derive behavior for the data records declared in docker.rs.
module devcontainerdocker

fn require_object(value &Value) ! {
	if value.kind != .object { return error('expected an object') }
}

fn required_field(value &Value, name string) !Value {
	require_object(value)!
	if field := value.object[name] { return field }
	return error('missing field `${name}`')
}

fn string_value(value &Value) !string {
	if value.kind != .string_ { return error('expected a string') }
	return value.text.clone()
}

fn bool_value(value &Value) !bool {
	if value.kind != .boolean { return error('expected a boolean') }
	return value.boolean
}

fn required_string_field(value &Value, name string) !string {
	field := required_field(value, name)!
	return string_value(&field)!
}

fn optional_string_field(value &Value, name string) !Optional[string] {
	if field := value.object[name] {
		if field.kind == .null_ { return Optional[string]{} }
		return Optional[string]{value: string_value(&field)!}
	}
	return Optional[string]{}
}

fn optional_bool_field(value &Value, name string) !Optional[bool] {
	if field := value.object[name] {
		if field.kind == .null_ { return Optional[bool]{} }
		return Optional[bool]{value: bool_value(&field)!}
	}
	return Optional[bool]{}
}

fn string_array(value &Value) ![]string {
	if value.kind != .array { return error('expected a string sequence') }
	mut result := []string{}
	for entry in &value.array { result << string_value(entry)! }
	return result
}

fn optional_strings(value &Value, name string) !Optional[[]string] {
	if field := value.object[name] {
		if field.kind == .null_ { return Optional[[]string]{} }
		return Optional[[]string]{value: string_array(&field)!}
	}
	return Optional[[]string]{}
}

fn optional_string_map(value &Value, name string) !Optional[map[string]string] {
	if field := value.object[name] {
		if field.kind == .null_ { return Optional[map[string]string]{} }
		require_object(&field)!
		mut result := map[string]string{}
		for key, entry in &field.object { result[key.clone()] = string_value(entry)! }
		return Optional[map[string]string]{value: result}
	}
	return Optional[map[string]string]{}
}

pub fn docker_ps_from_value(value &Value) !DockerPs {
	require_object(value)!
	if 'Id' in value.object && 'ID' in value.object { return error('duplicate field `Id`') }
	name := if 'ID' in value.object { 'ID' } else { 'Id' }
	return DockerPs{id: required_string_field(value, name)!}
}

fn state_from_value(value &Value) !DockerState {
	require_object(value)!
	running := required_field(value, 'Running')!
	return DockerState{running: bool_value(&running)!, started_at: (optional_string_field(value, 'StartedAt')!).value}
}

pub fn docker_inspect_from_value(value &Value, mut codec JsonCodec, mut logger Logger) !DockerInspect {
	require_object(value)!
	config_value := required_field(value, 'Config')!
	require_object(&config_value)!
	mut labels := DockerConfigLabels{}
	if field := config_value.object['Labels'] { labels = deserialize_nullable_labels(&field, mut codec, mut logger)! }
	mut env := []string{}
	if field := config_value.object['Env'] { env = string_array(&field)! }
	config := DockerInspectConfig{labels: labels, image_user: (optional_string_field(&config_value, 'User')!).value, env: env}
	mut mounts := ?[]DockerInspectMount(none)
	if field := value.object['Mounts'] {
		if field.kind != .null_ {
			if field.kind != .array { return error('expected mount sequence') }
			mut items := []DockerInspectMount{}
			for entry in &field.array {
				items << DockerInspectMount{source: required_string_field(entry, 'Source')!, destination: required_string_field(entry, 'Destination')!}
			}
			mounts = items
		}
	}
	mut state := ?DockerState(none)
	if field := value.object['State'] {
		if field.kind != .null_ { state = state_from_value(&field)! }
	}
	return DockerInspect{id: required_string_field(value, 'Id')!, config: config, mounts: mounts, state: state}
}

fn mount_from_value(value &Value) !MountDefinition {
	require_object(value)!
	read_only := if field := value.object['read_only'] { bool_value(&field)! } else { false }
	return MountDefinition{source: (optional_string_field(value, 'source')!).value, target: required_string_field(value, 'target')!, mount_type: (optional_string_field(value, 'type')!).value, read_only: read_only}
}

fn build_from_value(value &Value) !DockerComposeServiceBuild {
	require_object(value)!
	return DockerComposeServiceBuild{
		context: (optional_string_field(value, 'context')!).value
		dockerfile: (optional_string_field(value, 'dockerfile')!).value
		target: (optional_string_field(value, 'target')!).value
		args: (optional_string_map(value, 'args')!).value
		additional_contexts: (optional_string_map(value, 'additional_contexts')!).value
	}
}

fn port_from_value(value &Value) !DockerComposeServicePort {
	require_object(value)!
	target := required_field(value, 'target')!
	published := required_field(value, 'published')!
	return DockerComposeServicePort{
		target: deserialize_string_or_int(&target)!
		published: deserialize_string_or_int(&published)!
		mode: (optional_string_field(value, 'mode')!).value
		protocol: (optional_string_field(value, 'protocol')!).value
		host_ip: (optional_string_field(value, 'host_ip')!).value
		app_protocol: (optional_string_field(value, 'app_protocol')!).value
		name: (optional_string_field(value, 'name')!).value
	}
}

fn service_from_value(value &Value, mut codec JsonCodec) !DockerComposeService {
	require_object(value)!
	mut volumes := []MountDefinition{}
	if field := value.object['volumes'] { volumes = deserialize_compose_volumes(&field)! }
	mut ports := []DockerComposeServicePort{}
	if field := value.object['ports'] {
		if field.kind != .array { return error('expected port sequence') }
		for entry in &field.array { ports << port_from_value(entry)! }
	}
	mut labels := ?map[string]string(none)
	if field := value.object['labels'] { labels = (deserialize_labels(&field)!).value }
	mut environment := ?map[string]string(none)
	if field := value.object['environment'] { environment = (deserialize_environment(&field, mut codec)!).value }
	mut build := ?DockerComposeServiceBuild(none)
	if field := value.object['build'] {
		if field.kind != .null_ { build = build_from_value(&field)! }
	}
	command := deserialize_nullable_vec[string]((optional_strings(value, 'command')!).value)
	return DockerComposeService{
		image: (optional_string_field(value, 'image')!).value
		entrypoint: (optional_strings(value, 'entrypoint')!).value
		cap_add: (optional_strings(value, 'cap_add')!).value
		security_opt: (optional_strings(value, 'security_opt')!).value
		labels: labels
		build: build
		privileged: (optional_bool_field(value, 'privileged')!).value
		init: (optional_bool_field(value, 'init')!).value
		volumes: volumes
		env_file: (optional_strings(value, 'env_file')!).value
		ports: ports
		network_mode: (optional_string_field(value, 'network_mode')!).value
		command: command
		environment: environment
	}
}

pub fn docker_compose_config_from_value(value &Value, mut codec JsonCodec) !DockerComposeConfig {
	require_object(value)!
	services_value := required_field(value, 'services')!
	require_object(&services_value)!
	mut services := map[string]DockerComposeService{}
	for key, service in &services_value.object { services[key.clone()] = service_from_value(service, mut codec)! }
	mut volumes := map[string]DockerComposeVolume{}
	if field := value.object['volumes'] { volumes = deserialize_compose_top_level_volumes(&field)! }
	return DockerComposeConfig{name: (optional_string_field(value, 'name')!).value, services: services, volumes: volumes}
}
