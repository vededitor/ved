// Zed crates/migrator/src/migrations/m_2026_02_25/settings.rs, rank 1272.
module migrator

const registry_compatible_fields = ['env', 'default_mode', 'default_model', 'favorite_models', 'default_config_options', 'favorite_config_option_values']

fn registry_string(mut doc JsonDocument, text string) int {
	return permission_append_node(mut doc, JsonNode{kind: .string_value, text: text})
}

fn migrate_builtin_entry(mut doc JsonDocument, servers int, old_key string, registry_key string) {
	// Check if the old key exists and needs migration before taking ownership.
	old := permission_get(&doc, servers, old_key) or { return }
	if !permission_is_object(&doc, old) || permission_get(&doc, old, 'type') != none {
		return
	}

	// When the registry key differs from the old key and the target already
	// exists, just remove the stale old entry to avoid overwriting user data.
	if old_key != registry_key && permission_get(&doc, servers, registry_key) != none {
		_ = permission_remove(mut doc, servers, old_key)
		return
	}
	old_obj := permission_remove(mut doc, servers, old_key) or { return }
	if !permission_is_object(&doc, old_obj) { return }
	command := permission_get(&doc, old_obj, 'command')
	mut use_system := false
	if flag := permission_get(&doc, old_obj, 'ignore_system_version') {
		use_system = doc.nodes[flag].kind == .boolean && !doc.nodes[flag].boolean
	}
	// A custom entry is needed when the user configured a custom binary
	// or explicitly opted into using the system version via
	// ignore_system_version: false (only meaningful for gemini).
	needs_custom := command != none || (old_key == 'gemini' && use_system)
	target := if needs_custom { registry_key.clone() + '-custom' } else { registry_key.clone() }
	if needs_custom && permission_get(&doc, servers, target) != none {
		// Don't overwrite an existing -custom entry.
		return
	}

	// Build a registry entry with compatible fields only, or a custom entry.
	result := permission_append_node(mut doc, JsonNode{kind: .object})
	kind := registry_string(mut doc, if needs_custom { 'custom' } else { 'registry' })
	permission_insert(mut doc, result, 'type', kind)
	if needs_custom {
		if cmd := command {
			// Move arena child indices rather than retaining mutable JSON borrows.
			permission_insert(mut doc, result, 'command', cmd)
			if args := permission_get(&doc, old_obj, 'args') {
				if doc.nodes[args].kind != .array || doc.nodes[args].children.len > 0 {
					permission_insert(mut doc, result, 'args', args)
				}
			}
		} else {
			// ignore_system_version: false — the user wants the binary from PATH.
			cmd := registry_string(mut doc, old_key.clone())
			permission_insert(mut doc, result, 'command', cmd)
		}
	}

	// Carry over all compatible fields to the custom or registry entry.
	for field in registry_compatible_fields {
		if value := permission_get(&doc, old_obj, field) {
			if doc.nodes[value].kind == .null_value { continue }
			if doc.nodes[value].kind in [.array, .object] && doc.nodes[value].children.len == 0 { continue }
			permission_insert(mut doc, result, field, value)
		}
	}
	permission_insert(mut doc, servers, target, result)
}

fn migrate_builtin_agent_servers_at(mut doc JsonDocument, settings_id int) {
	servers := permission_get(&doc, settings_id, 'agent_servers') or { return }
	if !permission_is_object(&doc, servers) { return }
	migrate_builtin_entry(mut doc, servers, 'gemini', 'gemini')
	migrate_builtin_entry(mut doc, servers, 'claude', 'claude-acp')
	migrate_builtin_entry(mut doc, servers, 'codex', 'codex-acp')
}

pub fn migrate_builtin_agent_servers_to_registry(mut doc JsonDocument) ! {
	root := doc.root
	if !permission_is_object(&doc, root) { return }
	migrate_builtin_agent_servers_at(mut doc, root)
	for key in ['dev', 'nightly', 'preview', 'stable', 'macos', 'linux', 'windows'] {
		if settings := permission_get(&doc, root, key) {
			migrate_builtin_agent_servers_at(mut doc, settings)
		}
	}
	profiles := permission_get(&doc, root, 'profiles') or { return }
	if !permission_is_object(&doc, profiles) { return }
	profile_ids := doc.nodes[profiles].children.clone()
	for profile in profile_ids {
		settings := permission_get(&doc, profile, 'settings') or { profile }
		target := if permission_is_object(&doc, settings) { settings } else { profile }
		migrate_builtin_agent_servers_at(mut doc, target)
	}
}
