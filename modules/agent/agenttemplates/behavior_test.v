module agenttemplates

import sync.arc

#include "@VMODROOT/modules/agent/agenttemplates/native_fixture.h"
fn C.zed_v_template_counter_new() voidptr
fn C.zed_v_template_acquire(voidptr) u64
fn C.zed_v_template_is_live(u64) int
fn C.zed_v_template_release(u64)
fn C.zed_v_template_acquisitions(voidptr) int
fn C.zed_v_template_releases(voidptr) int
fn C.zed_v_template_counter_free(voidptr)

fn fixture_strict(id u64, strict bool) ! {
	assert id == 9 && strict
}

fn fixture_helper(id u64, name &string, helper ContainsHelper) ! {
	assert id == 9 && *name == 'contains'
	request := Helper{parameters: [Value{kind: .array, array: [Value{kind: .text, text: 'terminal'}]}, Value{kind: .text, text: 'terminal'}]}
	mut output := Output{}
	helper(&request, mut output)!
	assert output.text == 'true'
}

fn fixture_assets(id u64, assets &Assets) ! {
	assert id == 9
	assert assets.crate_relative == 'src/templates'
	assert assets.root_relative == 'crates/agent/src/templates'
	assert assets.include == ['*.hbs']
}

fn fixture_render(id u64, name &string, value &Value) !string {
	assert id == 9
	if *name == 'failure.hbs' { return error('strict mode: missing field') }
	assert *name == 'system_prompt.hbs'
	assert value.kind == .object
	return value.object['date'].text.clone()
}

fn fixture_release(id u64) { assert id == 9 }

fn fixture_engine() !Handlebars {
	return Handlebars{id: 9, set_strict_mode: fixture_strict, register_helper: fixture_helper,
		register_embed_templates: fixture_assets, render: fixture_render, release: fixture_release}
}

fn helper_error(helper &Helper, write_error ?string) string {
	mut output := Output{write_error: write_error}
	contains(helper, mut output) or { return err.msg() }
	return ''.to_owned()
}

fn test_contains_missing_parameters_and_output_error() {
	assert helper_error(&Helper{}, none) == 'contains: missing or invalid list parameter'
	assert helper_error(&Helper{parameters: [Value{kind: .text, text: 'bad'}]}, none) == 'contains: missing or invalid list parameter'
	assert helper_error(&Helper{parameters: [Value{kind: .array}]}, none) == 'contains: missing or invalid query parameter'
	request := Helper{parameters: [Value{kind: .array, array: [Value{kind: .text, text: 'git'}]}, Value{kind: .text, text: 'git'}]}
	assert helper_error(&request, 'write failed') == 'write failed'
}

fn test_contains_structural_equality_absence_and_empty_lists() {
	nested := Value{kind: .object, object: {'items': Value{kind: .array, array: [Value{kind: .integer, integer: -3}, Value{kind: .boolean, boolean: true}]}}}
	request := Helper{parameters: [Value{kind: .array, array: [nested.clone(), nested.clone()]}, nested.clone()]}
	mut output := Output{text: 'prefix:'.to_owned()}
	contains(&request, mut output) or { panic(err) }
	assert output.text == 'prefix:true'
	missing := Helper{parameters: [Value{kind: .array, array: [nested.clone()]}, Value{kind: .null_value}]}
	mut absent := Output{text: 'unchanged'.to_owned()}
	contains(&missing, mut absent) or { panic(err) }
	assert absent.text == 'unchanged'
	empty := Helper{parameters: [Value{kind: .array}, Value{}]}
	contains(&empty, mut absent) or { panic(err) }
	assert absent.text == 'unchanged'
	assert !Value{kind: .integer, integer: 1}.equals(&Value{kind: .text, text: '1'})
}

fn test_system_prompt_serializes_all_fields_flattens_project_and_propagates_render() {
	project := ProjectContext{serialized_fields: {'project_name': Value{kind: .text, text: 'zed'.to_owned()}}}
	template := SystemPromptTemplate{
		project: &project
		available_tools: ['terminal'.to_owned(), 'read_file'.to_owned()]
		model_name: 'test-model'.to_owned()
		date: '2026-01-01'.to_owned()
		user_agents_md: 'Be concise'.to_owned()
		sandboxing: true
		is_linux: true
		is_windows: false
		shell: 'bash'.to_owned()
	}
	input := template.as_template()
	assert input.template_name == 'system_prompt.hbs'
	assert input.value.object.len == 9
	assert input.value.object['project_name'].text == 'zed'
	assert input.value.object['available_tools'].array[1].text == 'read_file'
	assert input.value.object['model_name'].text == 'test-model'
	assert input.value.object['user_agents_md'].text == 'Be concise'
	assert input.value.object['sandboxing'].boolean && input.value.object['is_linux'].boolean
	assert !input.value.object['is_windows'].boolean
	assert input.value.object['shell'].text == 'bash'
	host := Host{new_handlebars: fixture_engine}
	templates := new_templates(&host)
	assert template.render(templates.get()) or { panic(err) } == '2026-01-01'
	failure := TemplateInput{template_name: 'failure.hbs'}
	if _ := render_template(&failure, templates.get()) {
		assert false
	} else { assert err.msg() == 'strict mode: missing field' }
	assert project.serialized_fields['project_name'].text == 'zed'
}

fn expired_templates() arc.Weak[Templates] {
	host := Host{new_handlebars: fixture_engine}
	templates := new_templates(&host)
	copy := templates.clone()
	assert templates.strong_count() == 2
	assert arc.ptr_eq(&templates, &copy)
	return templates.downgrade()
}

fn test_arc_shared_identity_expiry_and_absent_optional_fields() {
	weak := expired_templates()
	assert weak.upgrade() == none
	project := ProjectContext{}
	input := SystemPromptTemplate{project: &project}.as_template()
	assert input.value.object['model_name'].kind == .null_value
	assert input.value.object['user_agents_md'].kind == .null_value
	assert input.value.object['available_tools'].array.len == 0
}

fn tracked_render(id u64, name &string, value &Value) !string {
	assert C.zed_v_template_is_live(id) == 1
	return fixture_render(9, name, value)!
}

fn tracked_release(id u64) { C.zed_v_template_release(id) }

fn native_templates(counter voidptr) arc.Arc[Templates] {
	return arc.new(Templates{engine: Handlebars{
		id: C.zed_v_template_acquire(counter)
		render: tracked_render
		release: tracked_release
	}})
}

fn clone_native_owner(owner &arc.Arc[Templates], counter voidptr) {
	copy := owner.clone()
	assert copy.strong_count() == 2
	assert C.zed_v_template_releases(counter) == 0
	input := TemplateInput{template_name: 'system_prompt.hbs', value: Value{kind: .object,
		object: {'date': Value{kind: .text, text: '2026-01-01'}}}}
	assert render_template(&input, copy.get()) or { panic(err) } == '2026-01-01'
}

fn shared_native_scope(counter voidptr) {
	owner := native_templates(counter)
	clone_native_owner(&owner, counter)
	assert owner.strong_count() == 1
	assert C.zed_v_template_acquisitions(counter) == 1
	assert C.zed_v_template_releases(counter) == 0
}

fn failing_native_scope(counter voidptr) !string {
	owner := native_templates(counter)
	copy := owner.clone()
	assert owner.strong_count() == 2
	assert C.zed_v_template_releases(counter) == 0
	input := TemplateInput{template_name: 'failure.hbs'}
	return render_template(&input, copy.get())!
}

fn test_native_release_once_after_last_shared_owner_leaves_scope() {
	counter := C.zed_v_template_counter_new()
	defer { C.zed_v_template_counter_free(counter) }
	shared_native_scope(counter)
	assert C.zed_v_template_acquisitions(counter) == 1
	assert C.zed_v_template_releases(counter) == 1
}

fn test_failed_render_drops_shared_native_handle_exactly_once() {
	counter := C.zed_v_template_counter_new()
	defer { C.zed_v_template_counter_free(counter) }
	if _ := failing_native_scope(counter) {
		assert false
	} else { assert err.msg() == 'strict mode: missing field' }
	assert C.zed_v_template_acquisitions(counter) == 1
	assert C.zed_v_template_releases(counter) == 1
}
