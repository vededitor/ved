// SPDX-License-Identifier: GPL-3.0-or-later
module replstorecore

import sync.arc

pub const namespace = 'repl'

pub interface Filesystem { native_name() string }
pub struct MissingFilesystem {}
pub fn (_ &MissingFilesystem) native_name() string { return 'unavailable filesystem' }

// Retain the complete sibling object, including its launch arguments,
// environment, metadata, server, and native handles.
pub interface KernelPayload { native_type_name() string }
pub struct MissingKernelPayload {}
pub fn (_ &MissingKernelPayload) native_type_name() string { return 'unavailable kernel payload' }
pub enum SpecificationKind { jupyter python_env jupyter_server ssh_remote wsl_remote }
pub struct SpecificationData implements Drop {
mut:
 closed bool
pub:
 kind SpecificationKind
 name string
 path string
 language string
 payload arc.Arc[KernelPayload]
}
pub fn (mut data SpecificationData) drop() {
 if data.closed { return }
 data.closed = true
 data.payload.drop()
 unsafe { data.name.free(); data.path.free(); data.language.free() }
}
pub struct KernelSpecification implements Drop {
 data arc.Arc[SpecificationData] @[required]
pub mut:
 installed bool
}
pub fn specification(kind SpecificationKind, name string, path string, language string,
 installed bool, payload arc.Arc[KernelPayload]) KernelSpecification {
 return KernelSpecification{data: arc.new(SpecificationData{kind: kind, name: name,
  path: path, language: language, payload: payload}), installed: installed}
}
pub fn (spec &KernelSpecification) clone() KernelSpecification {
 return KernelSpecification{data: spec.data.clone(), installed: spec.installed}
}
pub fn (mut spec KernelSpecification) drop() { spec.data.drop() }
pub fn (spec &'a KernelSpecification) data['a]() &'a SpecificationData { return spec.data.get() }
pub fn (spec &KernelSpecification) has_ipykernel() bool { return spec.data.get().kind != .python_env || spec.installed }
pub fn (spec &KernelSpecification) same_python_environment(other &KernelSpecification) bool {
 return spec.data.get().kind == .python_env && other.data.get().kind == .python_env
  && spec.data.get().name == other.data.get().name && spec.data.get().path == other.data.get().path
}

pub struct SpecificationList implements Drop {
mut:
 closed bool
pub mut:
 values []KernelSpecification
}
pub fn specification_list(values []KernelSpecification) SpecificationList { return SpecificationList{values: values} }
pub fn (mut list SpecificationList) drop() {
 if list.closed { return }
 list.closed = true
 for list.values.len > 0 { mut value := list.values.pop(); value.drop() }
 unsafe { list.values.free() }
}
pub fn (list &SpecificationList) clone() SpecificationList {
 mut values := []KernelSpecification{}
 for i in 0 .. list.values.len { values << list.values[i].clone() }
 return specification_list(values)
}

pub interface Language {
 code_fence_block_name() string
 matches_kernel_language(language string) bool
}
pub struct Project implements Owned {
pub:
 id u64
 is_remote bool
 is_wsl_remote bool
}
pub struct RemoteServer implements Owned {
pub:
 base_url string
 token string
}

pub enum KernelState { starting running errored shutting_down shutdown restarting }
pub interface KernelResource {
mut:
 kill()
 close()
}
pub struct Session implements Drop {
pub mut:
 state KernelState
 resources []KernelResource
}
pub fn (mut session Session) drop() {
 for session.resources.len > 0 { mut resource := session.resources.pop(); resource.close(); drop_owned(resource) }
 unsafe { session.resources.free() }
}

pub interface SubscriptionResource { mut: cancel() }
pub struct Subscription implements Drop { mut: resources []SubscriptionResource }
pub fn subscription(resource SubscriptionResource) Subscription { return Subscription{resources: [resource]} }
pub fn (mut subscription Subscription) drop() {
 for subscription.resources.len > 0 { mut resource := subscription.resources.pop(); resource.cancel(); drop_owned(resource) }
 unsafe { subscription.resources.free() }
}

pub struct KernelPoll implements Drop {
pub:
 ready bool
pub mut:
 specifications SpecificationList
}
pub fn (mut value KernelPoll) drop() { value.specifications.drop() }
pub struct ToolchainPoll implements Owned { pub: ready bool path ?string }
pub interface KernelDiscovery {
mut:
 poll() !KernelPoll
 close()
}
pub interface ToolchainDiscovery {
mut:
 poll() !ToolchainPoll
 close()
}
pub struct MissingKernelDiscovery {}
pub fn (_ &MissingKernelDiscovery) poll() !KernelPoll { return error('native kernel discovery adapter unavailable') }
pub fn (_ &MissingKernelDiscovery) close() {}
pub struct MissingToolchainDiscovery {}
pub fn (_ &MissingToolchainDiscovery) poll() !ToolchainPoll { return error('native toolchain discovery adapter unavailable') }
pub fn (_ &MissingToolchainDiscovery) close() {}

pub interface Host {
 jupyter_enabled() !bool
 kernel_selections() !map[string]string
 environment(name string) ?string
 global_store() !arc.Arc[ReplStore]
 set_global_store(store arc.Arc[ReplStore]) !
 observe_settings(callback SettingsChanged) !Subscription
 on_app_quit(callback Quit) !Subscription
 hide_namespace(name string) !
 show_namespace(name string) !
 notify(store &arc.Arc[ReplStore]) !
 python_kernels(project &arc.Arc[Project], worktree_id u64) KernelDiscovery
 active_toolchain(project &arc.Arc[Project], worktree_id u64, relative_path string, language string) ToolchainDiscovery
 local_kernels(filesystem arc.Arc[Filesystem]) KernelDiscovery
 wsl_kernels() KernelDiscovery
 remote_kernels(server RemoteServer) KernelDiscovery
 detach_and_log(task RefreshTask) !
}

pub struct MissingHost {}
pub fn (_ &MissingHost) jupyter_enabled() !bool { return error('Jupyter settings adapter unavailable') }
pub fn (_ &MissingHost) kernel_selections() !map[string]string { return error('Jupyter settings adapter unavailable') }
pub fn (_ &MissingHost) environment(_ string) ?string { return none }
pub fn (_ &MissingHost) global_store() !arc.Arc[ReplStore] { return error('GPUI global store adapter unavailable') }
pub fn (_ &MissingHost) set_global_store(_ arc.Arc[ReplStore]) ! { return error('GPUI global store adapter unavailable') }
pub fn (_ &MissingHost) observe_settings(_ SettingsChanged) !Subscription { return error('settings observation adapter unavailable') }
pub fn (_ &MissingHost) on_app_quit(_ Quit) !Subscription { return error('application quit adapter unavailable') }
pub fn (_ &MissingHost) hide_namespace(_ string) ! { return error('command palette adapter unavailable') }
pub fn (_ &MissingHost) show_namespace(_ string) ! { return error('command palette adapter unavailable') }
pub fn (_ &MissingHost) notify(_ &arc.Arc[ReplStore]) ! { return error('GPUI notification adapter unavailable') }
pub fn (_ &MissingHost) python_kernels(_ &arc.Arc[Project], _ u64) KernelDiscovery { return MissingKernelDiscovery{} }
pub fn (_ &MissingHost) active_toolchain(_ &arc.Arc[Project], _ u64, _ string, _ string) ToolchainDiscovery { return MissingToolchainDiscovery{} }
pub fn (_ &MissingHost) local_kernels(_ arc.Arc[Filesystem]) KernelDiscovery { return MissingKernelDiscovery{} }
pub fn (_ &MissingHost) wsl_kernels() KernelDiscovery { return MissingKernelDiscovery{} }
pub fn (_ &MissingHost) remote_kernels(_ RemoteServer) KernelDiscovery { return MissingKernelDiscovery{} }
pub fn (_ &MissingHost) detach_and_log(task RefreshTask) ! {
 mut owned := task
 defer { owned.drop() }
 return error('GPUI task scheduler adapter unavailable')
}
