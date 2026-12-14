// SPDX-License-Identifier: GPL-3.0-or-later
module threadworktreearchive

import sync.arc

pub struct Host implements Owned {
pub:
	native                  Resource
	windows                 fn (&Resource) []WindowRef                                  = missing_windows
	multi_workspaces        fn (&Resource, &Entity) ![]Entity                           = missing_entities
	workspace_project       fn (&Resource, &Entity) Entity                              = missing_entity
	workspace_app_state     fn (&Resource, &Entity) Entity                              = missing_entity
	project_remote          fn (&Resource, &Entity) RemoteConnection                    = missing_remote
	visible_worktrees       fn (&Resource, &Entity) []WorktreeSnapshot                  = missing_worktrees
	repositories            fn (&Resource, &Entity) []Entity                            = missing_repositories
	repository_snapshot     fn (&Resource, &Entity) RepositorySnapshot                  = missing_snapshot
	global_git_settings     fn (&Resource) GitSettings                                  = missing_git_settings
	worktrees_directory     fn (&Resource, &string, &OptionalString, PathStyle) !string = missing_directory
	path_starts_with        fn (&Resource, &string, &string) bool                       = missing_starts_with
	recorded_created_at     fn (&Resource, &string, &RemoteConnection) ?Timestamp       = missing_recorded
	has_active_connection   fn (&Resource, &RemoteConnection) bool                      = missing_active
	create_local_project    fn (&Resource, &Entity) Entity               = missing_entity
	create_remote_project   fn (&Resource, &Entity, Entity, bool) Entity = missing_remote_project
	remove_project_worktree fn (&Resource, &Entity, u64)                 = missing_remove_project
	metadata_store          fn (&Resource) Entity                        = missing_store
	thread_entries          fn (&Resource, &Entity) []ThreadEntry        = missing_entries
	begin                   fn (&Resource, u64, Request) !Resource       = missing_begin
	await_reply             fn (&Resource, &Resource) Reply              = missing_await
	log                     fn (&Resource, LogLevel, &string)            = default_log
}

fn missing_windows(_ &Resource) []WindowRef { panic('GPUI windows adapter missing') }

fn missing_entities(_ &Resource, _ &Entity) ![]Entity {
	return error('GPUI multi-workspace adapter missing')
}

fn missing_entity(_ &Resource, _ &Entity) Entity { panic('GPUI project/app-state adapter missing') }

fn missing_remote(_ &Resource, _ &Entity) RemoteConnection {
	panic('Project remote identity adapter missing')
}

fn missing_worktrees(_ &Resource, _ &Entity) []WorktreeSnapshot {
	panic('Project visible worktrees adapter missing')
}

fn missing_repositories(_ &Resource, _ &Entity) []Entity {
	panic('GitStore repositories adapter missing')
}

fn missing_snapshot(_ &Resource, _ &Entity) RepositorySnapshot {
	panic('Repository snapshot adapter missing')
}

fn missing_git_settings(_ &Resource) GitSettings {
	panic('ProjectSettings global git settings adapter missing')
}

fn missing_directory(_ &Resource, _ &string, _ &OptionalString, _ PathStyle) !string {
	return error('worktrees_directory_for_repo adapter missing')
}

fn missing_starts_with(_ &Resource, _ &string, _ &string) bool {
	panic('native Path::starts_with adapter missing')
}

fn missing_recorded(_ &Resource, _ &string, _ &RemoteConnection) ?Timestamp {
	panic('created-worktree registry adapter missing')
}

fn missing_active(_ &Resource, _ &RemoteConnection) bool {
	panic('remote active-connection adapter missing')
}

fn missing_remote_project(_ &Resource, _ &Entity, client Entity, _ bool) Entity {
	drop_owned(client)
	panic('Project::remote adapter missing')
}

fn missing_remove_project(_ &Resource, _ &Entity, _ u64) {
	panic('Project remove_worktree adapter missing')
}

fn missing_store(_ &Resource) Entity { panic('ThreadMetadataStore global adapter missing') }

fn missing_entries(_ &Resource, _ &Entity) []ThreadEntry {
	panic('ThreadMetadataStore entries adapter missing')
}

fn missing_begin(_ &Resource, _ u64, request Request) !Resource {
	drop_owned(request)
	return error('native git/database/filesystem task adapter missing')
}

fn missing_await(_ &Resource, _ &Resource) Reply { return Reply{ canceled: true } }

fn default_log(_ &Resource, _ LogLevel, message &string) { eprintln(*message) }

pub struct Context implements Owned, IClone, Drop {
mut:
	owner arc.Arc[threadworktreearchive.Host]
}

pub fn new_context(host Host) Context { return Context{ owner: arc.new(host) } }

pub fn (ctx &Context) clone() Context { return Context{ owner: ctx.owner.clone() } }

@[markused]
fn (mut ctx Context) drop() { ctx.owner.drop() }

pub fn (ctx &'a Context) host['a]() &'a Host { return ctx.owner.get() }

fn (ctx &Context) log(level LogLevel, message string) {
	h := ctx.host()
	h.log(&h.native, level, &message)
}

pub struct NativeFuture implements Owned {
mut:
	resource Resource
	context  Context
	captures []Entity
}

pub fn (ctx &Context) begin(subject ?&Entity, request Request) !NativeFuture {
	h := ctx.host()
	mut captures := []Entity{}
	mut id := u64(0)
	if entity := subject {
		captures << entity.clone()
		id = entity.id()
	}
	resource := h.begin(&h.native, id, request)!
	return NativeFuture{ resource: resource, context: ctx.clone(), captures: captures }
}

pub fn await_native(future NativeFuture) Response {
	defer { drop_owned(future) }
	h := future.context.host()
	return new_response(h.await_reply(&h.native, &future.resource))
}

fn (ctx &Context) request(subject ?&Entity, request Request) !Response {
	return await_native(ctx.begin(subject, request)!)
}

fn checked(reply &Response, cancel string, context string) ! {
	reply.get().checked(&cancel, &context)!
}

fn log_reply(ctx &Context, reply &Response, cancel string, context string) {
	checked(reply, cancel, context) or { ctx.log(.error, err.msg().clone()) }
}

fn take_entity(mut reply Response) Entity {
	mut payload := unsafe { reply.owner.get() }
	return payload.entities.pop()
}
