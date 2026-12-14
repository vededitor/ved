// vtest vflags: -ownership -no-skip-unused
module skillcreatorpage

import modules.extensions.wasmhostv080 as api

#include "@VMODROOT/modules/extensions/wasmhostv080/runtime_fixture.h"

fn C.runtime_test_reset()
fn C.runtime_test_allocate(int, int, uint) u64
fn C.runtime_test_release(u64)
fn C.runtime_test_live() u32

fn render_release(id u64) { C.runtime_test_release(id) }

fn render_native() api.Handle {
	return api.handle(C.runtime_test_allocate(0, 0, 0), .state, render_release)
}

fn render_page() SkillCreatorPage {
	owner := render_native()
	return SkillCreatorPage{ focus_owner: owner.clone(), fs: owner.clone(), http_client: owner.clone(), url_editor: owner.clone(), name_editor: owner.clone(), description_editor: owner.clone(), body_editor: owner.clone(), settings_window: owner.downgrade(), scroll_handle: owner.clone(), wake_registration: owner.clone() }
}

struct RenderFixture {
	owner api.Handle
mut:
	focused            bool
	next_count         int
	previous_count     int
	tab_indices        []int
	tab_stops          []bool
	cloned_actions     []u64
	dispatched_actions []u64
}

fn (mut host RenderFixture) theme() PageTheme {
	return PageTheme{ error_border: PageColor{ h: 1 }, border_focused: PageColor{ h: 2 }, border: PageColor{ h: 3 }, editor_background: PageColor{ h: 4 }, text: PageColor{ h: 5 }, border_variant: PageColor{ h: 6, a: 0.5 }, buffer_font_family: 'test mono', buffer_font_features: host.owner.clone(), buffer_font_weight: 500.5, buffer_line_height: 1.25, local_player: host.owner.clone(), syntax: host.owner.clone(), inlay_hints_style: host.owner.clone(), edit_prediction_styles: host.owner.clone() }
}

fn (mut host RenderFixture) editor_focus(editor &api.Handle) api.Handle { return editor.clone() }

fn (mut host RenderFixture) contains_focused(focus &api.Handle) bool { return host.focused }

fn (mut host RenderFixture) focus_with_tab(focus api.Handle, index int, stop bool) api.Handle {
	host.tab_indices << index
	host.tab_stops << stop
	return focus
}

fn (mut host RenderFixture) focus_next() { host.next_count++ }

fn (mut host RenderFixture) focus_previous() { host.previous_count++ }

fn (mut host RenderFixture) boxed_clone_action(action &api.Handle) api.Handle {
	host.cloned_actions << action.id()
	return render_native()
}

fn (mut host RenderFixture) dispatch_action(action api.Handle) {
	host.dispatched_actions << action.id()
	drop_owned(action)
}

fn test_url_import_idle_fetching_and_error() {
	C.runtime_test_reset()
	mut page := render_page()
	idle := page.render_url_import()
	assert idle.layout.direction == .vertical && idle.layout.shrink_zero
	assert idle.children[0].children[0].label == 'Import from URL'
	assert idle.children[0].children[1].label_color == .muted
	assert idle.children[1].entities[0].id() == page.url_editor.id()
	assert idle.children[2].label.contains('GITHUB_TOKEN')
	assert idle.children[2].size == .small && idle.children[2].label_color == .muted
	page.url_import_status = UrlImportStatus{ kind: .fetching }
	fetching := page.render_url_import()
	assert fetching.children[2].kind == .loading
	assert fetching.children[2].label == 'Fetching and parsing…'
	page.url_import_status = UrlImportStatus{ kind: .error, error: 'request failed' }
	failed := page.render_url_import()
	assert failed.children[2].layout.direction == .horizontal
	assert failed.children[2].children[0].x_circle
	assert failed.children[2].children[0].label_color == .error
	assert failed.children[2].children[1].label == 'request failed'
}

fn test_form_fields_and_toggle_include_all_children() {
	C.runtime_test_reset()
	mut page := render_page()
	mut host := RenderFixture{ owner: render_native() }
	plain := page.render_form_fields(mut host)
	assert plain.id == 'skill-creator-form-fields'
	assert plain.layout.grow_one && plain.layout.shrink_zero && plain.layout.gap == 4
	assert plain.children.len == 4
	assert plain.children[0].children[0].label == 'Front-matter'
	assert plain.children[0].children[1].entities[0].id() == page.name_editor.id()
	assert plain.children[0].children[2].entities[0].id() == page.description_editor.id()
	assert plain.children[2].kind == .divider
	assert plain.children[3].children.len == 2
	assert plain.children[3].children[0].label == 'Skill Content'
	page.body_error = 'body missing'
	page.disable_model_invocation = true
	failed := page.render_form_fields(mut host)
	assert failed.children[3].children.len == 3
	assert failed.children[3].children[2].label == 'body missing'
	assert failed.children[3].children[2].label_color == .error
	toggle := page.render_optional_params()
	assert toggle.id == 'disable-model-invocation'
	assert toggle.toggle_state
	assert toggle.tab_index or { panic('missing toggle tab') } == disable_model_invocation_tab_index
	assert toggle.direct_action or { panic('missing toggle listener') } == .toggle_disable_model_invocation
	page_weak := page.focus_owner.downgrade()
	host_weak := host.owner.downgrade()
	drop_owned(plain)
	drop_owned(failed)
	drop_owned(toggle)
	drop_owned(page)
	drop_owned(host)
	assert page_weak.upgrade() == none
	assert host_weak.upgrade() == none
	assert C.runtime_test_live() == 0
}

fn test_body_border_precedence_focus_and_editor_style() {
	C.runtime_test_reset()
	mut page := render_page()
	mut host := RenderFixture{ owner: render_native() }
	plain := page.render_body_field(mut host)
	assert (plain.layout.border_color or { panic('missing border') }).h == 3
	host.focused = true
	focused := page.render_body_field(mut host)
	assert (focused.layout.border_color or { panic('missing border') }).h == 2
	page.body_error = 'invalid'
	failed := page.render_body_field(mut host)
	assert (failed.layout.border_color or { panic('missing border') }).h == 1
	assert (failed.layout.background or { panic('missing background') }).h == 4
	assert failed.layout.min_height or { panic('missing height') } == 160
	assert failed.layout.padding == 2.5 && failed.layout.border_width == 1
	assert failed.layout.rounded_md && failed.layout.overflow == .hidden
	assert failed.focus_handles[0].id() == page.body_editor.id()
	assert failed.children[0].kind == .editor
	style := &failed.children[0].editor_styles[0]
	assert style.text_color.h == 5
	assert style.font_family == 'test mono'
	assert style.font_size_rem == 0.875 && style.font_weight == 500.5
	assert style.line_height_relative == 1.25
	assert style.text_defaults && style.editor_defaults
	assert host.tab_indices == [body_field_tab_index, body_field_tab_index, body_field_tab_index]
	assert host.tab_stops == [true, true, true]
}

fn test_footer_keeps_direct_save_callback_and_error_loading_state() {
	C.runtime_test_reset()
	mut page := render_page()
	mut host := RenderFixture{ owner: render_native() }
	plain := page.render_footer(mut host)
	assert plain.children.len == 1 && plain.layout.gap == 0
	assert plain.layout.padding_x == 8 && plain.layout.padding_y == 2.5
	assert plain.layout.border_top_width == 1
	assert (plain.layout.border_color or { panic('missing border') }).a == f32(0.2)
	button := &plain.children[0].children[0]
	assert button.label == 'Save Skill' && !button.loading
	assert button.direct_action or { panic('missing direct save') } == .save
	assert button.actions.len == 0
	assert button.tab_index or { panic('missing save tab') } == save_button_tab_index
	assert button.size == .medium && button.button_style == .outlined
	page.saving = true
	page.save_error = 'disk full'
	saving := page.render_footer(mut host)
	assert saving.layout.gap == 2 && saving.children.len == 2
	assert saving.children[0].kind == .banner && saving.children[0].error_severity
	assert saving.children[0].children[0].label == 'disk full'
	assert saving.children[1].children[0].loading
	assert saving.children[1].children[0].label == 'Saving…'
}

fn test_focus_actions_and_boxed_sequence_preserve_order() {
	C.runtime_test_reset()
	mut page := render_page()
	mut host := RenderFixture{ owner: render_native() }
	page.focus_next_field(mut host)
	page.focus_previous_field(mut host)
	page.on_menu_next(mut host)
	page.on_menu_prev(mut host)
	assert host.next_count == 2 && host.previous_count == 2
	focus := page.focus_handle()
	assert focus.id() == page.focus_owner.id()
	actions := [render_native(), render_native()]
	dispatch_action_sequence(&actions, mut host)
	assert host.cloned_actions == [actions[0].id(), actions[1].id()]
	assert host.dispatched_actions.len == 2
	assert host.dispatched_actions[0] != actions[0].id()
	assert host.dispatched_actions[1] != actions[1].id()
	assert C.runtime_test_live() == 4
}

fn detached_render(mut host RenderFixture) Element {
	mut page := render_page()
	return page.render(mut host)
}

fn test_render_tree_retains_native_owners_after_page_is_dropped() {
	C.runtime_test_reset()
	mut host := RenderFixture{ owner: render_native() }
	mut rendered := detached_render(mut host)
	assert C.runtime_test_live() == 2
	assert_rendered_tree(&rendered)
	weak := rendered.focus_handles[0].downgrade()
	held := weak.upgrade() or { panic('rendered owner expired') }
	drop_owned(held)
	drop_owned(rendered)
	assert weak.upgrade() == none
	assert C.runtime_test_live() == 1
}

fn assert_rendered_tree(rendered &Element) {
	assert rendered.id == 'skill-creator' && rendered.key_context == 'SkillCreator'
	assert rendered.actions == [PageAction.action_sequence, .save, .cancel, .focus_next,
		.focus_previous, .menu_next, .menu_previous]
	assert rendered.layout.size_full && rendered.layout.overflow == .hidden
	assert rendered.children.len == 2
	content := &rendered.children[0]
	assert content.vertical_scrollbar && content.layout.flex_one
	assert content.layout.min_height or { panic('missing height') } == 0
	form := &content.children[0]
	assert form.id == 'skill-creator-form' && form.tab_group
	assert form.tab_index or { panic('missing tab') } == 0
	assert !(form.tab_stop or { panic('missing stop') })
	assert form.layout.size_full && form.layout.overflow == .scroll_y
	assert form.layout.padding_x == 8 && form.layout.padding_y == 4
	assert form.children.len == 3 && form.children[1].layout.grow_one
	assert form.children[1].layout.shrink_zero
	assert content.scroll_handles[0].id() == form.scroll_handles[0].id()
}

fn test_final_render_native_allocation_balance() {
	C.runtime_test_reset()
	assert C.runtime_test_live() == 0
}
