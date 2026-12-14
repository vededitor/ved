// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module workspacetoolbar

struct Host {
mut:
	subscribed []LocationSubscription
	updates int
	items []u64
	focus []bool
}

fn (mut host Host) subscribe_location(subscription LocationSubscription) { host.subscribed << subscription }
fn (mut host Host) notify_toolbar() { host.updates++ }
fn (mut host Host) notify_item(id u64) { host.items << id }

struct Button {
	id u64
	location ToolbarItemLocation
	requires_item u64
}

fn (button &Button) entity_id() u64 { return button.id }
fn (_ &Button) type_id() u64 { return 42 }

fn (button &Button) set_active_pane_item(active ?PaneItem, mut _cx Context) ToolbarItemLocation {
	if button.requires_item != 0 {
		item := active or { return .hidden }
		if item.id != button.requires_item { return .hidden }
	}
	return button.location
}

fn (_ &Button) pane_focus_update(focused bool, mut cx Context) {
	if mut cx is Host { cx.focus << focused }
}

fn (button &Button) contribute_context(mut keys []string) {
	keys << 'button-${button.id}'
}

fn test_active_item_before_and_after_registration() {
	mut bar := default_toolbar()
	mut cx := Host{}
	assert !bar.hidden()
	assert bar.render(Theme{}).group == ''
	active := PaneItem{id: 12, show_toolbar: false}
	bar.set_active_item(active, mut cx)
	assert bar.hidden()
	bar.add_item(Button{id: 1, location: .secondary, requires_item: 12}, mut cx)
	assert cx.subscribed.len == 1 && cx.subscribed[0].id == 1
	assert bar.has_any_visible_items()
	bar.set_active_item(active, mut cx)
	assert cx.updates == 1
	bar.set_active_item(PaneItem{id: 3}, mut cx)
	assert !bar.hidden()
	assert cx.updates == 2
	assert !bar.has_any_visible_items()
	bar.set_active_item(active, mut cx)
	bar.set_active_item(none, mut cx)
	assert !bar.hidden()
	assert cx.updates == 4
}

fn test_location_events_focus_and_context() {
	mut bar := new()
	mut cx := Host{}
	bar.add_item(Button{id: 1}, mut cx)
	bar.add_item(Button{id: 2, location: .primary_left}, mut cx)
	mut keys := ['pane']
	bar.contribute_context(mut keys)
	assert keys == ['pane', 'button-2']
	bar.focus_changed(true, mut cx)
	bar.focus_changed(false, mut cx)
	assert cx.focus == [true, true, false, false]
	assert cx.items == [u64(1), 2, 1, 2]
	event := ToolbarItemEvent{location: .primary_right}
	bar.change_location(90, event, mut cx)
	subscription := cx.subscribed[0]
	subscription.dispatch(mut bar, event, mut cx)
	subscription.dispatch(mut bar, event, mut cx)
	assert cx.updates == 3
	mut after := []string{}
	bar.contribute_context(mut after)
	assert after == ['button-1', 'button-2']
	assert bar.item_of_type(42)?.id() == 1
	assert bar.item_of_type(99) == none
}

fn rendered_toolbar() Layout {
	mut bar := new()
	mut cx := Host{}
	locations := [ToolbarItemLocation.primary_left, .secondary, .primary_right, .hidden,
		.primary_left, .secondary, .primary_right]
	for i, location in locations {
		bar.add_item(Button{id: u64(i + 1), location: location}, mut cx)
	}
	return bar.render(Theme{
		base06_rem:         0.375
		base08_rem:         0.5
		border_variant:     55
		toolbar_background: 66
	})
}

fn test_layout_retains_views_and_preserves_child_order() {
	layout := rendered_toolbar()
	assert layout.group == 'toolbar' && layout.relative && layout.primary_row
	assert layout.padding_y_rem == 0.375 && layout.gap_rem == 0.375
	assert layout.padding_x_rem == 0.5 && layout.primary_gap_rem == 0.5
	assert layout.border_bottom_px == 1 && layout.border_color == 55 && layout.background == 66
	assert layout.left_flex_auto && layout.left_clip_x && layout.left_min_height == 8
	assert layout.right_row_reverse && layout.right_flex_none && layout.right_height == 8
	assert layout.left.len == 2 && layout.left[0].id() == 1 && layout.left[1].id() == 5
	assert layout.right.len == 2 && layout.right[0].id() == 3 && layout.right[1].id() == 7
	assert layout.secondary.len == 2 && layout.secondary[0].id() == 6 && layout.secondary[1].id() == 2
}

fn test_optional_primary_row() {
	mut bar := new()
	mut cx := Host{}
	bar.add_item(Button{id: 1, location: .secondary}, mut cx)
	theme := Theme{base06_rem: 1, base08_rem: 2}
	first := bar.render(theme)
	assert !first.primary_row && first.gap_rem == 0 && first.secondary.len == 1
	bar.add_item(Button{id: 2, location: .primary_right}, mut cx)
	second := bar.render(theme)
	assert second.primary_row && !second.right_flex_none && second.right_row_reverse
	assert first.right.len == 0
}
