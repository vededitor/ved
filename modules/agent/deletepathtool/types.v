module deletepathtool

import sync.arc

pub const name = 'delete_path'
pub enum ToolKind { delete }
pub struct DeletePathToolInput { pub: path string }
pub struct ToolOutcome { pub: succeeded bool text string }
pub enum DecisionKind { allow confirm deny }
pub struct PermissionDecision { pub: kind DecisionKind reason string }
pub struct NativePath implements IClone { pub: bytes []u8 display string }
pub struct CanonicalRoot implements IClone { pub: worktree_id u64 path NativePath }
pub struct CanonicalRoots implements IClone { pub: roots []CanonicalRoot }
pub struct SensitiveSettingsKind implements IClone { pub: name string native_payload []u8 }
pub struct PermissionContext { pub: tool_name string paths []string }
pub struct SensitiveAuthorization { pub: settings ?SensitiveSettingsKind context PermissionContext title string }
pub struct SymlinkAuthorization { pub: tool_name string path string canonical_target NativePath }
pub struct GlobalSkillFileOperation { pub: path string }

// The sibling RelPath guarantees a normalized relative Unix path. Its original
// Arc ownership is retained for entries and project paths.
pub struct RelativePath { pub: unix string }
pub fn (path &RelativePath) starts_with(prefix &RelativePath) bool {
	return prefix.unix.len == 0 || path.unix == prefix.unix || path.unix.starts_with(prefix.unix + '/')
}
pub struct ProjectPath implements IClone { pub: worktree_id u64 path arc.Arc[RelativePath] @[required] }
pub struct Entry { pub: path arc.Arc[RelativePath] @[required] }
pub interface FileSystem { identity() u64 }
pub interface Buffer { identity() u64 }
pub struct BufferOwner implements Owned, Drop {
mut:
	handle arc.Arc[Buffer] @[required]
}
pub fn buffer_owner(handle arc.Arc[Buffer]) BufferOwner { return BufferOwner{handle: handle} }
pub fn (owner &BufferOwner) identity() u64 { return owner.handle.get().identity() }
fn (mut owner BufferOwner) drop() { owner.handle.drop() }
pub interface ActionLog { will_delete_buffer(buffer BufferOwner) }
pub interface Traversal { mut: next_entry() ?Entry }
pub interface WorktreeSnapshot { traverse_from_path(include_files bool, include_ignored bool, include_dirs bool, path &RelativePath) Traversal }
pub interface Project {
	filesystem() arc.Arc[FileSystem]
	find_project_path(path &string) ?ProjectPath
	worktree_snapshot(worktree_id u64) ?WorktreeSnapshot
	open_buffer(path ProjectPath) BufferFuture
	delete_file(path ProjectPath) ?DeleteFuture
}
pub interface GlobalSkillFiles {
	is_skills_dir(path string) BoolFuture
	resolve_descendant(path string) PathFuture
	apply(operation GlobalSkillFileOperation) DeleteFuture
}
pub interface ToolCallEventStream { cancelled_by_user() CancelFuture }
pub struct DeleteRace {
pub:
	cancelled bool
mut:
	errors []string
}
pub fn failed_deletion(message string) DeleteRace { return DeleteRace{errors: [message]} }
pub struct PathRace {
pub:
	cancelled bool
mut:
	paths []ProjectPath
}
pub fn received_path(path ProjectPath) PathRace { return PathRace{paths: [path]} }

// Each external operation is typed. Native implementations own retained entity,
// window, filesystem and cancellation captures. The two race operations await
// one branch and drop the losing owned future before returning.
pub interface Runtime {
	spawn(work RunWork) ToolTask
	decide_permission_for_path(tool &string, path &string) PermissionDecision
	canonicalize_worktree_roots(project &arc.Arc[Project], fs &arc.Arc[FileSystem]) RootsFuture
	global_skill_files(project &arc.Arc[Project]) arc.Arc[GlobalSkillFiles]
	detect_symlink_escape(project &Project, path &string, roots &CanonicalRoots) ?NativePath
	sensitive_settings_kind(path string, roots CanonicalRoots, fs arc.Arc[FileSystem]) SettingsFuture
	global_skill_settings_kind(path ?&NativePath) ?SensitiveSettingsKind
	authorize_symlink_access(request SymlinkAuthorization, events &ToolCallEventStream) AuthorizationFuture
	authorize_with_sensitive_settings(request SensitiveAuthorization, events &ToolCallEventStream) AuthorizationFuture
	channel(capacity int) PathChannel
	background_spawn_detached(work TraversalWork)
	select_delete(deletion DeleteFuture, cancellation CancelFuture) DeleteRace
	select_path(mut receiver PathReceiver, cancellation CancelFuture) PathRace
}

pub struct Context { pub: runtime arc.Arc[Runtime] @[required] }
pub struct DeletePathTool {
	project arc.Arc[Project] @[required]
	action_log arc.Arc[ActionLog] @[required]
}
pub fn new(project arc.Arc[Project], action_log arc.Arc[ActionLog]) DeletePathTool {
	return DeletePathTool{project: project, action_log: action_log}
}
pub fn kind() ToolKind { return .delete }
pub fn initial_title(input ?DeletePathToolInput) string {
	if value := input { return 'Delete “`${value.path}`”' }
	return 'Delete path'.to_owned()
}
fn failed(message string) ToolOutcome { return ToolOutcome{text: message} }
fn not_in_project(path &string) ToolOutcome { return failed("Couldn't delete ${*path} because that path isn't in this project.") }

pub struct RunWork implements Owned {
	project arc.Arc[Project] @[required]
	action_log arc.Arc[ActionLog] @[required]
	events arc.Arc[ToolCallEventStream] @[required]
	runtime arc.Arc[Runtime] @[required]
mut:
	inputs []InputTask
}

pub fn run(tool arc.Arc[DeletePathTool], input InputTask, events ToolCallEventStream, cx &Context) ToolTask {
	return cx.runtime.get().spawn(RunWork{project: tool.get().project.clone(), action_log: tool.get().action_log.clone(),
		events: arc.new(events), runtime: cx.runtime.clone(), inputs: [input]})
}
