// SPDX-License-Identifier: GPL-3.0-or-later
module zedapp

import json2

// zed.rs:2784. The returned task is the original foreground block_on barrier:
// the embedding must await it before publishing startup's selected themes.
// Both native loads start together; no theme reload occurs until all have ended.
pub fn eager_load_active_theme_and_icon_theme(fs_id u64, mut cx AppContext) Task {
	theme_name := cx.settings.theme.selected_name(cx.settings.system_appearance.clone())
	icon_name := cx.settings.icon_theme.selected_name(cx.settings.system_appearance.clone())
	mut jobs := []ThemeLoadJob{}
	if !(cx.settings_runtime.available_themes[theme_name] or { false }) {
		if path := cx.settings_runtime.theme_extension_paths[theme_name] {
			jobs << ThemeLoadJob{ kind: .theme, path: path.clone() }
		}
	}
	if !(cx.settings_runtime.available_icon_themes[icon_name] or { false }) {
		if target := cx.settings_runtime.icon_theme_extension_paths[icon_name] {
			jobs << ThemeLoadJob{ kind: .icon_theme, path: target.path.clone(), icons_root_path: target.icons_root_path.clone() }
		}
	}
	if jobs.len == 0 { return cx.ready_task(HostUnit{}) }
	task := cx.new_task()
	for mut job in jobs {
		job.request_id = cx.request(HostRequest{ operation: 'fs.load_bytes', fs_id: fs_id, path: job.path.clone() })
	}
	cx.settings_runtime.theme_load_groups[task.id] = ThemeLoadGroup{ task: task, fs_id: fs_id, jobs: jobs }
	return task
}

struct ReadyThemeReply {
	job_index        int
	completion_order u64
}

fn advance_theme_load_groups(mut cx AppContext) bool {
	mut progressed := false
	for task_id in cx.settings_runtime.theme_load_groups.keys() {
		mut group := (cx.settings_runtime.theme_load_groups[task_id] or { continue }).clone()
		mut ready := []ReadyThemeReply{}
		for index, job in group.jobs {
			if job.phase == .finished { continue }
			if reply := cx.peek_reply(job.request_id) {
				ready << ReadyThemeReply{ job_index: index, completion_order: reply.completion_order }
			}
		}
		ready.sort(a.completion_order < b.completion_order)
		for item in ready {
			mut job := group.jobs[item.job_index].clone()
			reply := cx.take_reply(job.request_id) or { continue }
			progressed = true
			if !reply.ok {
				if job.phase == .reading {
					label := if job.kind == .theme { 'theme' } else { 'icon' }
					cx.errors << 'loading ${label} bytes from ${json2.encode(job.path)}: ${reply.error}'
				} else {
					cx.errors << reply.error.clone()
				}
				job.phase = .finished
			} else if job.phase == .reading {
				if reply.value is HostBytes {
					job.request_id = cx.request(HostRequest{
						operation: if job.kind == .theme {
							'theme.load_user_theme'
						} else {
							'theme.load_icon_theme'
						}
						path:      job.path.clone()
						bytes:     reply.value.value.clone()
						data:      {
							'icons_root_path': job.icons_root_path.clone()
						}
					})
					job.phase = .loading
				} else {
					cx.errors << 'Theme byte loader returned an incompatible result'
					job.phase = .finished
				}
			} else {
				if reply.value is HostUnit {
					job.success = true
					job.completion_order = reply.completion_order
				} else {
					cx.errors << 'Theme registry loader returned an incompatible result'
				}
				job.phase = .finished
			}
			group.jobs[item.job_index] = job
		}
		mut finished := true
		for job in group.jobs {
			if job.phase != .finished {
				finished = false
				break
			}
		}
		if finished {
			// Rust records successful target reloads in completion order inside
			// the mutex, then performs all foreground reloads after scope exit.
			mut completed := []ThemeLoadJob{}
			for job in group.jobs { if job.success { completed << job.clone() } }
			completed.sort(a.completion_order < b.completion_order)
			for job in completed {
				cx.emit(HostRequest{
					operation: if job.kind == .theme {
						'theme.reload_theme'
					} else {
						'theme.reload_icon_theme'
					}
				})
			}
			cx.finish_task(group.task, HostUnit{})
			cx.settings_runtime.theme_load_groups.delete(task_id)
		} else {
			cx.settings_runtime.theme_load_groups[task_id] = group
		}
	}
	return progressed
}

pub fn advance_settings_tasks(mut cx AppContext) bool {
	// Evaluate every family even if another made progress; short-circuiting
	// here would starve independently ready source futures.
	reloads := advance_keymap_reloads(mut cx)
	workers := advance_keymap_workers(mut cx)
	themes := advance_theme_load_groups(mut cx)
	return reloads || workers || themes
}
