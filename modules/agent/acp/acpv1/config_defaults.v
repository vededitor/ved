// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2

pub fn AcpConnectionDefaults.new(mode ?string, config_options map[string]AgentConfigOptionValue) AcpConnectionDefaults {
	return AcpConnectionDefaults{ mode_value: cfg_optional_string(mode), config_values: config_options.clone() }
}

pub fn (defaults &AcpConnectionDefaults) mode() ?string {
	return cfg_optional_string(defaults.mode_value)
}

pub fn (defaults &AcpConnectionDefaults) config_option(config_id string) ?AgentConfigOptionValue {
	if value := defaults.config_values[config_id] { return value.clone() }
	return none
}

pub fn (defaults &AcpConnectionDefaults) initial_config_options() []json2.Any {
	mut keys := defaults.config_values.keys()
	keys.sort()
	mut entries := []json2.Any{}
	for config_id in keys {
		value := defaults.config_option(config_id.clone()) or { continue }
		mut entry := cfg_value_to_v1(value)
		entry['configId'] = config_id.clone()
		entries << json2.Any(entry)
	}
	return entries
}

pub fn (mut defaults AcpConnectionDefaults) set(mode ?string, config_options map[string]AgentConfigOptionValue) {
	defaults.mode_value = cfg_optional_string(mode)
	defaults.config_values = config_options.clone()
}

pub fn (mut defaults AcpConnectionDefaults) refresh_from_settings(agent_id string, settings &SettingsSnapshot) {
	if !settings.available {
		defaults.set(none, map[string]AgentConfigOptionValue{})
		return
	}
	if agent := settings.agents[agent_id] {
		defaults.set(agent.mode, agent.config_options)
	} else {
		defaults.set(none, map[string]AgentConfigOptionValue{})
	}
}

pub fn (mut defaults AcpConnectionDefaults) observe_settings(agent_id string, settings &SettingsSnapshot) DefaultsSubscription {
	if !settings.available { return DefaultsSubscription{} }
	defaults.refresh_from_settings(agent_id, settings)
	defaults.subscription = DefaultsSubscription{ agent_id: agent_id.clone(), active: true }
	return defaults.subscription.clone()
}

pub fn (mut c AcpConnection) update_settings(settings &SettingsSnapshot) {
	if c.defaults.subscription.active {
		agent_id := c.defaults.subscription.agent_id.clone()
		c.defaults.refresh_from_settings(agent_id, settings)
	}
}

fn cfg_value_to_v1(value &AgentConfigOptionValue) map[string]json2.Any {
	return match value.kind {
		.value_id {
			{
				'value': json2.Any(value.value_id.clone())
			}
		}
		.boolean {
			{
				'type':  json2.Any('boolean')
				'value': json2.Any(value.boolean)
			}
		}
	}
}

fn cfg_optional_string(value ?string) ?string {
	if text := value { return text.clone() }
	return none
}
