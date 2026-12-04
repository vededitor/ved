// SPDX-License-Identifier: GPL-3.0-or-later
module editoractions

import sync.arc
import json2

fn test_all_names_registration_aliases_and_unit_builders() {
	all := all_action_definitions()
	assert all.len == 310
	registered := registered_actions()
	assert registered.len == 309
	mut names := map[string]bool{}
	mut unit_count := 0
	mut alias_count := 0
	input := '{"arbitrary":[1,true,null]}'
	for definition in all {
		assert definition.name !in names
		names[definition.name] = true
		if definition.shape == .unit {
			action := build_action(&definition.name, &input) or { panic(err) }
			assert action.payload == 'null'
			assert action.kind == definition.kind
			assert definition.json_schema() == none
			unit_count++
		}
		for alias in definition.aliases {
			action := build_action(alias, &input) or { panic(err) }
			assert action.name == definition.name
			alias_count++
		}
	}
	assert unit_count == 265 && alias_count == 4
	go_action := 'go_to_line::Toggle'
	assert (lookup_action(&go_action) or { panic('missing override') }).kind == .toggle_go_to_line
	fold := 'editor::FoldAtLevel_1'
	assert (lookup_action(&fold) or { panic('missing numeric override') }).kind == .fold_at_level1
	private := 'DiffClipboardWithSelectionData'
	assert lookup_action(&private) == none
}

fn test_manual_and_serde_defaults_stay_distinct() {
	empty := '{}'
	assert default_toggle_comments().comment_empty_lines
	assert default_find_all_references().always_open_multibuffer
	assert !default_move_to_beginning_of_line().stop_at_soft_wraps
	assert !default_move_to_end_of_line().stop_at_soft_wraps
	assert !default_add_selection_above().skip_soft_wrap
	assert !default_add_selection_below().skip_soft_wrap
	assert (build_move_to_beginning_of_line(&empty) or { panic(err) }).stop_at_soft_wraps
	assert (build_move_to_end_of_line(&empty) or { panic(err) }).stop_at_soft_wraps
	assert (build_add_selection_above(&empty) or { panic(err) }).skip_soft_wrap
	assert (build_add_selection_below(&empty) or { panic(err) }).skip_soft_wrap
	assert !(build_select_to_beginning_of_line(&empty) or { panic(err) }).stop_at_soft_wraps
	assert (build_toggle_comments(&empty) or { panic(err) }).comment_empty_lines
	assert (build_find_all_references(&empty) or { panic(err) }).always_open_multibuffer
	explicit := '{"comment_empty_lines":false,"advance_downwards":true}'
	comments := build_toggle_comments(&explicit) or { panic(err) }
	assert !comments.comment_empty_lines && comments.advance_downwards
}

fn test_unknown_skipped_required_and_positional_fields() {
	empty := '{}'
	if _ := build_edit_review_comment(&empty) { assert false }
	unknown := '{"unknown":false}'
	if _ := build_select_next(&unknown) { assert false }
	skipped := '{"quick_launch":true}'
	if _ := build_toggle_code_actions(&skipped) { assert false }
	ignored := build_toggle_code_actions(&empty) or { panic(err) }
	assert !ignored.quick_launch && ignored.deployed_from == none
	positional := '[true,false]'
	comments := build_toggle_comments(&positional) or { panic(err) }
	assert comments.advance_downwards && !comments.ignore_indent && comments.comment_empty_lines
	too_many := '[true,false,true,false]'
	if _ := build_toggle_comments(&too_many) { assert false }
	identifier := '[42]'
	assert (build_delete_review_comment(&identifier) or { panic(err) }).id == 42
	duplicate := '{"replace_newest":false,"replace_newest":true}'
	assert (build_select_next(&duplicate) or { panic(err) }).replace_newest
}

fn test_numeric_newtypes_and_optional_strings() {
	number := '4294967295'
	assert (build_fold_at_level(&number) or { panic(err) }).value == u32(4294967295)
	for invalid in ['4294967296','-1','1.0','"1"','null'] { if _ := build_fold_at_level(invalid) { assert false } }
	for invalid in ['{"id":-1}','{"id":1.0}','{"id":null}','{"id":"1"}'] { if _ := build_edit_review_comment(invalid) { assert false } }
	max_id := '{"id":18446744073709551615}'
	assert (build_edit_review_comment(&max_id) or { panic(err) }).id == ~u64(0)
	input := r'"hello\n世界"'
	assert (build_handle_input(&input) or { panic(err) }).value == 'hello\n世界'
	snippet := r'{"language":"v","name":null,"snippet":"println(\"hi\")"}'
	parsed := build_insert_snippet(&snippet) or { panic(err) }
	assert parsed.language or { '' } == 'v'
	assert parsed.name == none
	assert parsed.snippet or { '' } == 'println("hi")'
	bad := '{"snippet":[]}'
	if _ := build_insert_snippet(&bad) { assert false }
}

fn test_enum_and_untagged_severity_rules() {
	for value in ['"V4"','{"V4":null}'] { assert parse_uuid_version(value) or { panic(err) } == .v4 }
	bad_uuid := '"v4"'
	if _ := parse_uuid_version(&bad_uuid) { assert false }
	for value in ['{"open_results_in":"picker"}','{"open_results_in":{"picker":null}}'] {
		assert (build_go_to_definition(value) or { panic(err) }).open_results_in or { OpenResultsIn.multi_buffer } == .picker
	}
	reveal := '{"reveal":"no_focus"}'
	assert (build_spawn_nearest_task(&reveal) or { panic(err) }).reveal == .no_focus
	empty := '{}'
	assert (build_spawn_nearest_task(&empty) or { panic(err) }).reveal == .always
	severity := '{"severity":"warning"}'
	assert (build_go_to_diagnostic(&severity) or { panic(err) }).severity.only or { DiagnosticSeverity.hint } == .warning
	range := '{"severity":{"min":"information","ignored":4}}'
	filter := (build_go_to_previous_diagnostic(&range) or { panic(err) }).severity
	assert filter.only == none && filter.min == .information && filter.max == .error
	sequence := '{"severity":["warning"]}'
	assert (build_go_to_diagnostic(&sequence) or { panic(err) }).severity.min == .warning
	bad := '{"severity":{"min":null}}'
	if _ := build_go_to_diagnostic(&bad) { assert false }
}

fn test_canonical_messages_cloning_and_schemas() {
	name := 'editor::ToggleComments'
	first := '{}'
	second := '{"ignore_indent":false,"comment_empty_lines":true,"advance_downwards":false}'
	left := build_action(&name,&first) or { panic(err) }
	right := build_action(&name,&second) or { panic(err) }
	assert left.partial_eq(&right)
	copy := left.clone()
	assert copy.partial_eq(&left)
	definition := definition_for_kind(.edit_review_comment)
	schema := definition.json_schema() or { panic('required schema') }
	decoded := json2.decode[map[string]json2.Any](schema) or { panic(err) }
	assert 'properties' in decoded && 'required' in decoded
	assert schema.contains('"required":["id"]')
	private := definition_for_kind(.diff_clipboard_with_selection_data)
	assert private.json_schema() == none
	if _ := build_diff_clipboard_with_selection_data(&first) { assert false }
}

fn make_owned_snippet() InsertSnippet {
	text := '{"snippet":"body","language":"v"}'
	return build_insert_snippet(&text) or { panic(err) }
}

fn test_owned_strings_survive_input_drop_and_clone() {
	first := make_owned_snippet()
	copy := first.clone()
	assert copy.snippet or { '' } == 'body'
	assert first.partial_eq(&copy)
}

fn hold_diff(editor &arc.Arc[EditorHandle]) {
	first := new_clipboard_diff('text', editor.clone())
	assert editor.strong_count() == 2
	copy := first.clone()
	assert editor.strong_count() == 3
	assert first.partial_eq(&copy)
}

fn test_native_editor_entity_retains_and_releases() {
	editor := arc.new(EditorHandle{id: 8})
	hold_diff(&editor)
	assert editor.strong_count() == 1
}

fn test_native_code_action_source_variant_equality() {
	first := ToggleCodeActions{deployed_from:CodeActionSource{kind:.quick_action_bar,display_row:99}}
	second := ToggleCodeActions{deployed_from:CodeActionSource{kind:.quick_action_bar}}
	assert first.partial_eq(&second)
	indicator := ToggleCodeActions{deployed_from:CodeActionSource{kind:.indicator,display_row:2}}
	other_row := ToggleCodeActions{deployed_from:CodeActionSource{kind:.indicator,display_row:3}}
	run_menu := ToggleCodeActions{deployed_from:CodeActionSource{kind:.run_menu,display_row:2}}
	assert !indicator.partial_eq(&other_row)
	assert !indicator.partial_eq(&run_menu)
	assert !first.partial_eq(&ToggleCodeActions{})
}

fn test_json_value_adapter_keeps_ordinary_type_keys_and_number_tokens() {
	input := '{"severity":{"_type":"Null","extra":1}}'
	filter := (build_go_to_diagnostic(&input) or { panic(err) }).severity
	assert filter.only == none && filter.min == .hint && filter.max == .error
	for invalid in ['{"id":1e0}','{"id":18446744073709551616}','{"id":-0}'] {
		if _ := build_edit_review_comment(invalid) { assert false }
	}
	unit_name := 'editor::Backspace'
	for invalid in ['1e999','[1,]','{"x":true,}','01','"unterminated'] {
		if _ := build_action(&unit_name,invalid) { assert false }
	}
}
