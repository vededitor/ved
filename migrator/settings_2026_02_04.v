// Zed crates/migrator/src/migrations/m_2026_02_04/settings.rs
// @ 1ee5d079e0c70319134f3579db345be210b808bb.
module migrator

const agent_key = 'agent'
const always_allow_tool_actions = 'always_allow_tool_actions'
const default_key = 'default'
const default_mode_key = 'default_mode'
const profiles_key = 'profiles'
const tool_permissions_key = 'tool_permissions'
const tools_key = 'tools'

// Adapt the serde_json mutable object operations to the existing owned arena.
// Every key remains aligned with its child index; no reference escapes a mutation.
fn permission_is_object(doc &JsonDocument, id int) bool {
	return id >= 0 && id < doc.nodes.len && doc.nodes[id].kind == .object
}

fn permission_get(doc &JsonDocument, id int, key string) ?int {
	if !permission_is_object(doc, id) { return none }
	index := doc.nodes[id].keys.index(key)
	if index < 0 || index >= doc.nodes[id].children.len { return none }
	return doc.nodes[id].children[index]
}

fn permission_remove(mut doc JsonDocument, id int, key string) ?int {
	if !permission_is_object(&doc, id) { return none }
	index := doc.nodes[id].keys.index(key)
	if index < 0 { return none }
	child := doc.nodes[id].children[index]
	doc.nodes[id].keys.delete(index)
	doc.nodes[id].children.delete(index)
	return child
}

fn permission_insert(mut doc JsonDocument, id int, key string, child int) {
	index := doc.nodes[id].keys.index(key)
	if index >= 0 {
		doc.nodes[id].children[index] = child
	} else {
		doc.nodes[id].keys << key
		doc.nodes[id].children << child
	}
}

fn permission_append_node(mut doc JsonDocument, node JsonNode) int {
	index := doc.nodes.len
	doc.nodes << node
	return index
}

// The shared migrate_settings traversal is spelled out here pending its
// sibling port: root, release-channel/platform overrides, and profiles.
pub fn migrate_tool_permission_defaults(mut doc JsonDocument) ! {
	root := doc.root
	if !permission_is_object(&doc, root) { return }
	migrate_permission_one(mut doc, root)!
	for key in ['dev', 'nightly', 'preview', 'stable', 'macos', 'linux', 'windows'] {
		if override := permission_get(&doc, root, key) {
			if permission_is_object(&doc, override) { migrate_permission_one(mut doc, override)! }
		}
	}
	if profiles := permission_get(&doc, root, profiles_key) {
		if permission_is_object(&doc, profiles) {
			children := doc.nodes[profiles].children.clone()
			for profile in children {
				if !permission_is_object(&doc, profile) { continue }
				settings := permission_get(&doc, profile, 'settings') or { profile }
				target := if permission_is_object(&doc, settings) { settings } else { profile }
				migrate_permission_one(mut doc, target)!
			}
		}
	}
}

fn migrate_permission_one(mut doc JsonDocument, obj int) ! {
	if agent := permission_get(&doc, obj, agent_key) {
		migrate_agent_with_profiles(mut doc, agent)!
	}
}

fn migrate_agent_with_profiles(mut doc JsonDocument, agent int) ! {
	migrate_agent_tool_permissions(mut doc, agent)!
	if profiles := permission_get(&doc, agent, profiles_key) {
		if permission_is_object(&doc, profiles) {
			children := doc.nodes[profiles].children.clone()
			for profile in children { migrate_agent_tool_permissions(mut doc, profile)! }
		}
	}
}

fn migrate_agent_tool_permissions(mut doc JsonDocument, agent int) ! {
	if !permission_is_object(&doc, agent) { return }
	mut should_migrate_always_allow := false
	if old := permission_get(&doc, agent, always_allow_tool_actions) {
		match doc.nodes[old].kind {
			.boolean {
				should_migrate_always_allow = doc.nodes[old].boolean
				_ = permission_remove(mut doc, agent, always_allow_tool_actions)
			}
			.null_value { _ = permission_remove(mut doc, agent, always_allow_tool_actions) }
			else {
				// Non-boolean value — leave it in place so the schema validator
				// can report it, rather than silently dropping user data.
			}
		}
	}

	if should_migrate_always_allow {
		mut permissions := permission_get(&doc, agent, tool_permissions_key) or { -1 }
		if permissions < 0 || doc.nodes[permissions].kind == .null_value {
			permissions = permission_append_node(mut doc, JsonNode{kind: .object})
			permission_insert(mut doc, agent, tool_permissions_key, permissions)
		}
		if !permission_is_object(&doc, permissions) {
			return error('agent.tool_permissions should be an object or null when migrating always_allow_tool_actions')
		}
		if permission_get(&doc, permissions, default_key) == none && permission_get(&doc, permissions, default_mode_key) == none {
			allow := permission_append_node(mut doc, JsonNode{kind: .string_value, text: 'allow'})
			permission_insert(mut doc, permissions, default_key, allow)
		}
	}
	if permissions := permission_get(&doc, agent, tool_permissions_key) {
		migrate_default_mode_to_default(mut doc, permissions)!
	}
}

fn migrate_permission_default(mut doc JsonDocument, obj int) {
	if old := permission_remove(mut doc, obj, default_mode_key) {
		if permission_get(&doc, obj, default_key) == none {
			permission_insert(mut doc, obj, default_key, old)
		}
	}
}

fn migrate_default_mode_to_default(mut doc JsonDocument, tool_permissions int) ! {
	if !permission_is_object(&doc, tool_permissions) { return }
	migrate_permission_default(mut doc, tool_permissions)
	if tools := permission_get(&doc, tool_permissions, tools_key) {
		if permission_is_object(&doc, tools) {
			children := doc.nodes[tools].children.clone()
			for rules in children {
				if permission_is_object(&doc, rules) { migrate_permission_default(mut doc, rules) }
			}
		}
	}
}
