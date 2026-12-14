// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/migrator/src/migrations.rs.
module settingsmigrations

import modules.settings.migrator
import modules.settings.settingsoverrides

// Callbacks mutate the indicated subtree. Arena indices survive appends to
// doc.nodes, so no node reference needs to live across a callback.
pub interface SettingsMigration {
mut:
	migrate_one(mut doc migrator.JsonDocument, index int) !
}

pub interface LanguageMigration {
mut:
	migrate_value(mut doc migrator.JsonDocument, index int, path &[]string) !
}

fn is_object(doc &migrator.JsonDocument, index int) bool {
	return index >= 0 && index < doc.nodes.len && doc.nodes[index].kind == .object
}

fn child(doc &migrator.JsonDocument, parent int, key string) ?int {
	if !is_object(doc, parent) { return none }
	node := &doc.nodes[parent]
	slot := node.keys.index(key)
	if slot < 0 || slot >= node.children.len { return none }
	index := node.children[slot]
	if index < 0 || index >= doc.nodes.len { return none }
	return index
}

fn override_keys() []string {
	mut keys := settingsoverrides.release_channel_override_keys.clone()
	keys << settingsoverrides.platform_override_keys.clone()
	return keys
}

fn object_keys(doc &migrator.JsonDocument, index int) []string {
	if !is_object(doc, index) { return []string{} }
	return doc.nodes[index].keys.clone()
}

/// Applies a migration callback to the root settings object as well as all
/// nested platform, release-channel, and profile override objects.
pub fn migrate_settings(mut doc migrator.JsonDocument, mut migration SettingsMigration) ! {
	root := doc.root
	if !is_object(&doc, root) { return }
	migration.migrate_one(mut doc, root)!
	for key in override_keys() {
		index := child(&doc, root, key.clone()) or { continue }
		if is_object(&doc, index) { migration.migrate_one(mut doc, index)! }
	}
	profiles := child(&doc, root, 'profiles') or { return }
	for name in object_keys(&doc, profiles) {
		profile := child(&doc, profiles, name.clone()) or { continue }
		if !is_object(&doc, profile) { continue }
		inner := child(&doc, profile, 'settings') or { profile }
		target := if is_object(&doc, inner) { inner } else { profile }
		migration.migrate_one(mut doc, target)!
	}
}

fn apply_to_value_and_languages(mut doc migrator.JsonDocument, index int, prefix &[]string,
	mut migration LanguageMigration) ! {
	migration.migrate_value(mut doc, index, prefix)!
	languages := child(&doc, index, 'languages') or { return }
	for name in object_keys(&doc, languages) {
		language := child(&doc, languages, name.clone()) or { continue }
		mut path := prefix.clone()
		path << 'languages'
		path << name.clone()
		migration.migrate_value(mut doc, language, &path)!
	}
}

/// Applies a migration callback to a value and its `languages` children,
/// at the root level as well as all nested platform, release-channel, and
/// profile override objects.
pub fn migrate_language_setting(mut doc migrator.JsonDocument, mut migration LanguageMigration) ! {
	root := doc.root
	if !is_object(&doc, root) { return }
	empty := []string{}
	apply_to_value_and_languages(mut doc, root, &empty, mut migration)!
	for key in override_keys() {
		index := child(&doc, root, key.clone()) or { continue }
		prefix := [key.clone()]
		apply_to_value_and_languages(mut doc, index, &prefix, mut migration)!
	}
	profiles := child(&doc, root, 'profiles') or { return }
	for name in object_keys(&doc, profiles) {
		profile := child(&doc, profiles, name.clone()) or { continue }
		target := child(&doc, profile, 'settings') or { profile }
		prefix := ['profiles', name.clone()]
		apply_to_value_and_languages(mut doc, target, &prefix, mut migration)!
	}
}
