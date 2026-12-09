// vtest vflags: -ownership
module modelselectorcomponents

import sync.arc

struct TestUi2 {
	MissingUi2Runtime
mut:
	actions []string
}

fn (mut host TestUi2) key_binding(action &Action, focus ?u64) !KeyBindingResult {
	if action.name == 'configure' { assert focus == ?u64(7) }
	return KeyBindingResult{value: 'Ctrl+K'}
}

fn (mut host TestUi2) dispatch_action(action Action) ! {
	host.actions << action.name.clone()
}

struct TestFavorite {}

fn (handler &TestFavorite) on_click(event &ClickEvent, mut host Ui2Runtime) ! {
	assert event.click_count == 1
	host.dispatch_action(Action{name: 'favorite'})!
}

fn release_test_focus(_ u64) {}

fn test_render_decisions_and_cost_tooltip_priority() {
	header := new_header('Models', true).render()
	assert header.border_top == 1
	assert header.padding_top == 2
	assert header.label_color == .muted
	for cost, expected in {'2×': 'Cost Multiplier: 2×', '$3': 'Cost per Million Tokens: $3', 'Free': 'Cost: Free'} {
		item := new_list_item(4, 'Model').icon('model').is_selected(true).is_focused(true).is_latest(true).cost_info(cost.clone()).render()
		assert item.icon_color == .accent
		assert item.toggle_state
		assert item.selected_check
		assert item.latest_chip != none
		chip := item.cost_chip or { panic('missing cost chip') }
		assert chip.tooltip == ?string(expected)
	}
	disabled := new_list_item(1, 'Disabled').disabled('Not available').is_selected(true).render()
	assert disabled.icon_color == .accent
	assert disabled.label_color == .disabled
	assert disabled.disabled_info
	assert !disabled.hover_slot_enabled
}

fn test_owned_callbacks_footer_focus_and_tooltip_rows() {
	mut host := TestUi2{}
	item := new_list_item(1, 'Model').is_favorite(true).on_toggle_favorite(TestFavorite{}).render()
	assert item.favorite_icon == 'star_filled'
	assert item.favorite_tooltip == 'Unfavorite Model'
	item.click_favorite(&ClickEvent{click_count: 1}, mut host) or { panic(err) }
	focus := new_focus_handle(7, release_test_focus)
	footer := new_footer(Action{name: 'configure', payload: '{}'}, focus).render(mut host) or { panic(err) }
	footer.click(mut host) or { panic(err) }
	footer.click(mut host) or { panic(err) }
	assert host.actions == ['favorite', 'configure', 'configure']
	tooltip := new_tooltip().render(mut host) or { panic(err) }
	assert tooltip.cycle_favorites != none
	short := new_tooltip().show_cycle_row(false).render(mut host) or { panic(err) }
	assert short.cycle_favorites == none
}

fn focus_owner_scope(counter arc.Atomic[int]) {
	release := fn [counter] (_ u64) { counter.add(1) }
	focus := new_focus_handle(7, release)
	other := focus.clone()
	assert focus.id() == 7
	assert other.id() == 7
}

fn test_focus_handle_clones_release_the_native_resource_once() {
	counter := arc.new_atomic(0)
	focus_owner_scope(counter.clone())
	assert counter.load() == 1
}
