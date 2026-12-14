// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2
import modules.agent.acp.acpconfigoptions

pub fn parse_config_options(value &json2.Any) ![]json2.Any {
	if value is []json2.Any { return acpconfigoptions.from_v1(value) }
	return error('Expected an array')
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

fn cfg_v2_value_to_v1(value &json2.Any) !map[string]json2.Any {
	return acpconfigoptions.value_to_v1(value)
}
