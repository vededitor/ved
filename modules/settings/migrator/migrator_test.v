// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals -nocache -no-parallel
module migrator

enum FixtureMode {
	unchanged
	tree_edits
	tree_noop
	tree_blank
	json_ordered
	json_values
}

__global fixture_mode = FixtureMode.unchanged
__global fixture_acquisitions = 0
__global fixture_releases = 0
__global fixture_next_id = u64(0)
__global fixture_released_ids = map[u64]bool{}
__global fixture_query_names = []string{}
__global fixture_indent_calls = 0
__global fixture_parse_calls = 0
__global fixture_json_calls = 0
__global fixture_pattern_calls = 0
__global fixture_log_calls = 0
__global fixture_language_failure = false
__global fixture_parse_none = false
__global fixture_match_failure = false
__global fixture_callback_failure = false

fn fixture_release(_ NativeKind, id u64) {
	assert id !in fixture_released_ids, 'native resource ${id} released twice'
	fixture_released_ids[id] = true
	fixture_releases++
}

fn fixture_handle(kind NativeKind) NativeHandle {
	fixture_next_id++
	fixture_acquisitions++
	return new_native_handle(fixture_next_id, kind, fixture_release)
}

fn reset_fixture() {
	fixture_mode = .unchanged
	fixture_query_names.clear()
	fixture_indent_calls = 0
	fixture_parse_calls = 0
	fixture_json_calls = 0
	fixture_pattern_calls = 0
	fixture_log_calls = 0
	fixture_language_failure = false
	fixture_parse_none = false
	fixture_match_failure = false
	fixture_callback_failure = false
}

fn fixture_patterns(_ &MigrationType) !MigrationPatterns {
	return MigrationPatterns{
		values: [
			MigrationPattern{ query_source: '(first)', callback_name: 'first' },
			MigrationPattern{ query_source: '(second)', callback_name: 'second' },
		]
	}
}

fn fixture_compile_query(definition &QueryDefinition, source &string) !NativeHandle {
	assert *source == '(first)(second)'
	fixture_query_names << definition.name.clone()
	return fixture_handle(.query)
}

fn fixture_parser() !NativeHandle { return fixture_handle(.parser) }

fn fixture_language(parser &NativeHandle) ! {
	assert parser.kind == .parser
	if fixture_language_failure { return error('language setup failed') }
}

fn fixture_tree(parser &NativeHandle, _ &string) !ParsedTree {
	assert parser.kind == .parser
	fixture_parse_calls++
	if fixture_parse_none { return ParsedTree{} }
	return ParsedTree{ values: [fixture_handle(.syntax_tree)] }
}

fn fixture_matches(query &NativeHandle, tree &NativeHandle, text &string) !MatchBatch {
	assert query.kind == .query && tree.kind == .syntax_tree
	if fixture_match_failure { return error('query traversal failed') }
	mut values := []QueryMatch{}
	match fixture_mode {
		.tree_edits {
			values = [
				QueryMatch{ pattern_index: 0, captures: [Capture{ range: ByteRange{4, 6} }] },
				QueryMatch{ pattern_index: 1, captures: [Capture{ range: ByteRange{1, 3} }] },
				QueryMatch{ pattern_index: 0, captures: [Capture{ range: ByteRange{0, 4} }] },
				QueryMatch{ pattern_index: 99 },
			]
		}
		.tree_noop, .tree_blank {
			values = [QueryMatch{ captures: [Capture{ range: ByteRange{0, text.len} }] }]
		}
		else {}
	}
	return MatchBatch{ cursor: fixture_handle(.query_cursor), values: values }
}

fn fixture_pattern(text &string, mat &QueryMatch, _ &NativeHandle, pattern &MigrationPattern) !EditBatch {
	fixture_pattern_calls++
	if fixture_callback_failure { return error('pattern callback failed') }
	assert pattern.callback_name in ['first', 'second']
	range := mat.captures[0].range
	replacement := match fixture_mode {
		.tree_edits {
			match range.start {
				0 { 'X' }
				1 { 'Y' }
				else { 'Z' }
			}
		}
		.tree_noop { text.clone() }
		.tree_blank { '\u00a0\u2003'.to_owned() }
		else { '' }
	}
	return EditBatch{ values: [Edit{ range: range, replacement: replacement }] }
}

fn fixture_indent(_ &string) int {
	fixture_indent_calls++
	return 2
}

fn fixture_parse_json(text &string) !JsonDocument {
	fixture_json_calls++
	if !text.starts_with('"') || !text.ends_with('"') { return error('invalid fixture JSON') }
	return JsonDocument{ nodes: [JsonNode{ kind: .string_value, text: text[1..text.len - 1].clone() }] }
}

fn fixture_apply_json(descriptor &MigrationType, mut value JsonDocument) ! {
	match fixture_mode {
		.json_ordered { value.nodes[0].text = 'XXYc'.to_owned() }
		.json_values {
			value.nodes[0].text = if descriptor.member_name == 'restore_old' {
				'abc'.to_owned()
			} else {
				'new'.to_owned()
			}
		}
		else {}
	}
}

fn fixture_update_json(mut work JsonUpdate, old &JsonDocument, new &JsonDocument) ! {
	assert work.indent == 2 && work.path.len == 0 && work.edits.len == 0
	assert old.nodes[0].text != new.nodes[0].text
	if fixture_mode == .json_ordered {
		assert old.nodes[0].text == 'abc' && new.nodes[0].text == 'XXYc'
		work.edits << Edit{ range: ByteRange{1, 2}, replacement: 'XX' }
		work.edits << Edit{ range: ByteRange{3, 4}, replacement: 'Y' }
	} else {
		work.edits << Edit{ range: ByteRange{0, work.current.len}, replacement: '"' + new.nodes[0].text + '"' }
	}
	// The source discards this workspace and applies edits to stage input.
	work.current = 'discarded scratch state'.to_owned()
	work.path << JsonPathPart{ key: 'temporary' }
}

fn fixture_log(edits &EditBatch) {
	assert edits.values.len > 0
	fixture_log_calls++
}

fn fixture_host() Host {
	return Host{ patterns: fixture_patterns, compile_query: fixture_compile_query, new_parser: fixture_parser, set_json_language: fixture_language, parse_tree: fixture_tree, query_matches: fixture_matches, pattern_edit: fixture_pattern, infer_indent: fixture_indent, parse_json: fixture_parse_json, apply_json: fixture_apply_json, update_json: fixture_update_json, log_unchanged: fixture_log }
}

fn scenario_catalog_query_initialization_and_cache() {
	reset_fixture()
	mut engine := new_migrator(fixture_host())
	empty := ''.to_owned()
	first := migrate_keymap(mut engine, &empty) or { panic(err) }
	assert !first.changed && fixture_indent_calls == 0 && fixture_parse_calls == 0
	assert fixture_query_names.len == 7 && cached_query_count(&engine) == 7
	keymap := keymap_migrations()
	for i in 0 .. 7 {
		assert fixture_query_names[i] == keymap.values[i].query_name
	}
	_ = migrate_keymap(mut engine, &empty) or { panic(err) }
	assert fixture_query_names.len == 7
	_ = migrate_settings(mut engine, &empty) or { panic(err) }
	assert fixture_query_names.len == 26 && cached_query_count(&engine) == 26
	assert fixture_indent_calls == 0 && fixture_parse_calls == 0
	settings := settings_migrations()
	assert settings.values.len == 39
	assert settings.values[19].module_name == 'm_2025_12_01'
	assert settings.values[20].module_name == 'm_2025_11_20'
	assert settings.values[23].module_name == 'm_2025_01_27'
	mut qi := 7
	for i in 0 .. settings.values.len {
		if settings.values[i].kind == .tree_sitter {
			assert fixture_query_names[qi] == settings.values[i].query_name
			qi++
		}
	}
	assert qi == 26
}

fn scenario_tree_sort_overlap_and_match_dispatch() {
	reset_fixture()
	fixture_mode = .tree_edits
	host := fixture_host()
	query := fixture_handle(.query)
	patterns := fixture_patterns(&MigrationType{}) or { panic(err) }
	text := 'abcdefgh'.to_owned()
	result := migrate(&text, &patterns, &query, &host) or { panic(err) }
	assert result.changed && result.text == 'XZgh'
	assert fixture_pattern_calls == 3 && strong_count(&query) == 1
	assert text == 'abcdefgh'
	// Equal starts must prefer the larger end before adjacent deduplication.
	// The surviving replacement ends exactly where the next edit begins.
	equal_start := EditBatch{
		values: [
			Edit{ range: ByteRange{0, 1}, replacement: 'short' },
			Edit{ range: ByteRange{3, 5}, replacement: 'Z' },
			Edit{ range: ByteRange{0, 3}, replacement: 'L' },
		]
	}
	widest := apply_tree_edits(&text, equal_start, &host) or { panic(err) }
	assert widest.text == 'LZfgh'
}

fn scenario_empty_range_boundary_and_unicode_owned_result() {
	reset_fixture()
	host := fixture_host()
	text := 'aéz'.to_owned()
	batch := EditBatch{
		values: [Edit{ range: ByteRange{1, 3}, replacement: 'X' },
			Edit{ range: ByteRange{3, 3}, replacement: '!' }]
	}
	result := apply_tree_edits(&text, batch, &host) or { panic(err) }
	assert result.text == 'aX!z' && text == 'aéz'
	bad := Edit{ range: ByteRange{2, 3}, replacement: '' }
	if _ := replace_range(&text, &bad) {
		assert false, 'split UTF-8 edit should fail'
	}
	empty_range_edits := EditBatch{
		values: [
			Edit{ range: ByteRange{0, 0}, replacement: 'A' },
			Edit{ range: ByteRange{0, 0}, replacement: 'B' },
		]
	}
	inserted := apply_tree_edits(&text, empty_range_edits, &host) or { panic(err) }
	assert inserted.text.len == text.len + 2
	assert inserted.text.starts_with('AB') || inserted.text.starts_with('BA')
}

fn scenario_noop_edits_log_and_none() {
	reset_fixture()
	fixture_mode = .tree_noop
	host := fixture_host()
	query := fixture_handle(.query)
	patterns := fixture_patterns(&MigrationType{}) or { panic(err) }
	text := 'abc'.to_owned()
	result := migrate(&text, &patterns, &query, &host) or { panic(err) }
	assert !result.changed && fixture_log_calls == 1
}

fn scenario_json_edit_order_and_once_only_indent() {
	reset_fixture()
	fixture_mode = .json_ordered
	plan := PreparedPlan{
		values: [
			PreparedMigration{ descriptor: MigrationType{ kind: .json, member_name: 'ordered' } },
			PreparedMigration{ descriptor: MigrationType{ kind: .json, member_name: 'ordered' } },
		]
	}
	host := fixture_host()
	text := '"abc"'.to_owned()
	result := run_migrations(&text, &plan, &host) or { panic(err) }
	assert result.changed && result.text == '"XXYc"' && text == '"abc"'
	assert fixture_indent_calls == 1 && fixture_json_calls == 2
}

fn scenario_final_filter_and_unicode_blank_early_return() {
	reset_fixture()
	fixture_mode = .json_values
	host := fixture_host()
	plan := PreparedPlan{
		values: [
			PreparedMigration{ descriptor: MigrationType{ kind: .json, member_name: 'set_new' } },
			PreparedMigration{ descriptor: MigrationType{ kind: .json, member_name: 'restore_old' } },
		]
	}
	text := '"abc"'.to_owned()
	result := run_migrations(&text, &plan, &host) or { panic(err) }
	assert !result.changed && fixture_indent_calls == 1 && fixture_json_calls == 2
	blank := '\u00a0\u2003\n'.to_owned()
	blank_result := run_migrations(&blank, &plan, &host) or { panic(err) }
	assert !blank_result.changed && fixture_json_calls == 2
	empty := ''.to_owned()
	assert !(run_migrations(&empty, &plan, &Host{}) or { panic(err) }).changed
}

fn scenario_tree_to_blank_discards_earlier_change() {
	reset_fixture()
	fixture_mode = .tree_blank
	mut engine := new_migrator(fixture_host())
	keymap := keymap_migrations()
	plan := MigrationPlan{
		values: [keymap.values[0].clone(), MigrationType{ kind: .json, member_name: 'unreached' }]
	}
	prepared := prepare_migrations(mut engine, &plan) or { panic(err) }
	text := '"abc"'.to_owned()
	result := run_migrations(&text, &prepared, &engine.host) or { panic(err) }
	assert !result.changed && fixture_json_calls == 0 && fixture_indent_calls == 1
}

fn prepared_after_engine_scope() PreparedPlan {
	mut engine := new_migrator(fixture_host())
	plan := keymap_migrations()
	return prepare_migrations(mut engine, &plan) or { panic(err) }
}

fn scenario_plan_retains_query_owners_after_engine_drops() {
	reset_fixture()
	prepared := prepared_after_engine_scope()
	assert fixture_acquisitions - fixture_releases == 7
	text := '"abc"'.to_owned()
	host := fixture_host()
	assert !(run_migrations(&text, &prepared, &host) or { panic(err) }).changed
	assert fixture_acquisitions - fixture_releases == 7
}

fn scenario_error_cleanup_and_missing_adapter() {
	reset_fixture()
	host := fixture_host()
	query := fixture_handle(.query)
	patterns := fixture_patterns(&MigrationType{}) or { panic(err) }
	text := 'abc'.to_owned()
	fixture_language_failure = true
	if _ := migrate(&text, &patterns, &query, &host) {
		assert false
	} else {
		assert err.msg() == 'language setup failed'
	}
	fixture_language_failure = false
	fixture_parse_none = true
	if _ := migrate(&text, &patterns, &query, &host) {
		assert false
	} else {
		assert err.msg() == 'failed to parse settings'
	}
	fixture_parse_none = false
	fixture_match_failure = true
	if _ := migrate(&text, &patterns, &query, &host) {
		assert false
	} else {
		assert err.msg() == 'query traversal failed'
	}
	fixture_match_failure = false
	fixture_mode = .tree_noop
	fixture_callback_failure = true
	if _ := migrate(&text, &patterns, &query, &host) {
		assert false
	} else {
		assert err.msg() == 'pattern callback failed'
	}
	assert strong_count(&query) == 1
	mut engine := new_migrator(Host{})
	if _ := migrate_settings(mut engine, &text) {
		assert false
	} else {
		assert err.msg().contains('missing migrator::migrations')
	}
}

fn scenario_json_semantic_equality_and_deep_clone() {
	left := JsonDocument{
		nodes: [JsonNode{ kind: .boolean, boolean: true },
			JsonNode{ kind: .string_value, text: 'value' },
			JsonNode{ kind: .object, keys: ['a', 'b'], children: [0, 1] }]
		root:  2
	}
	right := JsonDocument{
		nodes: [JsonNode{ kind: .string_value, text: 'value' },
			JsonNode{ kind: .boolean, boolean: true },
			JsonNode{ kind: .object, keys: ['b', 'a'], children: [0, 1] }]
		root:  2
	}
	assert json_values_equal(&left, &right)
	mut cloned := left.clone()
	cloned.nodes[1].text = 'different'.to_owned()
	assert !json_values_equal(&left, &cloned) && left.nodes[1].text == 'value'
	integer := JsonDocument{ nodes: [JsonNode{ kind: .number, positive: 1 }] }
	floating := JsonDocument{ nodes: [JsonNode{ kind: .number, number_kind: .floating, floating: 1.0 }] }
	assert !json_values_equal(&integer, &floating)
}

fn test_all_migration_scenarios_release_every_native_resource() {
	scenario_catalog_query_initialization_and_cache()
	assert fixture_acquisitions == fixture_releases, 'catalog: ${fixture_acquisitions}/${fixture_releases}'
	scenario_tree_sort_overlap_and_match_dispatch()
	assert fixture_acquisitions == fixture_releases, 'tree edits: ${fixture_acquisitions}/${fixture_releases}'
	scenario_empty_range_boundary_and_unicode_owned_result()
	assert fixture_acquisitions == fixture_releases
	scenario_noop_edits_log_and_none()
	assert fixture_acquisitions == fixture_releases
	scenario_json_edit_order_and_once_only_indent()
	assert fixture_acquisitions == fixture_releases
	scenario_final_filter_and_unicode_blank_early_return()
	assert fixture_acquisitions == fixture_releases
	scenario_tree_to_blank_discards_earlier_change()
	assert fixture_acquisitions == fixture_releases
	scenario_plan_retains_query_owners_after_engine_drops()
	assert fixture_acquisitions == fixture_releases, 'retained plan: ${fixture_acquisitions}/${fixture_releases}'
	scenario_error_cleanup_and_missing_adapter()
	assert fixture_acquisitions == fixture_releases, 'errors: ${fixture_acquisitions}/${fixture_releases}'
	scenario_json_semantic_equality_and_deep_clone()
	assert fixture_acquisitions == fixture_releases
	println('migrator native resources: acquired=${fixture_acquisitions}, released=${fixture_releases}')
}
