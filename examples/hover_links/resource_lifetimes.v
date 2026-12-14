// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.editor.hoverlinks as hl

// An ownership-bearing foreach binding can cause the pinned V compiler to
// insert an extra IClone call without dropping that temporary. These cases
// observe native target-buffer release, not merely the value returned by UI
// navigation, so an accidental additional Arc owner cannot pass unnoticed.
fn test_foreach_resource_lifetimes() {
	test_reveal_target_release()
	test_hover_definition_target_release()
	test_click_definition_target_release()
	test_picker_target_release()
	test_action_target_release()
	test_cached_target_release()
}

fn test_reveal_target_release() {
	reset()
	h := host()
	mut e := editor(&h, 1)
	mut executor := hl.new_executor(h.clone())
	mut target := h.adopt_entity(9)
	weak := target.downgrade()
	e.reveal_clicked_links(.symbol, [hl.HoverLink{ kind: .text, text: hl.LocationLink{ target: hl.Location{ buffer: target.clone(), range: range(0, 6) } } }], anchor(2), none, true, mut executor)
	assert navigation_calls == 1 && definition_target_releases == 0
	target.drop()
	assert definition_target_releases == 1
	assert weak.upgrade() == none
}

fn test_hover_definition_target_release() {
	reset()
	h := host()
	mut e := editor(&h, 1)
	provider_enabled = true
	definitions_have_target = true
	definitions_have_origin = true
	snap := e.snapshot()
	hl.show_link_definition(false, mut e, hl.TriggerPoint{ text: anchor(2) }, &snap)
	e.poll_hover()
	assert definition_calls == 1 && definition_target_releases == 0
	e.hide_hovered_link()
	assert definition_target_releases == 1
}

fn test_click_definition_target_release() {
	reset()
	h := host()
	mut executor := hl.new_executor(h.clone())
	mut editors := []hl.Editor{}
	editors << editor(&h, 1)
	provider_enabled = true
	definitions_have_target = true
	editors[0].handle_click_hovered_link(hl.PointForPosition{ valid: true, next_valid: hl.DisplayPoint{ column: 2 } }, hl.Modifiers{}, mut executor)
	executor.poll_clicks(mut editors)
	assert navigation_calls == 1 && definition_target_releases == 1
}

fn test_picker_target_release() {
	reset()
	h := host()
	mut executor := hl.new_executor(h.clone())
	mut editors := []hl.Editor{}
	editors << editor(&h, 1)
	facts_data = hl.EditorFacts{ lsp_data_enabled: true, results_in_picker: true }
	action_available = true
	mut target := h.adopt_entity(9)
	weak := target.downgrade()
	editors[0].reveal_clicked_links(.symbol, [hl.HoverLink{ kind: .text, text: hl.LocationLink{ target: hl.Location{ buffer: target.clone(), range: range(0, 6) } } }], anchor(2), none, false, mut executor)
	target.drop()
	assert definition_target_releases == 0
	executor.dispatch_deferred_actions(mut editors)
	assert dispatched == 1 && definition_target_releases == 1
	assert weak.upgrade() == none
}

fn test_action_target_release() {
	reset()
	h := host()
	mut e := editor(&h, 1)
	mut executor := hl.new_executor(h.clone())
	mut action := hl.new_definition_action(hl.DefinitionLocations{ editor: e.downgrade(), position: anchor(2), locations: [hl.Location{ buffer: h.adopt_entity(9), range: range(0, 6) }] })
	e.open_definition_locations(&action, mut executor)
	assert navigation_calls == 1 && definition_target_releases == 0
	action.drop()
	assert definition_target_releases == 1
}

fn test_cached_target_release() {
	reset()
	h := host()
	mut e := editor(&h, 1)
	mut executor := hl.new_executor(h.clone())
	mut target := h.adopt_entity(9)
	weak := target.downgrade()
	e.hovered_link_state << hl.HoveredLinkState{ last_trigger_point: hl.TriggerPoint{ text: anchor(2) }, links: [hl.HoverLink{ kind: .text, text: hl.LocationLink{ target: hl.Location{ buffer: target.clone(), range: range(0, 6) } } }] }
	e.handle_click_hovered_link(hl.PointForPosition{ valid: true, next_valid: hl.DisplayPoint{ column: 2 } }, hl.Modifiers{}, mut executor)
	assert navigation_calls == 1 && navigation_link_count == 1
	assert definition_target_releases == 0
	target.drop()
	assert definition_target_releases == 1
	assert weak.upgrade() == none
}
