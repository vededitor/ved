// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed crates/text/src/text.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module textcore

pub fn (s &BufferSnapshot) full_anchor_range() AnchorRange { return AnchorRange{anchor_min(s.remote),anchor_max(s.remote)} }
pub fn (s &BufferSnapshot) can_resolve(anchor Anchor) bool {
	return anchor.buffer_id == s.remote && (anchor.is_min() || anchor.is_max() || s.version.observed(anchor.timestamp))
}
fn (s &BufferSnapshot) anchor_fragment_index(anchor Anchor) ?int {
	mut best := -1
	mut best_offset := -1
	for i, fragment in s.tree.get().items {
		if fragment.timestamp != anchor.timestamp { continue }
		start:=int(fragment.insertion_offset)
		if start>int(anchor.offset) { continue }
		if start==int(anchor.offset) && anchor.bias==.left && anchor.offset>0 { continue }
		if start>best_offset { best=i;best_offset=start }
	}
	if best<0 {
		// At insertion offset zero, either bias refers to the first fragment.
		for i,fragment in s.tree.get().items {
			if fragment.timestamp==anchor.timestamp && fragment.insertion_offset==anchor.offset { return i }
		}
		return none
	}
	return best
}
pub fn (s &BufferSnapshot) try_find_fragment(anchor Anchor) ?&Fragment {
	index:=s.anchor_fragment_index(anchor) or { return none }
	return &s.tree.get().items[index]
}
pub fn (s &BufferSnapshot) panic_bad_anchor(anchor Anchor) {
	if anchor.buffer_id!=s.remote { panic('invalid anchor - buffer id does not match') }
	if !s.version.observed(anchor.timestamp) { panic('invalid anchor - snapshot has not observed lamport') }
	panic('invalid anchor')
}
pub fn (s &BufferSnapshot) try_fragment_id_for_anchor(anchor Anchor) ?Locator {
	if anchor.is_min() { return locator_min() }
	if anchor.is_max() { return locator_max() }
	fragment:=s.try_find_fragment(anchor) or { return none }
	return fragment.id.clone()
}
pub fn (s &BufferSnapshot) fragment_id_for_anchor(anchor Anchor) Locator {
	return s.try_fragment_id_for_anchor(anchor) or { s.panic_bad_anchor(anchor);return locator_min() }
}
pub fn (s &BufferSnapshot) offset_for_anchor(anchor Anchor) int {
	if anchor.is_min() { return 0 }
	if anchor.is_max() { return s.len() }
	if anchor.buffer_id!=s.remote || !s.version.observed(anchor.timestamp) { s.panic_bad_anchor(anchor) }
	index:=s.anchor_fragment_index(anchor) or { s.panic_bad_anchor(anchor);return 0 }
	mut offset:=0
	for i,fragment in s.tree.get().items {
		if i==index {
			if fragment.visible {
				assert anchor.offset>=fragment.insertion_offset && anchor.offset<=fragment.insertion_offset+fragment.len
				offset += int(anchor.offset-fragment.insertion_offset)
			}
			return offset
		}
		if fragment.visible { offset+=int(fragment.len) }
	}
	s.panic_bad_anchor(anchor)
	return 0
}
pub fn (s &BufferSnapshot) anchor_at_offset(offset int,bias Bias) Anchor {
	if bias==.left && offset==0 { return anchor_min(s.remote) }
	if bias==.right && offset>=s.len() { return anchor_max(s.remote) }
	clipped:=s.clip_offset(offset,bias)
	mut visible:=0
	for fragment in s.tree.get().items {
		if !fragment.visible { continue }
		end:=visible+int(fragment.len)
		if end>clipped || (end==clipped && bias==.left) {
			return Anchor{timestamp:fragment.timestamp,offset:fragment.insertion_offset+u32(clipped-visible),bias:bias,buffer_id:s.remote}
		}
		visible=end
	}
	return anchor_max(s.remote)
}
pub fn (s &BufferSnapshot) anchor_at(offset int,bias Bias) Anchor { return s.anchor_at_offset(offset,bias) }
pub fn (s &BufferSnapshot) anchor_before(offset int) Anchor { return s.anchor_at_offset(offset,.left) }
pub fn (s &BufferSnapshot) anchor_after(offset int) Anchor { return s.anchor_at_offset(offset,.right) }
pub fn (s &BufferSnapshot) anchor_range_inside(range Range) AnchorRange { return AnchorRange{s.anchor_after(range.start),s.anchor_before(range.end)} }
pub fn (s &BufferSnapshot) anchor_range_outside(range Range) AnchorRange { return AnchorRange{s.anchor_before(range.start),s.anchor_after(range.end)} }
pub fn (s &BufferSnapshot) summary_for_anchor(anchor Anchor) TextSummary { return s.text_summary_for_range(Range{0,s.offset_for_anchor(anchor)}) }

pub struct AnchorPayload[T] {
pub:
	anchor Anchor
	payload T
}
pub struct SummaryPayload[T] {
pub:
	summary TextSummary
	payload T
}
pub fn (s &BufferSnapshot) summaries_for_anchors(anchors &[]Anchor) []TextSummary {
	mut result:=[]TextSummary{}
	for anchor in anchors { result<<s.summary_for_anchor(anchor) }
	return result
}
pub fn (s &BufferSnapshot) summaries_for_anchors_unordered(anchors &[]Anchor) []TextSummary { return s.summaries_for_anchors(anchors) }
pub fn (s &BufferSnapshot) summaries_for_anchors_with_payload[T](anchors []AnchorPayload[T]) []SummaryPayload[T] {
	return s.summaries_for_anchors_with_payload_impl[T](anchors,false)
}
pub fn (s &BufferSnapshot) summaries_for_anchors_with_payload_impl[T](anchors []AnchorPayload[T],allow_backwards bool) []SummaryPayload[T] {
	mut result:=[]SummaryPayload[T]{}
	mut previous:=-1
	for entry in anchors {
		offset:=s.offset_for_anchor(entry.anchor)
		if !allow_backwards && !entry.anchor.is_min() && !entry.anchor.is_max() { assert offset>=previous }
		if !entry.anchor.is_min() && !entry.anchor.is_max() { previous=offset }
		result<<SummaryPayload[T]{summary:s.text_summary_for_range(Range{0,offset}),payload:entry.payload}
	}
	return result
}

pub struct AnchoredEdit implements Copy {
pub mut:
	edit Edit
	anchors AnchorRange
}
pub struct AnchoredSummaryEdit implements Copy {
pub:
	edit SummaryEdit
	anchors AnchorRange
}

fn (s &BufferSnapshot) anchor_location(anchor Anchor) (int,int) {
	if anchor.is_min() { return 0,0 }
	if anchor.is_max() { return s.tree.get().items.len,0 }
	index:=s.anchor_fragment_index(anchor) or { s.panic_bad_anchor(anchor);return 0,0 }
	return index,int(anchor.offset-s.tree.get().items[index].insertion_offset)
}
fn (s &BufferSnapshot) calculate_edits(since &Global,range AnchorRange) []AnchoredEdit {
	mut result:=[]AnchoredEdit{}
	start_index,start_offset:=s.anchor_location(range.start)
	end_index,end_offset:=s.anchor_location(range.end)
	mut old_end:=0
	mut new_end:=0
	mut pending:=AnchoredEdit{}
	mut has_pending:=false
	for i,fragment in s.tree.get().items {
		if i<start_index { continue }
		if i>end_index { break }
		start:=if i==start_index { start_offset } else { 0 }
		end:=if i==end_index { min(int(fragment.len),end_offset) } else { int(fragment.len) }
		if end<=start { continue }
		was_visible:=fragment.was_visible(since,&s.undo_map)
		is_visible:=fragment.visible
		len:=end-start
		if was_visible && is_visible {
			if has_pending { result<<pending;has_pending=false }
			old_end+=len
			new_end+=len
		} else if was_visible!=is_visible {
			start_anchor:=Anchor{timestamp:fragment.timestamp,offset:fragment.insertion_offset+u32(start),bias:.right,buffer_id:s.remote}
			end_anchor:=Anchor{timestamp:fragment.timestamp,offset:fragment.insertion_offset+u32(end),bias:.left,buffer_id:s.remote}
			if !has_pending {
				pending=AnchoredEdit{edit:Edit{old:Range{old_end,old_end},new:Range{new_end,new_end}},anchors:AnchorRange{start_anchor,end_anchor}}
				has_pending=true
			}
			if was_visible { old_end+=len } else { new_end+=len }
			pending.edit.old.end=old_end
			pending.edit.new.end=new_end
			pending.anchors=AnchorRange{pending.anchors.start,end_anchor}
		}
	}
	if has_pending { result<<pending }
	return result
}
pub fn (s &BufferSnapshot) anchored_edits_since_in_range(since &Global,range AnchorRange) []AnchoredEdit {
	if s.version.equal(since) { return []AnchoredEdit{} }
	return s.calculate_edits(since,range)
}
pub fn (s &BufferSnapshot) anchored_edits_since(since &Global) []AnchoredEdit { return s.anchored_edits_since_in_range(since,s.full_anchor_range()) }
pub fn (s &BufferSnapshot) edits_since_in_range(since &Global,range AnchorRange) []Edit {
	mut result:=[]Edit{}
	for change in s.anchored_edits_since_in_range(since,range) { result<<change.edit }
	return result
}
pub fn (s &BufferSnapshot) edits_since(since &Global) []Edit { return s.edits_since_in_range(since,s.full_anchor_range()) }
pub fn (s &BufferSnapshot) has_edits_since(since &Global) bool {
	if s.version.equal(since) { return false }
	for fragment in s.tree.get().items { if fragment.was_visible(since,&s.undo_map)!=fragment.visible { return true } }
	return false
}
pub fn (s &BufferSnapshot) has_edits_since_in_range(since &Global,range AnchorRange) bool {
	if s.version.equal(since) { return false }
	start:=s.fragment_id_for_anchor(range.start)
	end:=s.fragment_id_for_anchor(range.end)
	for fragment in s.tree.get().items {
		if fragment.id.compare(&end)>0 { break }
		if fragment.id.compare(&start)>0 && fragment.was_visible(since,&s.undo_map)!=fragment.visible { return true }
	}
	return false
}
pub fn (s &BufferSnapshot) offsets_to_version(offsets &[]int,version &Global) []int {
	edits:=s.edits_since(version)
	mut index:=0
	mut last_old_end:=0
	mut last_new_end:=0
	mut result:=[]int{}
	for offset in offsets {
		mut mapped:=-1
		for index<edits.len {
			edit:=edits[index]
			if edit.new.start>offset { break }
			if edit.new.end<=offset {
				last_new_end=edit.new.end
				last_old_end=edit.old.end
				index++
				continue
			}
			mapped=min(edit.old.start+offset-edit.new.start,edit.old.end)
			break
		}
		result<<if mapped>=0 { mapped } else { last_old_end+max(0,offset-last_new_end) }
	}
	return result
}
pub fn (s &BufferSnapshot) range_to_version(range Range,version &Global) Range {
	offsets:=[range.start,range.end]
	result:=s.offsets_to_version(&offsets,version)
	return Range{result[0],result[1]}
}
pub fn (s &BufferSnapshot) summaries_for_edits_since(version &Global) []AnchoredSummaryEdit {
	old:=s.rope_for_version(version)
	old_text:=old.as_str()
	new_text:=s.visible.as_str()
	mut result:=[]AnchoredSummaryEdit{}
	for change in s.anchored_edits_since(version) {
		old_start:=old_text[..change.edit.old.start]
		old_end:=old_text[..change.edit.old.end]
		new_start:=new_text[..change.edit.new.start]
		new_end:=new_text[..change.edit.new.end]
		result<<AnchoredSummaryEdit{edit:SummaryEdit{old:SummaryRange{summarize(&old_start),summarize(&old_end)},
			new:SummaryRange{summarize(&new_start),summarize(&new_end)}},anchors:change.anchors}
	}
	return result
}
pub struct Edits['a] {
	snapshot &'a BufferSnapshot
	since &'a Global
mut:
	items []AnchoredEdit
	index int
}
pub fn (s &'a BufferSnapshot) edits_iterator['a](version &'a Global,range AnchorRange) Edits['a] {
	return Edits['a]{snapshot:s,since:version,items:s.anchored_edits_since_in_range(version,range)}
}
pub fn (mut edits Edits['a]) next['a]() ?AnchoredEdit {
	if edits.index>=edits.items.len { return none }
	item:=edits.items[edits.index]
	edits.index++
	return item
}
