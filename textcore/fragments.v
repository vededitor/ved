// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed crates/text/src/text.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module textcore

import sync.arc

pub struct FragmentTextSummary implements Copy {
pub mut:
	visible int
	deleted int
}
pub fn (mut t FragmentTextSummary) add_summary(s &FragmentSummary) {
	t.visible += s.text.visible
	t.deleted += s.text.deleted
}
pub fn (t FragmentTextSummary) compare_visible(offset int) int {
	return if offset < t.visible { -1 } else if offset > t.visible { 1 } else { 0 }
}
pub struct FragmentSummary implements Owned, IClone {
pub mut:
	text FragmentTextSummary
	max_id Locator
	max_version Global
	min_insertion_version Global
	max_insertion_version Global
}
pub fn empty_fragment_summary() FragmentSummary { return FragmentSummary{max_id:locator_min()} }
pub fn (s &FragmentSummary) clone() FragmentSummary {
	return FragmentSummary{text:s.text,max_id:s.max_id.clone(),max_version:s.max_version.clone(),
		min_insertion_version:s.min_insertion_version.clone(),max_insertion_version:s.max_insertion_version.clone()}
}
pub fn (mut s FragmentSummary) add_summary(other &FragmentSummary) {
	s.max_id = other.max_id.clone()
	s.text.visible += other.text.visible
	s.text.deleted += other.text.deleted
	s.max_version.join(&other.max_version)
	s.min_insertion_version.meet(&other.min_insertion_version)
	s.max_insertion_version.join(&other.max_insertion_version)
}
pub fn (f &Fragment) summary() FragmentSummary {
	mut version := f.max_undos.clone()
	version.observe(f.timestamp)
	for deletion in f.deletions { version.observe(deletion) }
	mut insertion := Global{}
	insertion.observe(f.timestamp)
	return FragmentSummary{text:FragmentTextSummary{visible:if f.visible { int(f.len) } else { 0 },
		deleted:if f.visible { 0 } else { int(f.len) }},max_id:f.id.clone(),max_version:version,
		min_insertion_version:insertion.clone(),max_insertion_version:insertion}
}
pub struct VersionedFullOffset implements Copy {
pub mut:
	offset FullOffset
	invalid bool
}
pub fn (p VersionedFullOffset) full_offset() FullOffset { if p.invalid { panic('invalid version') }; return p.offset }
pub fn (mut p VersionedFullOffset) add_summary(summary &FragmentSummary,version &Global) {
	if p.invalid { return }
	if version.observed_all(&summary.max_insertion_version) {
		p.offset.value += summary.text.visible + summary.text.deleted
	} else if version.observed_any(&summary.min_insertion_version) { p.invalid = true }
}
pub fn (p VersionedFullOffset) compare(other VersionedFullOffset) int {
	assert !p.invalid
	if other.invalid { return -1 }
	return if p.offset.value < other.offset.value { -1 } else if p.offset.value > other.offset.value { 1 } else { 0 }
}
pub fn full_offset_add_summary(mut offset FullOffset, summary &FragmentSummary) { offset.value += summary.text.visible + summary.text.deleted }
pub fn visible_offset_add_summary(mut offset int, summary &FragmentSummary) { offset += summary.text.visible }
pub fn locator_add_summary(mut location Locator, summary &FragmentSummary) { location = summary.max_id.clone() }

fn undo_count(records &[]UndoRecord,edit Lamport) u32 {
	mut count := u32(0)
	for record in records { if record.edit_id == edit { count = max(count,record.count) } }
	return count
}
fn was_undone(records &[]UndoRecord,edit Lamport,version &Global) bool {
	mut count := u32(0)
	for record in records {
		if record.edit_id == edit && version.observed(record.undo_id) { count = max(count,record.count) }
	}
	return count % 2 == 1
}
pub fn (f &Fragment) is_visible(undos &[]UndoRecord) bool {
	if undo_count(undos,f.timestamp)%2 == 1 { return false }
	for deletion in f.deletions { if undo_count(undos,deletion)%2 == 0 { return false } }
	return true
}
pub fn (f &Fragment) was_visible(version &Global,undos &[]UndoRecord) bool {
	if !version.observed(f.timestamp) || was_undone(undos,f.timestamp,version) { return false }
	for deletion in f.deletions {
		if version.observed(deletion) && !was_undone(undos,deletion,version) { return false }
	}
	return true
}

// Tree chunks retain a shared immutable root. Loose chunks batch individual
// rewritten fragments; the native sum-tree adapter receives them in one batch.
pub struct FragmentChunk implements Owned {
	tree []arc.Arc[FragmentTree]
mut:
	loose []Fragment
}
pub struct FragmentBuilder implements Owned {
mut:
	chunks []FragmentChunk
	total FragmentSummary
}
fn clone_fragments(items &[]Fragment) []Fragment {
	mut result:=[]Fragment{}
	for item in items { result<<item.clone() }
	return result
}
fn fragment_tree_from_iter(items []Fragment) arc.Arc[FragmentTree] {
	return arc.new(FragmentTree{items:items})
}
fn fragment_tree_from_par_iter(items []Fragment) arc.Arc[FragmentTree] {
	// Native sum_tree::from_par_iter boundary: the self-contained vector
	// backend already has contiguous storage and needs no parallel packing.
	return arc.new(FragmentTree{items:items})
}
pub fn fragment_builder_from_tree(init arc.Arc[FragmentTree]) FragmentBuilder {
	mut builder:=FragmentBuilder{total:empty_fragment_summary()}
	builder.append_tree(init)
	return builder
}
pub fn fragment_builder(init &[]Fragment) FragmentBuilder {
	return fragment_builder_from_tree(fragment_tree_from_iter(clone_fragments(init)))
}
pub fn (mut b FragmentBuilder) append_tree(tree arc.Arc[FragmentTree]) {
	if tree.get().items.len==0 { return }
	mut summary:=empty_fragment_summary()
	for item in tree.get().items { item_summary:=item.summary();summary.add_summary(&item_summary) }
	b.total.add_summary(&summary)
	b.chunks<<FragmentChunk{tree:[tree]}
}
pub fn (mut b FragmentBuilder) append(items &[]Fragment) {
	b.append_tree(fragment_tree_from_iter(clone_fragments(items)))
}
pub fn (mut b FragmentBuilder) push(fragment Fragment) {
	summary:=fragment.summary()
	b.total.add_summary(&summary)
	last:=b.chunks.len-1
	if last>=0 && b.chunks[last].tree.len==0 {
		b.chunks[last].loose<<fragment
	} else {
		b.chunks<<FragmentChunk{loose:[fragment]}
	}
}
pub fn (b &FragmentBuilder) summary() &FragmentSummary { return &b.total }
pub fn (b FragmentBuilder) to_sum_tree() arc.Arc[FragmentTree] {
	mut result:=[]Fragment{}
	for chunk in b.chunks {
		if chunk.tree.len>0 {
			// The tree root remains shared until the flat backend materializes
			// its ordered view. Text allocations remain shared after that.
			for item in chunk.tree[0].get().items { result<<item.clone() }
		} else {
			items:=clone_fragments(&chunk.loose)
			subtree:=if items.len>1024 { fragment_tree_from_par_iter(items) } else { fragment_tree_from_iter(items) }
			for item in subtree.get().items { result<<item.clone() }
		}
	}
	return arc.new(FragmentTree{items:result})
}

// Cursor adapter for the missing Rope module. The input rope is borrowed;
// output ropes own their data and cannot retain a reference to the builder.
pub struct RopeBuilder['a] {
	old_visible &'a Rope
	old_deleted &'a Rope
mut:
	visible_offset int
	deleted_offset int
	visible []u8
	deleted []u8
}
pub fn rope_builder['a](visible &'a Rope,deleted &'a Rope) RopeBuilder['a] {
	return RopeBuilder['a]{old_visible:visible,old_deleted:deleted}
}
pub fn (mut b RopeBuilder['a]) push['a](len int,was_visible bool,is_visible bool) {
	raw := if was_visible { b.old_visible.as_str() } else { b.old_deleted.as_str() }
	start := if was_visible { b.visible_offset } else { b.deleted_offset }
	part := raw[start..start+len]
	if was_visible { b.visible_offset += len } else { b.deleted_offset += len }
	if is_visible { b.visible << part.bytes() } else { b.deleted << part.bytes() }
}
pub fn (mut b RopeBuilder['a]) append['a](len FragmentTextSummary) {
	b.push(len.visible,true,true)
	b.push(len.deleted,false,false)
}
pub fn (mut b RopeBuilder['a]) push_fragment['a](f &Fragment,was_visible bool) { assert f.len>0; b.push(int(f.len),was_visible,f.visible) }
pub fn (mut b RopeBuilder['a]) push_str['a](text &string) { b.visible << text.bytes() }
pub fn (mut b RopeBuilder['a]) finish['a]() (Rope,Rope) {
	visible := b.old_visible.as_str()
	deleted := b.old_deleted.as_str()
	b.visible << visible[b.visible_offset..].bytes()
	b.deleted << deleted[b.deleted_offset..].bytes()
	return rope(b.visible.bytestr()),rope(b.deleted.bytestr())
}

fn materialize(items &[]Fragment) (Rope,Rope) {
	mut visible := []u8{}
	mut deleted := []u8{}
	for f in items {
		text := f.content()
		if f.visible { visible << text.bytes() } else { deleted << text.bytes() }
	}
	return rope(visible.bytestr()),rope(deleted.bytestr())
}
fn append_fragment(mut items []Fragment,fragment Fragment) {
	if fragment.len > 0 { items << fragment }
}
fn previous_locator(items &[]Fragment) Locator {
	if items.len == 0 { return locator_min() }
	return items[items.len-1].id.clone()
}
fn split_for_output(f &Fragment,start int,end int,previous &Locator,change_id bool) Fragment {
	mut result := f.substring(start,end)
	if change_id { result.id = locator_between(previous,&f.id) }
	return result
}
fn push_fragments_for_insertion(text &SharedText,timestamp Lamport,mut insertion_offset u32,
	mut fragments []Fragment,mut slices []InsertionSlice,next_id &Locator,edit_timestamp Lamport) {
	raw := text.as_str()
	mut offset := 0
	for offset < raw.len {
		target := int(min(u64(raw.len),u64(offset)+max_insertion_len))
		end := clip_utf8(raw,target,.left)
		if end == offset { break }
		previous := previous_locator(&fragments)
		f := Fragment{id:locator_between(&previous,next_id),timestamp:timestamp,
			insertion_offset:insertion_offset,len:u32(end-offset),visible:true,
			text:text.clone(),text_start:offset}
		slices << insertion_slice(edit_timestamp,&f)
		fragments << f
		insertion_offset += u32(end-offset)
		offset = end
	}
}

fn visible_to_full(items &[]Fragment,offset int) int {
	mut visible := 0
	mut full := 0
	for f in items {
		if f.visible {
			if visible + int(f.len) > offset { return full + offset-visible }
			visible += int(f.len)
		}
		full += int(f.len)
	}
	assert visible == offset
	return full
}

// The traversal coordinate includes all insertions observed by the remote
// version, including deleted text. Concurrent insertions have zero width.
fn apply_remote_fragments(s &BufferSnapshot,version &Global,ranges &[]Range,texts &[]SharedText,timestamp Lamport) ([]Fragment,[]InsertionSlice) {
	assert ranges.len == texts.len
	old := &s.tree.get().items
	mut result := []Fragment{}
	mut slices := s.insertion_slices.clone()
	mut index := 0
	mut consumed := 0
	mut position := 0
	mut insertion_offset := u32(0)
	mut previous_range_end := 0
	for edit_index, range in ranges {
		assert range.start >= previous_range_end && range.end >= range.start
		previous_range_end = range.end
		// Reuse all fragments before the range, including a partially consumed
		// suffix. The next edit's coordinates are always in the original version.
		for index < old.len {
			f := &old[index]
			observed := version.observed(f.timestamp)
			width := if observed { int(f.len)-consumed } else { 0 }
			if position+width < range.start || (position+width == range.start && width > 0) {
				append_fragment(mut result,f.substring(consumed,int(f.len)))
				position += width
				index++
				consumed = 0
			} else { break }
		}
		// Earlier concurrent insertions sort by descending Lamport timestamp.
		for index < old.len && position == range.start && !version.observed(old[index].timestamp) && old[index].timestamp.compare(timestamp)>0 {
			f := &old[index]
			append_fragment(mut result,f.substring(consumed,int(f.len)))
			if version.observed(f.timestamp) { position += int(f.len)-consumed }
			index++
			consumed=0
		}
		// Preserve the prefix before a range that starts within one fragment.
		if position < range.start && index < old.len {
			f := &old[index]
			assert version.observed(f.timestamp)
			len := range.start-position
			previous := previous_locator(&result)
			append_fragment(mut result,split_for_output(f,consumed,consumed+len,&previous,true))
			consumed += len
			position = range.start
		}
		assert position == range.start
		next_id := if index < old.len { old[index].id.clone() } else { locator_max() }
		if texts[edit_index].len()>0 {
			push_fragments_for_insertion(&texts[edit_index],timestamp,mut insertion_offset,mut result,mut slices,&next_id,timestamp)
		}
		// Delete only portions visible to the issuing version. Concurrent text
		// stays intact even when it lies between the range's endpoints.
		for position < range.end && index < old.len {
			f := &old[index]
			if !version.observed(f.timestamp) {
				append_fragment(mut result,f.substring(consumed,int(f.len)))
				index++
				consumed=0
				continue
			}
			count := min(range.end-position,int(f.len)-consumed)
			previous := previous_locator(&result)
			mut intersection := split_for_output(f,consumed,consumed+count,&previous,true)
			if f.was_visible(version,&s.undo_map) {
				intersection.deletions << timestamp
				intersection.visible = false
				slices << insertion_slice(timestamp,&intersection)
			}
			append_fragment(mut result,intersection)
			consumed += count
			position += count
			if consumed == int(f.len) { index++; consumed=0 }
		}
		assert position == range.end
	}
	for index < old.len {
		append_fragment(mut result,old[index].substring(consumed,int(old[index].len)))
		index++
		consumed=0
	}
	return result,slices
}
pub fn (mut s BufferSnapshot) apply_edit_internal(edits []InputEdit,timestamp Lamport) (EditOperation,[]Edit) {
	mut ranges := []Range{}
	mut texts := []SharedText{}
	mut previous_end := 0
	for edit in edits {
		start := edit.range.start
		end := edit.range.end
		assert start >= 0 && end <= s.len()
		assert utf8_boundary(s.visible.as_str(),start) && utf8_boundary(s.visible.as_str(),end)
		assert start >= previous_end && end >= start
		previous_end = end
		ranges << Range{visible_to_full(&s.tree.get().items,start),visible_to_full(&s.tree.get().items,end)}
		texts << normalize_arc(edit.text.clone())
	}
	version := s.version.clone()
	op := EditOperation{timestamp:timestamp,version:version.clone(),ranges:ranges,new_text:texts}
	patch := s.apply_remote_edit(&op.version,&op.ranges,&op.new_text,timestamp)
	return op,patch
}
pub fn (mut s BufferSnapshot) apply_remote_edit(version &Global,ranges &[]Range,texts &[]SharedText,timestamp Lamport) []Edit {
	if ranges.len==0 { return []Edit{} }
	before := s.version.clone()
	items,slices := apply_remote_fragments(s,version,ranges,texts,timestamp)
	visible,deleted := materialize(&items)
	s.tree = arc.new(FragmentTree{items:items})
	s.visible = visible
	s.deleted = deleted
	s.insertion_slices = slices
	changes := s.calculate_edits(&before,s.full_anchor_range())
	mut patch := []Edit{}
	for change in changes { patch << change.edit }
	return patch
}
pub fn (s &BufferSnapshot) fragment_ids_for_edits(ids &[]Lamport) []Locator {
	mut result := []Locator{}
	for fragment in s.tree.get().items {
		mut found := false
		for slice in s.insertion_slices {
			if slice.edit_id in ids && slice.insertion_id==fragment.timestamp &&
				slice.range.start < int(fragment.insertion_offset)+int(fragment.len) &&
				slice.range.end > int(fragment.insertion_offset) { found = true; break }
		}
		if found { result << fragment.id.clone() }
	}
	return result
}
fn push_patch(mut patch []Edit,edit Edit) {
	if edit.is_empty() { return }
	last:=patch.len-1
	if last>=0 && patch[last].old.end==edit.old.start && patch[last].new.end==edit.new.start {
		patch[last].old.end=edit.old.end
		patch[last].new.end=edit.new.end
	} else { patch<<edit }
}
pub fn (mut s BufferSnapshot) apply_undo(undo &UndoOperation) []Edit {
	for count in undo.counts {
		mut exists := false
		for record in s.undo_map {
			if record.edit_id==count.edit_id && record.undo_id==undo.timestamp { exists=true;break }
		}
		if !exists { s.undo_map << UndoRecord{edit_id:count.edit_id,undo_id:undo.timestamp,count:count.count} }
	}
	mut items := []Fragment{}
	mut patch := []Edit{}
	mut old_start := 0
	mut new_start := 0
	for f in s.tree.get().items {
		mut fragment := f.clone()
		mut affected := false
		for count in undo.counts {
			for slice in s.insertion_slices {
				if slice.edit_id==count.edit_id && slice.insertion_id==f.timestamp &&
					slice.range.start<int(f.insertion_offset)+int(f.len) &&
					slice.range.end>int(f.insertion_offset) { affected=true;break }
			}
			if affected { break }
		}
		if affected {
			fragment.visible = fragment.is_visible(&s.undo_map)
			fragment.max_undos.observe(undo.timestamp)
		}
		if f.visible && !fragment.visible {
			push_patch(mut patch,Edit{old:Range{old_start,old_start+int(f.len)},new:Range{new_start,new_start}})
		} else if !f.visible && fragment.visible {
			push_patch(mut patch,Edit{old:Range{old_start,old_start},new:Range{new_start,new_start+int(f.len)}})
		}
		if f.visible { old_start+=int(f.len) }
		if fragment.visible { new_start+=int(fragment.len) }
		items << fragment
	}
	visible,deleted := materialize(&items)
	s.tree=arc.new(FragmentTree{items:items})
	s.visible=visible
	s.deleted=deleted
	return patch
}
pub fn (s &BufferSnapshot) rope_for_version(version &Global) Rope {
	mut bytes:=[]u8{}
	for f in s.tree.get().items {
		if f.was_visible(version,&s.undo_map) { text:=f.content();bytes<<text.bytes() }
	}
	return rope(bytes.bytestr())
}
