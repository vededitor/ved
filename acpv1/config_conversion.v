// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2

// Typed JSON adapters for the unavailable ACP schema crate. The conversion
// mirrors the pinned acp_thread::config_options::from_v1 implementation,
// including its rejection of unknown kinds and preservation of nested metadata.
pub fn parse_config_options(value &json2.Any) ![]json2.Any {
	entries := cfg_array(value)!
	mut options := []json2.Any{}
	for entry in entries {
		mut object := cfg_object(entry)!
		id := cfg_required_string(entry, 'id')!
		cfg_required_string(entry, 'name')!
		kind := cfg_required_string(entry, 'type')!
		current := cfg_field(entry, 'currentValue') or { return error('Missing configuration currentValue') }
		match kind {
			'boolean' {
				if current !is bool { return error('Invalid boolean configuration value') }
			}
			'select' {
				if current !is string { return error('Invalid select configuration value') }
				choices_value := cfg_field(entry, 'options') or { return error('Missing configuration choices') }
				choices := cfg_array(choices_value)!
				mut converted := []json2.Any{}
				mut shape := ''
				for choice in choices {
					mut item := cfg_object(choice)!
					cfg_required_string(choice, 'name')!
					if group := cfg_field_string(choice, 'group') {
						if shape == 'ungrouped' {
							return error('Unsupported legacy configuration choices')
						}
						shape = 'grouped'
						group_value := cfg_field(choice, 'options') or { return error('Missing group choices') }
						group_options := cfg_array(group_value)!
						for group_option in group_options {
							cfg_required_string(group_option, 'value')!
							cfg_required_string(group_option, 'name')!
						}
						item.delete('group')
						item['groupId'] = group.clone()
					} else {
						if shape == 'grouped' {
							return error('Unsupported legacy configuration choices')
						}
						shape = 'ungrouped'
						cfg_required_string(choice, 'value')!
					}
					converted << json2.Any(item)
				}
				object['options'] = json2.Any(converted)
			}
			else { return error('Unsupported legacy configuration option') }
		}
		if category := cfg_field(entry, 'category') {
			if category !is json2.Null && category !is string {
				return error('Unsupported legacy configuration category')
			}
		}
		object.delete('id')
		object['configId'] = id.clone()
		options << json2.Any(object)
	}
	return options
}

fn cfg_mode_state(value &json2.Any) !SessionModeState {
	current := cfg_required_string(value, 'currentModeId')!
	available_value := cfg_field(value, 'availableModes') or { return error('Missing availableModes') }
	available := cfg_array(available_value)!
	for mode in available {
		cfg_required_string(mode, 'id')!
		cfg_required_string(mode, 'name')!
	}
	return SessionModeState{ current_mode_id: current, available_modes: available }
}

pub fn (mut c AcpConnection) config_state(modes ?json2.Any, config_options ?json2.Any) !SessionConfigState {
	if options := config_options {
		converted := parse_config_options(options)!
		c.next_config_cell++
		id := c.next_config_cell
		c.config_cells[id] = ConfigOptions{ id: id, options: converted }
		return SessionConfigState{ config_id: id }
	}
	if value := modes {
		state := cfg_mode_state(value)!
		c.next_mode_cell++
		id := c.next_mode_cell
		c.mode_cells[id] = state.clone()
		return SessionConfigState{ mode_id: id }
	}
	return SessionConfigState{}
}

pub fn mode_from_v1(mode &json2.Any) json2.Any {
	mut result := cfg_object(mode) or { return json2.Any(map[string]json2.Any{}) }
	if id := cfg_field_string(mode, 'id') {
		result.delete('id')
		result['value'] = id.clone()
	}
	return json2.Any(result)
}

// A v2 value is tagged. v1 string IDs omit the type discriminator, while
// booleans retain it. Unknown v2 extension values must fail without revealing
// their payload in an error message.
fn cfg_v2_value_to_v1(value &json2.Any) !map[string]json2.Any {
	kind := cfg_required_string(value, 'type')!
	member := cfg_field(value, 'value') or { return error('Missing configuration value') }
	if kind == 'id' && member is string {
		return {
			'value': json2.Any(member.clone())
		}
	}
	if kind == 'boolean' && member is bool {
		return {
			'type':  json2.Any('boolean')
			'value': json2.Any(member)
		}
	}
	return error('This configuration value is not supported by ACP v1')
}
