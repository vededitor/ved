module openpathprompt

import sync.arc
import modules.foundation.utilpaths

pub fn new_delegate(sender arc.Arc[Resource], lister Lister, creating_path bool, relative_to utilpaths.Path, mut host Host) OpenPathDelegate {
	return with_confirmation(Confirmation{ owner: sender, kind: .paths }, lister, creating_path, .select_path, relative_to, mut host)
}

pub fn with_confirmation(confirmation Confirmation, lister Lister, creating_path bool, mode PromptMode, relative_to utilpaths.Path, mut host Host) OpenPathDelegate {
	style := lister.path_style
	sort := host.sort_mode() or { SortMode.directories_first }
	return OpenPathDelegate{
		on_confirm:      [confirmation]
		mode:            mode
		lister:          lister
		directory_state: DirectoryState{ create: creating_path, entries: arc.new(EntrySet{}) }
		cancel_flag:     arc.new_atomic(false)
		prompt_root:     if style == .unix {
			'/'
		} else {
			'C:\\'
		}
		path_style:      style
		footer:          arc.new(Footer{})
		sort_mode:       sort
		relative_to:     relative_to
	}
}

pub fn with_footer(delegate OpenPathDelegate, footer arc.Arc[Footer]) OpenPathDelegate {
	mut value := delegate
	value.footer = footer
	return value
}

pub fn show_hidden(delegate OpenPathDelegate) OpenPathDelegate {
	mut value := delegate
	value.hidden_entries = true
	return value
}

pub fn for_open(sender arc.Arc[Resource], lister Lister, mode PromptMode, relative_to utilpaths.Path, mut host Host) OpenPathDelegate {
	delegate := with_confirmation(Confirmation{ owner: sender, kind: .result }, lister, false, mode, relative_to, mut host)
	if mode == .select_path { return delegate }
	return with_footer(delegate, arc.new(Footer{ kind: .buttons, mode: mode }))
}

pub fn resolved(directory utilpaths.Path) RelativeBase {
	return RelativeBase{ directories: [directory] }
}

/// Directory of a project root: the root itself, or its parent directory when the root is
/// a single file, even one not saved yet. Returns `None` while that is not known yet.
// A local worktree gets its root entry on creation and a remote one with its first
// complete update, so a root still missing after that is a file not saved yet.
pub fn root_directory(worktree &WorktreeInfo, style utilpaths.PathStyle) ?utilpaths.Path {
	is_file := if value := worktree.root_is_file {
		value
	} else if worktree.local || worktree.completed_scan_id > 0 {
		true
	} else {
		return none
	}
	path := own_style(&worktree.absolute_path, style)
	if !is_file { return path }
	parent := utilpaths.parent_path(&path)
	return if parent.found { parent.path } else { path }
}

/// Directory that `./` and `../` queries resolve against: the active file's directory
/// when opening, otherwise the first project root (or its parent directory when the root
/// is a single file, even one not saved yet), falling back to the process cwd, or to the
/// remote home directory for a remote project, whose lister must never be asked for a client
/// path.
///
/// Workspace paths are only used when `lister` browses the project's own file system: a
/// [`DirectoryLister::Local`] lister for a remote project lists the local machine, where the
/// remote paths may be absent or point to unrelated files.
// Assume a directory, as most roots are, until the root's entries arrive.
pub fn relative_to(workspace &Resource, lister &Lister, creating_path bool, mut host Host) RelativeBase {
	project := host.project_info(workspace)
	if lister.local && !project.local {
		return resolved(host.current_directory() or { utilpaths.path('.', utilpaths.local_style()) })
	}
	if !creating_path {
		active := host.active_file_absolute_path(workspace)
		if active.len > 0 {
			path := own_style(&active[0], project.path_style)
			parent := utilpaths.parent_path(&path)
			if parent.found { return resolved(parent.path) }
		}
	}
	mut roots := host.first_visible_root(workspace)
	if roots.len > 0 {
		info := host.worktree_info(roots[0].get())
		if directory := root_directory(&info, project.path_style) { return resolved(directory) }
		return RelativeBase{ directories: [info.absolute_path], unresolved_root: [roots.pop()] }
	}
	if project.local {
		return resolved(host.current_directory() or { utilpaths.path('.', utilpaths.local_style()) })
	}
	return resolved(utilpaths.path(remote_home, project.path_style))
}

pub fn register(workspace &Resource, mut host Host) {
	host.register_open(workspace, begin_open_prompt)
}

pub fn register_new_path(workspace &Resource, mut host Host) {
	host.register_new(workspace, begin_new_prompt)
}

pub fn begin_open_prompt(workspace &Resource, lister Lister, mode PromptMode, mut host Host) arc.Arc[Resource] {
	mut pair := host.new_channel(false)
	mut base := relative_to(workspace, &lister, false, mut host)
	delegate := for_open(pair.senders.pop(), lister, mode, base.directories.pop(), mut host)
	prompt_for_path(workspace, delegate, drain_roots(mut base.unresolved_root), none, mut host)
	return pair.receivers.pop()
}

pub fn begin_new_prompt(workspace &Resource, lister Lister, suggested_name ?string, mut host Host) arc.Arc[Resource] {
	mut pair := host.new_channel(true)
	mut base := relative_to(workspace, &lister, true, mut host)
	delegate := new_delegate(pair.senders.pop(), lister, true, base.directories.pop(), mut host)
	prompt_for_path(workspace, delegate, drain_roots(mut base.unresolved_root), suggested_name, mut host)
	return pair.receivers.pop()
}

fn drain_roots(mut roots []arc.Arc[Resource]) []arc.Arc[Resource] {
	mut result := []arc.Arc[Resource]{}
	for roots.len > 0 { result << roots.pop() }
	return result
}

pub fn prompt_for_path(workspace &Resource, delegate OpenPathDelegate, unresolved_root []arc.Arc[Resource], suggested_name ?string, mut host Host) {
	host.toggle_modal(workspace, ModalRequest{
		delegates:       [delegate]
		unresolved_root: unresolved_root
		suggested_name:  if name := suggested_name {
			[name]
		} else {
			[]string{}
		}
	})
}

pub fn (mut request ModalRequest) build(mut host Host) Picker {
	assert request.delegates.len == 1, 'Modal constructor must be invoked once.'
	delegate := request.delegates.pop()
	mut query := host.default_query(delegate.lister.owner.get())
	mut picker := Picker{ identity: host.new_picker_identity(), delegate: show_hidden(delegate) }
	if request.unresolved_root.len > 0 {
		track_unresolved_root(mut picker, request.unresolved_root.pop(), mut host)
	}
	if request.suggested_name.len > 0 { query += request.suggested_name.pop() }
	picker.set_query(query, mut host)
	return picker
}

/// Resolves `./` and `../` against the directory of `root` once it is known whether `root`
/// is a single file, refreshing the listing when that changes the base directory.
// The listing is cached by the query, which no longer resolves to the same directory.
pub fn track_unresolved_root(mut picker Picker, root arc.Arc[Resource], mut host Host) {
	picker.delegate.unresolved_root = [host.observe_root(root.get(), picker.identity.downgrade())]
}

pub fn root_changed(mut picker Picker, root &Resource, mut host Host) {
	info := host.worktree_info(root)
	directory := root_directory(&info, picker.delegate.path_style) or { return }
	picker.delegate.unresolved_root = []arc.Arc[Resource]{}
	if utilpaths.path_equal(&directory, &picker.delegate.relative_to) { return }
	picker.delegate.relative_to = directory
	create := picker.delegate.directory_state.kind == .create || (picker.delegate.directory_state.kind == .none && picker.delegate.directory_state.create)
	picker.delegate.directory_state = DirectoryState{ create: create, entries: arc.new(EntrySet{}) }
	picker.refresh(mut host)
}

pub fn (mut picker Picker) set_query(query string, mut host Host) {
	picker.query = query
	picker.refresh(mut host)
}

pub fn (mut picker Picker) refresh(mut host Host) {
	picker.update_tasks = []UpdateTask{}
	picker.update_tasks = [picker.delegate.update_matches(picker.query.clone(), &picker.identity, mut host)]
	host.wake_picker(picker.identity.downgrade())
}

pub fn (mut picker Picker) poll_tasks(mut host Host) {
	if picker.update_tasks.len > 0 {
		mut task := picker.update_tasks.pop()
		if !task.poll(mut picker, mut host) { picker.update_tasks << task }
	}
	if picker.delegate.replace_prompt.len > 0 {
		mut task := picker.delegate.replace_prompt.pop()
		if !task.poll(mut picker, mut host) { picker.delegate.replace_prompt << task }
	}
}
