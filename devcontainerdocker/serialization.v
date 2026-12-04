// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainerdocker

fn text_value(text &string) Value { return Value{kind: .string_, text: text.clone()} }
fn boolean_value(value bool) Value { return Value{kind: .boolean, boolean: value} }
fn object_value(value map[string]Value) Value { return Value{kind: .object, object: value} }

fn clone_value_map(values &map[string]Value) map[string]Value {
	mut result := map[string]Value{}
	for key, value in values { result[key.clone()] = value.clone() }
	return result
}

fn strings_value(values &[]string) Value {
	mut items := []Value{}
	for value in values { items << text_value(value) }
	return Value{kind: .array, array: items}
}

fn string_map_value(values &map[string]string) Value {
	mut items := map[string]Value{}
	for key, value in values { items[key.clone()] = text_value(value) }
	return object_value(items)
}

fn optional_text(value ?string) Value {
	if text := value { return text_value(&text) }
	return Value{}
}

fn add_text(mut object map[string]Value, name string, value ?string) {
	if text := value { object[name] = text_value(&text) }
}

fn add_strings(mut object map[string]Value, name string, value ?[]string) {
	if values := value { object[name] = strings_value(&values) }
}

fn add_string_map(mut object map[string]Value, name string, value ?map[string]string) {
	if values := value { object[name] = string_map_value(&values) }
}

pub fn (ps &DockerPs) to_value() Value { return object_value({'Id': text_value(&ps.id)}) }

pub fn (state &DockerState) to_value() Value {
	return object_value({'Running': boolean_value(state.running), 'StartedAt': optional_text(state.started_at)})
}

pub fn (labels &DockerConfigLabels) to_value() Value {
	mut metadata := Value{}
	if entries := labels.metadata {
		mut items := []Value{}
		for entry in &entries { items << object_value(clone_value_map(entry)) }
		metadata = Value{kind: .array, array: items}
	}
	return object_value({'devcontainer.metadata': metadata})
}

pub fn (config &DockerInspectConfig) to_value() Value {
	return object_value({'Labels': config.labels.to_value(), 'User': optional_text(config.image_user), 'Env': strings_value(&config.env)})
}

pub fn (mount &DockerInspectMount) to_value() Value {
	return object_value({'Source': text_value(&mount.source), 'Destination': text_value(&mount.destination)})
}

pub fn (inspect &DockerInspect) to_value() Value {
	mut state := Value{}
	if value := inspect.state { state = value.to_value() }
	mut mounts := Value{}
	if values := inspect.mounts {
		mut items := []Value{}
		for value in &values { items << value.to_value() }
		mounts = Value{kind: .array, array: items}
	}
	return object_value({'Id': text_value(&inspect.id), 'Config': inspect.config.to_value(), 'Mounts': mounts, 'State': state})
}

pub fn (build &DockerComposeServiceBuild) to_value() Value {
	mut object := map[string]Value{}
	add_text(mut object, 'context', build.context)
	add_text(mut object, 'dockerfile', build.dockerfile)
	add_text(mut object, 'target', build.target)
	add_string_map(mut object, 'args', build.args)
	add_string_map(mut object, 'additional_contexts', build.additional_contexts)
	return object_value(object)
}

pub fn (port &DockerComposeServicePort) to_value() Value {
	mut object := {'target': text_value(&port.target), 'published': text_value(&port.published)}
	add_text(mut object, 'mode', port.mode)
	add_text(mut object, 'protocol', port.protocol)
	add_text(mut object, 'host_ip', port.host_ip)
	add_text(mut object, 'app_protocol', port.app_protocol)
	add_text(mut object, 'name', port.name)
	return object_value(object)
}

pub fn (mount &MountDefinition) to_value() Value {
	mut object := {'source': optional_text(mount.source), 'target': text_value(&mount.target), 'type': optional_text(mount.mount_type)}
	if mount.read_only { object['read_only'] = boolean_value(true) }
	return object_value(object)
}

pub fn (service &DockerComposeService) to_value() Value {
	mut object := map[string]Value{}
	add_text(mut object, 'image', service.image)
	add_strings(mut object, 'entrypoint', service.entrypoint)
	add_strings(mut object, 'cap_add', service.cap_add)
	add_strings(mut object, 'security_opt', service.security_opt)
	add_string_map(mut object, 'labels', service.labels)
	if build := service.build { object['build'] = build.to_value() }
	if privileged := service.privileged { object['privileged'] = boolean_value(privileged) }
	if init := service.init { object['init'] = boolean_value(init) }
	if service.volumes.len > 0 {
		mut items := []Value{}
		for mount in &service.volumes { items << mount.to_value() }
		object['volumes'] = Value{kind: .array, array: items}
	}
	add_strings(mut object, 'env_file', service.env_file)
	if service.ports.len > 0 {
		mut items := []Value{}
		for port in &service.ports { items << port.to_value() }
		object['ports'] = Value{kind: .array, array: items}
	}
	add_text(mut object, 'network_mode', service.network_mode)
	if service.command.len > 0 { object['command'] = strings_value(&service.command) }
	add_string_map(mut object, 'environment', service.environment)
	return object_value(object)
}

pub fn (volume &DockerComposeVolume) to_value() Value {
	mut object := map[string]Value{}
	add_text(mut object, 'name', volume.name)
	return object_value(object)
}

pub fn (config &DockerComposeConfig) to_value() Value {
	mut object := map[string]Value{}
	add_text(mut object, 'name', config.name)
	mut services := map[string]Value{}
	for name, service in &config.services { services[name.clone()] = service.to_value() }
	object['services'] = object_value(services)
	mut volumes := map[string]Value{}
	for name, volume in &config.volumes { volumes[name.clone()] = volume.to_value() }
	object['volumes'] = object_value(volumes)
	return object_value(object)
}
