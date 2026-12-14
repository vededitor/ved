// SPDX-License-Identifier: GPL-3.0-or-later
module matchingbrackethighlight

import sync.arc

pub enum CursorShape { bar block hollow underline }
pub struct Range { pub: start int; end int }
pub struct AnchorRange { pub: start u64; end u64 }
pub struct BracketRanges { pub: opening Range; closing Range }
pub struct Selection { pub: head int; tail int }
pub interface BufferSnapshot {
 len() int
 char_len_at(int) ?int
 innermost_enclosing_bracket_ranges(Range) ?BracketRanges
 to_anchors(Range) AnchorRange
}
pub struct HighlightJob {
pub:
 // The background task owns a shared immutable snapshot until completion.
 snapshot arc.Arc[BufferSnapshot]
 range Range
}
pub fn (job HighlightJob) run() []AnchorRange {
 snapshot := job.snapshot.get()
 ranges := snapshot.innermost_enclosing_bracket_ranges(job.range) or { return []AnchorRange{} }
 return [snapshot.to_anchors(ranges.opening),snapshot.to_anchors(ranges.closing)]
}

pub interface EditorHost {
mut:
 clear_matching_bracket()
 log_error(string)
 // Replace/cancel the previous task; only deliver a current result to
 // the weak editor owner on the UI thread.
 schedule(HighlightJob)
 current_ranges() []AnchorRange
 highlight_matching_brackets([]AnchorRange,u32)
 bracket_background() u32
}

pub fn refresh_matching_bracket_highlights(mut host EditorHost,snapshot arc.Arc[BufferSnapshot],selection Selection,cursor CursorShape) {
 // Don't highlight brackets if the selection isn't empty.
 if selection.head != selection.tail { host.clear_matching_bracket();return }
 length := snapshot.get().len()
 head := selection.head
 if head < 0 || head > length {
  host.log_error('bug: cursor offset is out of range while refreshing bracket highlights')
  return
 }
 mut tail := head
 if cursor in [.block,.hollow] && head < length {
  if count := snapshot.get().char_len_at(head) { tail += count }
 }
 host.schedule(HighlightJob{snapshot:snapshot,range:Range{head,tail}})
}
pub fn apply_result(mut host EditorHost,ranges []AnchorRange) {
 current := host.current_ranges()
 if current == ranges { return }
 host.clear_matching_bracket()
 if ranges.len > 0 {
  color := host.bracket_background()
  host.highlight_matching_brackets(ranges,color)
 }
}
