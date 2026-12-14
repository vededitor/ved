module tabularheader

import sync.arc
import modules.ui.buttonlike as ui

struct TestRuntime {
mut:
	values      []FilterValue
	active      bool = true
	fail        bool
	toggles     int
	clears      int
	applied     int
	focus_count int
	logs        []string
}

fn (runtime &TestRuntime) get_filters_for_column(_ &arc.Arc[ViewLifetime], _ AnyColumn) ![]FilterValue {
	if runtime.fail { return error('engine unavailable') }
	return runtime.values.clone()
}

fn (runtime &TestRuntime) has_active_filters(_ &arc.Arc[ViewLifetime], _ AnyColumn) bool {
	return runtime.active
}

fn (mut runtime TestRuntime) toggle_filter(_ &arc.Arc[ViewLifetime], _ AnyColumn, value ?string) {
	runtime.toggles++
	for index in 0 .. runtime.values.len {
		if runtime.values[index].entry.content == value {
			old := runtime.values[index].clone()
			runtime.values[index] = FilterValue{ entry: old.entry.clone(), state: FilterEntryState{ is_applied: !old.state.is_applied, blocked_by: old.state.blocked_by } }
		}
	}
}

fn (mut runtime TestRuntime) clear_filters(_ &arc.Arc[ViewLifetime], _ AnyColumn) {
	runtime.clears++
	runtime.active = false
}

fn (mut runtime TestRuntime) apply_filter_sort(_ &arc.Arc[ViewLifetime], _ ?AppliedSorting) {
	runtime.applied++
}

fn (mut runtime TestRuntime) focus_picker(_ &arc.Arc[ViewLifetime], _ AnyColumn) {
	runtime.focus_count++
}

fn (mut runtime TestRuntime) log_error(message &string) { runtime.logs << message.clone() }

fn value(content ?string, count u64, applied bool, hidden ?AnyColumn) FilterValue {
	return FilterValue{ entry: FilterEntry{ content: content, count: count }, state: FilterEntryState{ is_applied: applied, blocked_by: hidden } }
}

fn fixture_values() []FilterValue {
	return [value('Value10', 2, false, none), value('Value2', 8, false, none),
		value('Alpha', 1, true, none), value(none, 3, false, none),
		value('Hidden', 10, false, AnyColumn(9)), value('CheckedHidden', 4, true, AnyColumn(9))]
}

fn fixture_delegate(order FilterSortOrder) ColumnFilterDelegate {
	return new_delegate(AnyColumn(1), arc.new(ViewLifetime{ id: 1 }), order, arc.new(FilterEntries{ values: fixture_values() }))
}

fn test_natural_order_applied_priority_and_hidden_header() {
	alpha := fixture_delegate(.alpha_then_count)
	assert display_text(&alpha.rows[0].entry) == 'Alpha'
	assert alpha.rows[1].entry.content == none
	assert display_text(&alpha.rows[2].entry) == 'Value2'
	assert display_text(&alpha.rows[3].entry) == 'Value10'
	assert alpha.filtered[4].kind == .header && alpha.filtered[4].label == 'Hidden by other filters'
	assert alpha.match_count() == 7 && alpha.first_selectable_index() == 0
	assert alpha.placeholder_text() == 'Search 4 unique values…'
	counted := fixture_delegate(.count_then_alpha)
	assert display_text(&counted.rows[0].entry) == 'Alpha'
	assert display_text(&counted.rows[1].entry) == 'Value2'
	a := FilterEntry{ content: 'Value2' }
	b := FilterEntry{ content: 'Value10' }
	na := natural_content(&a) or { panic('a') }
	nb := natural_content(&b) or { panic('b') }
	assert na.partial_cmp(&nb) or { 0 } < 0
}

fn test_hidden_applied_rows_selectability_confirmation_and_clamping() {
	mut delegate := fixture_delegate(.alpha_then_count)
	mut runtime := TestRuntime{ values: fixture_values() }
	assert !delegate.can_select(4) && !delegate.can_select(5) && delegate.can_select(6)
	assert !delegate.can_select(99)
	delegate.set_selected_index(99)
	assert delegate.selected_index() == 6
	delegate.confirm(mut runtime)
	assert runtime.toggles == 1 && !delegate.rows[5].is_applied
	delegate.confirm(mut runtime)
	assert runtime.toggles == 1
	assert delegate.notifications == 2
}

fn test_actual_fuzzy_matching_cancellation_and_stale_completions() {
	mut delegate := fixture_delegate(.alpha_then_count)
	query := 'vl2'
	matches := delegate.matches_for_query(&query)
	assert matches.len == 1 && matches[0].row_index == 2 && matches[0].positions.len == 3
	old := delegate.update_matches('Value')
	new := delegate.update_matches('Alpha')
	assert old.cancellation.load()
	delegate.apply_matches(old.run())
	assert delegate.match_count() == 7
	delegate.apply_matches(new.run())
	assert delegate.match_count() == 1 && delegate.filtered[0].row_index == 0 && delegate.selected_index() == 0
	empty := delegate.update_matches('')
	delegate.apply_matches(empty.run())
	assert delegate.match_count() == 7
}

fn test_search_completion_releases_candidates_and_delegate_lifetime() {
	mut delegate := fixture_delegate(.alpha_then_count)
	weak := delegate.lifetime.downgrade()
	assert delegate.string_candidates.strong_count() == 1
	stale := delegate.update_matches('Value')
	current := delegate.update_matches('Alpha')
	assert delegate.string_candidates.strong_count() == 3
	stale_result := stale.run()
	assert delegate.string_candidates.strong_count() == 2
	delegate.apply_matches(stale_result)
	assert delegate.lifetime.strong_count() == 1
	current_result := current.run()
	assert delegate.string_candidates.strong_count() == 1
	delegate.apply_matches(current_result)
	assert delegate.lifetime.strong_count() == 1 && delegate.match_count() == 1
	ready := delegate.update_matches('')
	delegate.apply_matches(ready.run())
	assert delegate.string_candidates.strong_count() == 1
	assert delegate.lifetime.strong_count() == 1
	drop_owned(delegate)
	assert weak.upgrade() == none
}

fn test_search_completion_rejects_foreign_and_expired_delegate_owners() {
	mut original := fixture_delegate(.alpha_then_count)
	mut other := fixture_delegate(.alpha_then_count)
	weak := original.lifetime.downgrade()
	foreign := original.update_matches('Alpha').run()
	other.apply_matches(foreign)
	assert original.lifetime.strong_count() == 1
	assert other.lifetime.strong_count() == 1 && other.match_count() == 7
	late := original.update_matches('Value2').run()
	drop_owned(original)
	assert weak.upgrade() == none
	other.apply_matches(late)
	assert other.lifetime.strong_count() == 1 && other.match_count() == 7
}

fn test_refresh_preserves_order_and_count_placeholder_and_logs_errors() {
	mut delegate := fixture_delegate(.alpha_then_count)
	mut runtime := TestRuntime{
		values: [value('Value10', 80, true, none), value('Alpha', 7, false, AnyColumn(8)),
			value('New', 90, false, none)]
	}
	delegate.refresh_rows(mut runtime)
	assert display_text(&delegate.rows[0].entry) == 'Alpha'
	assert delegate.rows[0].hidden_by or { AnyColumn(0) } == AnyColumn(8)
	assert delegate.rows[3].entry.occurred_times() == 80
	assert delegate.rows.len == 6 && delegate.available_count == 4
	assert delegate.filtered[0].kind == .header
	runtime.fail = true
	delegate.refresh_rows(mut runtime)
	assert runtime.logs == ['Failed to get filters for column: engine unavailable']
	assert delegate.rows.len == 6
}

fn test_row_rendering_footer_counts_and_clear_dismissal() {
	mut delegate := fixture_delegate(.alpha_then_count)
	mut runtime := TestRuntime{ values: fixture_values() }
	theme := Theme{}
	header := delegate.render_match(4, false, &theme) or { panic('header') }
	assert header.kind == .header && header.border_top == 1 && header.label_size == .xsmall
	hidden := delegate.render_match(5, true, &theme) or { panic('hidden') }
	assert hidden.disabled && !hidden.check_visible && hidden.label_color == .disabled && hidden.selected
	checked := delegate.render_match(6, false, &theme) or { panic('checked') }
	assert !checked.disabled && checked.check_visible && checked.check_color == .disabled
	footer := delegate.render_footer(&theme, &runtime) or { panic('footer') }
	assert footer.text == '1 / 14 rows selected'
	delegate.clear_footer(mut runtime)
	assert runtime.clears == 1 && delegate.dismissals == 1
	assert delegate.render_footer(&theme, &runtime) == none
}

fn test_header_control_characters_sort_cycle_and_gradients() {
	mut view := TableView{ entity: arc.new(ViewLifetime{ id: 1 }) }
	mut runtime := TestRuntime{ active: false }
	theme := Theme{}
	header := view.create_header_element_with_sort_button('Name\n\t\x7f', AnyColumn(2), &theme, &runtime)
	assert header.displayed_header == 'Name⏎␉␡' && header.copied_header == 'Name\n\t\x7f'
	assert header.gradient_width_px == 20 && header.gradient_hover_width_px == 100 && header.buttons_visible_on_hover
	assert header.sort.text == '↕' && header.sort.style == .subtle
	view.click_sort(AnyColumn(2), mut runtime)
	assert view.create_sort_button(AnyColumn(2)).text == '↓'
	sorted := view.create_header_element_with_sort_button('Name', AnyColumn(2), &theme, &runtime)
	assert sorted.gradient_width_px == 100 && !sorted.buttons_visible_on_hover
	view.click_sort(AnyColumn(2), mut runtime)
	assert view.create_sort_button(AnyColumn(2)).text == '↑'
	view.click_sort(AnyColumn(2), mut runtime)
	assert view.applied_sorting == none && runtime.applied == 3 && view.notifications == 3
}

fn test_filter_menu_snapshot_open_focus_and_engine_failure() {
	native_owner := arc.new(ui.NativeLease{ id: 1, release: fn (_ u64) {} })
	view := TableView{ entity: retained_view_entity(native_owner.clone()), filter_sort_order: .count_then_alpha }
	mut runtime := TestRuntime{ values: fixture_values() }
	button := view.create_filter_button(AnyColumn(1), &runtime)
	assert native_owner.strong_count() == 2 && button.view.get().id == 1
	assert button.toggled && button.style == .filled && button.icon == 'FilterFunnel'
	picker := button.open(mut runtime) or { panic('picker') }
	assert picker.popover && picker.initial_width_rems == f32(18.75) && picker.show_scrollbar && picker.focused
	assert runtime.focus_count == 1 && display_text(&picker.delegate.rows[1].entry) == 'Value2'
	runtime.fail = true
	assert button.open(mut runtime) == none
	assert runtime.logs.len == 1
	assert delegate_name() == 'table column filter'
}
