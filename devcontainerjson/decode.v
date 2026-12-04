// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainerjson

import json2
import log

pub fn clone_json(value &json2.Any) json2.Any {
	match value {
		string { return json2.Any(value.clone()) }
		[]json2.Any {
			mut out := []json2.Any{}
			for item in value { out << clone_json(&item) }
			return json2.Any(out)
		}
		map[string]json2.Any {
			mut out := map[string]json2.Any{}
			for key, item in value { out[key] = clone_json(&item) }
			return json2.Any(out)
		}
		else { return *value }
	}
}

fn decode_as[T](value &json2.Any) !T {
	return json2.decode_any[T](clone_json(value), strict: true)!
}

fn string_value(value &json2.Any) !string {
	if value is string { return value.clone() }
	return error('expected string')
}

fn string_array(value &json2.Any) ![]string {
	if value is []json2.Any {
		mut result := []string{}
		for item in value { result << string_value(&item)! }
		return result
	}
	return error('expected array of strings')
}

// JSON-with-comments accepts comments and trailing commas, while preserving
// ordinary JSON's string/number/key syntax. This is the serde_json_lenient
// boundary; JSON5-only syntax is deliberately not enabled.
fn clean_jsonc(text &string) !string {
	mut bytes := text.bytes()
	mut in_string := false
	mut i := 0
	for i < bytes.len {
		if in_string {
			if bytes[i] == `\\` {
				i += 2
				continue
			}
			if bytes[i] == `"` { in_string = false }
			i++
			continue
		}
		if bytes[i] == `"` {
			in_string = true
			i++
			continue
		}
		if bytes[i] == `/` && i + 1 < bytes.len && bytes[i + 1] == `/` {
			bytes[i] = ` `
			bytes[i + 1] = ` `
			i += 2
			for i < bytes.len && bytes[i] != `\n` {
				bytes[i] = ` `
				i++
			}
			continue
		}
		if bytes[i] == `/` && i + 1 < bytes.len && bytes[i + 1] == `*` {
			bytes[i] = ` `
			bytes[i + 1] = ` `
			i += 2
			mut closed := false
			for i < bytes.len {
				if i + 1 < bytes.len && bytes[i] == `*` && bytes[i + 1] == `/` {
					bytes[i] = ` `
					bytes[i + 1] = ` `
					i += 2
					closed = true
					break
				}
				if bytes[i] !in [`\n`, `\r`] { bytes[i] = ` ` }
				i++
			}
			if !closed { return error('unclosed JSON comment') }
			continue
		}
		i++
	}
	in_string = false
	i = 0
	for i < bytes.len {
		if in_string {
			if bytes[i] == `\\` {
				i += 2
				continue
			}
			if bytes[i] == `"` { in_string = false }
			i++
			continue
		}
		if bytes[i] == `"` { in_string = true }
		if bytes[i] == `,` {
			mut next := i + 1
			for next < bytes.len && bytes[next] in [` `, `\t`, `\n`, `\r`] { next++ }
			mut prev := i - 1
			for prev >= 0 && bytes[prev] in [` `, `\t`, `\n`, `\r`] { prev-- }
			if prev >= 0 && bytes[prev] !in [`[`, `{`, `,`, `:`] && next < bytes.len && bytes[next] in [
				`}`,
				`]`,
			] {
				bytes[i] = ` `
			}
		}
		i++
	}
	return bytes.bytestr()
}

pub fn deserialize_devcontainer_json_to_value(text &string) !json2.Any {
	cleaned := clean_jsonc(text) or {
		log.error('Unable to deserialize json values: ${err}')
		return error('DevContainerParseFailed')
	}
	return json2.parse(cleaned, strict: true) or {
		log.error('Unable to deserialize json values: ${err}')
		return error('DevContainerParseFailed')
	}
}

pub fn deserialize_devcontainer_json_from_value(value json2.Any) !DevContainer {
	return parse_config(&value) or {
		log.error('Unable to deserialize devcontainer from json values: ${err}')
		return error('DevContainerParseFailed')
	}
}

pub fn deserialize_devcontainer_json(text &string) !DevContainer {
	return deserialize_devcontainer_json_from_value(deserialize_devcontainer_json_to_value(text)!)!
}

pub fn deserialize_mount_definition(value &json2.Any) !MountDefinition {
	if value is string { return MountDefinition.parse(value)! }
	if value is map[string]json2.Any {
		mut out := MountDefinition{}
		target := value['target'] or { return error('missing mount target') }
		out.target = string_value(&target)!
		if v := value['source'] {
			if v !is json2.Null { out.source = string_value(&v)! }
		}
		if v := value['type'] {
			if v !is json2.Null { out.mount_type = string_value(&v)! }
		}
		if v := value['read_only'] { out.read_only = decode_as[bool](&v)! }
		return out
	}
	return error('expected mount object or string')
}

pub fn deserialize_mount_definitions(value &json2.Any) ![]MountDefinition {
	if value is []json2.Any {
		mut out := []MountDefinition{}
		for item in value { out << deserialize_mount_definition(&item)! }
		return out
	}
	return error('expected mount array')
}

pub fn normalize_port(value &json2.Any) !string {
	if value is string {
		return if value.contains(':') { value.clone() } else { '${value}:${value}' }
	}
	n := decode_as[u32](value)!
	return '${n}:${n}'
}

pub fn deserialize_app_port(value &json2.Any) ![]string {
	if value is []json2.Any {
		mut out := []string{}
		for item in value { out << normalize_port(&item)! }
		return out
	}
	return [normalize_port(value)!]
}

pub fn deserialize_string_or_array(value &json2.Any) ![]string {
	if value is string { return [value.clone()] }
	return string_array(value)!
}

// Custom deserializer that parses the entire customizations object as a
// JSON value first, then extracts the zed portion. This avoids the source
// serde_json_lenient ignore_value codepath's trailing-comma bug in skipped values.
pub fn ZedCustomizationsWrapper.deserialize(value &json2.Any) !ZedCustomizationsWrapper {
	mut result := ZedCustomizationsWrapper{}
	if value is map[string]json2.Any {
		if zed := value['zed'] { result.zed = decode_as[ZedCustomization](&zed)! }
	}
	return result
}

fn parse_build(value &json2.Any) !ContainerBuild {
	if value is map[string]json2.Any {
		dockerfile := value['dockerfile'] or { return error('missing build.dockerfile') }
		mut result := ContainerBuild{ dockerfile: string_value(&dockerfile)! }
		if v := value['context'] {
			if v !is json2.Null { result.context = string_value(&v)! }
		}
		if v := value['args'] {
			if v !is json2.Null { result.args = decode_as[map[string]string](&v)! }
		}
		if v := value['options'] {
			if v !is json2.Null { result.options = string_array(&v)! }
		}
		if v := value['target'] {
			if v !is json2.Null { result.target = string_value(&v)! }
		}
		if v := value['cacheFrom'] { result.cache_from = deserialize_string_or_array(&v)! }
		return result
	}
	return error('expected build object')
}

fn parse_port_attributes(value &json2.Any) !PortAttributes {
	if value is map[string]json2.Any {
		mut result := PortAttributes{}
		if v := value['label'] {
			if v !is json2.Null { result.label = string_value(&v)! }
		}
		if v := value['onAutoForward'] {
			result.on_auto_forward = match string_value(&v)! {
				'notify' { .notify }
				'openBrowser' { .open_browser }
				'openBrowserOnce' { .open_browser_once }
				'openPreview' { .open_preview }
				'silent' { .silent }
				'ignore' { .ignore }
				else { return error('invalid onAutoForward') }
			}
		}
		if v := value['elevateIfNeeded'] { result.elevate_if_needed = decode_as[bool](&v)! }
		if v := value['requireLocalPort'] { result.require_local_port = decode_as[bool](&v)! }
		if v := value['protocol'] {
			if v !is json2.Null {
				result.protocol = match string_value(&v)! {
					'http' { PortAttributeProtocol.http }
					'https' { PortAttributeProtocol.https }
					else { return error('invalid protocol') }
				}
			}
		}
		return result
	}
	return error('expected port attributes')
}

fn parse_forward_ports(value &json2.Any) ![]ForwardPort {
	if value is []json2.Any {
		mut out := []ForwardPort{}
		for item in value {
			if item is string {
				out << ForwardPort(item.clone())
			} else {
				out << ForwardPort(decode_as[u16](&item)!)
			}
		}
		return out
	}
	return error('expected forwardPorts array')
}

fn parse_features(value &json2.Any) !map[string]FeatureOptions {
	if value is map[string]json2.Any {
		mut out := map[string]FeatureOptions{}
		for name, item in value {
			match item {
				bool { out[name] = FeatureOptions(item) }
				string { out[name] = FeatureOptions(item.clone()) }
				map[string]json2.Any {
					mut fields := map[string]json2.Any{}
					for k, v in item { fields[k] = clone_json(&v) }
					out[name] = FeatureOptions(fields)
				}
				else { return error('invalid feature options') }
			}
			continue
		}
		return out.clone()
	}
	return error('expected features object')
}

fn parse_config(value &json2.Any) !DevContainer {
	if value !is map[string]json2.Any { return error('expected devcontainer object') }
	mut result := DevContainer{}
	if v := value['image'] {
		if v !is json2.Null { result.image = decode_as[string](&v)! }
	}
	if v := value['name'] {
		if v !is json2.Null { result.name = decode_as[string](&v)! }
	}
	if v := value['remoteUser'] {
		if v !is json2.Null { result.remote_user = decode_as[string](&v)! }
	}
	if v := value['containerEnv'] {
		if v !is json2.Null { result.container_env = decode_as[map[string]string](&v)! }
	}
	if v := value['remoteEnv'] {
		if v !is json2.Null { result.remote_env = decode_as[map[string]string](&v)! }
	}
	if v := value['containerUser'] {
		if v !is json2.Null { result.container_user = decode_as[string](&v)! }
	}
	if v := value['updateRemoteUserUID'] {
		if v !is json2.Null { result.update_remote_user_uid = decode_as[bool](&v)! }
	}
	if v := value['overrideCommand'] {
		if v !is json2.Null { result.override_command_value = decode_as[bool](&v)! }
	}
	if v := value['init'] {
		if v !is json2.Null { result.init = decode_as[bool](&v)! }
	}
	if v := value['privileged'] {
		if v !is json2.Null { result.privileged = decode_as[bool](&v)! }
	}
	if v := value['capAdd'] {
		if v !is json2.Null { result.cap_add = decode_as[[]string](&v)! }
	}
	if v := value['securityOpt'] {
		if v !is json2.Null { result.security_opt = decode_as[[]string](&v)! }
	}
	if v := value['overrideFeatureInstallOrder'] {
		if v !is json2.Null { result.override_feature_install_order = decode_as[[]string](&v)! }
	}
	if v := value['workspaceFolder'] {
		if v !is json2.Null { result.workspace_folder = decode_as[string](&v)! }
	}
	if v := value['runArgs'] {
		if v !is json2.Null { result.run_args = decode_as[[]string](&v)! }
	}
	if v := value['service'] {
		if v !is json2.Null { result.service = decode_as[string](&v)! }
	}
	if v := value['runServices'] {
		if v !is json2.Null { result.run_services = decode_as[[]string](&v)! }
	}
	if v := value['hostRequirements'] {
		if v !is json2.Null { result.host_requirements = decode_as[HostRequirements](&v)! }
	}
	if v := value['forwardPorts'] {
		if v !is json2.Null { result.forward_ports = parse_forward_ports(&v)! }
	}
	if v := value['mounts'] { result.mounts = deserialize_mount_definitions(&v)! }
	if v := value['workspaceMount'] { result.workspace_mount = deserialize_mount_definition(&v)! }
	if v := value['appPort'] { result.app_port = deserialize_app_port(&v)! }
	if v := value['dockerComposeFile'] {
		result.docker_compose_file = deserialize_string_or_array(&v)!
	}
	if v := value['features'] {
		if v !is json2.Null { result.features = parse_features(&v)! }
	}
	if v := value['build'] {
		if v !is json2.Null { result.build = parse_build(&v)! }
	}
	if v := value['customizations'] {
		if v !is json2.Null { result.customizations = ZedCustomizationsWrapper.deserialize(&v)! }
	}
	if v := value['otherPortsAttributes'] {
		if v !is json2.Null { result.other_ports_attributes = parse_port_attributes(&v)! }
	}
	if v := value['initializeCommand'] {
		if v !is json2.Null { result.initialize_command = LifecycleScript.deserialize(&v)! }
	}
	if v := value['onCreateCommand'] {
		if v !is json2.Null { result.on_create_command = LifecycleScript.deserialize(&v)! }
	}
	if v := value['updateContentCommand'] {
		if v !is json2.Null { result.update_content_command = LifecycleScript.deserialize(&v)! }
	}
	if v := value['postCreateCommand'] {
		if v !is json2.Null { result.post_create_command = LifecycleScript.deserialize(&v)! }
	}
	if v := value['postStartCommand'] {
		if v !is json2.Null { result.post_start_command = LifecycleScript.deserialize(&v)! }
	}
	if v := value['postAttachCommand'] {
		if v !is json2.Null { result.post_attach_command = LifecycleScript.deserialize(&v)! }
	}
	if attrs := value['portsAttributes'] {
		if attrs !is json2.Null {
			if attrs !is map[string]json2.Any { return error('expected portsAttributes object') }
			mut parsed := map[string]PortAttributes{}
			for key, item in attrs { parsed[key] = parse_port_attributes(&item)! }
			result.ports_attributes = parsed
		}
	}
	if v := value['userEnvProbe'] {
		if v !is json2.Null {
			result.user_env_probe = match string_value(&v)! {
				'none' { UserEnvProbe.none }
				'interactiveShell' { UserEnvProbe.interactive_shell }
				'loginShell' { UserEnvProbe.login_shell }
				'loginInteractiveShell' { UserEnvProbe.login_interactive_shell }
				else { return error('invalid userEnvProbe') }
			}
		}
	}
	if v := value['shutdownAction'] {
		if v !is json2.Null {
			result.shutdown_action = match string_value(&v)! {
				'none' { ShutdownAction.none }
				'stopContainer' { ShutdownAction.stop_container }
				'stopCompose' { ShutdownAction.stop_compose }
				else { return error('invalid shutdownAction') }
			}
		}
	}
	if v := value['waitFor'] {
		if v !is json2.Null {
			result.wait_for = match string_value(&v)! {
				'initializeCommand' { LifecycleCommand.initialize_command }
				'onCreateCommand' { LifecycleCommand.on_create_command }
				'updateContentCommand' { LifecycleCommand.update_content_command }
				'postCreateCommand' { LifecycleCommand.post_create_command }
				'postStartCommand' { LifecycleCommand.post_start_command }
				else { return error('invalid waitFor') }
			}
		}
	}
	return result
}
