// Zed crates/migrator/src/migrations/m_2025_06_27/settings.rs
// @ 1ee5d079e0c70319134f3579db345be210b808bb.
module migrator

import strings

const settings_context_server_pattern = '(document
    (object
        (pair
            key: (string (string_content) @context-servers)
            value: (object
                (pair
                    key: (string (string_content) @server-name)
                    value: (object
                        (pair
                            key: (string (string_content) @command-key)
                            value: (object) @command-object
                        ) @command-pair
                    ) @server-settings
                )
            )
        )
    )
    (#eq? @context-servers "context_servers")
    (#eq? @command-key "command")
)'

pub fn settings_patterns_2025_06_27() MigrationPatterns {
	return MigrationPatterns{values: [MigrationPattern{
		query_source: settings_context_server_pattern
		callback_name: 'flatten_context_server_command'
	}]}
}

pub fn flatten_context_server_command(contents &string, matched &MigrationMatch) ?Edit {
	command_pair := matched.capture('command-pair') or { return none }
	command_object := matched.capture('command-object') or { return none }
	server_settings := matched.capture('server-settings') or { return none }
	if !matched.valid_node(command_pair) || !matched.valid_node(command_object) || !matched.valid_node(server_settings) { return none }

	// Parse the command object to extract path, args, and env
	mut path_value := ?string(none)
	mut args_value := ?string(none)
	mut env_value := ?string(none)
	for child in matched.nodes[command_object].children {
		if !matched.valid_node(child) || matched.nodes[child].kind != 'pair' { continue }
		key_id := matched.nodes[child].key or { continue }
		value_id := matched.nodes[child].value or { continue }
		if !matched.valid_node(key_id) || !matched.valid_node(value_id) { continue }
		if matched.nodes[key_id].children.len <= 1 { continue }
		string_content := matched.nodes[key_id].children[1]
		if !matched.valid_node(string_content) { continue }
		key := source_range(contents, matched.nodes[string_content].range) or { continue }
		value := source_range(contents, matched.nodes[value_id].range) or { continue }
		match key {
			'path' { path_value = value }
			'args' { args_value = value }
			'env' { env_value = value }
			else {}
		}
	}

	path := path_value or { return none }
	// Get the proper indentation from the command pair
	range := matched.nodes[command_pair].range
	if range.start < 0 || range.end > contents.len || range.end < range.start { return none }
	before := (*contents)[..range.start]
	line_start := (before.last_index('\n') or { -1 }) + 1
	indent := (*contents)[line_start..range.start]
	// Build the replacement string
	mut replacement := strings.new_builder(64)
	replacement.write_string('"command": ${path}')
	// Add args if present - need to reduce indentation
	if args := args_value {
		replacement.write_string(',\n')
		replacement.write_string(indent.clone())
		replacement.write_string('"args": ')
		replacement.write_string(reduce_indentation(&args, 4))
	}
	// Add env if present - need to reduce indentation
	if env := env_value {
		replacement.write_string(',\n')
		replacement.write_string(indent.clone())
		replacement.write_string('"env": ')
		replacement.write_string(reduce_indentation(&env, 4))
	}
	return Edit{range: range, replacement: replacement.str()}
}

fn reduce_indentation(text &string, spaces int) string {
	mut result := strings.new_builder(text.len)
	lines := text.split_into_lines()
	for i, line in lines {
		if i > 0 { result.write_string('\n') }
		// Count leading spaces
		mut leading_spaces := 0
		for byte in line {
			if byte != u8(32) { break }
			leading_spaces++
		}
		if leading_spaces >= spaces {
			// Reduce indentation
			result.write_string(line[spaces..].clone())
		} else {
			// Keep line as is if it doesn't have enough indentation
			result.write_string(line.clone())
		}
	}
	return result.str()
}
