// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/agent/src/global_skills.rs.
module agentglobalskills

import modules.agent.agentskills
import modules.foundation.utilpaths

pub fn global_skills_are_remote(project &Project) bool {
	return project.api.is_via_remote_server(project.resource.get())
}

pub fn remote_server_client(project &Project) !Client {
	return project.api.remote_client(project.resource.get()) or { return error('project has no remote server') }
}

pub fn load_remote_global_skills(project &Project) LoadTask {
	client := remote_server_client(project) or {
		return LoadTask{inner: RpcTask{ready: Reply{failure: RpcFailure{formatted: err.msg()}}}}
	}
	request := client.api.start(client.resource.get(), GetGlobalSkills{})
	return LoadTask{inner: RpcTask{requests: [request]}}
}

pub fn remote_skills_load_error(failure &RpcFailure) agentskills.SkillLoadError {
	return agentskills.SkillLoadError{path: '~/${agentskills.agents_dir_name}/${agentskills.skills_dir_name}',
		message: 'Failed to load global skills from the remote machine: ${failure.formatted}'}
}

pub fn create_remote_global_skill(project &Project, name &string, description &string,
	body &string, disable_model_invocation bool) CreateTask {
	client := remote_server_client(project) or {
		return CreateTask{inner: RpcTask{ready: Reply{failure: RpcFailure{formatted: err.msg()}}}}
	}
	request := client.api.start(client.resource.get(), CreateGlobalSkill{name: name.clone(),
		description: description.clone(), body: body.clone(), disable_model_invocation: disable_model_invocation})
	return CreateTask{inner: RpcTask{requests: [request]}}
}

pub fn trash_remote_global_skill(project &Project, directory_path &string) TrashTask {
	style := project.api.path_style(project.resource.get())
	path := utilpaths.path(directory_path.clone(), style)
	file_name := utilpaths.file_name(&path)
	if !file_name.found {
		return TrashTask{inner: RpcTask{ready: Reply{failure: RpcFailure{formatted: '${*directory_path} is not a skill directory'}}}}
	}
	client := remote_server_client(project) or {
		return TrashTask{inner: RpcTask{ready: Reply{failure: RpcFailure{formatted: err.msg()}}}}
	}
	request := client.api.start(client.resource.get(), TrashGlobalSkill{directory_name: utilpaths.lossy(&file_name.text)})
	return TrashTask{inner: RpcTask{requests: [request]}}
}

pub fn without_rpc_request_name(failure RpcFailure) RpcFailure {
	if failure.raw_rpc_messages.len > 0 { return RpcFailure{formatted: failure.raw_rpc_messages[0].clone()} }
	return failure
}

fn wait_request(request Request) Reply {
	reply := request.await_reply(&request.resource)
	drop_owned(request)
	return reply
}

fn wait_task(mut task RpcTask) Reply {
	if task.requests.len == 0 {
		if failure := task.ready.failure { return Reply{failure: failure.clone()} }
		return Reply{}
	}
	return wait_request(task.requests.pop())
}

pub fn (task LoadTask) wait() []SkillResult {
	return wait_load(task)
}

fn wait_load(task LoadTask) []SkillResult {
	mut owned := task
	reply := wait_task(mut owned.inner)
	drop_owned(owned)
	if failure := reply.failure { return [SkillResult(remote_skills_load_error(&failure))] }
	if reply.response is SkillsResponse {
		mut results := []SkillResult{}
		for item in reply.response.results {
			match item.variant {
				agentskills.ProtoSkill { results << agentskills.skill_from_proto(item.variant.clone()) }
				agentskills.ProtoSkillError { results << agentskills.skill_error_from_proto(item.variant.clone()) }
				MissingSkillVariant {}
			}
		}
		return results
	}
	return [SkillResult(remote_skills_load_error(&RpcFailure{formatted: 'invalid GetGlobalSkills response'}))]
}

pub fn (task CreateTask) wait() !string {
	return wait_create(task)
}
fn wait_create(task CreateTask) !string {
	mut owned := task
	reply := wait_task(mut owned.inner)
	drop_owned(owned)
	if failure := reply.failure { return without_rpc_request_name(failure) }
	if reply.response is CreatedResponse { return reply.response.skill_file_path.clone() }
	return error('invalid CreateGlobalSkill response')
}

pub fn (task TrashTask) wait() ! {
	wait_trash(task)!
}
fn wait_trash(task TrashTask) ! {
	mut owned := task
	reply := wait_task(mut owned.inner)
	drop_owned(owned)
	if failure := reply.failure { return without_rpc_request_name(failure) }
	if reply.response !is Ack { return error('invalid TrashGlobalSkill response') }
}

pub fn for_project(project &Project) GlobalSkillFiles {
	if global_skills_are_remote(project) { return RemoteFiles{project: project.clone()} }
	return LocalFiles{fs: project.api.fs(project.resource.get()), api: project.api.local}
}

pub fn (files &GlobalSkillFiles) path_style() utilpaths.PathStyle {
	match files {
		LocalFiles { return utilpaths.local_style() }
		RemoteFiles { return files.project.api.path_style(files.project.resource.get()) }
	}
}

pub fn (files &GlobalSkillFiles) resolve(path &string) ?string {
	located := files.locate(path, false) or { return none }
	return located.path.clone()
}
pub fn (files &GlobalSkillFiles) resolve_creatable(path &string) ?string {
	located := files.locate(path, true) or { return none }
	return located.path.clone()
}
pub fn (files &GlobalSkillFiles) resolve_descendant(path &string) ?string {
	located := files.locate(path, false) or { return none }
	return located.into_descendant()
}
pub fn (files &GlobalSkillFiles) resolve_creatable_descendant(path &string) ?string {
	located := files.locate(path, true) or { return none }
	return located.into_descendant()
}
pub fn (files &GlobalSkillFiles) is_skills_dir(path &string) bool {
	located := files.locate(path, true) or { return false }
	return located.is_skills_dir
}

pub fn (files &GlobalSkillFiles) locate(path &string, may_not_exist bool) ?GlobalSkillPath {
	return locate_impl(files, path, may_not_exist)
}
fn locate_impl(files &GlobalSkillFiles, path &string, may_not_exist bool) ?GlobalSkillPath {
	match files {
		LocalFiles { return files.api.locate(&files.fs, path, may_not_exist) }
		RemoteFiles {
			if !mentions_skills_dir(path) { return none }
			client := remote_server_client(&files.project) or {
				message := err.msg()
				files.project.api.log_error(files.project.resource.get(), &message)
				return none
			}
			request := client.api.start(client.resource.get(), ResolveGlobalSkillPath{path: utilpaths.lossy(path), may_not_exist: may_not_exist})
			reply := wait_request(request)
			if failure := reply.failure {
				files.project.api.log_error(files.project.resource.get(), &failure.formatted)
				return none
			}
			if reply.response is ResolvedResponse {
				resolved := reply.response.path or { return none }
				return GlobalSkillPath{path: resolved.clone(), is_skills_dir: reply.response.is_skills_dir, is_linked: reply.response.is_linked}
			}
			message := 'invalid ResolveGlobalSkillPath response'
			files.project.api.log_error(files.project.resource.get(), &message)
			return none
		}
	}
}

pub fn (files &GlobalSkillFiles) is_dir(path &string) !DirectoryStatus {
	match files {
		LocalFiles {
			metadata := files.fs.api.metadata(files.fs.resource.get(), path)!
			if value := metadata.value { return DirectoryStatus{value: value.is_dir} }
			return DirectoryStatus{}
		}
		RemoteFiles { return files.project.api.host_path_is_dir(files.project.resource.get(), path) }
	}
}

pub fn (files &GlobalSkillFiles) load(path &string) !string {
	match files {
		LocalFiles { return files.fs.api.load(files.fs.resource.get(), path) }
		RemoteFiles { return files.project.api.open_local_buffer_text(files.project.resource.get(), path) }
	}
}

pub fn (files &GlobalSkillFiles) list_directory(path &string) ![]GlobalSkillDirectoryEntry {
	return list_directory_impl(files, path)
}
fn list_directory_impl(files &GlobalSkillFiles, path &string) ![]GlobalSkillDirectoryEntry {
	mut entries := []GlobalSkillDirectoryEntry{}
	match files {
		LocalFiles {
			paths := files.fs.api.read_dir(files.fs.resource.get(), path)!
			for item in paths {
				if item.failed { continue }
				lookup := files.fs.api.metadata(files.fs.resource.get(), &item.path) or { continue }
				metadata := lookup.value or { continue }
				entries << GlobalSkillDirectoryEntry{path: item.path.clone(), is_dir: metadata.is_dir}
			}
		}
		RemoteFiles {
			task := files.project.api.start_list_directory(files.project.resource.get(), utilpaths.lossy(path))
			items := task.await_items(&task.resource)!
			base := utilpaths.path(path.clone(), task.path_style)
			for item in items {
				child := utilpaths.path(item.path.clone(), task.path_style)
				joined := utilpaths.path_join(&base, &child)
				entries << GlobalSkillDirectoryEntry{path: joined.raw.clone(), is_dir: item.is_dir}
			}
		}
	}
	return entries
}

pub fn (files &GlobalSkillFiles) apply(operation GlobalSkillFileOperation) ! {
	apply_impl(files, operation)!
}
fn apply_impl(files &GlobalSkillFiles, operation GlobalSkillFileOperation) ! {
	match files {
		LocalFiles { files.api.apply(&files.fs, operation)! }
		RemoteFiles {
			client := remote_server_client(&files.project)!
			wire := GlobalSkillFileOperation{kind: operation.kind, path: utilpaths.lossy(&operation.path),
				source: utilpaths.lossy(&operation.source), destination: utilpaths.lossy(&operation.destination)}
			request := client.api.start(client.resource.get(), ApplyGlobalSkillFileOperation{operation: wire})
			reply := wait_request(request)
			if failure := reply.failure { return failure }
			if reply.response !is Ack { return error('invalid ApplyGlobalSkillFileOperation response') }
		}
	}
}

pub fn mentions_skills_dir(path &string) bool {
	return path.contains(agentskills.agents_dir_name) && path.contains(agentskills.skills_dir_name)
}
