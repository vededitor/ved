// SPDX-License-Identifier: GPL-3.0-or-later
module settingsui

import modules.settings.settingspage

// All source-local action closures are executable routes. The native host
// supplies the action's bubbling region and physical focus/layout snapshots.
pub fn (mut window SettingsWindow) dispatch_action(action Action, index int, region string, mut cx Host) {
	match action {
		.minimize { cx.request(NativeRequest{ operation: .minimize_window, window_id: window.id }) }
		.open_current_file { window.open_current_settings_file(mut cx) }
		.focus_search { cx.focus(window.search_bar) }
		.toggle_focus_nav {
			if cx.contains_focus(window.navbar_focus_handle) {
				window.open_and_scroll_to_navbar_entry(window.navbar_entry, none, true, mut cx)
			} else {
				window.focus_and_scroll_to_nav_entry(window.navbar_entry, mut cx)
			}
		}
		.focus_file { window.focus_file_at_index(index, mut cx) }
		.focus_next_file {
			window.focus_file_at_index(min(window.focused_file_index(&cx) + 1, max(0, window.files.len - 1)), mut cx)
		}
		.focus_previous_file {
			window.focus_file_at_index(max(0, window.focused_file_index(&cx) - 1), mut cx)
		}
		.collapse_nav_entry {
			focused := window.focused_nav_entry(&cx) or { return }
			parent := window.root_entry_containing(focused)
			if window.navbar_entries[parent].expanded {
				window.toggle_navbar_entry(parent)
				cx.focus(window.navbar_entries[parent].focus)
			}
			cx.notify(window.id)
		}
		.expand_nav_entry {
			focused := window.focused_nav_entry(&cx) or { return }
			if !window.navbar_entries[focused].is_root { return }
			if !window.navbar_entries[focused].expanded { window.toggle_navbar_entry(focused) }
			cx.notify(window.id)
		}
		.focus_previous_root_nav_entry, .focus_next_root_nav_entry {
			current := window.focused_nav_entry(&cx) or { window.navbar_entry }
			mut chosen := ?int(none)
			for i in window.visible_navbar_entries() {
				if action == .focus_previous_root_nav_entry {
					if i >= current { break }
					if window.navbar_entries[i].is_root { chosen = i }
				} else {
					if i <= current { continue }
					if window.navbar_entries[i].is_root {
						chosen = i
						break
					}
				}
			}
			if target := chosen { window.focus_and_scroll_to_nav_entry(target, mut cx) }
		}
		.focus_first_nav_entry, .focus_last_nav_entry {
			visible := window.visible_navbar_entries()
			if visible.len > 0 {
				window.focus_and_scroll_to_nav_entry(if action == .focus_first_nav_entry {
					visible[0]
				} else {
					visible.last()
				}, mut cx)
			}
		}
		.focus_next_nav_entry, .focus_previous_nav_entry {
			current := window.focused_nav_entry(&cx) or { window.navbar_entry }
			mut chosen := ?int(none)
			for i in window.visible_navbar_entries() {
				if action == .focus_next_nav_entry {
					if i > current {
						chosen = i
						break
					}
				} else {
					if i >= current { break }
					chosen = i
				}
			}
			if target := chosen {
				window.open_and_scroll_to_navbar_entry(target, if action == .focus_next_nav_entry {
					'Bottom'
				} else {
					'Top'
				}, false, mut cx)
			}
		}
		.select_next, .select_previous {
			direction := if action == .select_next { 1 } else { -1 }
			if region == 'content' {
				window.select_content(direction, mut cx)
			} else if direction > 0 && cx.contains_focus(window.search_bar) {
				window.focus_and_scroll_to_first_visible_nav_entry(mut cx)
			} else {
				cx.step_focus(direction)
			}
		}
	}
}

pub fn (mut window SettingsWindow) select_content(direction int, mut cx Host) {
	if window.sub_page_stack.len > 0 {
		cx.step_focus(direction)
		if direction > 0 && !cx.contains_focus(window.content_focus_handle) {
			cx.focus(window.content_focus_handle)
			cx.step_focus(1)
		}
		return
	}
	visible := window.visible_page_items()
	page := window.current_page_index()
	mut previous_header := false
	for logical, index in visible {
		item := window.pages[page].items[index]
		handle := window.content_handles[page][index]
		mut offset := 1
		if direction > 0 {
			if logical + 1 < visible.len && window.pages[page].items[visible[logical + 1]].kind == .section_header {
				offset++
			}
		} else if previous_header {
			offset--
		}
		if cx.contains_focus(handle) {
			next := if direction > 0 { logical + offset + 1 } else { max(0, logical + offset - 1) }
			if direction > 0 && next > visible.len {
				if bounds := window.list_state.item_bounds[visible.len] {
					amount := max(f32(0), bounds.y + bounds.height - window.list_state.viewport.y - window.list_state.viewport.height)
					cx.request(NativeRequest{ operation: .scroll_by, object_id: window.id, amount: amount })
				}
			} else {
				cx.request(NativeRequest{ operation: .scroll_reveal, object_id: window.id, index: next })
			}
			cx.frames << ScheduledFrame{ window: window.weak(), remaining: 2, direction: direction }
			cx.request(NativeRequest{ operation: .next_frame, owner: window.weak(), callback: 'advance_frame' })
			cx.notify(window.id)
			return
		}
		previous_header = item.kind == .section_header
	}
	cx.step_focus(direction)
}

pub fn dispatch_ui(binding_id u64, event UiEvent, mut cx Host) {
	binding := (cx.bindings[binding_id] or { return }).clone()
	lease := cx.upgrade(binding.owner) or { return }
	mut window := (cx.windows[binding.owner.id] or {
		cx.release(lease)
		return
	}).clone()
	window.dispatch_binding(binding, event, mut cx)
	cx.windows[window.id] = window
	cx.release(lease)
}

pub fn (mut window SettingsWindow) dispatch_binding(binding UiBinding, event UiEvent, mut cx Host) {
	match binding.kind {
		.open_current_file { window.open_current_settings_file(mut cx) }
		.reset_field { window.reset_field(&binding, mut cx) }
		.copy_link {
			cx.request(NativeRequest{ operation: .clipboard, text: 'zed://settings/' + binding.text })
			window.last_copied_link_path = binding.text
			cx.notify(window.id)
		}
		.configure_subpage {
			mut header := ?string(none)
			if window.sub_page_stack.len > 0 {
				header = window.sub_page_stack.last().link.title
			} else if page := window.current_page() {
				limit := min(binding.index, page.items.len)
				for i := limit - 1; i >= 0; i-- {
					if text := header_text(&page.items[i]) {
						header = text
						break
					}
				}
			}
			section := header or { panic('All items always have a section header above them') }
			window.push_sub_page(binding.link, section, mut cx)
		}
		.invoke_page_action { window.invoke_page_action(binding.action, mut cx) }
		.change_file {
			window.change_file(binding.index, mut cx)
			cx.focus(binding.focus)
		}
		.change_scope {
			window.change_file_in_sub_page(binding.index, mut cx)
			cx.focus(binding.focus)
		}
		.clear_search { window.clear_search(mut cx) }
		.nav_toggle { window.toggle_and_focus_navbar_entry(binding.index, mut cx) }
		.nav_click {
			if window.toggle_navbar_entry_on_double_click(binding.index, event.clicks, mut cx) {
				return
			}
			if binding.index < 0 || binding.index >= window.navbar_entries.len { return }
			entry := window.navbar_entries[binding.index]
			cx.telemetry('Settings Navigation Clicked', {
				'category':    window.pages[entry.page_index].title
				'subcategory': if entry.is_root { '' } else { entry.title }
			})
			window.open_and_scroll_to_navbar_entry(binding.index, none, true, mut cx)
		}
		.nav_focus { window.nav_focus(binding.index, mut cx) }
		.pop_subpage { window.pop_sub_page(mut cx) }
		.create_skill { window.open_skill_creator_sub_page(SkillOpenMode{}, mut cx) }
		.manage_trust {
			if original := window.original_window {
				cx.request(NativeRequest{ operation: .manage_trust, window_id: original, flag: true, callback: 'log_native_error' })
			}
			cx.request(NativeRequest{ operation: .remove_window, window_id: window.id })
		}
		.write_text, .write_toggle, .write_number, .write_dropdown, .write_picker {
			mut value := event.value
			if binding.kind == .write_text {
				value = if text := event.text { settingspage.sv_text(text) } else { none }
			} else if binding.kind == .write_toggle {
				cx.telemetry('Settings Change', {
					'setting': binding.field.json_path or { '' }
					'type':    binding.file.setting_type()
				})
				value = settingspage.sv_bool(event.selected)
			} else if binding.kind == .write_picker {
				if text := event.text { value = settingspage.sv_text(text) }
			}
			holder := OptionalValue{ value: value }
			if binding.kind == .write_dropdown && optional_value_equal(holder.clone().value, binding.value) {
				return
			}
			update_settings_file(binding.file, binding.field.json_path, SettingUpdate{ field: binding.field.clone(), value: holder.clone().value }, window.id, mut cx) or { cx.log_error(err.msg()) }
		}
		.open_ollama, .query_ollama, .confirm_ollama, .dismiss_ollama {
			window.dispatch_ollama(&binding, &event, mut cx)
		}
		.show_picker {
			cx.request(NativeRequest{
				operation: .render_external
				owner:     window.weak()
				object_id: binding.focus
				text:      binding.text
				callback:  'show_picker'
				fields:    {
					'file':    binding.file.key()
					'path':    binding.field.path
					'current': if value := binding.value { field_text(value) } else { '' }
				}
			})
		}
		.hide_picker {
			cx.request(NativeRequest{ operation: .render_external, object_id: binding.focus, callback: 'hide_picker' })
		}
		.measure_list { window.measure_last_item(event.viewport, event.measured_last, mut cx) }
		.prepaint {
			previous := window.navbar_entry
			window.update_navbar_entry_from_scroll_position(&cx)
			if previous != window.navbar_entry {
				cx.request(NativeRequest{ operation: .defer, owner: window.weak(), callback: 'notify' })
			}
		}
		.next_frame_focus {
			cx.focus(binding.focus)
			cx.notify(window.id)
		}
		.next_frame_notify { cx.notify(window.id) }
	}
}

pub fn (mut window SettingsWindow) invoke_page_action(action settingspage.ActionLink, mut cx Host) {
	mut page_window := settingspage.PageWindow{
		id:              window.id.str()
		original_window: if original := window.original_window {
			?string(original.str())
		} else {
			none
		}
	}
	for id, multi in cx.multi_workspaces {
		cx.page_context.windows[id.str()] = &settingspage.PageWindow{ id: id.str(), available: multi.readable }
	}
	before := cx.page_context.effects.len
	action.handler(mut page_window, mut cx.page_context)
	for effect in cx.page_context.effects[before..].clone() {
		kind := match effect.kind {
			'dispatch_action' { NativeOperation.dispatch_action }
			'activate_window' { NativeOperation.activate_window }
			'remove_window' { NativeOperation.remove_window }
			else { NativeOperation.render_external }
		}
		cx.request(NativeRequest{ operation: kind, window_id: effect.window_id.u64(), text: effect.action, fields: effect.payload.clone(), callback: effect.kind })
	}
}

pub fn (mut window SettingsWindow) dispose(mut cx Host) {
	if task := window.search_task {
		cx.finish(task, true)
		cx.pending_searches.delete(task)
	}
	window.clear_sub_pages(mut cx)
	if page := window.skill_creator {
		cx.request(NativeRequest{ operation: .unsubscribe, other_id: page.subscription })
		cx.drop_object(page.entity)
	}
	for id in window.navbar_focus_subscriptions {
		cx.request(NativeRequest{ operation: .unsubscribe, other_id: id })
	}
	cx.windows.delete(window.id)
	cx.drop_object(window.id)
}

pub fn example_summary() string {
	mut cx := Host{}
	init_renderers(mut cx)
	mut window := SettingsWindow{ pages: settingspage.settings_data(&cx.page_context) }
	window.build_search_index()
	index := window.search_index or { return 'settings UI: search index missing' }
	mut settings_count := 0
	for page in window.pages {
		for item in page.items { if item.kind in [.setting, .dynamic] { settings_count++ } }
	}
	return 'settings UI: ${window.pages.len} pages, ${settings_count} settings, ${index.documents.len} search documents, ${index.candidates.len} candidates, ${cx.renderers.renderers.len} registered field renderers'
}
