// SPDX-License-Identifier: GPL-3.0-or-later
// Typed boundaries for crates/agent/src/global_skills.rs.
module agentglobalskills

import modules.agent.agentskills
import sync.arc
import modules.foundation.utilpaths

pub const remote_server_project_id = u64(0)

pub struct NativeResource implements Owned, Drop {
pub:
	id u64
	release fn (u64) = no_release
}
fn no_release(_ u64) {}
fn (mut resource NativeResource) drop() { if resource.id != 0 { resource.release(resource.id) } }

pub struct RpcFailure implements IClone {
pub:
	formatted string
	// Ordered inner RPC errors from the anyhow error chain. An empty array
	// means that the original error was not caused by an RPC error.
	raw_rpc_messages []string
}
pub fn (failure &RpcFailure) msg() string { return failure.formatted.clone() }
pub fn (failure &RpcFailure) code() int { return 0 }

pub struct GetGlobalSkills { pub: project_id u64 = remote_server_project_id }
pub struct CreateGlobalSkill implements IClone {
pub:
	project_id u64 = remote_server_project_id
	name string
	description string
	body string
	disable_model_invocation bool
}
pub struct TrashGlobalSkill implements IClone { pub: project_id u64 = remote_server_project_id directory_name string }
pub struct ResolveGlobalSkillPath implements IClone { pub: project_id u64 = remote_server_project_id path string may_not_exist bool }
pub enum OperationKind { create_directory delete copy move }
pub struct GlobalSkillFileOperation implements Owned, IClone {
pub:
	kind OperationKind
	path string
	source string
	destination string
}
pub struct ApplyGlobalSkillFileOperation implements Owned { pub: project_id u64 = remote_server_project_id operation GlobalSkillFileOperation }
pub type RequestPayload = GetGlobalSkills | CreateGlobalSkill | TrashGlobalSkill | ResolveGlobalSkillPath | ApplyGlobalSkillFileOperation

pub struct MissingSkillVariant {}
pub type ProtoSkillVariant = MissingSkillVariant | agentskills.ProtoSkill | agentskills.ProtoSkillError
pub struct ProtoSkillResult { pub: variant ProtoSkillVariant = MissingSkillVariant{} }
pub struct SkillsResponse { pub: results []ProtoSkillResult }
pub struct CreatedResponse { pub: skill_file_path string }
pub struct ResolvedResponse { pub: path ?string is_skills_dir bool is_linked bool }
pub struct Ack {}
pub type RpcResponse = Ack | SkillsResponse | CreatedResponse | ResolvedResponse
pub struct Reply { pub: failure ?RpcFailure response RpcResponse = Ack{} }

// A native request starts before its task is returned and owns all captured
// transport state. Waiting or cancellation releases it exactly once.
pub struct Request implements Owned {
pub:
	resource NativeResource
	await_reply fn (&NativeResource) Reply = missing_reply
}
fn missing_reply(_ &NativeResource) Reply { return Reply{failure: RpcFailure{formatted: 'global skills RPC request is not connected'}} }
pub struct ClientApi implements Copy { pub: start fn (&NativeResource, RequestPayload) Request = missing_start }
fn missing_start(_ &NativeResource, _ RequestPayload) Request { return Request{} }
pub struct Client implements IClone { pub: resource arc.Arc[NativeResource] api ClientApi }

pub struct GlobalSkillPath implements IClone { pub: path string is_skills_dir bool is_linked bool }
pub fn (path GlobalSkillPath) into_descendant() ?string {
	if path.is_skills_dir || path.is_linked { return none }
	return path.path
}

// The sibling agent_skills/global_skill_paths.rs implementation is not yet
// available in agentskills. These callbacks must perform canonicalization and
// the original filesystem checks on the machine owning the FsHandle.
pub struct LocalApi implements Copy {
pub:
	locate fn (&agentskills.FsHandle, &string, bool) ?GlobalSkillPath = missing_locate
	apply fn (&agentskills.FsHandle, GlobalSkillFileOperation) ! = missing_apply
}
fn missing_locate(_ &agentskills.FsHandle, _ &string, _ bool) ?GlobalSkillPath {
	panic('agentglobalskills: connect agent_skills.locate_global_skill_path')
}
fn missing_apply(_ &agentskills.FsHandle, _ GlobalSkillFileOperation) ! {
	return error('agentglobalskills: connect agent_skills.apply_global_skill_file_operation')
}
pub struct RemoteDirectoryItem implements IClone { pub: path string is_dir bool }
pub struct DirectoryTask implements Owned {
pub:
	resource NativeResource
	path_style utilpaths.PathStyle
	await_items fn (&NativeResource) ![]RemoteDirectoryItem = missing_items
}
fn missing_items(_ &NativeResource) ![]RemoteDirectoryItem { return error('remote directory request is not connected') }

pub struct DirectoryStatus { pub: value ?bool }

pub struct ProjectApi implements Copy {
pub:
	is_via_remote_server fn (&NativeResource) bool = not_remote
	path_style fn (&NativeResource) utilpaths.PathStyle = local_style
	remote_client fn (&NativeResource) ?Client = no_client
	fs fn (&NativeResource) agentskills.FsHandle = missing_fs
	local LocalApi
	host_path_is_dir fn (&NativeResource, &string) !DirectoryStatus = missing_is_dir
	open_local_buffer_text fn (&NativeResource, &string) !string = missing_load
	start_list_directory fn (&NativeResource, string) DirectoryTask = missing_list
	log_error fn (&NativeResource, &string) = print_error
}
fn not_remote(_ &NativeResource) bool { return false }
fn local_style(_ &NativeResource) utilpaths.PathStyle { return utilpaths.local_style() }
fn no_client(_ &NativeResource) ?Client { return none }
fn missing_fs(_ &NativeResource) agentskills.FsHandle { panic('agentglobalskills: connect Project.fs') }
fn missing_is_dir(_ &NativeResource, _ &string) !DirectoryStatus { return error('project has no remote server') }
fn missing_load(_ &NativeResource, _ &string) !string { return error('agentglobalskills: connect Project.open_local_buffer') }
fn missing_list(_ &NativeResource, _ string) DirectoryTask { return DirectoryTask{} }
fn print_error(_ &NativeResource, message &string) { eprintln(*message) }
pub struct Project implements IClone { pub: resource arc.Arc[NativeResource] api ProjectApi }
pub struct LocalFiles implements IClone { pub: fs agentskills.FsHandle api LocalApi }
pub struct RemoteFiles implements IClone { pub: project Project }
pub type GlobalSkillFiles = LocalFiles | RemoteFiles
pub struct GlobalSkillDirectoryEntry implements IClone { pub: path string is_dir bool }
pub type SkillResult = agentskills.Skill | agentskills.SkillLoadError

struct RpcTask implements Owned {
mut:
	requests []Request
	ready Reply
}
pub struct LoadTask implements Owned { inner RpcTask }
pub struct CreateTask implements Owned { inner RpcTask }
pub struct TrashTask implements Owned { inner RpcTask }
