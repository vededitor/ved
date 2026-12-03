// SPDX-License-Identifier: GPL-3.0-or-later
module filefinder

pub struct FileFinder {
	target Target
	focus  Target
pub mut:
	delegate           FileFinderDelegate
	init_modifiers     u32
	has_init_modifiers bool
	query              string
	query_selected     bool
	width              f64
	pending_update     ?UpdateTask
}

pub struct FinderOpenTask {
	host      Host
	workspace WeakTarget
	input     OpenInput
}

pub fn init(host &Host) ! {
	host.api().register(.observe_workspace)!
	host.api().register(.observe_open_path)!
	host.api().register(.observe_new_path)!
}

pub fn register(host &Host) ! { host.api().register(.toggle_file_finder)! }

pub fn open(host Host, workspace &Target, input OpenInput) FinderOpenTask {
	return FinderOpenTask{host, workspace.downgrade(), input}
}

pub fn (task FinderOpenTask) run() !FileFinder { return file_finder_finder_open_task_run(task) }

fn file_finder_finder_open_task_run(task FinderOpenTask) !FileFinder {
	workspace := task.workspace.upgrade() or { return error('workspace no longer exists') }
	project := task.host.api().snapshot()!
	mut history := []FoundPath{}
	// Start independent checks together, retaining all captures until completion.
	mut checks := []HistoryCheck{}
	for path in task.input.history {
		if entry := project.entry(&path.project) {
			if entry.is_file { history << path.clone() }
			continue
		}
		if project.local || project.via_remote_server {
			if !project.local && !valid_utf8(&path.absolute) { continue }
			pending := begin_resolution(&task.host, &path.absolute, if project.local {
				.local_file
			} else {
				.absolute
			})!
			checks << HistoryCheck{path.clone(), pending}
		} else {
			history << path.clone()
		}
	}
	for i in 0 .. checks.len {
		check := checks[i].found.clone()
		result := checks[i].check.wait()!
		if result.present && result.is_file { history << check }
	}
	// Preserve recent-navigation order even when asynchronous checks finish in a
	// different order. This is the ordering guaranteed by join_all in Rust.
	mut ordered := []FoundPath{}
	for original in task.input.history {
		for kept in history {
			if original.equals(&kept) {
				ordered << original.clone()
				break
			}
		}
	}
	input := OpenInput{ currently_opened: task.input.currently_opened, history: ordered, separate_history: task.input.separate_history, include_ignored: task.input.include_ignored, seed_query: task.input.seed_query, modifiers: task.input.modifiers }
	return new_file_finder(task.host.clone(), &workspace, input)
}

// BEGIN file_finder adapted L167
// The query to pre-fill the finder with from the user's latest selection,
// END file_finder adapted
// BEGIN file_finder adapted L168
// when `prefill_query_from_selection` is enabled. The focused pane's item
// END file_finder adapted
// BEGIN file_finder adapted L169
// (e.g. a terminal in a dock) is consulted before the active center pane's
// END file_finder adapted
// BEGIN file_finder adapted L170
// item, so the selection next to the focus wins.
// END file_finder adapted
pub fn seed_query(enabled bool, focused &SelectionItem, active &SelectionItem) ?string {
	if !enabled { return none }
	if focused.searchable {
		if query := sanitize_file_query(&focused.suggestion) { return query }
	}
	if active.id != focused.id && active.searchable {
		return sanitize_file_query(&active.suggestion)
	}
	return none
}

pub fn new_file_finder(host Host, workspace &Target, input OpenInput) !FileFinder {
	settings := host.api().settings()
	width := modal_max_width(&settings)
	target := new_target(&host, .finder)!
	mut delegate := new_delegate(host.clone(), &target, workspace, &input)!
	focus := delegate.focus.clone()
	mut query := ''
	mut selected := false
	if seed := input.seed_query {
		query = seed.clone()
		selected = true
		host.api().notify(.select_query)!
	}
	history := delegate.refresh_history()!
	history.run(mut delegate)!
	return FileFinder{ target: target, focus: focus, delegate: delegate, query: query, query_selected: selected, width: width, init_modifiers: input.modifiers, has_init_modifiers: input.modifiers != 0 }
}

pub fn (mut finder FileFinder) toggle(modifiers u32) ! {
	file_finder_file_finder_toggle(mut finder, modifiers)!
}

fn file_finder_file_finder_toggle(mut finder FileFinder, modifiers u32) ! {
	finder.init_modifiers = modifiers
	finder.has_init_modifiers = true
	if finder.delegate.matches.len() > 0 {
		next := (finder.delegate.selected + 1) % finder.delegate.matches.len()
		finder.delegate.set_selected_index(next)!
	}
}

pub fn (mut finder FileFinder) handle_modifiers_changed(modifiers u32) ! {
	file_finder_file_finder_handle_modifiers_changed(mut finder, modifiers)!
}

fn file_finder_file_finder_handle_modifiers_changed(mut finder FileFinder, modifiers u32) ! {
	if !finder.has_init_modifiers { return }
	original := finder.init_modifiers
	finder.has_init_modifiers = false
	if finder.delegate.has_changed_selected_index && (modifiers == 0 || (original & modifiers) != original) {
		finder.delegate.host.api().dispatch(.confirm, 0)!
	}
}

pub fn (mut finder FileFinder) handle_select_prev(modifiers u32) ! {
	file_finder_file_finder_handle_select_prev(mut finder, modifiers)!
}

// BEGIN file_finder adapted L58
// Selects the previous item in the file finder.
// END file_finder adapted
fn file_finder_file_finder_handle_select_prev(mut finder FileFinder, modifiers u32) ! {
	finder.init_modifiers = modifiers
	finder.has_init_modifiers = true
	finder.delegate.host.api().dispatch(.select_previous, 0)!
}

pub fn (mut finder FileFinder) handle_toggle_ignored() ! {
	file_finder_file_finder_handle_toggle_ignored(mut finder)!
}

fn file_finder_file_finder_handle_toggle_ignored(mut finder FileFinder) ! {
	settings := finder.delegate.host.api().settings()
	current := finder.delegate.include_ignored
	finder.delegate.include_ignored = if current.present && current.value {
		OptionalBool{settings.include_ignored.present, false}
	} else {
		OptionalBool{true, true}
	}
	finder.pending_update = finder.delegate.update_matches(finder.query.clone())!
}

pub fn (mut finder FileFinder) go_to_file_split_left() ! {
	file_finder_file_finder_go_to_file_split_left(mut finder)!
}

fn file_finder_file_finder_go_to_file_split_left(mut finder FileFinder) ! {
	finder.go_to_file_split_inner(.left)!
}

pub fn (mut finder FileFinder) go_to_file_split_right() ! {
	file_finder_file_finder_go_to_file_split_right(mut finder)!
}

fn file_finder_file_finder_go_to_file_split_right(mut finder FileFinder) ! {
	finder.go_to_file_split_inner(.right)!
}

pub fn (mut finder FileFinder) go_to_file_split_up() ! {
	file_finder_file_finder_go_to_file_split_up(mut finder)!
}

fn file_finder_file_finder_go_to_file_split_up(mut finder FileFinder) ! {
	finder.go_to_file_split_inner(.up)!
}

pub fn (mut finder FileFinder) go_to_file_split_down() ! {
	file_finder_file_finder_go_to_file_split_down(mut finder)!
}

fn file_finder_file_finder_go_to_file_split_down(mut finder FileFinder) ! {
	finder.go_to_file_split_inner(.down)!
}

pub fn (mut finder FileFinder) go_to_file_split_inner(direction SplitDirection) ! {
	file_finder_file_finder_go_to_file_split_inner(mut finder, direction)!
}

fn file_finder_file_finder_go_to_file_split_inner(mut finder FileFinder, direction SplitDirection) ! {
	if finder.delegate.selected_matches.len > 0 {
		finder.delegate.open_selected_in_one_split(direction)!
		return
	}
	live := finder.delegate.workspace.upgrade() or { return }
	_ = live.id()
	item := finder.delegate.matches.get(finder.delegate.selected) or { return }
	if item.kind == .channel { return }
	request := OpenRequest{ split: true, direction: direction, allow_preview: false, focus: true }
	task := OpenTask{finder.delegate.host.clone(), finder.delegate.file_finder.clone(), finder.delegate.workspace.clone(), item.clone(), CurrentQuery{}, request, true, false}
	finder.delegate.host.api().schedule_open(task)!
}

pub fn (mut finder FileFinder) open_without_dismiss() ! {
	file_finder_file_finder_open_without_dismiss(mut finder)!
}

// BEGIN file_finder adapted L60
// Opens the selected file in the editor without dismissing the file finder,
// END file_finder adapted
// BEGIN file_finder adapted L61
// so additional files can be opened in sequence.
// END file_finder adapted
fn file_finder_file_finder_open_without_dismiss(mut finder FileFinder) ! {
	finder.delegate.confirm_without_dismiss()!
}

pub fn modal_max_width(settings &Settings) f64 {
	return match settings.modal_width {
		.small { settings.small_width }
		.medium { f64_max(settings.viewport_width - 1024.0, settings.small_width) }
		.large { f64_max(settings.viewport_width - 768.0, settings.small_width) }
		.full { settings.viewport_width }
		.xlarge { f64_max(settings.viewport_width - 512.0, settings.small_width) }
	}
}

pub fn (finder &FileFinder) focus_handle() Target {
	return file_finder_file_finder_focus_handle(finder)
}

fn file_finder_file_finder_focus_handle(finder &FileFinder) Target { return finder.focus.clone() }

pub struct FinderRender implements IClone {
pub:
	key_context          string
	actions              []Action
	width                f64
	vertical             bool
	picker_id            u64
	on_modifiers_changed bool
	picker_owner         Target
}

pub fn (finder &FileFinder) render() FinderRender { return file_finder_file_finder_render(finder) }

fn file_finder_file_finder_render(finder &FileFinder) FinderRender {
	return FinderRender{finder.delegate.key_context(), [Action.select_previous, .toggle_ignored,
		.split_left, .split_right, .split_up, .split_down, .open_without_dismiss], finder.width, true, finder.target.id(), true, finder.target.clone()}
}

fn f64_max(a f64, b f64) f64 { return if a > b { a } else { b } }
