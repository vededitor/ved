// SPDX-License-Identifier: GPL-3.0-or-later
module sandboxsettings

import modules.foundation.utilpaths
import encoding.utf8

// Rust str::trim uses Unicode White_Space, whereas V trim_space only removes
// six ASCII characters. Retain the source behavior for pasted domain/path text.
fn trim_user_input(input &string) string {
	runes := input.runes()
	mut first := 0
	mut last := runes.len
	for first < last && utf8.is_space(runes[first]) { first++ }
	for last > first && utf8.is_space(runes[last - 1]) { last-- }
	return runes[first..last].string()
}

// Selected is the source ToggleState::Selected; every other state is false.
pub fn dispatch_toggle(action &Action, selected bool, mut cx Context) ! {
	match action.kind {
		.set_sandbox_enabled { set_sandbox_enabled(selected, mut cx) }
		.set_allow_all_hosts { set_allow_all_hosts(selected, mut cx) }
		.set_allow_fs_write_all { set_allow_fs_write_all(selected, mut cx) }
		.set_warn_confusable_unicode { set_warn_confusable_unicode(selected, mut cx) }
		else { return error('Action does not accept a toggle event') }
	}
}

pub fn dispatch_click(action &Action, mut cx Context) ! {
	match action.kind {
		.open_docs { cx.adapters.open_url(&action.text)! }
		.dismiss_error {
			if !cx.can_update(action.window) { return }
			cx.settings_window.sandbox_host_validation_error = none
			cx.notifications++
		}
		.remove_host {
			if cx.can_update(action.window) { remove_network_host(action.text.clone(), mut cx) }
		}
		.remove_path {
			if cx.can_update(action.window) { remove_write_path(utilpaths.clone_path(&action.path), mut cx) }
		}
		else { return error('Action does not accept a click event') }
	}
}

pub fn dispatch_confirm(action &Action, value ?string, mut cx Context) ! {
	input := value or { return }
	text := trim_user_input(&input)
	match action.kind {
		.update_host, .add_host {
			if text.len == 0 || (action.kind == .update_host && text == action.text) { return }
			// Validation precedes the WeakEntity update, just as in the source.
			canonical := canonicalize_host(&text, &cx.adapters) or {
				if !cx.can_update(action.window) {
					cx.logged_errors << 'SettingsWindow entity is no longer available'
					return
				}
				cx.settings_window.sandbox_host_validation_error = err.msg()
				cx.notifications++
				return
			}
			if !cx.can_update(action.window) {
				cx.logged_errors << 'SettingsWindow entity is no longer available'
				return
			}
			cx.settings_window.sandbox_host_validation_error = none
			if action.kind == .update_host {
				update_network_host(action.text.clone(), canonical, mut cx)
			} else {
				add_network_host(canonical, mut cx)
			}
			cx.notifications++
		}
		.update_path, .add_path {
			if text.len == 0 { return }
			path := utilpaths.path(text, utilpaths.local_style())
			if action.kind == .update_path {
				if path_equal(&path, &action.path) { return }
				update_write_path(utilpaths.clone_path(&action.path), path, mut cx)
			} else {
				add_write_path(path, mut cx)
			}
			// Paths enqueue before upgrading the weak settings-window handle.
			// Even a rejected lexical normalization reaches this notification.
			notify_window(action.window, mut cx)
		}
		else { return error('Action does not accept a confirmation event') }
	}
}
