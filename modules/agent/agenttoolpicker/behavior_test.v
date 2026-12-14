module agenttoolpicker

import sync.arc

#include "@VMODROOT/modules/agent/agenttoolpicker/ownership_checks/counters.h"

fn C.toolpicker_reset()
fn C.toolpicker_release(u64)
fn C.toolpicker_released(u64) int
fn C.toolpicker_write(int)
fn C.toolpicker_dismiss(u64)
fn C.toolpicker_create(int)
fn C.toolpicker_count(int) int

fn release(token u64) { C.toolpicker_release(token) }

fn dismiss(token u64) { C.toolpicker_dismiss(token) }

fn write_settings(write SettingsWrite) ! {
	assert write.fs.get().token == 17 && write.profile_id == 'profile' && write.tool_name == 'read'
	C.toolpicker_write(int(write.enabled))
}

fn create_picker(delegate ToolPickerDelegate, uniform bool, embedded bool) !Resource {
	assert embedded
	assert delegate.profile_id == 'profile'
	C.toolpicker_create(int(uniform))
	return Resource{ token: 200, release: release }
}

fn focus(token u64) !Resource {
	assert token == 200
	return Resource{ token: 201, release: release }
}

fn host() Host {
	return Host{ create_picker: create_picker, focus: focus, update_settings_file: write_settings, dismiss: dismiss }
}

fn test_builtin_matching_is_case_sensitive_and_clamps_current_selection() {
	parent := resource(100, release)
	picker := resource(200, release)
	mut delegate := builtin_delegate(['Alpha'.clone(), 'alphabet'.clone(), 'mallet'.clone()], resource(17, release), 'profile', ProfileSettings{}, &parent)
	assert delegate.match_count() == 0 && delegate.placeholder_text() == 'Search built-in tools…'
	task := delegate.update_matches('al'.clone(), &picker)
	result := task.compute()
	delegate.set_selected_index(9)
	assert delegate.apply_matches(result, &picker)
	assert picker.strong_count() == 1
	assert delegate.match_count() == 2 && delegate.selected_index() == 1
	assert delegate.can_select(0) && !delegate.can_select(3)
	first := delegate.render_match(0, true) or { panic('missing row') }
	assert first.label == 'alphabet' && first.selected && first.inset && first.sparse && !first.check_icon
	second := delegate.render_match(1, false) or { panic('missing row') }
	assert second.label == 'mallet'
	empty := delegate.update_matches('not found', &picker).compute()
	assert delegate.apply_matches(empty, &picker) && delegate.match_count() == 0 && delegate.selected_index() == 0
	assert picker.strong_count() == 1
}

fn test_mcp_provider_order_headers_and_name_order() {
	parent := resource(100, release)
	picker := resource(200, release)
	servers := [RegistryServer{ id: 'zeta', tools: ['run_second', 'run_first'] },
		RegistryServer{ id: 'alpha', tools: ['run_alpha', 'ignored'] }]
	mut delegate := mcp_delegate(&servers, resource(17, release), 'profile', ProfileSettings{ enable_all_context_servers: true }, &parent)
	assert delegate.placeholder_text() == 'Search MCP tools…'
	result := delegate.update_matches('run_', &picker).compute()
	assert delegate.apply_matches(result, &picker)
	assert delegate.match_count() == 5 && !delegate.can_select(0) && delegate.can_select(1) && !delegate.can_select(2)
	first := delegate.render_match(0, false) or { panic('missing header') }
	assert first.label == 'alpha' && first.xsmall && first.muted && first.border_top_px == 0
	second := delegate.render_match(2, false) or { panic('missing header') }
	assert second.label == 'zeta' && second.margin_top_rems == 0.25 && second.padding_top_rems == 0.5 && second.border_top_px == 1
	row3 := delegate.render_match(3, false) or { panic('missing tool') }
	row4 := delegate.render_match(4, false) or { panic('missing tool') }
	assert row3.label == 'run_second' && row4.label == 'run_first' && row3.check_icon && row3.check_success
}

fn test_confirm_toggles_local_state_and_captures_write() {
	C.toolpicker_reset()
	parent := resource(100, release)
	picker := resource(200, release)
	host := host()
	mut delegate := builtin_delegate(['read'], resource(17, release), 'profile', ProfileSettings{}, &parent)
	result := delegate.update_matches('', &picker).compute()
	assert delegate.apply_matches(result, &picker)
	delegate.confirm(&host) or { panic(err) }
	row := delegate.render_match(0, false) or { panic('missing row') }
	assert row.check_icon && C.toolpicker_count(0) == 1 && C.toolpicker_count(3) == 1
	delegate.confirm(&host) or { panic(err) }
	assert C.toolpicker_count(0) == 2 && C.toolpicker_count(3) == 0
	delegate.set_selected_index(99)
	delegate.confirm(&host) or { panic(err) }
	assert C.toolpicker_count(0) == 2
}

fn test_server_default_display_and_confirm_entry_default_are_distinct() {
	C.toolpicker_reset()
	parent := resource(100, release)
	picker := resource(200, release)
	host := host()
	servers := [RegistryServer{ id: 'server', tools: ['read'] }]
	mut delegate := mcp_delegate(&servers, resource(17, release), 'profile', ProfileSettings{ enable_all_context_servers: true }, &parent)
	result := delegate.update_matches('', &picker).compute()
	assert delegate.apply_matches(result, &picker)
	delegate.confirm(&host) or { panic(err) }
	assert C.toolpicker_count(0) == 0
	delegate.set_selected_index(1)
	before := delegate.render_match(1, false) or { panic('missing row') }
	assert before.check_icon
	// Source confirm() defaults a missing explicit entry to false, even when
	// render_match() displays the profile's enable-all fallback as true.
	delegate.confirm(&host) or { panic(err) }
	assert C.toolpicker_count(3) == 1
	assert delegate.profile_settings.context_servers['server'].tools['read']
}

fn test_write_inserts_defaults_and_preserves_existing_profile_fields() {
	fs := resource(17, release)
	defaults := ProfileSettings{
		name:                       'Default'.clone()
		tools:                      {
			'other': true
		}
		enable_all_context_servers: true
		context_servers:            {
			'server': ServerPreset{
				tools: {
					'extra': true
				}
			}
		}
		default_model:              [ModelSelection{ encoded: '{"provider":"p","model":"m","extra":7}'.clone() }]
	}
	write := SettingsWrite{ fs: fs.clone(), profile_id: 'profile', default_profile: defaults.clone(), server_ids: ['server'], tool_name: 'read', enabled: true }
	mut settings := SettingsContent{}
	write.apply(mut settings)
	assert settings.has_agent && settings.has_profiles
	assert settings.profiles['profile'].name == 'Default'
	assert settings.profiles['profile'].tools['other']
	assert settings.profiles['profile'].context_servers['server'].tools['extra']
	assert settings.profiles['profile'].context_servers['server'].tools['read']
	assert settings.profiles['profile'].default_model[0].encoded == defaults.default_model[0].encoded
	settings.profiles['profile'].name = 'Existing'.clone()
	settings.profiles['profile'].enable_all_context_servers = false
	write_again := SettingsWrite{ fs: fs.clone(), profile_id: 'profile', default_profile: defaults.clone(), tool_name: 'read', enabled: false }
	write_again.apply(mut settings)
	assert settings.profiles['profile'].name == 'Existing'
	assert settings.profiles['profile'].enable_all_context_servers or { true } == false
	assert !settings.profiles['profile'].tools['read'] && settings.profiles['profile'].tools['other']
}

fn dead_target_task(delegate &ToolPickerDelegate) MatchResult {
	picker := resource(200, release)
	return delegate.update_matches('', &picker).compute()
}

fn test_expired_match_target_and_dismissal_lifetimes() {
	C.toolpicker_reset()
	parent := resource(100, release)
	fs := resource(17, release)
	weak_fs := fs.downgrade()
	mut delegate := builtin_delegate(['read'], fs, 'profile', ProfileSettings{}, &parent)
	result := dead_target_task(&delegate)
	replacement := resource(200, release)
	assert !delegate.apply_matches(result, &replacement)
	host := host()
	delegate.confirm(&host) or { panic(err) }
	assert C.toolpicker_count(1) == 1
	drop_owned(parent)
	delegate.dismissed(&host)
	assert C.toolpicker_count(1) == 1
	drop_owned(delegate)
	assert weak_fs.upgrade() == none
}

fn test_picker_constructors_focus_render_and_native_lifetime() {
	C.toolpicker_reset()
	parent := resource(100, release)
	host := host()
	delegate := builtin_delegate(['read'], resource(17, release), 'profile', ProfileSettings{}, &parent)
	picker := builtin_tools(delegate, &host) or { panic(err) }
	assert C.toolpicker_count(2) == 1
	focus_handle := picker.focus_handle(&host) or { panic(err) }
	assert focus_handle.token == 201
	rendered := picker.render()
	assert rendered.vertical
	drop_owned(picker)
	assert C.toolpicker_released(200) == 0
	drop_owned(rendered)
	assert C.toolpicker_released(200) == 1
	delegate2 := mcp_delegate(&[]RegistryServer{}, resource(17, release), 'profile', ProfileSettings{}, &parent)
	other := mcp_tools(delegate2, &host) or { panic(err) }
	assert C.toolpicker_count(2) == 0 && other.picker.get().token == 200
}

fn assert_retained_name(weak &arc.Weak[string]) {
	owner := weak.upgrade() or { panic('tool name released too soon') }
	assert *owner.get() == 'read'
	drop_owned(owner)
}

fn test_background_task_retains_items_without_retaining_delegate_or_fs() {
	C.toolpicker_reset()
	parent := resource(100, release)
	picker := resource(200, release)
	delegate := builtin_delegate(['read'.clone()], resource(17, release), 'profile', ProfileSettings{}, &parent)
	weak := delegate.items.get().items[0].name.downgrade()
	task := delegate.update_matches('read'.clone(), &picker)
	drop_owned(delegate)
	assert C.toolpicker_released(17) == 1
	assert_retained_name(&weak)
	result := task.compute()
	assert result.items.len == 1
	assert_retained_name(&weak)
	drop_owned(result)
	assert weak.upgrade() == none
	delegate2 := builtin_delegate(['read'.clone()], resource(17, release), 'profile', ProfileSettings{}, &parent)
	weak2 := delegate2.items.get().items[0].name.downgrade()
	cancelled := delegate2.update_matches('read'.clone(), &picker)
	drop_owned(delegate2)
	drop_owned(cancelled)
	assert weak2.upgrade() == none
}

fn assert_original_allocation(weak &arc.Weak[string], retained &arc.Arc[string]) {
	original := weak.upgrade() or { panic('original allocation was not retained') }
	assert arc.ptr_eq(&original, retained)
	drop_owned(original)
}

fn test_canonical_builtin_constructor_moves_original_name_allocations_in_order() {
	parent := resource(100, release)
	picker := resource(200, release)
	read_name := arc.new('read'.clone())
	write_name := arc.new('write'.clone())
	read_weak := read_name.downgrade()
	write_weak := write_name.downgrade()
	mut delegate := builtin_delegate_shared([read_name, write_name], resource(17, release), 'profile', ProfileSettings{}, &parent)
	assert delegate.items.get().items.len == 2
	assert *delegate.items.get().items[0].name.get() == 'read'
	assert *delegate.items.get().items[1].name.get() == 'write'
	assert_original_allocation(&read_weak, &delegate.items.get().items[0].name)
	assert_original_allocation(&write_weak, &delegate.items.get().items[1].name)
	assert delegate.items.get().items[0].name.strong_count() == 1
	assert delegate.items.get().items[1].name.strong_count() == 1
	result := delegate.update_matches('', &picker).compute()
	assert delegate.apply_matches(result, &picker)
	assert_original_allocation(&read_weak, &delegate.filtered_items[0].name)
	assert_original_allocation(&write_weak, &delegate.filtered_items[1].name)
	assert delegate.filtered_items[0].name.strong_count() == 2
	drop_owned(delegate)
	assert read_weak.upgrade() == none && write_weak.upgrade() == none
}

fn test_canonical_mcp_constructor_retains_original_registry_server_allocation() {
	parent := resource(100, release)
	picker := resource(200, release)
	server_id := arc.new('original-server'.clone())
	weak := server_id.downgrade()
	servers := [SharedRegistryServer{ id: server_id, tools: ['read'.clone(), 'write'.clone()] }]
	mut delegate := mcp_delegate_shared(&servers, resource(17, release), 'profile', ProfileSettings{}, &parent)
	assert delegate.items.get().items.len == 3
	assert servers[0].id.strong_count() == 4
	for index in 0 .. delegate.items.get().items.len {
		assert_original_allocation(&weak, &delegate.items.get().items[index].server_ids[0])
	}
	result := delegate.update_matches('', &picker).compute()
	assert delegate.apply_matches(result, &picker)
	assert servers[0].id.strong_count() == 7
	drop_owned(servers)
	for index in 0 .. delegate.filtered_items.len {
		assert_original_allocation(&weak, &delegate.filtered_items[index].server_ids[0])
	}
	assert delegate.filtered_items[0].server_ids[0].strong_count() == 6
	drop_owned(delegate)
	assert weak.upgrade() == none
}
