module gpuiactions
import json2
import sync.arc

fn build_example(value json2.Any) !Action {
	if value is map[string]json2.Any { assert value.len == 0 }
	return UnitAction{qualified_name:'editor::Example',concrete_type:'tests.Example'}
}
fn example_schema(mut generator SchemaGenerator) ?string {
	generator.definitions['example'] = '{"type":"object"}'
	return '{"$ref":"#/definitions/example"}'
}
fn example_metadata() MacroActionData {
	return MacroActionData{name:'editor::Example',type_id:'tests.Example',builder:build_example,schema:example_schema,aliases:['editor::OldExample'],deprecation:'use the new action',doc:'Example docs'}
}
fn failing_builder(value json2.Any) !Action { _ = value; return ExternalActionError{message:'bad parameters',source_text:'root cause'} }
fn build_registry() ActionRegistry { return new_action_registry([MacroActionBuilder{factory:example_metadata}]) }

fn test_builtin_types_equality_and_shared_unbind_clone() {
	registry := default_action_registry()
	action_key_1 := 'zed::NoAction'
	no_action := registry.build_action(&action_key_1,none) or { panic(err) }
	assert is_no_action(&no_action) && !is_unbind(&no_action)
	assert no_action.partial_eq(&no_action)
	assert action_debug(&no_action) == 'dyn Action { name: "zed::NoAction" }'
	action_key_2 := 'zed::Unbind'
	unbind := registry.build_action(&action_key_2,json2.Any('editor::NewLine')) or { panic(err) }
	copy := action_boxed_clone(&unbind)
	assert !arc.ptr_eq(&copy.owner,&unbind.owner)
	assert is_unbind(&unbind) && unbind.partial_eq(&copy) && !unbind.partial_eq(&no_action)
	raw_unbind := unbind.borrow()
	raw_copy := copy.borrow()
	if raw_unbind is Unbind {
		if raw_copy is Unbind { assert arc.ptr_eq(&raw_unbind.action_name,&raw_copy.action_name) } else { assert false }
	} else { assert false }
	spoof := own_action(UnitAction{qualified_name:'zed::NoAction',concrete_type:'gpuiactions.NoAction'})
	assert !is_no_action(&spoof)
	view := as_any(&no_action)
	assert view.get() is NoAction
	assert !(view.get() is UnitAction)
	assert arc.ptr_eq(&view.owner, &no_action.owner)
}

fn test_registry_alias_order_and_metadata() {
	registry := build_registry()
	names := registry.all_action_names()
	assert *names.values() == ['zed::NoAction','zed::Unbind','editor::OldExample','editor::Example']
	aliases := registry.deprecated_aliases()
	deprecations := registry.deprecation_messages()
	docs := registry.documentation()
	assert (*aliases.entries())['editor::OldExample'] == 'editor::Example'
	assert (*deprecations.entries())['editor::Example'] == 'use the new action'
	assert (*docs.entries())['editor::Example'] == 'Example docs'
	action_key_3 := 'editor::OldExample'
	alias := registry.build_action(&action_key_3,none) or { panic(err) }
	action_key_4 := 'tests.Example'
	canonical := registry.build_action_type(&action_key_4) or { panic(err) }
	assert alias.partial_eq(&canonical)
	action_key_5 := 'tests.Example'
	assert registry.try_resolve_action(&action_key_5)? == 'editor::Example'
	action_key_6 := 'missing'
	assert registry.try_resolve_action(&action_key_6) == none
}

fn test_schema_order_and_nested_optional_distinction() {
	registry := build_registry()
	mut generator := SchemaGenerator{}
	schemas := registry.action_schemas(mut generator)
	assert schemas.len == 4 && schemas[0].name == 'zed::NoAction'
	assert schemas[0].schema == none
	assert schemas[2].name == 'editor::OldExample' && schemas[2].schema? == schemas[3].schema?
	assert generator.definitions['example'] == '{"type":"object"}'
	action_key_7 := 'unknown'
	assert registry.action_schema_by_name(&action_key_7,mut generator) == none
	action_key_8 := 'zed::NoAction'
	unit := registry.action_schema_by_name(&action_key_8,mut generator) or { panic('registered action missing') }
	assert unit.value == none
	action_key_9 := 'editor::Example'
	data := registry.action_schema_by_name(&action_key_9,mut generator) or { panic('schema missing') }
	assert data.value? == '{"$ref":"#/definitions/example"}'
}

fn test_errors_retain_kind_requested_alias_and_source() {
	mut registry := build_registry()
	registry.insert_action(MacroActionData{name:'editor::Broken',type_id:'tests.Broken',builder:failing_builder,aliases:['editor::OldBroken']})
	action_key_10 := 'unknown'
	if _ := registry.build_action(&action_key_10,none) { assert false } else {
		assert err.msg() == 'Didn\'t find an action named "unknown"'
		if err is ActionBuildError { assert err.kind == .not_found; assert err.source() == none } else { assert false }
	}
	action_key_11 := 'editor::OldBroken'
	if _ := registry.build_action(&action_key_11,none) { assert false } else {
		assert err.msg() == 'Error while building action "editor::OldBroken": bad parameters'
		if err is ActionBuildError { assert err.kind == .build_error; assert err.source()? == 'root cause' } else { assert false }
	}
	action_key_12 := 'unregistered.Type'
	if _ := registry.build_action_type(&action_key_12) { assert false } else { assert err.msg() == 'no action type registered for unregistered.Type' }
	action_key_13 := 'zed::Unbind'
	if _ := registry.build_action(&action_key_13,none) { assert false } else { assert err.msg().contains('expected a string') }
}

fn test_static_action_contract_defaults_and_host_inventory() {
	data := MacroActionData{name:'extension::Unavailable',type_id:'extension.Type'}
	assert data.name_for_type() == 'extension::Unavailable'
	assert data.deprecated_aliases().len == 0
	assert data.deprecation_message() == none && data.documentation() == none
	mut generator := SchemaGenerator{}
	assert data.action_json_schema(mut generator) == none
	if _ := data.build(json2.Any(map[string]json2.Any{})) { assert false } else { assert err.msg() == 'GPUI action builder is not connected' }
	builders := [MacroActionBuilder{factory:example_metadata}]
	inventory := generate_list_of_all_registered_actions(&builders)
	assert inventory.len == 3 && inventory[2].name == 'editor::Example'
}
fn retained_names() ActionNames { registry := build_registry(); return registry.all_action_names() }
fn retained_docs() ActionMetadata { registry := build_registry(); return registry.documentation() }
fn test_returned_metadata_retains_storage_after_registry_drop() {
	names := retained_names()
	docs := retained_docs()
	assert (*names.values())[3] == 'editor::Example'
	assert (*docs.entries())['editor::Example'] == 'Example docs'
	other := names.clone()
	assert *other.values() == *names.values()
}

fn retained_any() AnyActionView {
    action := own_action(new_unbind('editor::Example'.to_owned()))
    return as_any(&action)
}
fn test_any_view_retains_exact_action_after_handle_drop() {
    view := retained_any()
    assert view.get().name() == 'zed::Unbind'
}

fn test_debug_quotes_action_name() {
	action := own_action(UnitAction{qualified_name: 'weird"\\name\n\t\x01', concrete_type:'example'})
	assert action_debug(&action) == r'dyn Action { name: "weird\"\\name\n\t\u{1}" }'
}
