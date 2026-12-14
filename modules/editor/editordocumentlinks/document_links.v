// SPDX-License-Identifier: GPL-3.0-or-later
module editordocumentlinks

import sync.arc
import modules.project.lspdocumentlinks as lsp

pub struct LspDocumentLinks {
pub mut:
 enabled bool
 per_buffer map[u64][]lsp.TaggedLink
}
pub fn new(enabled bool) LspDocumentLinks {return LspDocumentLinks{enabled:enabled}}
pub struct RefreshJob {
pub:
 // The project is a weak entity identity in the host; the task owns a
 // buffer handle and waits the editor's LSP debounce interval.
 project_id u64
 buffer arc.Arc[lsp.Buffer]
}
pub interface RefreshHost {
mut:
 lsp_data_enabled() bool
 weak_project_id() ?u64
 buffers_to_query(?u64) []arc.Arc[lsp.Buffer]
 spawn_lsp_data_tasks(?u64,[]RefreshJob)
}
pub fn (cache &LspDocumentLinks) refresh_document_links(for_buffer ?u64,mut host RefreshHost) {
 if !cache.enabled || !host.lsp_data_enabled(){return}
 project:=host.weak_project_id() or {return}
 mut buffers:=host.buffers_to_query(for_buffer)
 mut jobs:=[]RefreshJob{}
 buffers.reverse_in_place()
 for buffers.len>0 {jobs << RefreshJob{project_id:project,buffer:buffers.pop()}}
 host.spawn_lsp_data_tasks(for_buffer,jobs)
}
pub fn (mut cache LspDocumentLinks) finish_refresh(buffer_id u64,links ?[]lsp.TaggedLink) {
 values:=links or {return}
 if values.len==0 {cache.per_buffer.delete(buffer_id)}
 else {cache.per_buffer[buffer_id]=values}
}

pub struct MatchKey {pub: server_id u64; link_id u64}
pub struct ResolvedLink implements IClone {
pub:
 server_id u64
 link_id u64
 link lsp.DocumentLink
}
pub struct PendingResolve {
pub:
 server_id u64
 ticket arc.Arc[lsp.ResolveTicket]
}
pub struct ResolutionTask {
pub:
 buffer_id u64
 ready []ResolvedLink
 pending []PendingResolve
}
pub interface ResolveHost {
mut:
 has_project() bool
 // The existing LSP store deduplicates by (server_id,link_id). The
 // returned ticket is a shared owner, not a new request per hover.
 resolved_document_link(u64,u64,u64) ?lsp.ResolveTask
 notify()
}
// Anchor offsets are resolved against the same buffer snapshot by the host.
pub fn link_contains(link &lsp.DocumentLink,position int) bool {
 return link.range.start<=position && link.range.end>=position
}
// Returns a task yielding resolved links covering position, paired with
// their language servers. Return none if no link is cached at that position.
pub fn (cache &LspDocumentLinks) document_links_at(buffer_id u64,position int,mut host ResolveHost) ?ResolutionTask {
 if buffer_id !in cache.per_buffer {return none}
 mut matches:=[]MatchKey{}
 for i in 0 .. cache.per_buffer[buffer_id].len {
  entry:=&cache.per_buffer[buffer_id][i]
  if link_contains(&entry.link,position){matches << MatchKey{entry.link.server_id,entry.id}}
 }
 if matches.len==0 || !host.has_project(){return none}
 mut ready:=[]ResolvedLink{}
 mut pending:=[]PendingResolve{}
 for key in matches {
  task:=host.resolved_document_link(buffer_id,key.server_id,key.link_id) or {
   // Cache may no longer hold the link after a version bump.
   continue
  }
  if result:=task.ready {ready << ResolvedLink{server_id:key.server_id,link_id:result.id,link:result.link.clone()}}
  else if ticket:=task.ticket {pending << PendingResolve{server_id:key.server_id,ticket:ticket.clone()}}
 }
 return ResolutionTask{buffer_id:buffer_id,ready:ready,pending:pending}
}
pub struct OwnedServerLink {pub: server_id u64; link lsp.DocumentLink}
pub fn (mut cache LspDocumentLinks) finish_resolution(task ResolutionTask,completed []ResolvedLink,mut host ResolveHost) []OwnedServerLink {
 mut all:=task.ready
 mut pending:=completed
 pending.reverse_in_place()
 for pending.len>0 {all << pending.pop()}
 // Only an actual pending task updates the mirror, as the ready-only path
 // in the source returns immediately. Never recreate an evicted link.
 if task.pending.len>0 {
  if task.buffer_id in cache.per_buffer {
   for i in 0 .. cache.per_buffer[task.buffer_id].len {
    for j in 0 .. all.len {
     if cache.per_buffer[task.buffer_id][i].id==all[j].link_id && cache.per_buffer[task.buffer_id][i].link.server_id==all[j].server_id {
      cache.per_buffer[task.buffer_id][i]=lsp.TaggedLink{id:all[j].link_id,link:all[j].link.clone()}
      break
     }
    }
   }
  }
  host.notify()
 }
 mut result:=[]OwnedServerLink{}
 for i in 0 .. all.len {result << OwnedServerLink{server_id:all[i].server_id,link:all[i].link.clone()}}
 return result
}
