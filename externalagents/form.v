// SPDX-License-Identifier: GPL-3.0-or-later
module externalagents

import encoding.utf8

pub fn get_agent_server_store(settings &SettingsWindow, mut host Host) ?Entity {
	mut project := host.active_project(&settings.entity) or { return none }
	defer { project.drop() }
	return host.project_agent_store(&project)
}

pub fn collect_agents(store &Entity, mut host Host) []AgentRow {
	mut agents := []AgentRow{}
	ids := host.external_agents(store)
	for ix in 0 .. ids.len {
		id := &ids[ix]
		display_name := host.agent_display_name(store, id) or { id.text() }
		sort_key := host.unicode_lowercase(display_name.clone())
		agents << AgentRow{
			id:           id.clone()
			icon:         host.agent_icon(store, id)
			display_name: display_name
			sort_key:     sort_key
			source:       host.agent_source(store, id) or { ExternalAgentSource.custom }
		}
	}
	agents.sort_with_compare(fn (a &AgentRow, b &AgentRow) int {
		return if a.sort_key < b.sort_key {
			-1
		} else if a.sort_key > b.sort_key {
			1
		} else {
			0
		}
	})
	return agents
}

/// Reads the raw, user-configured settings for a custom agent so the edit form
/// can be pre-filled. Reading the parsed settings (rather than the resolved
/// runtime server) keeps this resilient to malformed `settings.json`: the
/// settings layer drops individual bad fields instead of failing.
pub fn custom_agent_settings(id &AgentId, mut host Host) ?CustomAgentServerSettings {
	settings := host.user_settings() or { return none }
	if !settings.has_agent_servers { return none }
	value := settings.agent_servers[id.text()] or { return none }
	return value.clone()
}

pub fn remove_agent(id &AgentId, source ExternalAgentSource, mut host Host) {
	host.update_settings_file(host.global_fs(), SettingsEdit{ kind: .remove, id: id.clone(), source: source })
}

pub fn (edit &SettingsEdit) apply(mut settings SettingsFile) {
	id := edit.id.text()
	if edit.kind == .remove {
		if !settings.has_agent_servers { return }
		// Only remove the entry if it still matches the source we rendered, so a
		// stale row can't clobber an entry that was changed in the meantime.
		if entry := settings.agent_servers[id] {
			if entry.source == edit.source { settings.agent_servers.delete(id) }
		}
		return
	}
	settings.has_agent_servers = true
	if original := edit.original_id {
		if original.text() != id { settings.agent_servers.delete(original.text()) }
	}
	settings.agent_servers[id] = edit.content.clone()
}

// === Custom external agent add/edit form ===

pub fn new_custom_agent_form(existing ?ExistingAgent, mut host Host) CustomAgentForm {
	mut original_id := ?AgentId(none)
	mut name_initial := ?string(none)
	mut command_initial := ?string(none)
	mut args_initial := ?string(none)
	mut env := []KeyValueRow{}
	mut default_mode := ?string(none)
	mut default_config_options := map[string]AgentConfigOptionValue{}
	mut favorites := map[string][]string{}
	// Pre-fill from the raw settings so invalid values typed directly into
	// settings.json still load into the form for correction.
	if value := existing {
		original_id = value.id.clone()
		name_initial = value.id.text()
		settings := &value.settings
		if settings.source == .custom {
			command_initial = settings.path.clone()
			if settings.args.len > 0 {
				args := settings.args.clone()
				args_initial = args.join(' ')
			}
		}
		pairs := sorted_pairs(&settings.env)
		for ix in 0 .. pairs.len {
			pair := &pairs[ix]
			env << new_kv_row(pair.key.clone(), pair.value.clone(), mut host)
		}
		default_mode = settings.default_mode
		default_config_options = settings.default_config_options.clone()
		favorites = settings.favorite_config_option_values.clone()
	}
	return CustomAgentForm{
		original_id:                   original_id
		name:                          new_input('my-agent', name_initial, mut host)
		command:                       new_input('/path/to/agent', command_initial, mut host)
		args:                          new_input('--flag value', args_initial, mut host)
		env:                           env
		default_mode:                  default_mode
		default_config_options:        default_config_options
		favorite_config_option_values: favorites
		cancel_focus_handle:           host.new_focus()
		save_focus_handle:             host.new_focus()
	}
}

pub fn sorted_pairs(values &map[string]string) []KeyValue {
	mut pairs := []KeyValue{}
	for key, value in values { pairs << KeyValue{ key: key.clone(), value: value.clone() } }
	pairs.sort(a.key < b.key)
	return pairs
}

pub fn new_input(placeholder string, initial ?string, mut host Host) Entity {
	editor := host.new_single_line_editor()
	host.set_placeholder(&editor, placeholder)
	if value := initial { host.set_text(&editor, value.clone()) }
	return editor
}

pub fn new_kv_row(key ?string, value ?string, mut host Host) KeyValueRow {
	return KeyValueRow{ key: new_input('Key', key, mut host), value: new_input('Value', value, mut host) }
}

/// Creates the form state and pushes the form sub-page onto the stack.
pub fn open_custom_agent_form(mut settings SettingsWindow, existing ?ExistingAgent, mut host Host) {
	is_edit := existing != none
	settings.custom_agent_form = [new_custom_agent_form(existing, mut host)]
	host.push_dynamic_sub_page(DynamicPage{
		title:       if is_edit { 'Configure External Agent' } else { 'Add Custom Agent' }
		section:     'Agent Configuration'
		setting_key: 'agent_servers'
		is_root:     false
	})
}

pub fn save_custom_agent_form(mut settings SettingsWindow, mut host Host) {
	if settings.custom_agent_form.len == 0 { return }
	built := build_settings_from_form(&settings.custom_agent_form[0], mut host) or {
		if settings.custom_agent_form.len > 0 { settings.custom_agent_form[0].error = err.msg() }
		host.notify()
		return
	}
	// Reject names that would collide with a *different* existing agent. This
	// covers both adding a new agent and renaming an existing one.
	mut collides := false
	if mut store := get_agent_server_store(&settings, mut host) {
		ids := host.external_agents(&store)
		collides = name_collides_with_other_agent(&built.id, built.original_owner(), &ids)
		store.drop()
	}
	if collides {
		if settings.custom_agent_form.len > 0 {
			settings.custom_agent_form[0].error = 'An agent named "${built.id.text()}" already exists.'
		}
		host.notify()
		return
	}
	host.update_settings_file(host.global_fs(), SettingsEdit{
		kind:        .save
		id:          built.id.clone()
		original_id: built.original_owner()
		content:     built.content.clone()
	})
	settings.custom_agent_form = []CustomAgentForm{}
	host.pop_sub_page()
}

pub fn build_settings_from_form(form &CustomAgentForm, mut host Host) !BuiltSettings {
	return build_settings_from_values(CustomAgentFormValues{
		original_id:                   form.original_owner()
		name:                          host.editor_text(&form.name)
		command:                       host.editor_text(&form.command)
		args:                          host.editor_text(&form.args)
		env:                           read_kv(&form.env, mut host)
		default_mode:                  form.mode_value()
		default_config_options:        form.default_config_options.clone()
		favorite_config_option_values: form.favorite_config_option_values.clone()
	})
}

pub fn read_kv(rows &[]KeyValueRow, mut host Host) []KeyValue {
	mut values := []KeyValue{}
	for ix in 0 .. rows.len {
		row := &(*rows)[ix]
		values << KeyValue{ key: host.editor_text(&row.key), value: host.editor_text(&row.value) }
	}
	return values
}

// Rust's str::trim and split_whitespace use Unicode White_Space, including NBSP.
fn trim_unicode(value string) string {
	runes := value.runes()
	mut start := 0
	mut end := runes.len
	for start < end && utf8.is_space(runes[start]) { start++ }
	for end > start && utf8.is_space(runes[end - 1]) { end-- }
	return runes[start..end].string()
}

fn split_whitespace(value string) []string {
	mut result := []string{}
	mut word := []rune{}
	for r in value.runes() {
		if utf8.is_space(r) {
			if word.len > 0 {
				result << word.string()
				word = []rune{}
			}
		} else {
			word << r
		}
	}
	if word.len > 0 { result << word.string() }
	return result
}

pub fn build_settings_from_values(values CustomAgentFormValues) !BuiltSettings {
	name := trim_unicode(values.name)
	if name.len == 0 { return error('Agent name is required.') }
	command := trim_unicode(values.command)
	if command.len == 0 { return error('Command is required.') }
	args := split_whitespace(values.args)
	env := collect_kv(&values.env, 'environment variable')!
	return BuiltSettings{
		id:          agent_id(name)
		original_id: values.original_owner()
		content:     CustomAgentServerSettings{
			source:                        .custom
			path:                          command
			args:                          args
			env:                           env
			default_mode:                  values.mode_value()
			default_config_options:        values.default_config_options.clone()
			favorite_config_option_values: values.favorite_config_option_values.clone()
		}
	}
}

/// Returns whether saving under `id` would overwrite a *different* existing
/// agent. Editing an agent in place (`id == original_id`) is allowed.
pub fn name_collides_with_other_agent(id &AgentId, original_id ?AgentId, existing_ids &[]AgentId) bool {
	if original := original_id {
		if original.text() == id.text() { return false }
	}
	for ix in 0 .. existing_ids.len { if existing_ids[ix].text() == id.text() { return true } }
	return false
}

pub fn collect_kv(rows &[]KeyValue, label string) !map[string]string {
	mut values := map[string]string{}
	for ix in 0 .. rows.len {
		row := &(*rows)[ix]
		key := trim_unicode(row.key)
		if key.len == 0 { continue }
		if key in values { return error('Duplicate ${label} "${key}".') }
		values[key] = row.value.clone()
	}
	return values
}

// Readonly accessors explicitly clone optional shared owners; moving a field
// out of an aggregate must never alias the aggregate's eventual destructor.
fn (form &CustomAgentForm) original_owner() ?AgentId {
	if id := form.original_id { return id.clone() }
	return none
}

fn (values &CustomAgentFormValues) original_owner() ?AgentId {
	if id := values.original_id { return id.clone() }
	return none
}

fn (built &BuiltSettings) original_owner() ?AgentId {
	if id := built.original_id { return id.clone() }
	return none
}

fn (form &CustomAgentForm) mode_value() ?string {
	if mode := form.default_mode { return mode.clone() }
	return none
}

fn (values &CustomAgentFormValues) mode_value() ?string {
	if mode := values.default_mode { return mode.clone() }
	return none
}
