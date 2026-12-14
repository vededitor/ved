// SPDX-License-Identifier: GPL-3.0-or-later
module extensionmanifest

import modules.foundation.relpath
import toml

fn quoted(value string) string {
	return toml.Any(value).to_toml()
}

fn strings_toml(values &[]string) string {
	mut items := []string{}
	for value in *values { items << quoted(value.clone()) }
	return '[' + items.join(', ') + ']'
}

fn paths_toml(paths &[]relpath.RelPathBuf) string {
	mut items := []string{}
	for path in *paths { items << quoted(path.text()) }
	return '[' + items.join(', ') + ']'
}

// Encode the live manifest so defaults discovered during compilation survive
// packaging, including extensions originally loaded from extension.json.
pub fn (m &ExtensionManifest) to_toml() !string {
	mut lines := [
		'id = ' + quoted(m.id.text()),
		'name = ' + quoted(m.name.clone()),
		'version = ' + quoted(m.version.text()),
		'schema_version = ' + m.schema_version.str(),
		'authors = ' + strings_toml(&m.authors),
	]
	if description := m.description { lines << 'description = ' + quoted(description.clone()) }
	if repository := m.repository { lines << 'repository = ' + quoted(repository.clone()) }
	if m.themes.len > 0 { lines << 'themes = ' + paths_toml(&m.themes) }
	if m.icon_themes.len > 0 { lines << 'icon_themes = ' + paths_toml(&m.icon_themes) }
	if m.languages.len > 0 { lines << 'languages = ' + paths_toml(&m.languages) }
	if m.snippets != none {
		if m.snippets.single {
			if m.snippets.paths_list.len != 1 { return error('expected a single snippet path') }
			lines << 'snippets = ' + quoted(m.snippets.paths_list[0].clone())
		} else {
			lines << 'snippets = ' + strings_toml(&m.snippets.paths_list)
		}
	}
	if m.capabilities.len > 0 {
		mut values := []string{}
		for i in 0 .. m.capabilities.len {
			capability := &m.capabilities[i]
			match capability {
				OtherCapability { values << capability.configuration.clone() }
				ProcessExec {
					if capability.matcher is ProcessRule {
						values << '{ kind = "process:exec", command = ' + quoted(capability.matcher.command.clone()) +
							', args = ' + strings_toml(&capability.matcher.args) + ' }'
					} else {
						return error('cannot serialize a custom process matcher')
					}
				}
			}
		}
		lines << 'capabilities = [' + values.join(', ') + ']'
	}
	if m.lib.kind != none || m.lib.version != none {
		lines << '[lib]'
		if m.lib.kind != none { lines << 'kind = "Rust"' }
		if version := m.lib.version { lines << 'version = ' + quoted(version.clone()) }
	}
	for name, entry in m.grammars {
		lines << '[grammars.' + quoted(name.clone()) + ']'
		lines << 'repository = ' + quoted(entry.repository.clone())
		lines << 'rev = ' + quoted(entry.rev.clone())
		if path := entry.path { lines << 'path = ' + quoted(path.clone()) }
	}
	for name, entry in m.language_servers {
		lines << '[language_servers.' + quoted(name.clone()) + ']'
		if language := entry.language { lines << 'language = ' + quoted(language.clone()) }
		lines << 'languages = ' + strings_toml(&entry.languages_list)
		lines << 'opt_in_languages = ' + strings_toml(&entry.opt_in_values)
		if kinds := entry.code_action_kinds { lines << 'code_action_kinds = ' + strings_toml(&kinds) }
		for key, value in entry.language_ids {
			lines << 'language_ids.' + quoted(key.clone()) + ' = ' + quoted(value.clone())
		}
	}
	for name, _ in m.context_servers { lines << '[context_servers.' + quoted(name.clone()) + ']' }
	for name, entry in m.slash_commands {
		lines << '[slash_commands.' + quoted(name.clone()) + ']'
		lines << 'description = ' + quoted(entry.description.clone())
		lines << 'requires_argument = ' + entry.requires_argument.str()
	}
	for name, entry in m.debug_adapters {
		lines << '[debug_adapters.' + quoted(name.clone()) + ']'
		if entry.schema_path != none { lines << 'schema_path = ' + quoted(entry.schema_path.text()) }
	}
	for name, _ in m.debug_locators { lines << '[debug_locators.' + quoted(name.clone()) + ']' }
	for name, entry in m.language_model_providers {
		lines << '[language_model_providers.' + quoted(name.clone()) + ']'
		lines << 'name = ' + quoted(entry.name.clone())
		if icon := entry.icon { lines << 'icon = ' + quoted(icon.clone()) }
	}
	return lines.join('\n') + '\n'
}
