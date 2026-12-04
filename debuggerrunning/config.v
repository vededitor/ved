// SPDX-License-Identifier: GPL-3.0-or-later
module debuggerrunning

// todo(debugger) move this to util and make it so you pass a closure to it that converts a string
pub fn substitute_variables_in_config(mut config JsonValue, context &TaskContext, host &Host) {
	match config.kind {
		.object {
			for i in 0 .. config.fields.len {
				substitute_variables_in_config(mut config.fields[i].value, context, host)
			}
		}
		.array {
			for i in 0 .. config.items.len {
				substitute_variables_in_config(mut config.items[i], context, host)
			}
		}
		.string_value {
			// Some built-in zed tasks wrap their arguments in quotes as they might contain spaces.
			if config.text.starts_with('"$ZED_') && config.text.ends_with('"') {
				config.text = config.text[1..config.text.len - 1]
			}
			substituted := host.substitute_variables(&config.text, context)
			if substituted.present { config.text = substituted.text.clone() }
		}
		else {}
	}
}

pub fn contains_substring(config &JsonValue, substring &string) bool {
	match config.kind {
		.object {
			for i in 0 .. config.fields.len {
				if contains_substring(&config.fields[i].value, substring) { return true }
			}
		}
		.array {
			for i in 0 .. config.items.len {
				if contains_substring(&config.items[i], substring) { return true }
			}
		}
		.string_value { return config.text.contains(*substring) }
		else {}
	}
	return false
}

pub fn substitute_process_id_in_config(mut config JsonValue, process_id i32, host &Host) {
	placeholder := host.process_id_placeholder()
	replace_process_id(mut config, &placeholder, process_id)
}

fn replace_process_id(mut config JsonValue, placeholder &string, process_id i32) {
	match config.kind {
		.object {
			for i in 0 .. config.fields.len {
				replace_process_id(mut config.fields[i].value, placeholder, process_id)
			}
		}
		.array {
			for i in 0 .. config.items.len {
				replace_process_id(mut config.items[i], placeholder, process_id)
			}
		}
		.string_value {
			if config.text.contains(*placeholder) {
				config.text = config.text.replace(*placeholder, process_id.str())
			}
		}
		else {}
	}
}

// An empty borrowed key is the source's None; only program and cwd are inspected.
pub fn relativize_paths(key &string, mut config JsonValue, context &TaskContext, host &Host) {
	match config.kind {
		.object {
			for i in 0 .. config.fields.len {
				field_key := config.fields[i].key.clone()
				relativize_paths(&field_key, mut config.fields[i].value, context, host)
			}
		}
		.array {
			for i in 0 .. config.items.len {
				empty_key := ''
				relativize_paths(&empty_key, mut config.items[i], context, host)
			}
		}
		.string_value {
			if *key == 'program' || *key == 'cwd' {
				// Some built-in zed tasks wrap their arguments in quotes as they might contain spaces.
				if config.text.starts_with('"$ZED_') && config.text.ends_with('"') {
					config.text = config.text[1..config.text.len - 1]
				}
				config.text = host.resolve_path(&config.text)
				substituted := host.substitute_variables(&config.text, context)
				if substituted.present { config.text = substituted.text.clone() }
			}
		}
		else {}
	}
}
