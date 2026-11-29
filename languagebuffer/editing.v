// SPDX-License-Identifier: GPL-3.0-or-later
module languagebuffer

import sync.arc

pub fn (mut buffer Buffer) set_text(text string,mut cx Context) ?Timestamp {buffer.autoindent_requests.clear();return buffer.edit([TextEdit{range:OffsetRange{0,buffer.text.snapshot.len()},text:text}],none,mut cx)}
pub fn (mut buffer Buffer) append(text string,mut cx Context) ?Timestamp {end:=buffer.text.snapshot.len();return buffer.edit([TextEdit{range:OffsetRange{end,end},text:text}],none,mut cx)}
pub fn (mut buffer Buffer) edit(edits []TextEdit,mode ?AutoindentMode,mut cx Context) ?Timestamp {return buffer.edit_internal(edits,mode,true,.preceding_line,mut cx)}
pub fn (mut buffer Buffer) edit_before(edits []TextEdit,mode ?AutoindentMode,mut cx Context) ?Timestamp {return buffer.edit_internal(edits,mode,true,.following_line,mut cx)}
pub fn (mut buffer Buffer) edit_non_coalesce(edits []TextEdit,mode ?AutoindentMode,mut cx Context) ?Timestamp {return buffer.edit_internal(edits,mode,false,.preceding_line,mut cx)}

// Invalid empty edits are removed and input-order contiguous edits coalesced.
// The text crate normalizes inserted text; its actual new_text is used below.
fn (mut buffer Buffer) edit_internal(input []TextEdit,mode ?AutoindentMode,coalesce bool,exclusion AutoIndentExclusion,mut cx Context) ?Timestamp {
	mut edits:=[]TextEdit{}
	for i in 0..input.len{
		edit:=&input[i]
		range:=OffsetRange{min(edit.range.start,edit.range.end),max(edit.range.start,edit.range.end)}
		if range.len()==0&&edit.text.len==0{continue}
		if edits.len>0 {
			last:=edits.len-1
			combine:=if coalesce{edits[last].range.end>=range.start}else{edits[last].range.end>range.start}
			if combine{edits[last]=TextEdit{range:OffsetRange{edits[last].range.start,max(edits[last].range.end,range.end)},text:edits[last].text+edit.text};continue}
		}
		edits<<TextEdit{range:range,text:edit.text.clone()}
	}
	if edits.len==0{return none}
	buffer.start_transaction(&cx)
	buffer.pending_autoindent.clear()
	mut before:=?BufferSnapshot(none)
	if mode!=none&&buffer.has_language(){before=buffer.snapshot()}
	operation:=cx.adapters.text.edit(mut buffer.text,edits.clone()) or{panic(err)}
	id:=operation.timestamp
	if snapshot:=before {
		auto_mode:=mode or{panic('autoindent snapshot requires mode')}
		mut entries:=[]AutoindentRequestEntry{}
		mut delta:=0
		// Settings are queried using the old language at each insertion. Native
		// settings adapters must preserve the source's syntax-aware decision.
		for i in 0..min(edits.len,operation.new_text.len){
			edit:=edits[i].clone()
			settings:=snapshot.settings_at(edit.range.start)
			if !settings.get().syntax_indent{continue}
			inserted:=&operation.new_text[i]
			old_start:=snapshot.text.point(edit.range.start);old_end:=snapshot.text.point(edit.range.end)
			new_start:=delta+edit.range.start
			delta+=inserted.len-edit.range.len()
			mut part:=OffsetRange{0,inserted.len}
			mut first_is_new:=true
			old_indent:=snapshot.indent_size_for_line(old_start.row).len
			old_line_len:=snapshot.text.line_len(old_start.row)
			if old_start.column>old_indent{first_is_new=false}
			if !inserted.contains('\n')&&(old_end.row==old_start.row||old_line_len==old_indent){first_is_new=false}
			if exclusion==.preceding_line&&inserted.starts_with('\n'){part.start++;first_is_new=true}
			if exclusion==.following_line&&inserted.ends_with('\n'){part.end--;first_is_new=true}
			mut original:=?u32(none)
			if auto_mode.kind==.block{
				part_text:=(*inserted)[part.start..part.end]
				mut original_column:=indent_size_for_text(&part_text).len
				if !inserted.starts_with('\n')&&i<auto_mode.original_indent_columns.len{if column:=auto_mode.original_indent_columns[i]{original_column=column}}
				original=original_column
				if part_text.ends_with('\n'){part.end--}
			}
			entries<<AutoindentRequestEntry{range:AnchorRange{buffer.text.snapshot.anchor_before(new_start+part.start),buffer.text.snapshot.anchor_after(new_start+part.end)},old_row:if first_is_new{none}else{?u32(old_start.row)},indent_size:snapshot.language_indent_size_at(edit.range.start),original_indent_column:original,only_explicit_outdents:auto_mode.kind==.preserve_single_line&&old_start.row==old_end.row&&!inserted.contains('\n')}
		}
		if entries.len>0{buffer.autoindent_requests<<arc.new(AutoindentRequest{before_edit:snapshot,entries:entries,is_block_mode:auto_mode.kind==.block})}
	}
	buffer.end_transaction(mut cx)
	buffer.send_operation(Operation{kind:.buffer,text:operation},true,mut cx)
	return id
}
fn (mut buffer Buffer) did_edit(old_version &Version,was_dirty bool,source BufferEditSource,mut cx Context){
	buffer.was_changed()
	if buffer.text.snapshot.edits_since(&buffer.text.snapshot,old_version).len==0{return}
	buffer.pending_autoindent.clear();buffer.reparse(true,mut cx);cx.emit(BufferEvent{kind:.edited,source:source})
	dirty:=buffer.is_dirty()
	if was_dirty!=dirty{cx.emit(BufferEvent{kind:.dirty_changed})}
	if was_dirty&&!dirty{if file:=buffer.file(){if file.disk_state().exists()&&file.disk_state().mtime()!=buffer.saved_mtime_value{cx.emit(BufferEvent{kind:.reload_needed})}}}
	cx.notify()
}
pub fn (mut buffer Buffer) autoindent_ranges(ranges []OffsetRange,mut cx Context){
	snapshot:=buffer.snapshot();mut entries:=[]AutoindentRequestEntry{}
	for range in ranges{entries<<AutoindentRequestEntry{range:AnchorRange{snapshot.text.anchor_before(range.start),snapshot.text.anchor_after(range.end)},indent_size:snapshot.language_indent_size_at(range.start)}}
	buffer.autoindent_requests<<arc.new(AutoindentRequest{before_edit:snapshot,entries:entries,ignore_empty_lines:true})
	buffer.request_autoindent(u64(300),mut cx)
}
pub fn (mut buffer Buffer) insert_empty_line(input Point,space_above bool,space_below bool,mut cx Context) Point {
	mut position:=input
	buffer.start_transaction(&cx)
	buffer.insert_newline(position,mut cx)
	if position.column>0{position=Point{row:position.row+1}}
	if !buffer.text.snapshot.is_line_blank(position.row){buffer.insert_newline(position,mut cx)}
	if space_above&&position.row>0&&!buffer.text.snapshot.is_line_blank(position.row-1){buffer.insert_newline(position,mut cx);position.row++}
	if space_below&&(position.row==buffer.text.snapshot.max_point().row||!buffer.text.snapshot.is_line_blank(position.row+1)){buffer.insert_newline(position,mut cx)}
	buffer.end_transaction(mut cx)
	return position
}
fn (mut buffer Buffer) insert_newline(position Point,mut cx Context){offset:=buffer.text.snapshot.offset(position);buffer.edit([TextEdit{range:OffsetRange{offset,offset},text:'\n'}],AutoindentMode{kind:.each_line},mut cx)}
pub fn edit_for_indent_size_adjustment(row u32,current IndentSize,next IndentSize) ?PointEdit {
	if current.kind==next.kind{
		if next.len>current.len{return PointEdit{range:PointRange{Point{row:row},Point{row:row}},text:next.char().str().repeat(int(next.len-current.len))}}
		if next.len<current.len{return PointEdit{range:PointRange{Point{row:row},Point{row:row,column:current.len-next.len}}}}
		return none
	}
	return PointEdit{range:PointRange{Point{row:row},Point{row:row,column:current.len}},text:next.char().str().repeat(int(next.len))}
}
pub struct PointEdit implements IClone {
pub:
	range PointRange
	text string
}
pub struct DiffWork {
 old TextSnapshot
 new_text string
 adapters NativeAdapters
}
pub fn (buffer &Buffer) diff(new_text string,cx &Context) DiffWork {
 return DiffWork{old:buffer.text.snapshot.clone(),new_text:new_text,adapters:cx.adapters}
}
pub fn (work DiffWork) run() Diff {
 normalized:=work.adapters.normalize(&work.new_text)
 return Diff{base_version:work.old.version.clone(),line_ending:normalized.line_ending,edits:work.adapters.text_diff(work.old.bytes(),&normalized.text)}
}
pub struct WhitespaceWork {
 text TextSnapshot
 rows ?[]RowRange
}
pub fn (buffer &Buffer) remove_trailing_whitespace(rows ?&[]RowRange) WhitespaceWork {
 mut owned_rows:=?[]RowRange(none)
 if selected:=rows{owned_rows=selected.clone()}
 return WhitespaceWork{text:buffer.text.snapshot.clone(),rows:owned_rows}
}
pub fn (work WhitespaceWork) run() Diff {
 chunks:=[work.text.bytes().clone()]
 ranges:=if selected:=work.rows{trailing_whitespace_ranges(&chunks,&selected)}else{trailing_whitespace_ranges(&chunks,none)}
 mut edits:=[]TextEdit{}
 for range in ranges{edits<<TextEdit{range:range}}
 return Diff{base_version:work.text.version.clone(),line_ending:work.text.line_ending,edits:edits}
}
pub fn (buffer &Buffer) ensure_final_newline(rows ?&[]RowRange) Diff {
	text:=buffer.text.snapshot.bytes();len:=text.len
	mut edits:=[]TextEdit{}
	if len>0{
		if selected:=rows{
			point:=buffer.text.snapshot.max_point();mut included:=false
			for range in selected{if range.start<=point.row&&point.row<range.end{included=true;break}}
			if point.column>0&&included{edits<<TextEdit{range:OffsetRange{len,len},text:'\n'}}
		}else{
			mut end:=len
			for end>0&&(*text)[end-1] in [u8(9),10,11,12,13,32]{end--}
			if !(end==len-1&&(*text)[end..]=='\n'){edits<<TextEdit{range:OffsetRange{end,len},text:'\n'}}
		}
	}
	return Diff{base_version:buffer.text.snapshot.version.clone(),line_ending:buffer.text.snapshot.line_ending,edits:edits}
}
pub fn (mut buffer Buffer) apply_diff(diff Diff,mut cx Context) ?Timestamp {
	changes:=buffer.text.snapshot.edits_since(&buffer.text.snapshot,&diff.base_version)
	mut cursor:=0;mut delta:=0;mut adjusted:=[]TextEdit{}
	for i in 0..diff.edits.len{
		edit:=&diff.edits[i];mut conflict:=false
		for cursor<changes.len{
			change:=changes[cursor]
			if change.old.start>edit.range.end{break}
			if change.old.end<edit.range.start{delta+=change.new.len()-change.old.len();cursor++}else{conflict=true;break}
		}
		if !conflict{adjusted<<TextEdit{range:OffsetRange{edit.range.start+delta,edit.range.end+delta},text:edit.text.clone()}}
	}
	buffer.start_transaction(&cx);buffer.text.snapshot=buffer.text.snapshot.with_line_ending(diff.line_ending);buffer.edit(adjusted,none,mut cx);return buffer.end_transaction(mut cx)
}
