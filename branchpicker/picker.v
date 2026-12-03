// SPDX-License-Identifier: GPL-3.0-or-later
module branchpicker

pub struct BranchListDelegate implements Owned, Drop {
pub mut:
	matches                 []Entry
	all_branches            []Branch
	branch_list_error       Text
	default_branch          Text
	style                   BranchListStyle
	selected                int
	last_query              string
	modifiers               Modifiers
	branch_filter           BranchFilter
	filter_menu_open        bool
	filter_menu_focused     bool
	has_filter_menu         bool = true
	state                   PickerState
	remote_url              string
	behavior                BranchSelectionBehavior
	restore_selected_branch Text
	show_footer             bool
	hovered_delete_index    int = -1
	remote_icons            map[string]string
}

pub fn new_delegate(style BranchListStyle, behavior BranchSelectionBehavior, filter BranchFilter) BranchListDelegate {
	selected := behavior.selected_branch()
	return BranchListDelegate{ style: style, behavior: behavior, branch_filter: filter, restore_selected_branch: selected }
}

pub fn (delegate &BranchListDelegate) is_select_only() bool {
	return delegate.behavior.is_select_only()
}

pub fn (delegate &BranchListDelegate) match_count() int { return delegate.matches.len }

pub fn (delegate &BranchListDelegate) selected_index() int { return delegate.selected }

pub fn (mut delegate BranchListDelegate) set_selected_index(index int) { delegate.selected = index }

pub fn (delegate &BranchListDelegate) has_another_open_menu() bool {
	return delegate.filter_menu_open || delegate.filter_menu_focused
}

pub fn (delegate &BranchListDelegate) is_force_delete_hovering_index(index int) bool {
	return delegate.modifiers.alt && delegate.hovered_delete_index == index
}

pub fn (mut delegate BranchListDelegate) set_delete_hover(index int, hovered bool) {
	if hovered {
		delegate.hovered_delete_index = index
	} else if delegate.hovered_delete_index == index {
		delegate.hovered_delete_index = -1
	}
}

pub fn picker_name() string { return 'branch picker' }

pub fn (delegate &BranchListDelegate) placeholder_text() string {
	if delegate.state == .create_remote { return 'Enter a name for this remote…' }
	if delegate.state == .list && delegate.is_select_only() { return 'Select a branch…' }
	return 'Switch or type to create a branch…'
}

pub fn (delegate &BranchListDelegate) no_matches_text() Text {
	return if delegate.state == .create_remote {
		some_text("Remote name can't be empty")
	} else {
		Text{}
	}
}

pub fn (delegate &BranchListDelegate) editor_position() EditorPosition {
	return if delegate.is_select_only() || delegate.style == .modal { .start } else { .end }
}

// Owning snapshots cross the async fuzzy boundary; borrowed references never do.
pub struct MatchJob implements Owned {
	branches []Branch
	context  []BranchSelectionContext
	filter   BranchFilter
	query    string
}

pub struct MatchResult implements Owned {
	branches []Branch
	entries  []Entry
	query    string
}

pub fn (delegate &BranchListDelegate) begin_update(query string, active &[]Branch) MatchJob {
	mut context := []BranchSelectionContext{}
	if delegate.is_select_only() {
		context << selection_context(delegate.behavior.selected_branch(), active)
	}
	return MatchJob{ branches: delegate.all_branches.clone(), context: context, filter: delegate.branch_filter, query: query }
}

pub fn (job &MatchJob) evaluate(host &Host) !MatchResult {
	mut branches := []Branch{}
	for branch in job.branches { if job.filter.accepts(&branch) { branches << branch.clone() } }
	mut entries := []Entry{}
	if job.query.len == 0 {
		for branch in branches { entries << Entry{ branch: branch.clone() } }
	} else {
		mut candidates := []Candidate{}
		for index, branch in branches { candidates << Candidate{ id: index, text: branch.name() } }
		core := host.core.get()
		fuzzy := core.api.fuzzy_match(core.id, &candidates, &job.query, 10_000)!
		for matched in fuzzy {
			if matched.candidate_id < 0 || matched.candidate_id >= branches.len {
				return error('fuzzy adapter returned an invalid candidate id')
			}
			entries << Entry{ branch: branches[matched.candidate_id].clone(), positions: matched.positions.clone() }
		}
	}
	sort_branch_entries(mut entries, &job.context)
	return MatchResult{ branches: job.branches.clone(), entries: entries, query: job.query.clone() }
}

pub fn (mut delegate BranchListDelegate) finish_update(host &Host, result MatchResult) ! {
	core := host.core.get()
	if delegate.state == .create_remote {
		query := core.api.normalize_branch_name(core.id, &result.query)!
		delegate.matches = if query.len == 0 {
			[]Entry{}
		} else {
			[Entry{ kind: .new_remote_name, text: query.clone(), url: delegate.remote_url.clone() }]
		}
		delegate.selected = 0
		delegate.last_query = query
		return
	}
	mut entries := result.entries.clone()
	mut exact := false
	for branch in result.branches {
		if branch.name() == result.query {
			exact = true
			break
		}
	}
	if !delegate.is_select_only() && result.query.len > 0 && !exact {
		query := core.api.normalize_branch_name(core.id, &result.query)!
		mut url_query := query.clone()
		for url_query.starts_with('git@') { url_query = url_query[4..].clone() }
		is_url := core.api.valid_url(core.id, &url_query)!
		entry := Entry{ kind: if is_url { .new_url } else { .new_branch }, text: query }
		// Only a creation-only list changes state; matching existing branches keep
		// List state so the usual footer buttons remain visible.
		delegate.state = if entries.len == 0 {
			if is_url { .new_remote } else { .new_branch }
		} else {
			.list
		}
		entries << entry
	} else {
		delegate.state = .list
	}
	delegate.matches = entries
	if delegate.matches.len == 0 {
		delegate.selected = 0
	} else if delegate.restore_selected_branch.present {
		delegate.selected = 0
		for index, entry in delegate.matches {
			if entry.kind == .branch && branch_matches_ref(&entry.branch, &delegate.restore_selected_branch.value) {
				delegate.selected = index
				break
			}
		}
		delegate.restore_selected_branch = Text{}
	} else if delegate.selected >= delegate.matches.len {
		delegate.selected = delegate.matches.len - 1
	}
	delegate.last_query = result.query.clone()
}

pub fn (mut delegate BranchListDelegate) update_matches(host &Host, query string, active &[]Branch) ! {
	job := delegate.begin_update(query, active)
	result := job.evaluate(host)!
	delegate.finish_update(host, result)!
}

pub struct BranchList implements Owned, Drop {
	host      Host
	workspace WeakEntity
	picker    Entity
	focus     Entity
mut:
	repositories  []Entity
	subscriptions []Subscription
	loaders       []Task
pub:
	id       u64
	width    f32
	embedded bool
pub mut:
	guard_dismissal bool
	delegate        BranchListDelegate
}

pub fn new_inner_with_behavior(host &Host, id u64, workspace WeakEntity, repositories []Entity, style BranchListStyle, width f32, embedded bool, behavior BranchSelectionBehavior) !BranchList {
	if repositories.len > 1 { return error('a branch list accepts at most one repository') }
	core := host.core.get()
	filter := core.api.global_filter(core.id)!
	mut delegate := new_delegate(style, behavior, filter)
	mut loaders := []Task{}
	if repositories.len > 0 {
		repository := &repositories[0]
		snapshot := core.api.repository_snapshot(core.id, repository.id())!
		delegate.all_branches = process_branches(&snapshot.branches, !delegate.is_select_only())
		delegate.branch_list_error = snapshot.error_text.clone()
		// Both requests start before either result is joined, matching the original
		// independent default-branch and remote-provider tasks.
		loaders << start_task(host, repository, Operation{ kind: .default_branch, repository: repository.id() })!
		loaders << start_task(host, repository, Operation{ kind: .remote_urls, repository: repository.id() })!
	}
	identity := core.api.create_picker(core.id, id, width, embedded)!
	picker := adopt_entity(host, .picker, identity.picker)
	focus := adopt_entity(host, .focus, identity.focus)
	delegate.show_footer = !embedded && !delegate.is_select_only()
	mut subscriptions := []Subscription{}
	if repositories.len > 0 {
		subscriptions << subscribe(host, id, repositories[0].id(), .repository_changes)!
	}
	return BranchList{ host: host.clone(), workspace: workspace, repositories: repositories, picker: picker, focus: focus, subscriptions: subscriptions, loaders: loaders, id: id, width: width, embedded: embedded, delegate: delegate }
}

pub fn new_inner(host &Host, id u64, workspace WeakEntity, repositories []Entity, style BranchListStyle, width f32, embedded bool) !BranchList {
	return new_inner_with_behavior(host, id, workspace, repositories, style, width, embedded, checkout_behavior())
}

fn with_dismiss_subscription(list BranchList, guarded bool) !BranchList {
	mut owned := list
	owned.subscriptions << subscribe(&owned.host, owned.id, owned.picker.id(), .picker_dismissal)!
	// The immutable policy is set at construction; select and ordinary modal
	// lists guard dismissal while the deferred filter popover is open.
	owned.guard_dismissal = guarded
	return owned
}

pub fn new_list(host &Host, id u64, workspace WeakEntity, repositories []Entity, style BranchListStyle, width f32) !BranchList {
	mut list := new_inner(host, id, workspace, repositories, style, width, false)!
	return with_dismiss_subscription(list, true)
}

pub fn new_select(host &Host, id u64, workspace WeakEntity, repositories []Entity, style BranchListStyle, width f32, embedded bool, selected Text, callback Entity) !BranchList {
	mut list := new_inner_with_behavior(host, id, workspace, repositories, style, width, embedded, select_behavior(selected, callback))!
	return with_dismiss_subscription(list, true)
}

pub fn new_embedded(host &Host, id u64, workspace WeakEntity, repositories []Entity, width f32, show_footer bool) !BranchList {
	mut list := new_inner(host, id, workspace, repositories, .modal, width, true)!
	list.delegate.show_footer = show_footer
	return with_dismiss_subscription(list, false)
}

pub fn open(host &Host, id u64, workspace &Entity) !BranchList {
	core := host.core.get()
	identities := core.api.active_repository(core.id, workspace.id())!
	mut repositories := []Entity{}
	for identity in identities { repositories << adopt_entity(host, identity.kind, identity.id) }
	list := new_list(host, id, workspace.downgrade()!, repositories, .modal, 34)!
	notice(host, id, Notice{ kind: .toggle_modal })!
	return list
}

pub fn checkout_branch(host &Host, id u64, workspace &Entity) !BranchList {
	return open(host, id, workspace)
}

pub fn switch(host &Host, id u64, workspace &Entity) !BranchList {
	return open(host, id, workspace)
}

pub fn popover(host &Host, id u64, workspace WeakEntity, repositories []Entity, modal_style bool) !BranchList {
	list := new_list(host, id, workspace, repositories, if modal_style { .modal } else { .popover }, if modal_style {
		f32(34)
	} else {
		f32(20)
	})!
	list.focus()!
	return list
}

pub fn select_popover(host &Host, id u64, workspace WeakEntity, repositories []Entity, selected Text, callback Entity) !BranchList {
	list := new_select(host, id, workspace, repositories, .popover, 20, false, selected, callback)!
	list.focus()!
	return list
}

pub fn select_modal(host &Host, id u64, workspace WeakEntity, repositories []Entity, selected Text, callback Entity) !BranchList {
	list := new_select(host, id, workspace, repositories, .modal, 34, false, selected, callback)!
	list.focus()!
	return list
}

// Embedded selectors let their parent draw the surface and own dismissal.
pub fn select_embedded(host &Host, id u64, workspace WeakEntity, repositories []Entity, selected Text, callback Entity) !BranchList {
	mut list := new_select(host, id, workspace, repositories, .popover, 20, true, selected, callback)!
	// A submenu would obscure this popover's filter. Disable the hidden menu and
	// reset only this delegate to All so a saved global filter cannot trap users.
	list.delegate.has_filter_menu = false
	list.delegate.branch_filter = .all
	notice(host, id, Notice{ kind: .refresh })!
	return list
}

pub fn create_embedded(host &Host, id u64, workspace WeakEntity, repositories []Entity, width f32, show_footer bool) !BranchList {
	return new_embedded(host, id, workspace, repositories, width, show_footer)
}

pub fn (list &BranchList) focus_handle() Entity { return list.focus.clone() }

pub fn (list &BranchList) focus() ! {
	notice(&list.host, list.id, Notice{ kind: .focus, target: list.focus.id() })!
}

pub fn (list &BranchList) branch_filter_menu_open() bool { return list.delegate.filter_menu_open }

pub fn (mut list BranchList) handle_modifiers_changed(modifiers Modifiers) ! {
	list.delegate.modifiers = modifiers
	notice(&list.host, list.id, Notice{ kind: .notify })!
}

pub fn (mut list BranchList) set_branch_filter(filter BranchFilter) ! {
	core := list.host.core.get()
	core.api.set_global_filter(core.id, filter)!
	if list.delegate.branch_filter == filter { return }
	list.delegate.branch_filter = filter
	query := list.delegate.last_query.clone()
	list.update_matches(query)!
	notice(&list.host, list.id, Notice{ kind: .refresh_placeholder })!
}

pub fn (mut list BranchList) cycle_branch_filter() ! {
	list.set_branch_filter(list.delegate.branch_filter.next())!
}

pub fn (mut list BranchList) repository_changed(snapshot RepositorySnapshot) ! {
	index := list.delegate.selected
	list.delegate.restore_selected_branch = if index >= 0 && index < list.delegate.matches.len && list.delegate.matches[index].kind == .branch {
		some_text(list.delegate.matches[index].branch.ref_name.clone())
	} else {
		Text{}
	}
	list.delegate.all_branches = process_branches(&snapshot.branches, !list.delegate.is_select_only())
	list.delegate.branch_list_error = snapshot.error_text.clone()
	notice(&list.host, list.id, Notice{ kind: .refresh })!
}

pub fn (mut list BranchList) finish_loader(index int) ! {
	if index < 0 || index >= list.loaders.len { return error('invalid branch-picker loader index') }
	kind := list.loaders[index].kind
	reply := list.loaders[index].wait() or {
		if kind == .default_branch {
			list.delegate.default_branch = Text{}
			return
		}
		notice(&list.host, list.id, Notice{ kind: .log_error, message: err.msg() })!
		return
	}
	if kind == .default_branch {
		list.delegate.default_branch = if reply.error_text.present {
			Text{}
		} else {
			reply.default_branch.clone()
		}
	} else if kind == .remote_urls {
		if reply.error_text.present {
			notice(&list.host, list.id, Notice{ kind: .log_error, message: reply.error_text.value.clone() })!
			return
		}
		list.delegate.remote_icons = remote_provider_icons(&list.host, &reply.remote_urls)!
		notice(&list.host, list.id, Notice{ kind: .notify })!
	}
}

pub fn (mut list BranchList) update_matches(query string) ! {
	mut active := []Branch{}
	if list.repositories.len > 0 && list.delegate.is_select_only() {
		core := list.host.core.get()
		snapshot := core.api.repository_snapshot(core.id, list.repositories[0].id())!
		active = snapshot.active.clone()
	}
	list.delegate.update_matches(&list.host, query, &active)!
}

pub fn (list &BranchList) on_picker_dismiss() ! {
	if !list.guard_dismissal || !list.branch_filter_menu_open() {
		notice(&list.host, list.id, Notice{ kind: .dismiss })!
	}
}

pub fn (list &BranchList) mouse_down_out() ! {
	// The deferred filter popover lies outside the picker bounds but belongs to
	// the same interaction. Clicking inside it must not cancel the branch list.
	if list.embedded || list.branch_filter_menu_open() { return }
	notice(&list.host, list.id, Notice{ kind: .cancel_picker })!
}

pub fn (mut list BranchList) dismissed() ! {
	list.delegate.state = .list
	notice(&list.host, list.id, Notice{ kind: .dismiss })!
}

pub fn (mut list BranchList) dispatch(action Action) ! {
	match action {
		.delete_branch { list.handle_delete()! }
		.force_delete_branch { list.handle_force_delete()! }
		.show_all_branches { list.set_branch_filter(.all)! }
		.show_local_branches { list.set_branch_filter(.local)! }
		.show_remote_branches { list.set_branch_filter(.remote)! }
		.cycle_branch_filter { list.cycle_branch_filter()! }
		.toggle_filter_menu {
			if list.delegate.has_filter_menu {
				notice(&list.host, list.id, Notice{ kind: .toggle_filter_menu })!
			}
		}
		.confirm { list.confirm(false)! }
		.secondary_confirm { list.confirm(true)! }
	}
}

// Release retained subscriptions and tasks before the entity/host they address.
@[markused]
pub fn (mut list BranchList) drop() {
	list.loaders = []Task{}
	list.subscriptions = []Subscription{}
	list.repositories = []Entity{}
	list.delegate.drop()
	list.picker.drop()
	list.focus.drop()
	list.workspace.drop()
	list.host.drop()
}

@[markused]
pub fn (mut delegate BranchListDelegate) drop() {
	delegate.matches = []Entry{}
	delegate.all_branches = []Branch{}
	delegate.branch_list_error = Text{}
	delegate.default_branch = Text{}
	delegate.last_query = ''
	delegate.remote_url = ''
	delegate.behavior = BranchSelectionBehavior{}
	delegate.restore_selected_branch = Text{}
	delegate.remote_icons = map[string]string{}
}
