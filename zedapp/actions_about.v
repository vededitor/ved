// SPDX-License-Identifier: GPL-3.0-or-later
module zedapp

pub fn about_window_icon(release_channel string) AboutIcon {
	resource := match release_channel {
		'dev' { 'crates/zed/resources/app-icon-dev.png' }
		'nightly' { 'crates/zed/resources/app-icon-nightly.png' }
		'preview' { 'crates/zed/resources/app-icon-preview.png' }
		'stable' { 'crates/zed/resources/app-icon.png' }
		else { panic('Unknown Zed release channel: ${release_channel}') }
	}
	return AboutIcon{ resource: resource }
}

pub fn AboutWindow.new_window(mut cx AppContext) AboutWindow {
	debug := if cx.debug_build { '(debug)' } else { '' }
	mut commit := ?string(none)
	if sha := cx.commit_sha {
		if sha.len > 0 { commit = sha.clone() }
	}
	focus_id := cx.alloc_id()
	ok_focus_id := cx.alloc_id()
	copy_focus_id := cx.alloc_id()
	for id in [focus_id, ok_focus_id, copy_focus_id] {
		cx.emit(HostRequest{ operation: 'focus_handle.create', subject_id: id })
	}
	return AboutWindow{
		focus_id:      focus_id
		ok_focus_id:   ok_focus_id
		copy_focus_id: copy_focus_id
		app_icon:      about_window_icon(cx.release_channel.clone())
		message:       '${cx.release_channel_name} ${cx.package_version} ${debug}'
		commit:        commit
		full_version:  cx.full_version.clone()
	}
}

pub fn (about &AboutWindow) copy_details(window_id u64, mut cx AppContext) {
	content := if commit := about.commit {
		'${about.message}\nCommit: ${commit}\nVersion: ${about.full_version}'
	} else {
		'${about.message}\nVersion: ${about.full_version}'
	}
	cx.emit(HostRequest{ operation: 'clipboard.write', text: content })
	close_about_window(window_id, mut cx)
}

pub fn (about &AboutWindow) focus_handle() u64 { return about.ok_focus_id }

pub fn (about &AboutWindow) render(window &WindowState, cx &AppContext) UiNode {
	ok_focused := window.focused_handle == about.ok_focus_id || about.ok_focus_id in window.focus_ancestors
	copy_focused := window.focused_handle == about.copy_focus_id || about.copy_focus_id in window.focus_ancestors
	mut details := []UiNode{}
	details << UiNode{
		kind:  'image'
		props: {
			'resource': about.app_icon.resource.clone()
			'format':   about.app_icon.format.clone()
			'size':     '16'
		}
		flags: {
			'flex_none': true
		}
	}
	details << UiNode{ kind: 'headline', text: about.message.clone() }
	if commit := about.commit {
		details << UiNode{
			kind:  'label'
			text:  'Commit'
			props: {
				'color': 'muted'
				'size':  'x_small'
			}
		}
		details << UiNode{
			kind:  'label'
			text:  commit.clone()
			props: {
				'size': 'small'
			}
		}
	}
	details << UiNode{
		kind:  'label'
		text:  'Version'
		props: {
			'color': 'muted'
			'size':  'x_small'
		}
	}
	details << UiNode{
		kind:  'label'
		text:  about.full_version.clone()
		props: {
			'size': 'small'
		}
	}
	root := UiNode{
		kind:     'v_flex'
		id:       'about-window'
		props:    {
			'focus_handle': about.focus_id.str()
			'background':   'theme.editor_background'
			'text_color':   'theme.text'
			'padding':      '4'
			'gap':          '4'
			'padding_top':  if cx.platform == 'macos' { '10' } else { '4' }
		}
		flags:    {
			'min_w_0':         true
			'size_full':       true
			'text_center':     true
			'justify_between': true
		}
		bindings: [UiBinding{
			event:   'menu::Cancel'
			handler: 'dispatch_about_action'
			data:    {
				'action': 'close'
			}
		}]
		children: [
			UiNode{
				kind:     'v_flex'
				props:    {
					'gap': '2'
				}
				flags:    {
					'w_full':       true
					'items_center': true
				}
				children: details
			},
			UiNode{
				kind:     'h_flex'
				props:    {
					'gap': '1'
				}
				flags:    {
					'w_full': true
				}
				children: [
					UiNode{
						kind:     'div'
						props:    {
							'focus_handle': about.ok_focus_id.str()
						}
						flags:    {
							'flex_1': true
						}
						bindings: [UiBinding{
							event:   'menu::Confirm'
							handler: 'dispatch_about_action'
							data:    {
								'action': 'close'
							}
						}]
						children: [UiNode{
							kind:     'button'
							id:       'ok'
							text:     'OK'
							props:    {
								'style':          'outlined_ghost'
								'selected_style': 'tinted_accent'
							}
							flags:    {
								'full_width':   true
								'toggle_state': ok_focused
							}
							bindings: [UiBinding{
								event:   'click'
								handler: 'dispatch_about_action'
								data:    {
									'action': 'close'
								}
							}]
						}]
					},
					UiNode{
						kind:     'div'
						props:    {
							'focus_handle': about.copy_focus_id.str()
						}
						flags:    {
							'flex_1': true
						}
						bindings: [UiBinding{
							event:   'menu::Confirm'
							handler: 'dispatch_about_action'
							data:    {
								'action': 'copy'
							}
						}]
						children: [UiNode{
							kind:     'button'
							id:       'copy'
							text:     'Copy'
							props:    {
								'style':          'tinted_accent'
								'selected_style': 'tinted_accent'
							}
							flags:    {
								'full_width':   true
								'toggle_state': copy_focused
							}
							bindings: [UiBinding{
								event:   'click'
								handler: 'dispatch_about_action'
								data:    {
									'action': 'copy'
								}
							}]
						}]
					},
				]
			},
		]
	}
	return UiNode{
		kind:     'navigable'
		props:    {
			'entries': '${about.ok_focus_id},${about.copy_focus_id}'
		}
		children: [root]
	}
}

pub fn dispatch_about_action(window_id u64, action string, mut cx AppContext) {
	about := (cx.actions_runtime.about_windows[window_id] or { return }).clone()
	if _ := cx.window(window_id) {
		match action {
			'copy' { about.copy_details(window_id, mut cx) }
			'close' { close_about_window(window_id, mut cx) }
			else {}
		}
	}
}

fn close_about_window(window_id u64, mut cx AppContext) {
	if window := cx.windows[window_id] {
		mut closed := window.clone()
		closed.alive = false
		cx.windows[window_id] = closed.clone()
	}
	cx.actions_runtime.about_windows.delete(window_id)
	cx.emit(HostRequest{ operation: 'window.remove', window_id: window_id })
}

pub fn open_about_window(mut cx AppContext) Task {
	// Don't open the about window twice. Existing instances are activated and
	// focus returns to OK, matching the source's native typed-window lookup.
	for id in cx.window_order {
		if window := cx.windows[id] {
			if window.alive && window.kind == 'about' {
				if about := cx.actions_runtime.about_windows[id] {
					mut activated := window.clone()
					activated.active = true
					activated.focused_handle = about.ok_focus_id
					cx.windows[id] = activated.clone()
					cx.emit(HostRequest{ operation: 'window.activate', window_id: id })
					cx.emit(HostRequest{ operation: 'focus_handle.focus', window_id: id, subject_id: about.ok_focus_id })
					return cx.ready_task(HostUnit{})
				}
				cx.errors << 'About window state was released'
				return cx.failed_task('About window state was released')
			}
		}
	}
	// Native open_window is synchronous in Rust. Coalesce its pending adapter
	// boundary so repeated About actions still cannot create duplicate windows.
	for pending in cx.actions_runtime.about_open_jobs.values() { return pending.task }
	mut ids := []u64{}
	if display_id := cx.active_display_id { ids << display_id }
	request := cx.request(HostRequest{
		operation: 'window.open_about'
		title:     'About Zed'
		ids:       ids
		data:      {
			'kind':            'floating'
			'app_id':          cx.app_id.clone()
			'width':           '440'
			'height':          '300'
			'traffic_light_x': '12'
			'traffic_light_y': '12'
		}
		flags:     {
			'titlebar':             true
			'titlebar_transparent': true
			'bounds_centered':      true
			'display_id_present':   cx.active_display_id != none
			'resizable':            false
			'minimizable':          false
		}
	})
	task := cx.new_task()
	cx.actions_runtime.about_open_jobs[task.id] = AboutOpenJob{ task: task, request_id: request }
	return task
}

fn advance_about_tasks(mut cx AppContext) bool {
	mut progressed := false
	for id in cx.actions_runtime.about_open_jobs.keys() {
		job := (cx.actions_runtime.about_open_jobs[id] or { continue }).clone()
		reply := cx.take_reply(job.request_id) or { continue }
		progressed = true
		if !reply.ok {
			cx.errors << reply.error.clone()
			cx.fail_task(job.task, reply.error)
		} else if reply.value is HostId {
			window_id := reply.value.value
			about := AboutWindow.new_window(mut cx)
			cx.actions_runtime.about_windows[window_id] = about.clone()
			mut window := (cx.windows[window_id] or { WindowState{ id: window_id, kind: 'about' } }).clone()
			window.kind = 'about'
			window.active = true
			window.focused_handle = about.ok_focus_id
			cx.windows[window_id] = window.clone()
			if window_id !in cx.window_order { cx.window_order << window_id }
			cx.emit(HostRequest{
				operation: 'about_window.attach'
				window_id: window_id
				path:      about.app_icon.resource.clone()
				data:      {
					'image_format':   about.app_icon.format.clone()
					'view_handler':   'AboutWindow.render'
					'action_handler': 'dispatch_about_action'
				}
			})
			cx.emit(HostRequest{ operation: 'window.activate', window_id: window_id })
			cx.emit(HostRequest{ operation: 'focus_handle.focus', window_id: window_id, subject_id: about.ok_focus_id })
			cx.finish_task(job.task, HostId{ value: window_id })
		} else {
			cx.errors << 'About window adapter returned an incompatible result'
			cx.fail_task(job.task, 'About window adapter returned an incompatible result')
		}
		cx.actions_runtime.about_open_jobs.delete(id)
	}
	return progressed
}
