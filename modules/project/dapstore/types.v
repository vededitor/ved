// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/project/src/debugger/dap_store.rs.
module dapstore

import sync.arc

pub struct NativeLease implements Drop {pub: id u64 release fn(u64) @[required]}
fn (mut lease NativeLease) drop(){lease.release(lease.id)}
pub struct Entity implements IClone {owner arc.Arc[NativeLease] @[required]}
pub fn entity(id u64,release fn(u64)) Entity {return Entity{owner:arc.new(NativeLease{id:id,release:release})}}
pub fn (value &Entity) id() u64{return value.owner.get().id}
pub fn (value &Entity) clone() Entity{return Entity{owner:value.owner.clone()}}
pub fn (value &'a Entity) lease['a]() &'a NativeLease{return value.owner.get()}
pub struct WeakEntity {owner arc.Weak[NativeLease] @[required]}
pub fn (value &Entity) downgrade() WeakEntity{return WeakEntity{owner:value.owner.downgrade()}}
pub fn (value &WeakEntity) clone() WeakEntity{return WeakEntity{owner:value.owner.clone()}}
pub fn (value &WeakEntity) upgrade() ?Entity{strong:=value.owner.upgrade() or{return none};return Entity{owner:strong}}

pub enum StoreMode {local remote collab}
pub struct LocalDapStore {
pub:
 fs Entity @[required]
 node_runtime Entity @[required]
 http_client Entity @[required]
 environment Entity @[required]
 toolchain_store Entity @[required]
 is_headless bool
}
pub struct RemoteDapStore {
pub:
 remote_client Entity @[required]
 upstream_client Entity @[required]
 upstream_project_id u64
 node_runtime Entity @[required]
 http_client Entity @[required]
}
pub struct SharedClient {pub: client Entity @[required] project_id u64}
pub struct SessionEntry {pub: id u32 session Entity @[required]}
pub struct DapStore {
pub:
 identity Entity @[required]
 mode StoreMode
 breakpoints Entity @[required]
 worktrees Entity @[required]
mut:
 local []LocalDapStore
 remote []RemoteDapStore
 downstream []SharedClient
 sessions []SessionEntry
 next_session_id u32
 options map[string]SharedOptions
}
pub struct LocalBorrow['a] {pub: value &'a LocalDapStore}
pub struct SessionBorrow['a] {pub: value &'a Entity}
pub enum EventKind {debug_client_started debug_session_initialized debug_client_shutdown debug_client_event notification remote_has_initialized}
pub struct StoreEvent {pub: kind EventKind session_id u32 message string}
pub enum SessionEventKind {shutdown restart spawn_child_session running}
pub struct SessionHandler {pub: session_id u32}

pub struct PersistedExceptionBreakpoint {pub: enabled bool}
/// Represents best-effort serialization of adapter state during last session (e.g. watches)
pub struct PersistedAdapterOptions implements IClone {
pub:
 /// Which exception breakpoints were enabled during the last session with this adapter?
 exception_breakpoints map[string]PersistedExceptionBreakpoint
}
pub struct SharedOptions implements IClone {owner arc.Arc[PersistedAdapterOptions] @[required]}
pub fn shared_options(options PersistedAdapterOptions) SharedOptions{return SharedOptions{owner:arc.new(options)}}
pub fn (options &SharedOptions) clone() SharedOptions{return SharedOptions{owner:options.owner.clone()}}
pub fn (options &'a SharedOptions) value['a]() &'a PersistedAdapterOptions{return options.owner.get()}

pub struct StdioProxy implements IClone {pub: command string arguments []string}
pub struct TcpArguments implements IClone {
pub:
 host string
 port u16
 timeout ?u64
 proxy []StdioProxy
}
pub struct DebugAdapterBinary implements IClone {
pub mut:
 command ?string
 arguments []string
 envs map[string]string
 cwd ?string
 connection []TcpArguments
 request_args ?string
}
pub struct DebugTaskDefinition implements IClone {pub: adapter string request string arguments string}
pub struct DebugRequest implements IClone {pub: kind string arguments string}
pub struct TaskTemplate implements IClone {pub: label string command string arguments []string env map[string]string}
pub struct DebugScenario implements IClone {pub: label string adapter string request DebugRequest}
pub struct BuildCommand implements IClone {pub: label string command string arguments []string env map[string]string}
pub struct DapSettings {
pub:
 custom_binary ?string
 args ?[]string
 env ?map[string]string
}
pub struct Command implements IClone {pub: program string args []string env map[string]string}
pub struct ProxyCommands {pub: proxy Command child Command}
pub struct PortForward {pub: local_port u16 remote_host string remote_port u16}
pub struct WorktreeSnapshot implements IClone {
pub:
 id u64
 root string
 entries map[string]string
}
pub struct SessionQuirks implements IClone {pub: configuration string}
pub struct SessionConfig {
pub:
 id u32
 parent []Entity
 label ?string
 adapter string
 task_context Entity @[required]
 quirks SessionQuirks
 breakpoint_store Entity @[required]
 remote_client []Entity
 node_runtime []Entity
 http_client []Entity
}
pub struct SessionSnapshot {
pub:
 id u32
 parent ?u32
 children []u32
 adapter string
 exceptions map[string]bool
}
pub struct BinaryRequest {
pub:
 session_id u32
 project_id u64
 worktree_id u64
 definition []DebugTaskDefinition
}
pub struct LocatorRequest {pub: project_id u64 locator string command []BuildCommand}
pub struct ConsoleMessage {pub: project_id u64 session_id u32 message string}
pub struct ConsolePair {pub: sender Entity @[required] receiver Entity @[required]}
pub struct ConsolePoll {pub: pending bool closed bool message string}
pub struct ConsoleWorker {pub: store WeakEntity @[required] receiver Entity @[required] session_id u32}
pub struct EnvironmentPoll {pub: pending bool present bool values map[string]string}
pub struct BinaryPoll {pub: pending bool values []DebugAdapterBinary}
pub struct UnitPoll {pub: pending bool}
pub struct RequestPoll {pub: pending bool values []DebugRequest}
pub struct ScenarioPoll {pub: pending bool values []DebugScenario}
pub struct StringPoll {pub: pending bool values []string}
pub struct DirectoryPoll {pub: pending bool paths []string}

pub struct DapAdapterDelegate implements IClone {
pub:
 filesystem Entity @[required]
 console Entity @[required]
 snapshot WorktreeSnapshot
 runtime Entity @[required]
 http Entity @[required]
 toolchains Entity @[required]
 load_shell_env_task Entity @[required]
 headless bool
}
pub struct IgnoreTask {mut: request []Entity done bool}
pub struct EnvTask {pub: request Entity @[required]}
pub struct ReadTask {pub: request Entity @[required]}
pub struct WhichTask {
pub:
 command string
 root string
 windows bool
mut:
 request []Entity
 finished bool
}
pub enum BinaryPhase {binary environment remote ready done}
pub struct BinaryTask {
pub:
 mode StoreMode
mut:
 store_owner []WeakEntity
 request []Entity
 environment []Entity
 worktree []Entity
 remote []Entity
 binary []DebugAdapterBinary
 phase BinaryPhase
}
pub struct LocatorTask {pub: label string local bool request Entity @[required]}
pub struct ScenarioTask {
pub:
 build TaskTemplate
 label string
 adapter string
mut:
 locators []Entity
 index int
 request []Entity
 done bool
}
pub struct BootTask {
mut:
 session Entity @[required]
 worktree Entity @[required]
 store WeakEntity @[required]
 binary BinaryTask
 request []Entity
 done bool
}
pub struct CleanupTask {
pub:
 fs Entity @[required]
mut:
 request []Entity
 paths []string
 index int
 scanned bool
 done bool
}
pub struct ShutdownTask {
mut:
 children []ShutdownTask
 own []Entity
 parent []ShutdownTask
 error_message string
 stage int
}
pub enum LookupKind {variable expression}
pub enum VariableScope {local global}
pub struct InlineLocation implements IClone {pub: row u32 column u32 variable_name string lookup LookupKind scope VariableScope}
pub struct Variable implements IClone {pub: name string value string}
pub struct Anchor {pub: row u32 column u32 snapshot_id u64}
pub struct InlayHint {pub: position Anchor label string kind string='type' padding_left bool padding_right bool resolved bool=true}
pub struct InlineTask {
pub:
 session Entity @[required]
 snapshot Entity @[required]
 frame_id u64
 locations []InlineLocation
 local_variables []Variable
 global_variables []Variable
mut:
 index int
 request []Entity
 hints []InlayHint
 done bool
}

// Typed placeholders for native GPUI entities, registry/adapters, filesystem,
// RPC, environment tasks and Session methods. Every deferred request has a
// retained owner; native results are polled and interpreted by V state machines.
pub interface Host {
mut:
 register_locators_once(names []string)
 register_handler(name string)
 remote_proto(remote &Entity) Entity
 debug_adapters_dir() string
 begin_read_dir(fs &Entity,path string) Entity
 poll_directory(request &Entity) !DirectoryPoll
 begin_remove_dir(fs &Entity,path string,recursive bool,ignore_missing bool) Entity
 poll_unit(request &Entity) !UnitPoll
 spawn_cleanup(task CleanupTask)
 adapter(name &string) ?Entity
 dap_settings(worktree &Entity,adapter &Entity) DapSettings
 resolve_relative_path(worktree &Entity,path &string) string
 snapshot(worktree &Entity) WorktreeSnapshot
 begin_environment(environment &Entity,worktree &Entity) Entity
 poll_environment(request &Entity) !EnvironmentPoll
 begin_adapter_binary(adapter &Entity,delegate DapAdapterDelegate,definition DebugTaskDefinition,path ?string,args ?[]string,env ?map[string]string) Entity
 poll_binary(request &Entity) !BinaryPoll
 request_binary(client &Entity,message BinaryRequest) Entity
 proxy_commands(remote &Entity,connection &TcpArguments,timeout u64,binary &DebugAdapterBinary) ![]ProxyCommands
 build_command(remote &Entity,command ?string,args &[]string,env &map[string]string,cwd ?string,forward &[]PortForward) !Command
 shares_network(remote &Entity) bool
 unused_port(host &string) !u16
 default_timeout() u64
 locators() []Entity
 locator(name &string) ?Entity
 begin_scenario(locator &Entity,build &TaskTemplate,label &string,adapter &string) Entity
 poll_scenario(request &Entity) !ScenarioPoll
 begin_locator(locator &Entity,command BuildCommand) Entity
 request_locator(client &Entity,message LocatorRequest) Entity
 poll_request(request &Entity) !RequestPoll
 add_child(parent &Entity,id u32)
 new_session(config SessionConfig) Entity
 subscribe_session(session &Entity,handler SessionHandler)
 session_snapshot(session &Entity) SessionSnapshot
 console_output(session &Entity) Entity
 begin_boot(session &Entity,binary DebugAdapterBinary,worktree Entity,store WeakEntity) Entity
 begin_ignore_breakpoints(session &Entity,ignore bool) Entity
 buffer_snapshot(buffer &Entity) Entity
 variables(session &Entity,frame u64,global bool,local bool) []Variable
 anchor_after(snapshot &Entity,row u32,column u32) Anchor
 begin_evaluate(session &Entity,frame u64,expression string,context string) Entity
 poll_string(request &Entity) !StringPoll
 remove_child(parent &Entity,id u32)
 begin_shutdown(session &Entity) Entity
 spawn_shutdown(task ShutdownTask)
 worktree_for_id(store &Entity,id u64) ?Entity
 console_channel() ConsolePair
 spawn_console_worker(worker ConsoleWorker)
 poll_console(receiver &Entity) !ConsolePoll
 send_console(client &Entity,message ConsoleMessage) !
 output_console(sender &Entity,message string) !
 which_windows(command &string) ?string
 which_in(command &string,path ?string,cwd &string) ?string
 begin_load_file(fs &Entity,path string) Entity
 notify()
 emit(event StoreEvent)
 log_error(message string)
}
