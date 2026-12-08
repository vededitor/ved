// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/extension_host/src/wasm_host/wit/since_v0_6_0.rs.
module wasmhostv060

import sync.arc

pub const min_version = '0.6.0'
pub const max_version = '0.7.0'

pub struct Range { pub: start u32 end u32 }
pub struct EnvVar implements IClone { pub: key string value string }
pub enum InstallationKind { none downloading checking_for_update failed }
pub enum DownloadedFileType { gzip gzip_tar zip uncompressed }
pub enum Architecture { aarch64 x8664 }
pub enum Os { linux mac windows }
pub enum StartDebugRequest { launch attach }
pub enum IpKind { ipv4 ipv6 }
pub struct IpAddress { pub: kind IpKind ipv4 [4]u8 ipv6 [8]u16 }
pub struct TcpArguments { pub: host u32 port u16 timeout ?u64 }
pub struct LatestTcpArguments { pub: host IpAddress port u16 timeout ?u64 }
pub struct TcpArgumentsTemplate { pub: host ?u32 port ?u16 timeout ?u64 }
pub struct LatestTcpArgumentsTemplate { pub: host ?IpAddress port ?u16 timeout ?u64 }
pub struct LatestInstallationStatus implements IClone { pub: kind InstallationKind message string }
pub struct InstallationStatus implements IClone { pub: kind InstallationKind message string }
pub struct GithubReleaseOptions { pub: require_assets bool pre_release bool }
pub struct Platform { pub: os Os arch Architecture }
pub struct Resource { pub: id u32 }
pub struct Unit {}

// An owning native lease replaces Arc<dyn ...>. Views never release resources;
// the final owner runs the required native release hook.
pub struct NativeLease implements Drop { pub: id u64 release fn (u64) @[required] }
@[markused]
pub fn (mut lease NativeLease) drop() { lease.release(lease.id) }
pub struct Handle implements Owned, IClone, Drop { owner arc.Arc[NativeLease] @[required] }
pub fn handle(id u64, release fn (u64)) Handle { return Handle{owner:arc.new(NativeLease{id:id,release:release})} }
pub fn (h &Handle) clone() Handle { return Handle{owner:h.owner.clone()} }
pub fn (h &Handle) id() u64 { return h.owner.get().id }
pub fn (h &'a Handle) borrow['a]() &'a NativeLease { return h.owner.get() }
@[markused]
pub fn (mut h Handle) drop() { h.owner.drop() }

// The import executor owns and polls these tasks. Dropping a task cancels its
// native future; outer traps stay distinct from guest Result<String> failures.
pub enum PollState { pending ready failed trap }
pub struct CallPoll[T] { pub: state PollState message string pub mut: values []T }
pub fn ready[T](value T) CallPoll[T] { return CallPoll[T]{state:.ready,values:[value]} }
pub fn failed[T](message string, trap bool) CallPoll[T] { return CallPoll[T]{state:if trap{PollState.trap}else{PollState.failed},message:message} }
pub struct Task[T] implements Owned, Drop { mut: owner Handle @[required] next fn (&Handle) CallPoll[T] @[required] }
pub fn task[T](owner Handle, next fn (&Handle) CallPoll[T]) Task[T] { return Task[T]{owner:owner,next:next} }
pub fn (mut task Task[T]) poll[T]() CallPoll[T] { return task.next(&task.owner) }
@[markused]
pub fn (mut task Task[T]) drop[T]() { task.owner.drop() }
pub struct MappedTask[A,B] implements Owned { mut: source Task[A] @[required] transform fn (A) !B @[required] }
pub fn mapped[A,B](source Task[A], transform fn (A) !B) MappedTask[A,B] { return MappedTask[A,B]{source:source,transform:transform} }
pub fn (mut value MappedTask[A,B]) poll[A,B]() CallPoll[B] {
 mut result:=value.source.poll()
 if result.state!=.ready {return CallPoll[B]{state:result.state,message:result.message.clone()}}
 assert result.values.len==1
 mapped_value:=value.transform(result.values.pop()) or{return failed[B](err.msg(),false)}
 return ready[B](mapped_value)
}

pub struct CodeLabelSpanLiteral implements IClone {
pub:
 text string
 highlight_name ?string
}

pub struct CodeRangeSpan implements IClone {
pub:
 range Range
}

pub struct CodeLabel implements IClone {
pub:
 code string
 spans []CodeLabelSpan
 filter_range Range
}

pub struct SettingsLocation implements IClone {
pub:
 worktree_id u64
 path string
}

pub struct GithubReleaseAsset implements IClone {
pub:
 name string
 download_url string
}

pub struct GithubRelease implements IClone {
pub:
 version string
 assets []GithubReleaseAsset
}

pub struct CompletionLabelDetails implements IClone {
pub:
 detail ?string
 description ?string
}

pub struct Completion implements IClone {
pub:
 label string
 label_details ?CompletionLabelDetails
 detail ?string
 kind ?CompletionKind
 insert_text_format ?InsertTextFormat
}

pub struct Symbol implements IClone {
pub:
 name string
 kind SymbolKind
}

pub struct LaunchRequest implements IClone {
pub:
 program string
 cwd ?string
 args []string
 envs []EnvVar
}

pub struct AttachRequest implements IClone {
pub:
 process_id ?u32
}

pub struct DebugConfig implements IClone {
pub:
 label string
 adapter string
 request DebugRequest
 stop_on_entry ?bool
}

pub struct TaskTemplate implements IClone {
pub:
 label string
 command string
 args []string
 env []EnvVar
 cwd ?string
}

pub struct BuildTaskByName implements IClone {
pub:
 name string
}

pub struct BuildTaskTemplatePayload implements IClone {
pub:
 locator_name ?string
 template TaskTemplate
}

pub struct DebugScenario implements IClone {
pub:
 label string
 adapter string
 build ?BuildTaskDefinition
 config string
 tcp_connection ?TcpArgumentsTemplate
}

pub struct DebugTaskDefinition implements IClone {
pub:
 label string
 adapter string
 config string
 tcp_connection ?TcpArgumentsTemplate
}

pub struct StartDebuggingRequestArguments implements IClone {
pub:
 configuration string
 request StartDebugRequest
}

pub struct DebugAdapterBinary implements IClone {
pub:
 command ?string
 arguments []string
 envs []EnvVar
 cwd ?string
 connection ?TcpArguments
 request_args StartDebuggingRequestArguments
}
pub type CodeLabelSpan = CodeLabelSpanLiteral | CodeRangeSpan
pub type DebugRequest = LaunchRequest | AttachRequest
pub type BuildTaskDefinition = BuildTaskByName | BuildTaskTemplatePayload

pub struct LatestCodeLabelSpanLiteral implements IClone {
pub:
 text string
 highlight_name ?string
}

pub struct LatestCodeRangeSpan implements IClone {
pub:
 range Range
}

pub struct LatestCodeLabel implements IClone {
pub:
 code string
 spans []LatestCodeLabelSpan
 filter_range Range
}

pub struct LatestSettingsLocation implements IClone {
pub:
 worktree_id u64
 path string
}

pub struct LatestGithubReleaseAsset implements IClone {
pub:
 name string
 download_url string
}

pub struct LatestGithubRelease implements IClone {
pub:
 version string
 assets []LatestGithubReleaseAsset
}

pub struct LatestCompletionLabelDetails implements IClone {
pub:
 detail ?string
 description ?string
}

pub struct LatestCompletion implements IClone {
pub:
 label string
 label_details ?LatestCompletionLabelDetails
 detail ?string
 kind ?CompletionKind
 insert_text_format ?InsertTextFormat
}

pub struct LatestSymbol implements IClone {
pub:
 name string
 kind SymbolKind
}

pub struct LatestLaunchRequest implements IClone {
pub:
 program string
 cwd ?string
 args []string
 envs []EnvVar
}

pub struct LatestAttachRequest implements IClone {
pub:
 process_id ?u32
}

pub struct LatestDebugConfig implements IClone {
pub:
 label string
 adapter string
 request LatestDebugRequest
 stop_on_entry ?bool
}

pub struct LatestTaskTemplate implements IClone {
pub:
 label string
 command string
 args []string
 env []EnvVar
 cwd ?string
}

pub struct LatestBuildTaskByName implements IClone {
pub:
 name string
}

pub struct LatestBuildTaskTemplatePayload implements IClone {
pub:
 locator_name ?string
 template LatestTaskTemplate
}

pub struct LatestDebugScenario implements IClone {
pub:
 label string
 adapter string
 build ?LatestBuildTaskDefinition
 config string
 tcp_connection ?LatestTcpArgumentsTemplate
}

pub struct LatestDebugTaskDefinition implements IClone {
pub:
 label string
 adapter string
 config string
 tcp_connection ?LatestTcpArgumentsTemplate
}

pub struct LatestStartDebuggingRequestArguments implements IClone {
pub:
 configuration string
 request StartDebugRequest
}

pub struct LatestDebugAdapterBinary implements IClone {
pub:
 command ?string
 arguments []string
 envs []EnvVar
 cwd ?string
 connection ?LatestTcpArguments
 request_args LatestStartDebuggingRequestArguments
}
pub type LatestCodeLabelSpan = LatestCodeLabelSpanLiteral | LatestCodeRangeSpan
pub type LatestDebugRequest = LatestLaunchRequest | LatestAttachRequest
pub type LatestBuildTaskDefinition = LatestBuildTaskByName | LatestBuildTaskTemplatePayload

pub enum CompletionTag {
 text
 method
 function_
 constructor
 field
 variable
 class_
 interface_
 module_
 property
 unit
 value
 enum_
 keyword
 snippet
 color
 file
 reference
 folder
 enum_member
 constant
 struct_
 event
 operator_
 type_parameter
 other
}

pub enum SymbolTag {
 file
 module_
 namespace
 package_
 class_
 method
 property
 field
 constructor
 enum_
 interface_
 function_
 variable
 constant
 string_
 number
 boolean
 array
 object
 key
 null_
 enum_member
 struct_
 event
 operator_
 type_parameter
 other
}

pub enum InsertTextTag {
 plain_text
 snippet
 other
}
pub struct CompletionKind {pub: tag CompletionTag other i32}
pub struct SymbolKind {pub: tag SymbolTag other i32}
pub struct InsertTextFormat {pub: tag InsertTextTag other i32}

pub fn (value &CodeLabelSpan) clone() CodeLabelSpan {
 return match value {
  CodeLabelSpanLiteral { (CodeLabelSpanLiteral(value)).clone() }
  CodeRangeSpan { (CodeRangeSpan(value)).clone() }
 }
}

pub fn (value &DebugRequest) clone() DebugRequest {
 return match value {
  LaunchRequest { (LaunchRequest(value)).clone() }
  AttachRequest { (AttachRequest(value)).clone() }
 }
}

pub fn (value &BuildTaskDefinition) clone() BuildTaskDefinition {
 return match value {
  BuildTaskByName { (BuildTaskByName(value)).clone() }
  BuildTaskTemplatePayload { (BuildTaskTemplatePayload(value)).clone() }
 }
}

pub fn (value &LatestCodeLabelSpan) clone() LatestCodeLabelSpan {
 return match value {
  LatestCodeLabelSpanLiteral { (LatestCodeLabelSpanLiteral(value)).clone() }
  LatestCodeRangeSpan { (LatestCodeRangeSpan(value)).clone() }
 }
}

pub fn (value &LatestDebugRequest) clone() LatestDebugRequest {
 return match value {
  LatestLaunchRequest { (LatestLaunchRequest(value)).clone() }
  LatestAttachRequest { (LatestAttachRequest(value)).clone() }
 }
}

pub fn (value &LatestBuildTaskDefinition) clone() LatestBuildTaskDefinition {
 return match value {
  LatestBuildTaskByName { (LatestBuildTaskByName(value)).clone() }
  LatestBuildTaskTemplatePayload { (LatestBuildTaskTemplatePayload(value)).clone() }
 }
}
