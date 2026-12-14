// SPDX-License-Identifier: GPL-3.0-or-later
module contextservermodal

import json2
import sync.arc

pub struct LocalInput implements IClone {
pub:
	id string
	command ContextServerCommand
}
pub struct HttpInput implements IClone {
pub:
	id string
	url string
	headers map[string]string
	oauth ?OAuthClientSettings
}

pub fn context_server_input(existing ?LocalInput) string {
	mut name := 'some-mcp-server'
	mut command := ''
	mut args := '[]'
	mut env := '{}'
	if value := existing {
		name = value.id.clone()
		command = json2.encode(value.command.path)
		args = json2.encode(value.command.args)
		env = json2.encode(value.command.env)
	}
	return '{\n  /// Configure an MCP server that runs locally via stdin/stdout\n  ///\n  /// The name of your MCP server\n  "${name}": {\n    /// The command which runs the MCP server\n    "command": ${command},\n    /// The arguments to pass to the MCP server\n    "args": ${args},\n    /// The environment variables to set\n    "env": ${env}\n  }\n}'
}

pub fn context_server_http_input(existing ?HttpInput) string {
	mut name := 'some-remote-server'
	mut url := 'https://example.com/mcp'
	mut headers := '// "Authorization": "Bearer <token>"'
	mut oauth_text := '\n    /// Uncomment to use a pre-registered OAuth client. You can include the client secret here as well, otherwise it will be prompted interactively and saved in the system keychain.\n    // "oauth": {\n    //   "client_id": "your-client-id",\n    // },'
	if value := existing {
		name = value.id.clone()
		url = value.url.clone()
		if value.headers.len > 0 {
			pretty := json2.encode(value.headers, prettify: true)
			lines := pretty.split('\n')
			mut inside := ''
			if lines.len > 1 { for line in lines[1..lines.len - 1] { inside += '  ${line}' } }
			else { inside = pretty.clone() }
			headers = inside
		}
		if oauth := value.oauth {
			mut lines := ['\n    "oauth": {', '      "client_id": ${json2.encode(oauth.client_id)},']
			if secret := oauth.client_secret { lines << '      "client_secret": ${json2.encode(secret)}' }
			else { lines << '      /// Optional client secret for confidential clients\n      // "client_secret": "your-client-secret"' }
			lines << '    },'
			oauth_text = lines.join('\n')
		}
	}
	return '{\n  /// Configure an MCP server that you connect to over HTTP\n  ///\n  /// The name of your remote MCP server\n  "${name}": {\n    /// The URL of the remote MCP server\n    "url": "${url}",${oauth_text}\n    "headers": {\n     /// Any headers to send along\n     ${headers}\n    }\n  }\n}'
}

// serde_json_lenient accepts comments and trailing commas. Preserve normal JSON
// type validation by removing just these extensions before using the JSON parser.
pub fn parse_jsonc(text &string) !json2.Any {
	mut clean := []u8{ cap: text.len }
	mut index := 0
	mut quoted := false
	mut escaped := false
	for index < text.len {
		c := (*text)[index]
		if quoted {
			clean << c
			if escaped { escaped = false } else if c == `\\` { escaped = true } else if c == `"` { quoted = false }
			index++
			continue
		}
		if c == `"` { quoted = true; clean << c; index++; continue }
		if c == `/` && index + 1 < text.len && (*text)[index + 1] == `/` {
			index += 2
			for index < text.len && (*text)[index] != `\n` { index++ }
			clean << ` `
			continue
		}
		if c == `/` && index + 1 < text.len && (*text)[index + 1] == `*` {
			index += 2
			for index + 1 < text.len && !((*text)[index] == `*` && (*text)[index + 1] == `/`) { index++ }
			if index + 1 >= text.len { return error('Unterminated JSON comment') }
			index += 2
			clean << ` `
			continue
		}
		clean << c
		index++
	}
	mut result := []u8{ cap: clean.len }
	quoted = false
	escaped = false
	for i, c in clean {
		if quoted {
			result << c
			if escaped { escaped = false } else if c == `\\` { escaped = true } else if c == `"` { quoted = false }
			continue
		}
		if c == `"` { quoted = true }
		if c == `,` {
			mut next := i + 1
			for next < clean.len && clean[next] in [` `, `\t`, `\r`, `\n`] { next++ }
			if next < clean.len && clean[next] in [`}`, `]`] { continue }
		}
		result << c
	}
	return json2.parse(result.bytestr(), strict: true)
}

fn object(value &json2.Any) !map[string]json2.Any {
	if value is map[string]json2.Any { return value.clone() }
	return error('Expected object')
}
fn required_string(values &map[string]json2.Any, key string) !string {
	if key !in values { return error('Missing required field `${key}`') }
	value := values[key] or { return error('Missing JSON field') }
	if value is string { return value.clone() }
	return error('Expected string for `${key}`')
}
fn string_map(value &json2.Any) !map[string]string {
	values := object(value)!
	mut result := map[string]string{}
	for key, entry in values {
		if entry is string { result[key] = entry.clone() } else { return error('Expected string in map') }
	}
	return result
}
pub fn parse_input(text &string) !LocalInput {
	value := parse_jsonc(text)!
	outer := object(&value)!
	if outer.len != 1 { return error('Expected exactly one key-value pair') }
	for name, item in outer {
		fields := object(&item)!
		path := required_string(&fields, 'command')!
		mut args := []string{}
		if 'args' in fields {
			items := fields['args'] or { return error('Missing JSON field') }
			if items is []json2.Any {
				for arg in items { if arg is string { args << arg.clone() } else { return error('Expected string argument') } }
			} else { return error('Expected args array') }
		}
		mut env := map[string]string{}
		if 'env' in fields {
			entry := fields['env'] or { return error('Missing JSON field') }
			if entry !is json2.Null { env = string_map(&entry)! }
		}
		return LocalInput{ id: name.clone(), command: ContextServerCommand{ path: path, args: args, env: env } }
	}
	return error('Expected exactly one key-value pair')
}
pub fn parse_http_input(text &string) !HttpInput {
	value := parse_jsonc(text)!
	outer := object(&value)!
	if outer.len != 1 { return error('Expected exactly one context server configuration') }
	for name, item in outer {
		fields := object(&item)!
		url := required_string(&fields, 'url')!
		mut headers := map[string]string{}
		if 'headers' in fields { entry := fields['headers'] or { return error('Missing JSON field') }; headers = string_map(&entry)! }
		mut oauth := ?OAuthClientSettings(none)
		if 'oauth' in fields {
			entry := fields['oauth'] or { return error('Missing JSON field') }
			if entry !is json2.Null {
				settings := object(&entry)!
				id := required_string(&settings, 'client_id')!
				mut secret := ?string(none)
				if 'client_secret' in settings {
					secret_value := settings['client_secret'] or { return error('Missing JSON field') }
					if secret_value is string { secret = secret_value.clone() } else if secret_value !is json2.Null { return error('Expected string for `client_secret`') }
				}
				oauth = OAuthClientSettings{ client_id: id, client_secret: secret }
			}
		}
		return HttpInput{ id: name.clone(), url: url, headers: headers, oauth: oauth }
	}
	return error('Expected exactly one context server configuration')
}

pub fn (source &ConfigurationSource) has_configuration_options() bool { return source.kind != .extension || source.editor.len > 0 }
pub fn create_editor(json string, language string, mut host Host) arc.Arc[Resource] {
	return host.new_editor(json, EditorOptions{ auto_height: true, minimum_lines: 4, maximum_lines: 16, language: language })
}
pub fn source_from_target(target ConfigurationTarget, jsonc_language string, mut host Host) ConfigurationSource {
	match target.kind {
		.existing {
			text := context_server_input(LocalInput{ id: target.id, command: target.command })
			return ConfigurationSource{ kind: .existing, server_type: .local, editor: [create_editor(text, jsonc_language, mut host)] }
		}
		.existing_http {
			text := context_server_http_input(HttpInput{ id: target.id, url: target.url, headers: target.headers, oauth: target.oauth })
			return ConfigurationSource{ kind: .existing, server_type: .remote, editor: [create_editor(text, jsonc_language, mut host)] }
		}
		.extension {
			mut editors := []arc.Arc[Resource]{}
			mut validators := []arc.Arc[Resource]{}
			mut instructions := ?string(none)
			if installation := target.installation {
				if validator := host.compile_schema(&installation.settings_schema) { validators << validator }
				else { host.log_error('Failed to load JSON schema for context server settings: ${err}') }
				instructions = installation.installation_instructions
				editors << create_editor(installation.default_settings, jsonc_language, mut host)
			}
			return ConfigurationSource{ kind: .extension, id: target.id, repository_url: target.repository_url, installation_instructions: instructions, editor: editors, settings_validator: validators }
		}
	}
}
pub fn (source &ConfigurationSource) output(mut host Host) !ServerOutput {
	if source.editor.len == 0 { return error('No output available') }
	text := host.editor_text(source.editor[0].get())
	if source.kind == .extension {
		value := parse_jsonc(&text)!
		encoded := value.json_str()
		if source.settings_validator.len > 0 { host.validate_schema(source.settings_validator[0].get(), &encoded)! }
		return ServerOutput{ id: source.id.clone(), settings: ContextServerSettings{ kind: .extension, extension_json: encoded } }
	}
	if source.server_type == .remote {
		value := parse_http_input(&text)!
		return ServerOutput{ id: value.id, settings: ContextServerSettings{ kind: .http, url: value.url, headers: value.headers, oauth: value.oauth } }
	}
	value := parse_input(&text)!
	return ServerOutput{ id: value.id, settings: ContextServerSettings{ kind: .stdio, command: value.command } }
}
