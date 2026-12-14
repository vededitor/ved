module toolpermissionssetup

fn valid_window(window &SettingsWindow, element &Element, mut host Host) bool {
	if element.windows.len == 0 { return true }
	mut owner := element.windows[0].upgrade() or {
		host.log_error('Settings window is no longer available.')
		return false
	}
	valid := owner.get().id == window.identity.get().id
	owner.drop()
	if !valid { host.log_error('Settings window does not match the callback.') }
	return valid
}

pub fn dispatch_element(mut window SettingsWindow, element &Element, mut host Host) {
	if !valid_window(&window, element, mut host) { return }
	match element.action {
		'configure' {
			tool_id := &element.tool_id
			index := tool_index(tool_id)
			host.push_subpage(window.identity.get(), tools[index].name.clone(), 'Tool Permissions', none, true, get_tool_render_fn(tool_id))
		}
		'dismiss-error' {
			window.regex_validation_error = []string{}
			host.notify(window.identity.get().id)
		}
		'delete-pattern' {
			delete_pattern(&element.tool_id, element.mode, &element.pattern, mut host)
		}
		'global-default' { set_global_default_permission(element.mode, mut host) }
		'tool-default' { set_default_mode(&element.tool_id, element.mode, mut host) }
		else {}
	}
}

fn validation_error(pattern &string, mut host Host) []string {
	mut regex := host.compile_regex(pattern) or { return ['Invalid regex: ${err.msg()}. Pattern saved but will block this tool until fixed or removed.'] }
	regex.drop()
	return []string{}
}

pub fn confirm_pattern(mut window SettingsWindow, element &Element, input ?string, mut host Host) {
	if text := input {
		pattern := trim_text(&text)
		if pattern.len == 0 { return }
		if element.confirm_action == 'update-pattern' {
			if pattern == element.pattern { return }
			updated := update_pattern(&element.tool_id, element.mode, &element.pattern, pattern.clone(), mut host)
			error_message := if !updated {
				['A pattern with that name already exists in this rule list.']
			} else {
				validation_error(&pattern, mut host)
			}
			if valid_window(&window, element, mut host) {
				window.regex_validation_error = error_message
				host.notify(window.identity.get().id)
			}
		} else if element.confirm_action == 'save-pattern' {
			save_pattern(&element.tool_id, element.mode, pattern.clone(), mut host)
			error_message := validation_error(&pattern, mut host)
			if valid_window(&window, element, mut host) {
				window.regex_validation_error = error_message
				host.notify(window.identity.get().id)
			}
		}
	}
}

pub fn navigate(element &Element, next bool, mut host Host) {
	if element.owners.len == 0 { return }
	if next { host.focus_next() } else { host.focus_previous() }
	offset := host.scroll_offset(element.owners[0].get())
	host.set_scroll_offset(element.owners[0].get(), Point{
		x: offset.x
		y: offset.y + if next {
			-element.scroll_step
		} else {
			element.scroll_step
		}
	})
}
