// SPDX-License-Identifier: GPL-3.0-or-later
module debugattachmodal

import sync.arc
import modules.foundation.utilpaths

$if !ownership ? { $compile_error('debugattachmodal requires V -ownership') }

pub struct Candidate implements IClone {
pub:
	pid u32
	name arc.Arc[string]
	command []string
}

pub fn new_candidate(pid u32, name string, command []string) Candidate {
	return Candidate{pid: pid, name: arc.new(name), command: command}
}

pub fn (value &Candidate) clone() Candidate {
	return Candidate{pid: value.pid, name: value.name.clone(), command: value.command.clone()}
}

// These keys are the typed boundary to GPUI's native entity registry. Generation
// checks are mandatory when a queued command is applied; no job captures a
// borrowed pointer to a delegate or a window.
pub struct WeakPicker implements Copy { pub: id u64 generation u64 }
pub struct WeakWorkspace implements Copy { pub: id u64 generation u64 }
// Strong native entities and clients retain their lease through Arc, while
// weak keys above never prolong a native entity's lifetime.
pub struct NativeLease implements Drop { pub: id u64 release fn (u64) = missing_subscription_release }
pub fn (mut lease NativeLease) drop() { lease.release(lease.id) }
pub struct NativeHandle implements IClone { lease arc.Arc[NativeLease] }
pub fn new_native_handle(id u64, release fn (u64)) NativeHandle {
	return NativeHandle{lease: arc.new(NativeLease{id: id, release: release})}
}
pub fn (handle &NativeHandle) clone() NativeHandle { return NativeHandle{lease: handle.lease.clone()} }
pub struct PanelHandle implements IClone { pub: id u64 keep_alive NativeHandle }
pub fn (handle &PanelHandle) clone() PanelHandle { return PanelHandle{id: handle.id, keep_alive: handle.keep_alive.clone()} }
pub struct AdapterHandle implements IClone { pub: id u64 keep_alive NativeHandle }
pub fn (handle &AdapterHandle) clone() AdapterHandle { return AdapterHandle{id: handle.id, keep_alive: handle.keep_alive.clone()} }
pub struct PanelLookup { pub: handles []PanelHandle }
pub struct AdapterLookup { pub: handles []AdapterHandle }
pub struct RemoteClient implements IClone { pub: id u64 keep_alive NativeHandle }
pub fn (handle &RemoteClient) clone() RemoteClient { return RemoteClient{id: handle.id, keep_alive: handle.keep_alive.clone()} }
pub struct FocusHandle implements Copy { pub: id u64 }
pub struct Sender implements Drop { pub: id u64 release fn (u64) = missing_subscription_release }
pub fn (mut sender Sender) drop() { if sender.id != 0 { sender.release(sender.id) } }

pub struct Subscription implements Drop {
pub:
	id u64
	release fn (u64) = missing_subscription_release
}

fn missing_subscription_release(id u64) {
	if id != 0 { panic('native subscription release adapter is not connected') }
}

pub fn (mut value Subscription) drop() {
	if value.id != 0 { value.release(value.id) }
}

pub enum RequestKind { attach launch }
pub struct DebugConfig implements IClone {
pub:
	adapter string
	configuration string
pub mut:
	request RequestKind
	process_id ?u32
}

pub enum IntentKind { resolve_process_id attach_to_process }
pub struct ModalIntent {
pub:
	kind IntentKind
mut:
	senders []Sender
	definition DebugConfig
}

pub fn resolve_process_id(sender Sender) ModalIntent {
	return ModalIntent{kind: .resolve_process_id, senders: [sender]}
}

pub fn attach_to_process(definition DebugConfig) ModalIntent {
	return ModalIntent{kind: .attach_to_process, definition: definition}
}

pub struct StringMatch {
pub:
	candidate_id int
	string_value string
	positions []int
	score f64
}

pub struct Delegate {
mut:
	selection int
	matches []StringMatch
	placeholder arc.Arc[string]
	intent ModalIntent
	workspace WeakWorkspace
	candidates arc.Arc[[]Candidate]
}

pub fn new_delegate(workspace WeakWorkspace, intent ModalIntent, candidates arc.Arc[[]Candidate]) Delegate {
	return Delegate{workspace: workspace, intent: intent, candidates: candidates,
		placeholder: arc.new('Select the process you want to attach the debugger to')}
}

pub fn name() string { return 'attach modal' }
pub fn (delegate &Delegate) match_count() int { return delegate.matches.len }
pub fn (delegate &Delegate) selected_index() int { return delegate.selection }
pub fn (mut delegate Delegate) set_selected_index(index int) { delegate.selection = index }
pub fn (delegate &Delegate) placeholder_text() arc.Arc[string] { return delegate.placeholder.clone() }

pub struct AttachModal {
mut:
	binding PickerBinding
	delegate Delegate
	alive bool = true
pub:
	picker WeakPicker
	focus FocusHandle
	embedded bool
pub mut:
	refresh_count int
	dismiss_count int
}

pub struct PickerBinding {
pub:
	picker WeakPicker
	focus FocusHandle
	subscription Subscription
	picker_lease NativeHandle
}

pub struct Project { pub: remote_clients []RemoteClient path_style utilpaths.PathStyle }
pub struct RawProcess { pub: pid u32 name string command []string }
pub struct RefreshPolicy implements Copy {
pub:
	all_other_refreshes_disabled bool = true
	processes bool = true
	refresh_tasks bool
	command_always bool = true
}
pub enum ProjectId { remote_server_project_id }
pub struct GetProcessesRequest implements Copy { pub: project_id ProjectId = .remote_server_project_id }
pub interface ProcessBackend {
mut:
	local_processes(RefreshPolicy) ![]RawProcess
	remote_processes(RemoteClient, GetProcessesRequest) ![]RawProcess
}

pub struct StringMatchCandidate { pub: id int text string }
pub struct MatchOptions implements Copy {
pub:
	smart_case bool = true
	match_paths bool = true
	limit int = 100
	cancelled bool
}
pub interface Matcher {
mut:
	match_strings(&[]StringMatchCandidate, &string, MatchOptions) ![]StringMatch
}

pub struct Scenario { pub: configuration string }
pub struct StartSessionOptions implements Copy { pub: default_options bool = true first_optional_is_none bool = true second_optional_is_none bool = true }

pub interface Platform {
mut:
	create_uniform_picker(bool) !PickerBinding
	schedule_load(LoadProcessesTask) !
	refresh_picker(WeakPicker) !
	emit_dismiss(WeakPicker) !
	send_process_id(Sender, ?i32) !
	debug_panel(WeakWorkspace) !PanelLookup
	adapter(&string) !AdapterLookup
	schedule_attach(AttachTask) !
	config_from_zed_format(AdapterHandle, DebugConfig) !Scenario
	start_session(PanelHandle, Scenario, StartSessionOptions) !
	debug_panic(&string)
	log_error(&string)
}

// Native dependencies fail explicitly. Source-local selection, task capture,
// updates, ordering, configuration mutation and rendering are implemented here.
pub struct MissingBackend {}
pub fn (mut _ MissingBackend) local_processes(_ RefreshPolicy) ![]RawProcess { return error('sysinfo process snapshot adapter is not connected') }
pub fn (mut _ MissingBackend) remote_processes(_ RemoteClient, _ GetProcessesRequest) ![]RawProcess { return error('RPC GetProcesses adapter is not connected') }
pub struct MissingMatcher {}
pub fn (mut _ MissingMatcher) match_strings(_ &[]StringMatchCandidate, _ &string, _ MatchOptions) ![]StringMatch { return error('fuzzy match_strings adapter is not connected') }
pub struct MissingPlatform {}
pub fn (mut _ MissingPlatform) create_uniform_picker(_ bool) !PickerBinding { return error('GPUI Picker adapter is not connected') }
pub fn (mut _ MissingPlatform) schedule_load(_ LoadProcessesTask) ! { return error('GPUI background task scheduler is not connected') }
pub fn (mut _ MissingPlatform) refresh_picker(_ WeakPicker) ! { return error('GPUI picker refresh adapter is not connected') }
pub fn (mut _ MissingPlatform) emit_dismiss(_ WeakPicker) ! { return error('GPUI DismissEvent adapter is not connected') }
pub fn (mut _ MissingPlatform) send_process_id(_ Sender, _ ?i32) ! { return error('oneshot sender adapter is not connected') }
pub fn (mut _ MissingPlatform) debug_panel(_ WeakWorkspace) !PanelLookup { return error('workspace DebugPanel adapter is not connected') }
pub fn (mut _ MissingPlatform) adapter(_ &string) !AdapterLookup { return error('DapRegistry adapter is not connected') }
pub fn (mut _ MissingPlatform) schedule_attach(_ AttachTask) ! { return error('GPUI window task scheduler is not connected') }
pub fn (mut _ MissingPlatform) config_from_zed_format(_ AdapterHandle, _ DebugConfig) !Scenario { return error('DAP configuration adapter is not connected') }
pub fn (mut _ MissingPlatform) start_session(_ PanelHandle, _ Scenario, _ StartSessionOptions) ! { return error('DebugPanel start_session adapter is not connected') }
pub fn (mut _ MissingPlatform) debug_panic(message &string) { panic(*message) }
pub fn (mut _ MissingPlatform) log_error(message &string) { eprintln(*message) }
