// SPDX-License-Identifier: GPL-3.0-or-later
module migrator

import encoding.utf8

pub fn new_migrator(host Host) Migrator {
	$if !ownership ? {
		$compile_error('migrator requires V -ownership')
	}
	return Migrator{ host: host }
}

pub fn cached_query_count(engine &Migrator) int { return engine.queries.len }

pub fn join_pattern_source(patterns &MigrationPatterns) string {
	mut source := ''
	for i in 0 .. patterns.values.len { source += patterns.values[i].query_source }
	return source.clone()
}

// LazyLock<Query> becomes a query cached for the explicit Migrator owner.
// Every prepared plan independently retains the compiled query's native owner.
pub fn prepare_tree(mut engine Migrator, descriptor &MigrationType) !PreparedTree {
	if descriptor.kind != .tree_sitter { return error('JSON migration has no tree query') }
	for i in 0 .. engine.queries.len {
		if engine.queries[i].descriptor.query_name == descriptor.query_name {
			if engine.queries[i].descriptor != *descriptor {
				return error('query descriptor does not match cached definition')
			}
			return engine.queries[i].clone()
		}
	}
	definitions := query_definitions()
	for i in 0 .. definitions.values.len {
		definition := &definitions.values[i]
		if definition.name != descriptor.query_name { continue }
		if definition.module_name != descriptor.module_name || definition.member_name != descriptor.member_name {
			return error('query descriptor does not match source definition')
		}
		patterns := engine.host.patterns(descriptor)!
		source := join_pattern_source(&patterns)
		query := engine.host.compile_query(definition, &source) or {
			// The source's LazyLock initializer unwraps Query::new: an invalid
			// static query is a programming error, not an optional migration.
			panic('failed to compile migration query ${definition.name}: ${err.msg()}')
		}
		prepared := PreparedTree{ descriptor: descriptor.clone(), patterns: patterns, query: query, source: source }
		engine.queries << prepared.clone()
		return prepared
	}
	return error('unknown migration query: ${descriptor.query_name}')
}

pub fn prepare_migrations(mut engine Migrator, plan &MigrationPlan) !PreparedPlan {
	mut prepared := []PreparedMigration{}
	for i in 0 .. plan.values.len {
		descriptor := &plan.values[i]
		if descriptor.kind == .tree_sitter {
			tree := prepare_tree(mut engine, descriptor)!
			prepared << PreparedMigration{ descriptor: descriptor.clone(), trees: [tree] }
		} else {
			prepared << PreparedMigration{ descriptor: descriptor.clone() }
		}
	}
	return PreparedPlan{ values: prepared }
}

pub fn migrate(text &string, patterns &MigrationPatterns, query &NativeHandle, host &Host) !MigrationResult {
	parser := host.new_parser()!
	host.set_json_language(&parser)!
	parsed := host.parse_tree(&parser, text)!
	if parsed.values.len != 1 { return error('failed to parse settings') }
	matches := host.query_matches(query, &parsed.values[0], text)!
	mut edits := EditBatch{}
	for i in 0 .. matches.values.len {
		mat := &matches.values[i]
		if mat.pattern_index < 0 || mat.pattern_index >= patterns.values.len { continue }
		computed := host.pattern_edit(text, mat, query, &patterns.values[mat.pattern_index])!
		if computed.values.len > 1 {
			return error('tree migration callback must return zero or one edit')
		}
		for j in 0 .. computed.values.len { edits.values << computed.values[j].clone() }
	}
	return apply_tree_edits(text, edits, host)
}

fn compare_edits(a &Edit, b &Edit) int {
	if a.range.start != b.range.start { return if a.range.start < b.range.start { -1 } else { 1 } }
	if a.range.end != b.range.end { return if a.range.end > b.range.end { -1 } else { 1 } }
	return 0
}

fn contains(range ByteRange, offset int) bool { return range.start <= offset && offset < range.end }

pub fn replace_range(text &string, edit &Edit) !string {
	range := edit.range
	if range.start < 0 || range.end < range.start || range.end > text.len {
		return error('migration edit range is outside the current text')
	}
	if (range.start < text.len && ((*text)[range.start] & 0xc0) == 0x80) || (range.end < text.len && ((*text)[range.end] & 0xc0) == 0x80) {
		return error('migration edit range splits a UTF-8 character')
	}
	return text[..range.start] + edit.replacement + text[range.end..]
}

pub fn apply_tree_edits(text &string, batch EditBatch, host &Host) !MigrationResult {
	mut sorted := batch
	sorted.values.sort_with_compare(compare_edits)
	mut edits := EditBatch{}
	for i in 0 .. sorted.values.len {
		candidate := &sorted.values[i]
		if edits.values.len > 0 {
			previous := edits.values[edits.values.len - 1].range
			// Vec::dedup_by passes the later element first. Keep this exact
			// half-open predicate, including its behavior for empty ranges.
			if contains(previous, candidate.range.start) || contains(previous, candidate.range.end) {
				continue
			}
		}
		edits.values << candidate.clone()
	}
	if edits.values.len == 0 { return MigrationResult{} }
	mut updated := text.clone()
	for i := edits.values.len - 1; i >= 0; i-- {
		updated = replace_range(&updated, &edits.values[i])!
	}
	if updated == *text {
		host.log_unchanged(&edits)
		return MigrationResult{}
	}
	return MigrationResult{ changed: true, text: updated }
}

fn unicode_blank(text &string) bool {
	for r in text.runes() { if !utf8.is_space(r) { return false } }
	return true
}

// Run the already prepared stages. Empty input bypasses indent detection,
// parsing and callbacks, just as the private Rust runner does.
pub fn run_migrations(text &string, migrations &PreparedPlan, host &Host) !MigrationResult {
	if text.len == 0 { return MigrationResult{} }
	mut current_text := text.clone()
	mut changed := false
	json_indent_size := host.infer_indent(&current_text)
	for i in 0 .. migrations.values.len {
		migration := &migrations.values[i]
		if migration.descriptor.kind == .tree_sitter {
			if migration.trees.len != 1 { return error('tree migration is not prepared') }
			stage := migrate(&current_text, &migration.trees[0].patterns, &migration.trees[0].query, host)!
			if stage.changed {
				current_text = stage.text.clone()
				changed = true
			}
		} else {
			// Rust str::trim recognizes Unicode whitespace. This early None
			// also discards an earlier tree stage that produced only whitespace.
			if unicode_blank(&current_text) { return MigrationResult{} }
			old_value := host.parse_json(&current_text)!
			mut new_value := old_value.clone()
			host.apply_json(&migration.descriptor, mut new_value)!
			if !json_values_equal(&old_value, &new_value) {
				mut work := JsonUpdate{ current: current_text.clone(), indent: json_indent_size }
				host.update_json(mut work, &old_value, &new_value)!
				mut migrated_text := current_text.clone()
				// JSON edits are already ordered by settings_json and can use
				// coordinates relative to the preceding edit's result.
				for j in 0 .. work.edits.len {
					migrated_text = replace_range(&migrated_text, &work.edits[j])!
				}
				current_text = migrated_text
				changed = true
			}
		}
	}
	if !changed || current_text == *text { return MigrationResult{} }
	return MigrationResult{ changed: true, text: current_text }
}

pub fn migrate_keymap(mut engine Migrator, text &string) !MigrationResult {
	plan := keymap_migrations()
	// Coercing &LazyLock<Query> to &Query constructs all queries before the
	// runner's empty/whitespace/error early returns. Preserve that ordering.
	prepared := prepare_migrations(mut engine, &plan)!
	return run_migrations(text, &prepared, &engine.host)
}

pub fn migrate_settings(mut engine Migrator, text &string) !MigrationResult {
	plan := settings_migrations()
	prepared := prepare_migrations(mut engine, &plan)!
	return run_migrations(text, &prepared, &engine.host)
}
