// SPDX-License-Identifier: GPL-3.0-or-later
module settingsmigrations

import modules.settings.migrator

struct Recorder {
	fail_at int = -1
mut:
	indices []int
	paths []string
}

fn (mut r Recorder) migrate_one(mut doc migrator.JsonDocument, index int) ! {
	r.indices << index
	if index == r.fail_at { return error('stop') }
	doc.nodes[index].keys << 'migrated'
	doc.nodes[index].children << doc.nodes.len
	doc.nodes << migrator.JsonNode{kind: .boolean, boolean: true}
}

fn (mut r Recorder) migrate_value(mut doc migrator.JsonDocument, index int, path &[]string) ! {
	r.indices << index
	r.paths << path.join('/')
	if index == r.fail_at { return error('stop') }
	if doc.nodes[index].kind == .boolean { doc.nodes[index].boolean = true }
}

fn object(keys []string, children []int) migrator.JsonNode {
	return migrator.JsonNode{kind: .object, keys: keys, children: children}
}

fn fixture() migrator.JsonDocument {
	return migrator.JsonDocument{nodes: [
		object(['profiles', 'windows', 'preview', 'languages', 'dev', 'linux', 'unknown'], [1, 2, 3, 4, 5, 6, 7]),
		object(['legacy', 'wrapped', 'scalar', 'invalid'], [8, 9, 10, 11]),
		object(['languages'], [12]),
		migrator.JsonNode{kind: .boolean},
		object(['Rust', 'V'], [13, 14]),
		object([], []),
		object([], []),
		object([], []),
		object(['languages'], [15]),
		object(['settings', 'languages'], [16, 17]),
		object(['settings'], [18]),
		migrator.JsonNode{kind: .number},
		object(['Go'], [19]),
		object([], []),
		migrator.JsonNode{kind: .boolean},
		object(['C'], [20]),
		object(['languages'], [21]),
		object(['Ignored'], [22]),
		migrator.JsonNode{},
		object([], []),
		object([], []),
		object(['Zig'], [23]),
		object([], []),
		object([], []),
	]}
}

fn test_object_only_traversal_and_profile_fallback() {
	mut doc := fixture()
	mut r := Recorder{}
	migrate_settings(mut doc, mut r)!
	assert r.indices == [0, 5, 6, 2, 8, 16, 10]
	for index in 0 .. 24 {
		assert ('migrated' in doc.nodes[index].keys) == (index in r.indices)
	}
}

fn test_language_paths_preserve_logical_profile_names_and_visit_scalars() {
	mut doc := fixture()
	mut r := Recorder{}
	migrate_language_setting(mut doc, mut r)!
	assert r.indices == [0, 13, 14, 5, 3, 6, 2, 19, 8, 20, 16, 23, 18, 11]
	assert r.paths == ['', 'languages/Rust', 'languages/V', 'dev', 'preview', 'linux',
		'windows', 'windows/languages/Go', 'profiles/legacy', 'profiles/legacy/languages/C',
		'profiles/wrapped', 'profiles/wrapped/languages/Zig', 'profiles/scalar', 'profiles/invalid']
	assert doc.nodes[3].boolean && doc.nodes[14].boolean
}

fn test_override_order_is_independent_of_document_order() {
	mut doc := migrator.JsonDocument{nodes: [
		object(['windows', 'linux', 'macos', 'stable', 'preview', 'nightly', 'dev'], [1, 2, 3, 4, 5, 6, 7]),
	]}
	for _ in 0 .. 7 { doc.nodes << object([], []) }
	mut r := Recorder{}
	migrate_settings(mut doc, mut r)!
	assert r.indices == [0, 7, 6, 5, 4, 3, 2, 1]
}

fn test_non_object_roots_are_ignored() {
	mut doc := migrator.JsonDocument{nodes: [migrator.JsonNode{kind: .array}]}
	mut r := Recorder{}
	migrate_settings(mut doc, mut r)!
	migrate_language_setting(mut doc, mut r)!
	assert r.indices.len == 0
}

fn test_errors_stop_both_walks_and_keep_prior_edits() {
	mut doc := fixture()
	mut objects := Recorder{fail_at: 6}
	mut failures := []string{}
	migrate_settings(mut doc, mut objects) or { failures << err.msg().clone() }
	assert objects.indices == [0, 5, 6]
	assert 'migrated' in doc.nodes[5].keys
	assert 'migrated' !in doc.nodes[6].keys
	mut languages := Recorder{fail_at: 14}
	migrate_language_setting(mut doc, mut languages) or { failures << err.msg().clone() }
	assert languages.indices == [0, 13, 14]
	assert failures == ['stop', 'stop']
}

struct Rewrite {
mut:
	visited []int
}

fn (mut r Rewrite) migrate_value(mut doc migrator.JsonDocument, index int, _ &[]string) ! {
	r.visited << index
	if index == doc.root {
		doc.nodes << object(['New'], [3])
		doc.nodes << migrator.JsonNode{}
		doc.nodes[index] = object(['languages'], [2])
	}
}

fn test_callback_can_replace_root_before_children_are_discovered() {
	mut doc := migrator.JsonDocument{nodes: [object(['dev'], [1]), object([], [])]}
	mut r := Rewrite{}
	migrate_language_setting(mut doc, mut r)!
	assert r.visited == [0, 3]
}
