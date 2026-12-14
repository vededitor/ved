// Port of crates/migrator/src/migrations/m_2026_09_16/settings.rs (Zed rank 1262).
module migrator

fn migrate_threads_sidebar_at(mut doc JsonDocument, settings_id int) {
	agent := permission_get(&doc, settings_id, 'agent') or { return }
	if !permission_is_object(&doc, agent) { return }
	old_keys := ['sidebar_side', 'threads_sidebar_default_width', 'threads_sidebar_auto_open']
	new_keys := ['position', 'default_width', 'auto_open']
	mut has_legacy := false
	for key in old_keys {
		if permission_get(&doc, agent, key) != none { has_legacy = true; break }
	}
	if !has_legacy { return }

	mut sidebar := 0
	if existing := permission_remove(mut doc, agent, 'threads_sidebar') {
		if permission_is_object(&doc, existing) {
			sidebar = existing
		} else if doc.nodes[existing].kind == .null_value {
			sidebar = permission_append_node(mut doc, JsonNode{kind: .object})
		} else {
			permission_insert(mut doc, agent, 'threads_sidebar', existing)
			return
		}
	} else {
		sidebar = permission_append_node(mut doc, JsonNode{kind: .object})
	}

	for index, old in old_keys {
		if node := permission_remove(mut doc, agent, old) {
			if permission_get(&doc, sidebar, new_keys[index]) == none {
				permission_insert(mut doc, sidebar, new_keys[index], node)
			}
		}
	}
	permission_insert(mut doc, agent, 'threads_sidebar', sidebar)
}

// Node indices are stable across appending and moving owned JSON nodes.
pub fn migrate_threads_sidebar_settings(mut doc JsonDocument, root int) {
	migrate_threads_sidebar_at(mut doc, root)
	for key in ['dev', 'nightly', 'preview', 'stable', 'macos', 'linux', 'windows'] {
		if node := permission_get(&doc, root, key) {
			migrate_threads_sidebar_at(mut doc, node)
		}
	}
	profiles := permission_get(&doc, root, 'profiles') or { return }
	if !permission_is_object(&doc, profiles) { return }
	profile_ids := doc.nodes[profiles].children.clone()
	for profile in profile_ids {
		if settings := permission_get(&doc, profile, 'settings') {
			if permission_is_object(&doc, settings) {
				migrate_threads_sidebar_at(mut doc, settings)
				continue
			}
		}
		migrate_threads_sidebar_at(mut doc, profile)
	}
}
