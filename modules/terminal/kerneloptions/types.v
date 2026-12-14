// SPDX-License-Identifier: GPL-3.0-or-later
module kerneloptions
import sync.arc
pub const kernel_docs_url='https://zed.dev/docs/repl#changing-kernels'
pub enum KernelKind { python_env jupyter jupyter_server ssh_remote wsl_remote }
// Retain the complete native specification. Equality uses the store-supplied
// identity, not the potentially nonunique displayed name or filesystem path.
pub interface KernelPayload { identity() string }
pub struct KernelSpecification {
pub:
 key string
 kind KernelKind
 name string
 path string
 environment_kind ?string
 icon string
 has_ipykernel bool=true
 payload ?arc.Arc[KernelPayload]
}
pub fn (spec &KernelSpecification) clone() KernelSpecification {
 mut payload:=?arc.Arc[KernelPayload](none)
 if owner:=spec.payload {payload=owner.clone()}
 return KernelSpecification{key:spec.key.clone(),kind:spec.kind,name:spec.name.clone(),path:spec.path.clone(),environment_kind:clone_optional_string(spec.environment_kind),icon:spec.icon.clone(),has_ipykernel:spec.has_ipykernel,payload:payload}
}
pub fn (spec &KernelSpecification) equals(other &KernelSpecification) bool {return spec.key==other.key}
pub interface KernelStore {
 specifications(worktree_id u64) []KernelSpecification
 selected_kernel(worktree_id u64) ?KernelSpecification
 is_recommended_kernel(worktree_id u64,spec &KernelSpecification) bool
 active_kernelspec(worktree_id u64) ?KernelSpecification
mut:
 ensure_kernelspecs() !
}
pub struct MissingKernelStore {}
pub fn (_ &MissingKernelStore) specifications(_ u64) []KernelSpecification {return []KernelSpecification{}}
pub fn (_ &MissingKernelStore) selected_kernel(_ u64) ?KernelSpecification {return none}
pub fn (_ &MissingKernelStore) is_recommended_kernel(_ u64,_ &KernelSpecification) bool {return false}
pub fn (_ &MissingKernelStore) active_kernelspec(_ u64) ?KernelSpecification {return none}
pub fn (_ &MissingKernelStore) ensure_kernelspecs() ! {return error('REPL store adapter unavailable')}
pub interface Events {
mut:
 notify()
 dismiss()
 open_url(string)
}
pub interface SelectionHandler {select(KernelSpecification,mut Events)}
pub struct NoSelectionHandler {}
pub fn (_ NoSelectionHandler) select(_ KernelSpecification,mut _ Events) {}
pub struct KernelPickerEntry {
pub:
 header ?string
 spec KernelSpecification
 is_recommended bool
}
pub fn section(title string) KernelPickerEntry {return KernelPickerEntry{header:title}}
pub fn kernel_entry(spec KernelSpecification,recommended bool) KernelPickerEntry {return KernelPickerEntry{spec:spec,is_recommended:recommended}}
pub fn (entry &KernelPickerEntry) clone() KernelPickerEntry {
 if entry.header==none {return kernel_entry(entry.spec.clone(),entry.is_recommended)}
 return section((entry.header or {''}).clone())
}
fn clone_entries(entries &[]KernelPickerEntry) []KernelPickerEntry {
 mut result:=[]KernelPickerEntry{}
 for i in 0..entries.len {result<<entries[i].clone()}
 return result
}
fn append_section(mut entries []KernelPickerEntry,title string,values &[]KernelPickerEntry) {
 if values.len==0 {return}
 entries<<section(title)
 for i in 0..values.len {entries<<values[i].clone()}
}
pub struct NativeHandle implements Drop {
pub:
 id u64
 release fn(u64) @[required]
}
pub fn (mut handle NativeHandle) drop() {handle.release(handle.id)}
pub struct KernelSelector {
mut:
 handle ?arc.Arc[NativeHandle]
 on_select SelectionHandler
 trigger arc.Arc[NativeHandle]
 tooltip arc.Arc[NativeHandle]
 worktree_id u64
}
pub fn new_selector(on_select SelectionHandler,worktree_id u64,trigger arc.Arc[NativeHandle],tooltip arc.Arc[NativeHandle]) KernelSelector {
 return KernelSelector{on_select:on_select,worktree_id:worktree_id,trigger:trigger,tooltip:tooltip}
}
pub fn (selector KernelSelector) with_handle(handle arc.Arc[NativeHandle]) KernelSelector {mut owned:=selector;owned.handle=handle;return owned}
pub struct Popover {
pub:
 id string='kernel-switcher'
 attach string='bottom_left'
 measure_all bool=true
 popover bool=true
 trigger arc.Arc[NativeHandle]
 tooltip arc.Arc[NativeHandle]
 handle ?arc.Arc[NativeHandle]
pub mut:
 picker KernelPickerDelegate
}
pub fn (selector KernelSelector) render(mut store KernelStore) !Popover {
 store.ensure_kernelspecs()!
 entries:=build_grouped_entries(&store,selector.worktree_id)
 selected:=store.active_kernelspec(selector.worktree_id)
 delegate:=new_delegate(entries,selected,selector.on_select)
 return Popover{picker:delegate,trigger:selector.trigger,tooltip:selector.tooltip,handle:selector.handle}
}

fn clone_optional_string(value ?string) ?string {if text:=value {return text.clone()};return none}
