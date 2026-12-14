// SPDX-License-Identifier: GPL-3.0-or-later
module agentcontent

import modules.foundation.utilcore

/// A persisted sandbox writable-path grant. Deserializes from either a bare
/// path string (`"/tmp/x"`, a legacy/hand-authored entry with no resolved
/// target) or an object (`{ "requested": "/tmp/x", "resolved": "/tmp/real" }`).
/// Serializes back as a bare string when `resolved` is `None` and as an object
/// otherwise, so hand-authored bare strings round-trip and Zed-written grants
/// are objects.
/// The path used for lexical subtree/coverage/dedup logic: the resolved
/// canonical target when known, otherwise the requested path.
pub fn (value &'a GrantedWritePathContent) canonical_or_requested['a]() &'a PathBuf {
	if value.resolved.is_some() { return value.resolved.borrow() }
	return &value.requested
}

pub fn (value &GrantedWritePathContent) serialize(paths &PathHost) !utilcore.Json {
	if !value.resolved.is_some() { return paths.serialize_path(&value.requested) }
	requested := paths.serialize_path(&value.requested)!
	resolved := paths.serialize_path(value.resolved.borrow())!
	return utilcore.Json{
		kind:       .object
		properties: {
			'requested': requested
			'resolved':  resolved
		}
	}
}

pub fn granted_path_deserialize(value &utilcore.Json, paths &PathHost) !GrantedWritePathContent {
	if value.kind == .string {
		return GrantedWritePathContent{ requested: paths.deserialize_path(value)! }
	}
	if value.kind != .object { return error('expected a path string or a granted-path object') }
	requested := value.properties['requested'] or { return error('missing field `requested`') }
	mut result := GrantedWritePathContent{ requested: paths.deserialize_path(&requested)! }
	if resolved := value.properties['resolved'] {
		if resolved.kind != .null { result.resolved.set(paths.deserialize_path(&resolved)!) }
	}
	return result
}

pub fn granted_path_schema_name() string { return 'GrantedWritePathContent' }

pub fn granted_path_json_schema() utilcore.Json {
	return utilcore.Json{
		kind:       .object
		properties: {
			'oneOf': utilcore.Json{
				kind:  .array
				items: [
					utilcore.Json{
						kind:       .object
						properties: {
							'type': json_string('string')
						}
					},
					utilcore.Json{
						kind:       .object
						properties: {
							'type':       json_string('object')
							'properties': utilcore.Json{
								kind:       .object
								properties: {
									'requested': utilcore.Json{
										kind:       .object
										properties: {
											'type': json_string('string')
										}
									}
									'resolved':  utilcore.Json{
										kind:       .object
										properties: {
											'type': utilcore.Json{
												kind:  .array
												items: [
													json_string('string'),
													json_string('null'),
												]
											}
										}
									}
								}
							}
							'required':   utilcore.Json{ kind: .array, items: [json_string('requested')] }
						}
					},
				]
			}
		}
	}
}

pub struct AllAgentServersSettings implements IClone {
pub mut:
	servers map[string]CustomAgentServerSettings
}

pub fn (value &'a AllAgentServersSettings) deref['a]() &'a map[string]CustomAgentServerSettings {
	return &value.servers
}

pub fn (mut value AllAgentServersSettings) deref_mut() &map[string]CustomAgentServerSettings {
	return &value.servers
}

pub struct CustomAgentServer implements IClone {
pub mut:
	path PathBuf
	args []string
	/// Default: {}
	env map[string]string
	/// The default mode to use for this agent.
	///
	/// Note: Not only all agents support modes.
	///
	/// Default: None
	default_mode Maybe[string]
	/// Default values for session config options.
	///
	/// This is a map from config option ID to the default value for that option.
	///
	/// Default: {}
	default_config_options map[string]AgentConfigOptionValue
	/// Favorited values for session config options.
	///
	/// This is a map from config option ID to a list of favorited value IDs.
	///
	/// Default: {}
	favorite_config_option_values map[string][]string
}

// Used for the ACP extension migration
pub struct RegistryAgentServer implements IClone {
pub mut:
	/// Additional environment variables to pass to the agent.
	///
	/// Default: {}
	env map[string]string
	/// The default mode to use for this agent.
	///
	/// Note: Not only all agents support modes.
	///
	/// Default: None
	default_mode Maybe[string]
	/// Default values for session config options.
	///
	/// This is a map from config option ID to the default value for that option.
	///
	/// Default: {}
	default_config_options map[string]AgentConfigOptionValue
	/// Favorited values for session config options.
	///
	/// This is a map from config option ID to a list of favorited value IDs.
	///
	/// Default: {}
	favorite_config_option_values map[string][]string
}

pub type CustomAgentServerSettings = CustomAgentServer | RegistryAgentServer
