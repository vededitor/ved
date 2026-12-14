// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/repl/src/components/kernel_options.rs.
module kerneloptions
import sync.arc

pub fn build_grouped_entries(store &KernelStore,worktree_id u64) []KernelPickerEntry {
 mut entries:=[]KernelPickerEntry{}
 mut recommended:=?KernelPickerEntry(none)
 mut found_selected:=false
 selected_key:=if active:=store.selected_kernel(worktree_id) {?string(active.key.clone())}else{none}
 mut python:=[]KernelPickerEntry{}
 mut jupyter:=[]KernelPickerEntry{}
 mut wsl:=[]KernelPickerEntry{}
 mut remote:=[]KernelPickerEntry{}
 specs:=store.specifications(worktree_id)
 for i in 0..specs.len {
  spec:=&specs[i]
  is_recommended:=store.is_recommended_kernel(worktree_id,spec)
  is_selected:=if key:=selected_key {key==spec.key}else{false}
  if is_selected {recommended=kernel_entry(spec.clone(),true);found_selected=true}
  else if is_recommended && !found_selected {recommended=kernel_entry(spec.clone(),true)}
  entry:=kernel_entry(spec.clone(),is_recommended)
  match spec.kind {.python_env {python<<entry} .jupyter {jupyter<<entry} .wsl_remote {wsl<<entry} .jupyter_server,.ssh_remote {remote<<entry}}
 }
 // Sort Python envs: has_ipykernel first, then by name
 python.sort_with_compare(fn(a &KernelPickerEntry,b &KernelPickerEntry) int {
  sa:=&a.spec;sb:=&b.spec
  if sa.has_ipykernel!=sb.has_ipykernel {return if sa.has_ipykernel {-1}else{1}}
  return if sa.name<sb.name {-1}else if sa.name>sb.name {1}else{0}
 })
 // Recommended section
 if rec:=recommended {entries<<section('Recommended');entries<<rec}
 // Python Environments section
 append_section(mut entries,'Python Environments',&python)
 // Jupyter Kernels section
 append_section(mut entries,'Jupyter Kernels',&jupyter)
 // WSL Kernels section
 append_section(mut entries,'WSL Kernels',&wsl)
 // Remote section
 append_section(mut entries,'Remote Servers',&remote)
 return entries
}
pub struct KernelPickerDelegate {
mut:
 all_entries []KernelPickerEntry
 filtered_entries []KernelPickerEntry
 selected_kernels []KernelSpecification
 selected_index_value int
 on_select SelectionHandler
}
pub fn new_delegate(entries []KernelPickerEntry,selected ?KernelSpecification,on_select SelectionHandler) KernelPickerDelegate {
 mut selected_index:=first_selectable_index(&entries)
 mut selected_specs:=[]KernelSpecification{}
 if active:=selected {
  for i in 0..entries.len {if entries[i].header==none && entries[i].spec.equals(&active) {selected_index=i;break}}
  selected_specs<<active
 }
 return KernelPickerDelegate{all_entries:clone_entries(&entries),filtered_entries:entries,selected_kernels:selected_specs,selected_index_value:selected_index,on_select:on_select}
}
pub fn first_selectable_index(entries &[]KernelPickerEntry) int {
 for i in 0..entries.len {if entries[i].header==none {return i}}
 return 0
}
pub fn (delegate &KernelPickerDelegate) next_selectable_index(from int,direction int) int {
 if delegate.filtered_entries.len==0 {return 0}
 if direction==0 {return from}
 mut index:=from+direction
 for index>=0 && index<delegate.filtered_entries.len {
  if delegate.filtered_entries[index].header==none {return index}
  index+=direction
 }
 return from
}
pub fn name() string {return 'kernel picker'}
pub fn (delegate &KernelPickerDelegate) match_count() int {return delegate.filtered_entries.len}
pub fn (delegate &KernelPickerDelegate) selected_index() int {return delegate.selected_index_value}
pub fn (mut delegate KernelPickerDelegate) set_selected_index(ix int,mut events Events) {
 if ix>=0 && ix<delegate.filtered_entries.len && delegate.filtered_entries[ix].header!=none {
  forward:=delegate.next_selectable_index(ix,1)
  delegate.selected_index_value=if forward!=ix {forward}else{delegate.next_selectable_index(ix,-1)}
 }else{delegate.selected_index_value=ix}
 delegate.update_selected_spec()
 events.notify()
}
fn (mut delegate KernelPickerDelegate) update_selected_spec() {
 ix:=delegate.selected_index_value
 if ix>=0 && ix<delegate.filtered_entries.len {if delegate.filtered_entries[ix].header==none {delegate.selected_kernels=[delegate.filtered_entries[ix].spec.clone()]}}
}
pub fn placeholder_text() arc.Arc[string] {return arc.new('Select a kernel...'.to_owned())}
pub struct ReadyTask implements Owned {pub: ready bool=true}
pub fn (mut delegate KernelPickerDelegate) update_matches(query string) ReadyTask {
 if query.len==0 {delegate.filtered_entries=clone_entries(&delegate.all_entries)}
 else {
  lower:=query.to_lower()
  mut filtered:=[]KernelPickerEntry{}
  mut pending:=?KernelPickerEntry(none)
  for i in 0..delegate.all_entries.len {
   entry:=&delegate.all_entries[i]
   if entry.header!=none {pending=entry.clone()}
   else {
    if entry.spec.name.to_lower().contains(lower) {
     if header:=pending {filtered<<header;pending=none}
     filtered<<entry.clone()
    }
   }
  }
  delegate.filtered_entries=filtered
 }
 delegate.selected_index_value=first_selectable_index(&delegate.filtered_entries)
 delegate.update_selected_spec()
 return ReadyTask{}
}
pub fn (delegate &KernelPickerDelegate) separators_after_indices() []int {
 mut separators:=[]int{}
 for i in 0..delegate.filtered_entries.len {if i>0 && delegate.filtered_entries[i].header!=none {separators<<i-1}}
 return separators
}
pub fn (mut delegate KernelPickerDelegate) confirm(_ bool,mut events Events) {
 ix:=delegate.selected_index_value
 if ix>=0 && ix<delegate.filtered_entries.len {if delegate.filtered_entries[ix].header==none {delegate.on_select.select(delegate.filtered_entries[ix].spec.clone(),mut events);events.dismiss()}}
}
pub fn (_ &KernelPickerDelegate) dismissed() {}
