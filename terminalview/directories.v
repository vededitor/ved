// SPDX-License-Identifier: GPL-3.0-or-later
module terminalview

fn paths_from_reply(reply HostReply) Paths { return Paths{ values: reply.paths.clone() } }

fn project_for_workspace(workspace &NativeHandle, mut host Host) !HostReply {
	project := host.call(HostCall{ kind: .workspace_project, handles: [clone_native(workspace)] })!
	if project.handles.len == 0 { return error('workspace adapter did not supply its project') }
	return host.call(HostCall{
		kind:    .project_snapshot
		handles: [
			clone_native(&project.handles[0]),
			clone_native(workspace),
		]
	})
}

pub fn default_working_directory(workspace &NativeHandle, mut host Host) !Paths {
	reply := project_for_workspace(workspace, mut host)!
	if reply.projects.len == 0 {
		return error('project adapter did not supply its directory snapshot')
	}
	return directory_for_project(&reply.projects[0], mut host)
}

fn directory_for_project(project &ProjectSnapshot, mut host Host) !Paths {
	paths := choose_working_directory(project, mut host)!
	if project.is_remote || paths.values.len > 0 { return Paths{ values: paths.values.clone() } }
	return paths_from_reply(host.call(HostCall{ kind: .home_directory })!)
}

fn choose_working_directory(project &ProjectSnapshot, mut host Host) !Paths {
	match host.settings.working_directory {
		.current_file {
			if project.active_entry_directory.len > 0 {
				return Paths{ values: project.active_entry_directory.clone() }
			}
			return current_directory_for_project(project, mut host)
		}
		.current_project { return current_directory_for_project(project, mut host) }
		.first_project { return first_directory_for_project(project, mut host) }
		.always_home { return Paths{} }
		.always {
			if project.is_remote { return Paths{} }
			expanded := host.call(HostCall{ kind: .expand_shell_path, texts: [host.settings.directory.clone()] })!
			if expanded.paths.len == 0 { return Paths{} }
			check := host.call(HostCall{ kind: .path_is_directory, paths: expanded.paths.clone() })!
			return if check.flag { Paths{ values: expanded.paths.clone() } } else { Paths{} }
		}
	}
}

pub fn current_project_directory(workspace &NativeHandle, mut host Host) !Paths {
	reply := project_for_workspace(workspace, mut host)!
	if reply.projects.len == 0 { return error('missing project directory snapshot') }
	return current_directory_for_project(&reply.projects[0], mut host)
}

fn current_directory_for_project(project &ProjectSnapshot, mut host Host) !Paths {
	if project.active_project_directory.len > 0 {
		return Paths{ values: project.active_project_directory.clone() }
	}
	return first_directory_for_project(project, mut host)
}

pub fn first_project_directory(workspace &NativeHandle, mut host Host) !Paths {
	reply := project_for_workspace(workspace, mut host)!
	if reply.projects.len == 0 { return error('missing project worktree snapshot') }
	return first_directory_for_project(&reply.projects[0], mut host)
}

fn first_directory_for_project(project &ProjectSnapshot, mut host Host) !Paths {
	if project.worktrees.len == 0 || !project.worktrees[0].root_exists { return Paths{} }
	if project.worktrees[0].root_is_directory {
		return Paths{ values: [clone_path(&project.worktrees[0].path)] }
	}
	return paths_from_reply(host.call(HostCall{ kind: .path_parent, paths: [clone_path(&project.worktrees[0].path)] })!)
}
