module agentglobalskills

import modules.agent.agentskills
import sync.arc
import modules.foundation.utilpaths

#include "@VMODROOT/modules/agent/agentglobalskills/ownership_checks/counters.h"
fn C.zed_b3_skills_reset()
fn C.zed_b3_skills_inc(int)
fn C.zed_b3_skills_count(int) int
fn release_test(id u64) { C.zed_b3_skills_inc(int(id)) }

fn fixture_project(mode u64) Project {
	return Project{resource: arc.new(NativeResource{id: mode, release: release_test}),
		api: ProjectApi{is_via_remote_server: remote_flag, path_style: windows_style,
			remote_client: fixture_client, fs: fixture_fs, local: LocalApi{locate: local_locate, apply: local_apply},
			host_path_is_dir: remote_is_dir, open_local_buffer_text: remote_load,
			start_list_directory: remote_list, log_error: fixture_log}}
}
fn remote_flag(resource &NativeResource) bool { return resource.id != 1 }
fn windows_style(_ &NativeResource) utilpaths.PathStyle { return .windows }
fn fixture_client(resource &NativeResource) ?Client {
	if resource.id == 3 { return none }
	return Client{resource: arc.new(NativeResource{id: 100 + resource.id, release: release_test}), api: ClientApi{start: fixture_start}}
}
fn fixture_start(client &NativeResource, payload RequestPayload) Request {
	C.zed_b3_skills_inc(900)
	mut kind := 0
	match payload {
		GetGlobalSkills { kind = 1; assert payload.project_id == 0 }
		CreateGlobalSkill {
			kind = 2
			assert payload.project_id == 0 && payload.name == 'new' && payload.description == 'description'
			assert payload.body == 'body' && payload.disable_model_invocation
		}
		TrashGlobalSkill { kind = 3; assert payload.project_id == 0 && payload.directory_name == 'sample' }
		ResolveGlobalSkillPath {
			kind = 4; assert payload.project_id == 0 && payload.path.contains('.agents')
			if payload.may_not_exist { C.zed_b3_skills_inc(903) }
		}
		ApplyGlobalSkillFileOperation {
			kind = 5; assert payload.project_id == 0
			assert payload.operation.kind == .copy && payload.operation.source == 'source'
			assert payload.operation.destination == 'destination'
		}
	}
	return Request{resource: NativeResource{id: 200 + (client.id - 100) * 10 + u64(kind), release: release_test}, await_reply: fixture_reply}
}
fn fixture_reply(resource &NativeResource) Reply {
	C.zed_b3_skills_inc(901)
	mode := (resource.id - 200) / 10
	if mode == 4 { return Reply{failure: RpcFailure{formatted: 'RPC request failed: denied', raw_rpc_messages: ['denied', 'inner']}} }
	kind := (resource.id - 200) % 10
	match kind {
		1 {
			return Reply{response: SkillsResponse{results: [
				ProtoSkillResult{variant: agentskills.ProtoSkill{name: 'remote'.clone(), description: 'd'.clone(), directory_path: '/skills/remote'.clone(),
					skill_file_path: '/skills/remote/SKILL.md'.clone(), disable_model_invocation: true,
					load_warnings: [agentskills.ProtoWarning{known_variant: true, actual_len: 12, max_len: 10}, agentskills.ProtoWarning{}]}},
				ProtoSkillResult{},
				ProtoSkillResult{variant: agentskills.ProtoSkillError{path: '/bad'.clone(), message: 'bad'.clone()}}]}}
		}
		2 { return Reply{response: CreatedResponse{skill_file_path: '/remote/new/SKILL.md'.clone()}} }
		4 {
			return Reply{response: ResolvedResponse{path: if mode == 8 { none } else { ?string('/canonical/file'.clone()) },
				is_skills_dir: mode == 6, is_linked: mode == 7}}
		}
		else { return Reply{} }
	}
}
fn fixture_fs(_ &NativeResource) agentskills.FsHandle {
	return agentskills.FsHandle{resource: arc.new(agentskills.FsResource{id: 500, release: release_test}),
		api: agentskills.FsApi{metadata: local_metadata, read_dir: local_read_dir, load: local_load}}
}
fn local_metadata(_ &agentskills.FsResource, path &string) !agentskills.MetadataLookup {
	if *path == 'error' { return error('metadata failed') }
	if *path in ['dangling', 'missing'] { return agentskills.MetadataLookup{} }
	return agentskills.MetadataLookup{value: agentskills.FileMetadata{is_dir: *path == 'directory'}}
}
fn local_read_dir(_ &agentskills.FsResource, path &string) ![]agentskills.DirectoryEntry {
	if *path == 'error' { return error('read_dir failed') }
	return [agentskills.DirectoryEntry{path: 'file'.clone()}, agentskills.DirectoryEntry{path: 'directory'.clone()},
		agentskills.DirectoryEntry{path: 'dangling'.clone()}, agentskills.DirectoryEntry{path: 'error'.clone()},
		agentskills.DirectoryEntry{path: 'unreadable'.clone(), failed: true}]
}
fn local_load(_ &agentskills.FsResource, path &string) !string { return 'local:${*path}' }
fn local_locate(_ &agentskills.FsHandle, path &string, may_not_exist bool) ?GlobalSkillPath {
	C.zed_b3_skills_inc(902)
	if may_not_exist { C.zed_b3_skills_inc(903) }
	if *path == 'absent' { return none }
	return GlobalSkillPath{path: '/canonical/${*path}', is_skills_dir: *path == 'root', is_linked: *path == 'linked'}
}
fn local_apply(_ &agentskills.FsHandle, operation GlobalSkillFileOperation) ! {
	assert operation.kind == .delete && operation.path == '/skill'
	C.zed_b3_skills_inc(904)
}
fn remote_is_dir(_ &NativeResource, path &string) !DirectoryStatus {
	return if *path == 'missing' { DirectoryStatus{} } else { DirectoryStatus{value: *path == 'directory'} }
}
fn remote_load(_ &NativeResource, path &string) !string { return 'buffer:${*path}' }
fn remote_list(_ &NativeResource, path string) DirectoryTask {
	assert path == 'C:\\.agents\\skills'
	C.zed_b3_skills_inc(905)
	return DirectoryTask{resource: NativeResource{id: 600, release: release_test}, path_style: .windows, await_items: remote_items}
}
fn remote_items(_ &NativeResource) ![]RemoteDirectoryItem {
	assert C.zed_b3_skills_count(905) == 1
	return [RemoteDirectoryItem{path: 'one'.clone(), is_dir: true}, RemoteDirectoryItem{path: 'other\\file'.clone()}]
}
fn fixture_log(_ &NativeResource, message &string) { assert message.len > 0; C.zed_b3_skills_inc(906) }

fn alive(weak &arc.Weak[NativeResource]) bool {
 value := weak.upgrade() or { return false }
 drop_owned(value)
 return true
}

fn test_local_and_remote_path_style_and_shared_project_lifetime() {
	C.zed_b3_skills_reset()
	local := fixture_project(1)
	assert !global_skills_are_remote(&local)
	files := for_project(&local)
	assert files.path_style() == utilpaths.local_style()
	drop_owned(files)
	assert C.zed_b3_skills_count(500) == 1
	remote := fixture_project(2)
	assert global_skills_are_remote(&remote)
	remote_files := for_project(&remote)
	weak := remote.resource.downgrade()
	drop_owned(remote)
	assert alive(&weak) && remote_files.path_style() == .windows
	drop_owned(remote_files)
	assert !alive(&weak) && C.zed_b3_skills_count(2) == 1
}

fn test_load_starts_before_wait_converts_variants_and_releases_request() {
	C.zed_b3_skills_reset()
	project := fixture_project(2)
	task := load_remote_global_skills(&project)
	assert C.zed_b3_skills_count(900) == 1 && C.zed_b3_skills_count(901) == 0
	results := task.wait()
	assert results.len == 2 && C.zed_b3_skills_count(221) == 1, 'results=${results.len} released=${C.zed_b3_skills_count(221)}'
	first := &results[0]
	assert first is agentskills.Skill
	if first is agentskills.Skill {
		assert first.name == 'remote' && first.source.kind == .global && first.load_warnings.len == 1
		assert first.disable_model_invocation && first.skill_file_path == '/skills/remote/SKILL.md'
	}
	second := &results[1]
	assert second is agentskills.SkillLoadError
	if second is agentskills.SkillLoadError { assert second.path == '/bad' && second.message == 'bad' }
}

fn drop_pending(project &Project) { task := load_remote_global_skills(project); drop_owned(task) }
fn test_ready_load_errors_keep_context_and_dropping_a_task_cancels() {
	C.zed_b3_skills_reset()
	missing := fixture_project(3)
	results := load_remote_global_skills(&missing).wait()
	assert results.len == 1 && C.zed_b3_skills_count(900) == 0
	first := &results[0]
	if first is agentskills.SkillLoadError {
		assert first.path == '~/.agents/skills'
		assert first.message == 'Failed to load global skills from the remote machine: project has no remote server'
	} else { assert false }
	failed := fixture_project(4)
	errors := load_remote_global_skills(&failed).wait()
	item := &errors[0]
	if item is agentskills.SkillLoadError { assert item.message.ends_with('RPC request failed: denied') } else { assert false }
	project := fixture_project(2)
	drop_pending(&project)
	assert C.zed_b3_skills_count(221) == 1 && C.zed_b3_skills_count(901) == 1
}

fn test_create_trash_copy_inputs_and_unwrap_only_rpc_errors() {
	C.zed_b3_skills_reset()
	project := fixture_project(2)
	name := 'new'; description := 'description'; body := 'body'
	created := create_remote_global_skill(&project, &name, &description, &body, true).wait() or { panic(err) }
	assert created == '/remote/new/SKILL.md' && name == 'new'
	directory := 'C:\\skills\\sample'
	trash_remote_global_skill(&project, &directory).wait() or { panic(err) }
	assert C.zed_b3_skills_count(222) == 1 && C.zed_b3_skills_count(223) == 1, 'create=${C.zed_b3_skills_count(222)} trash=${C.zed_b3_skills_count(223)}'
	root := 'C:\\'
	mut failed := false
	trash_remote_global_skill(&project, &root).wait() or { failed = true; assert err.msg() == 'C:\\ is not a skill directory' }
	assert failed && C.zed_b3_skills_count(900) == 2
	remote_error := fixture_project(4)
	mut unwrapped := false
	create_remote_global_skill(&remote_error, &name, &description, &body, true).wait() or { unwrapped = true; assert err.msg() == 'denied' }
	assert unwrapped
	plain := without_rpc_request_name(RpcFailure{formatted: 'original'.clone()})
	assert plain.formatted == 'original'
}

fn test_resolve_passes_flags_guards_root_and_linked_descendants() {
	C.zed_b3_skills_reset()
	project := fixture_project(1)
	files := for_project(&project)
	child := 'child'; root := 'root'; linked := 'linked'; absent := 'absent'
	assert files.resolve(&child) or { panic('missing child') } == '/canonical/child'
	assert files.resolve_creatable(&child) or { panic('missing child') } == '/canonical/child'
	assert files.resolve_descendant(&root) == none && files.resolve_descendant(&linked) == none
	assert files.resolve_descendant(&child) or { panic('missing child') } == '/canonical/child'
	assert files.resolve_creatable_descendant(&child) or { panic('missing child') } == '/canonical/child'
	assert files.is_skills_dir(&root) && !files.is_skills_dir(&absent)
	assert C.zed_b3_skills_count(903) == 4
	remote := fixture_project(2); remote_files := for_project(&remote)
	unrelated := '/project/file'; eligible := 'C:\\.agents\\skills\\one'
	assert remote_files.resolve(&unrelated) == none && C.zed_b3_skills_count(900) == 0
	assert remote_files.resolve_creatable(&eligible) or { panic('remote missing') } == '/canonical/file'
	assert C.zed_b3_skills_count(903) == 5
	for mode in [u64(6), 7, 8] {
		candidate := fixture_project(mode); scoped := for_project(&candidate)
		assert scoped.resolve_descendant(&eligible) == none
	}
	missing := fixture_project(3); missing_files := for_project(&missing)
	assert missing_files.resolve(&eligible) == none && C.zed_b3_skills_count(906) == 1
	failed := fixture_project(4); failed_files := for_project(&failed)
	assert failed_files.resolve(&eligible) == none && C.zed_b3_skills_count(906) == 2
	literal_path_1 := 'prefix.agents--skills.suffix'
	assert mentions_skills_dir(&literal_path_1)
	literal_path_2 := '.AGENTS/skills'
	assert !mentions_skills_dir(&literal_path_2)
}

fn test_local_listing_skips_entry_metadata_errors_and_missing_symlink_targets() {
	C.zed_b3_skills_reset()
	project := fixture_project(1); files := for_project(&project)
	path := '/skills'; entries := files.list_directory(&path) or { panic(err) }
	assert entries.len == 2 && entries[0].path == 'file' && !entries[0].is_dir
	assert entries[1].path == 'directory' && entries[1].is_dir
	mut failed := false
	literal_path_3 := 'error'
	files.list_directory(&literal_path_3) or { failed = true; assert err.msg() == 'read_dir failed' }
	assert failed
	literal_path_4 := 'missing'
	missing := files.is_dir(&literal_path_4) or { panic(err) }; assert missing.value == none
	literal_path_5 := 'directory'
	directory := files.is_dir(&literal_path_5) or { panic(err) }; assert directory.value or { panic('metadata') }
	literal_path_6 := 'path'
	assert files.load(&literal_path_6) or { panic(err) } == 'local:path'
	files.apply(GlobalSkillFileOperation{kind: .delete, path: '/skill'.clone()}) or { panic(err) }
	assert C.zed_b3_skills_count(904) == 1
}

fn test_remote_listing_uses_remote_style_and_apply_preserves_rpc_context() {
	C.zed_b3_skills_reset()
	project := fixture_project(2); files := for_project(&project)
	path := 'C:\\.agents\\skills'
	entries := files.list_directory(&path) or { panic(err) }
	assert entries.len == 2 && entries[0].path == 'C:\\.agents\\skills\\one' && entries[0].is_dir
	assert entries[1].path == 'C:\\.agents\\skills\\other\\file' && C.zed_b3_skills_count(600) == 1
	literal_path_7 := 'path'
	assert files.load(&literal_path_7) or { panic(err) } == 'buffer:path'
	literal_path_8 := 'directory'
	status := files.is_dir(&literal_path_8) or { panic(err) }; assert status.value or { panic('directory') }
	files.apply(GlobalSkillFileOperation{kind: .copy, source: 'source'.clone(), destination: 'destination'.clone()}) or { panic(err) }
	failed := fixture_project(4); failed_files := for_project(&failed)
	mut saw_error := false
	failed_files.apply(GlobalSkillFileOperation{kind: .copy, source: 'source'.clone(), destination: 'destination'.clone()}) or {
		saw_error = true; assert err.msg() == 'RPC request failed: denied'
	}
	assert saw_error
}
