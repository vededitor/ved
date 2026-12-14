module bm25context

pub fn expanded_anchor_range(snapshot &BufferSnapshot, range AnchorRange) AnchorRange {
 values := lines(&snapshot.text)
 max_row := if values.len == 0 { u32(0) } else if snapshot.text.ends_with('\n') { u32(values.len) } else { u32(values.len - 1) }
 start_row := if range.start.point.row > u32(query_line_count) { range.start.point.row - u32(query_line_count) } else { u32(0) }
 proposed_end := if range.end.point.row > u32(0xffffffff) - u32(query_line_count) { u32(0xffffffff) } else { range.end.point.row + u32(query_line_count) }
 end_row := if proposed_end < max_row { proposed_end } else { max_row }
 line_len := if int(end_row) >= values.len { 0 } else { values[int(end_row)].trim_right('\n').len }
 return AnchorRange{start: Anchor{point: Point{row: start_row}, bias: .before}, end: Anchor{point: Point{row: end_row, column: u32(line_len)}, bias: .after}}
}

fn excerpt(snapshot &BufferSnapshot, range AnchorRange) string {
 expanded := expanded_anchor_range(snapshot, range)
 values := lines(&snapshot.text)
 mut result := ''
 for row in int(expanded.start.point.row) .. int_min(int(expanded.end.point.row), values.len) {
  result += values[row]
 }
 if int(expanded.end.point.row) < values.len {
  result += values[int(expanded.end.point.row)][..int(expanded.end.point.column)]
 }
 return result
}

pub fn build_query(project &Entity, active_buffer &Entity, cursor Anchor, history &[]EditHistoryEntry, mut cx ContextApi) ?Query {
 buffer := cx.read_buffer(active_buffer.id()) or { return none }
 file := buffer.file or { return none }
 project_snapshot := cx.read_project(project.id()) or { return none }
 if !project_snapshot.is_local { return none }
 mut absolute_path := ''
 mut root_name := ''
 mut found := false
 for worktree in project_snapshot.worktrees {
  if worktree.id == file.worktree_id {
   if !worktree.is_local { return none }
   absolute_path = worktree.absolute_path.clone()
   root_name = worktree.root_name.clone()
   found = true
   break
  }
 }
 if !found { return none }
 cursor_excerpt := excerpt(&buffer, AnchorRange{cursor, cursor})
 mut excerpts := []string{cap: int_min(history.len, edit_history_query_entry_count)}
 for entry in history[..int_min(history.len, edit_history_query_entry_count)] {
  edited := cx.read_buffer(entry.buffer.id()) or { return none }
  excerpts << excerpt(&edited, entry.edited_range)
 }
 return Query{absolute_path, root_name, file.path.clone(), cursor_excerpt, excerpts}
}

pub fn collect_bm25_context(project Entity, active_buffer Entity, cursor Anchor, history &[]EditHistoryEntry, next_order int, mut cx ContextApi) []Candidate {
 query := build_query(&project, &active_buffer, cursor, history, mut cx) or { return []Candidate{} }
 return cx.background(disk_job(query, next_order)) or {
  message := 'failed to collect BM25 context: ${err.msg()}'
  cx.debug(&message)
  []Candidate{}
 }
}
