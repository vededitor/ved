// SPDX-License-Identifier: GPL-3.0-or-later
module editorclipboard

import sync.arc
import strings
import json2

pub struct Range {pub: start int end int}
pub struct Point {pub: row u32 column u32}
pub struct LineRange {pub: start u32 end u32}
pub struct Selection {
pub:
	start int
	end int
	reversed bool
}
fn (s Selection) head() int {return if s.reversed {s.start} else {s.end}}
fn (s Selection) is_empty() bool {return s.start==s.end}
pub struct ClipboardSelection implements IClone {
pub:
	len int
	is_entire_line bool
	first_line_indent u32
	file_path ?string @[json_null]
	line_range ?LineRange @[json_null]
}
// Owned file information for one projected selection. The host may resolve a
// file even when a range crossing excerpts cannot map to one underlying buffer.
pub struct FileRangeMetadata implements IClone {
pub:
	file_path ?string
	line_range ?LineRange
}
pub struct TextEntry implements IClone {pub: text string metadata ?[]ClipboardSelection}
pub struct ImageEntry implements IClone {pub: bytes []u8 extension string}
pub type Entry = ImageEntry | TextEntry
pub struct ClipboardItem {pub: entries []Entry}
pub struct Edit implements IClone {pub: range Range insert string}
pub struct EditBatch implements IClone {
pub:
	edits []Edit
	autoindent bool
	original_indent_columns []?u32
}
pub struct SnippetRequest implements IClone {pub: template string ranges []Range}
pub struct DiffRequest {pub: clipboard_text string}
pub enum Language { other markdown }
struct EditorLifetime {}

// Imported linkify and worktree services have explicit typed boundaries.
// Defaults report absence or an unavailable operation, never fake a disk write.
pub struct Services {
pub:
	id u64
	url_links fn (&string) []Range = missing_url_links
	path_exists fn (u64,&string) bool = no_path
	create_image fn (u64,&string,&[]u8) ! = missing_create_image
}
fn missing_url_links(_ &string) []Range {return []Range{}}
fn no_path(_ u64,_ &string) bool {return false}
fn missing_create_image(_ u64,_ &string,_ &[]u8) ! {return error('worktree image creation adapter is unavailable')}
fn default_language(_ int) Language {return .other}

pub struct Editor {
	lifetime arc.Arc[EditorLifetime] @[required]
pub mut:
	text string
	selections []Selection
	read_only bool
	line_mode bool
	buffer_id u64 = 1
	// Native callbacks borrow this editor; adapter_id identifies their context.
	adapter_id u64
	file_metadata fn (&Editor,Range) FileRangeMetadata = single_buffer_file_metadata
	display_line_end fn (&Editor,int) int = single_buffer_display_line_end
	next_display_line_start fn (&Editor,int) int = single_buffer_next_display_line_start
	source_buffer_id_at fn (&Editor,int) ?u64 = single_buffer_source_buffer_id
	auto_indent_at fn (&Editor,int) bool = single_buffer_auto_indent
	file_path ?string
	image_directory ?string
	file_range_available bool = true
	project_available bool
	worktree_available bool
	singleton bool = true
	auto_indent_on_paste bool = true
	active_edit_prediction bool
	show_edit_predictions_in_menu bool
	language_at fn (int) Language = default_language
	finalized_transactions int
	transactions int
	completion_trigger_in_words bool
	completion_input string
	last_batch EditBatch
	last_snippet ?SnippetRequest
}
pub fn new_editor(text string,selections []Selection) Editor {
	return Editor{lifetime:arc.new(EditorLifetime{}),text:text,selections:selections}
}
pub fn (e &'a Editor) contents['a]() &'a string {return &e.text}
fn (e &Editor) point(offset int) Point {
	mut row:=u32(0);mut column:=u32(0)
	for byte in e.text[..clip(offset,e.text.len)].bytes() {if byte==`\n` {row++;column=0} else {column++}}
	return Point{row,column}
}
fn clip(n int,len int) int {return if n<0 {0} else if n>len {len} else {n}}
fn (e &Editor) offset(point Point) int {
	mut row:=u32(0);mut start:=0
	for i,byte in e.text.bytes() {
		if row==point.row && byte==`\n` {return start+clip(int(point.column),i-start)}
		if byte==`\n` {row++;start=i+1}
	}
	if row==point.row {return start+clip(int(point.column),e.text.len-start)}
	return e.text.len
}
fn (e &Editor) line_len(row u32) u32 {
	start:=e.offset(Point{row,0})
	mut end:=start
	for end<e.text.len && e.text[end]!=`\n` {end++}
	return u32(end-start)
}
fn (e &Editor) indent(row u32) u32 {
	start:=e.offset(Point{row,0})
	mut end:=start
	for end<e.text.len && e.text[end] in [` `,`\t`] {end++}
	return u32(end-start)
}
fn single_buffer_file_metadata(e &Editor,range Range) FileRangeMetadata {
	mut path:=?string(none)
	if value:=e.file_path {path=value.clone()}
	start:=e.point(range.start)
	end:=e.point(range.end)
	rows:=if path!=none && e.file_range_available {?LineRange(LineRange{start.row,end.row})} else {?LineRange(none)}
	return FileRangeMetadata{file_path:path,line_range:rows}
}
fn single_buffer_display_line_end(e &Editor,offset int) int {
	row:=e.point(offset).row
	return e.offset(Point{row,e.line_len(row)})
}
fn single_buffer_next_display_line_start(e &Editor,offset int) int {
	return e.offset(Point{e.point(offset).row+1,0})
}
fn single_buffer_source_buffer_id(e &Editor,_ int) ?u64 {
	if e.buffer_id==0 {return none}
	return e.buffer_id
}
fn single_buffer_auto_indent(e &Editor,_ int) bool {return e.auto_indent_on_paste}
pub fn for_buffer(len int,entire bool,range Range,e &Editor) ClipboardSelection {
	start:=e.point(range.start)
	location:=if e.project_available {e.file_metadata(e,range)} else {FileRangeMetadata{}}
	// The source only records rows when project lookup resolved an absolute path.
	rows:=if location.file_path!=none {location.line_range} else {?LineRange(none)}
	return ClipboardSelection{len:len,is_entire_line:entire,first_line_indent:e.indent(start.row),file_path:location.file_path,line_range:rows}
}
fn (e &Editor) metadata_clone(metadata ?[]ClipboardSelection) ?[]ClipboardSelection {
	if data:=metadata {return data.clone()}
	return none
}
fn metadata_of(entry &TextEntry) ?[]ClipboardSelection {
	if metadata:=entry.metadata {return metadata.clone()}
	return none
}
fn translate_offset(offset int,edits &[]Edit,right_bias bool) int {
	mut delta:=0
	for edit in edits {
		if offset<edit.range.start {break}
		if offset<=edit.range.end {return edit.range.start+delta+if right_bias {edit.insert.len} else {0}}
		delta+=edit.insert.len-(edit.range.end-edit.range.start)
	}
	return offset+delta
}
fn (mut e Editor) apply_edits(edits []Edit,autoindent bool,original []?u32,collapse bool) {
	mut output:=strings.new_builder(e.text.len)
	mut cursor:=0
	for edit in edits {
		assert edit.range.start>=cursor && edit.range.end>=edit.range.start && edit.range.end<=e.text.len
		output.write_string(e.text[cursor..edit.range.start]);output.write_string(edit.insert)
		cursor=edit.range.end
	}
	output.write_string(e.text[cursor..])
	mut selected:=[]Selection{cap:e.selections.len}
	for selection in e.selections {
		if collapse {
			head:=translate_offset(selection.head(),&edits,true)
			selected<<Selection{start:head,end:head,reversed:selection.reversed}
		} else {
			selected<<Selection{start:translate_offset(selection.start,&edits,true),end:translate_offset(selection.end,&edits,true),reversed:selection.reversed}
		}
	}
	e.text=output.str();e.selections=normalized_selections(selected)
	// The native Buffer::edit adapter consumes these exact indentation settings.
	// This in-memory buffer applies raw text; syntax-aware indentation is external.
	e.last_batch=EditBatch{edits:edits,autoindent:autoindent,original_indent_columns:original}
}

pub fn is_standalone_url(text &string,services &Services) bool {
	links:=services.url_links(text)
	return links.len>0 && links[0].start==0 && links[0].end==text.len
}
pub fn edit_for_markdown_paste(e &Editor,range Range,to_insert &string,is_url bool,services &Services) Edit {
	if !is_url {return Edit{range:range,insert:to_insert.clone()}}
	old:=e.text[range.start..range.end]
	if range.start==range.end || is_standalone_url(&old,services) {return Edit{range:range,insert:to_insert.clone()}}
	return Edit{range:range,insert:'[${old}](${*to_insert})'}
}
pub fn (mut e Editor) do_paste(text &string,metadata ?[]ClipboardSelection,entire_lines bool,services &Services) {
	if e.read_only {return}
	e.finalized_transactions++;e.transactions++
	had_prediction:=e.active_edit_prediction
	mut edits:=[]Edit{}
	mut original:=[]?u32{}
	mut indent_mode:=text.len>0
	mut collapse:=true
	if selections:=metadata {
		collapse=false
		cursor_offset:=if e.selections.len>0 {e.selections[e.selections.len-1].head()} else {0}
		indent_mode=e.auto_indent_at(&e,cursor_offset)
		mut all_entire:=true
		for item in selections {if !item.is_entire_line {all_entire=false}}
		first_indent:=if selections.len>0 {?u32(selections[0].first_line_indent)} else {?u32(none)}
		matched:=selections.len==e.selections.len
		mut cursor:=0
		for ix,selection in e.selections {
			mut insert:=text.clone()
			mut entire:=all_entire
			mut indent:=first_indent
			if matched {
				item:=&selections[ix]
				end:=cursor+item.len
				assert cursor>=0 && end<=text.len
				insert=(*text)[cursor..end]
				entire=item.is_entire_line
				cursor=end+if entire {0} else {1}
				indent=?u32(item.first_line_indent + u32(0))
			}
			mut range:=Range{selection.start,selection.end}
			if selection.is_empty() && entire_lines && entire {
				start:=selection.start-int(e.point(selection.start).column)
				range=Range{start,start};edits<<Edit{range:range,insert:insert}
			} else if e.language_at(selection.head())==.markdown {
				edits<<edit_for_markdown_paste(&e,range,&insert,is_standalone_url(&insert,services),services)
			} else {edits<<Edit{range:range,insert:insert}}
			original<<indent
		}
	} else {
		clipboard_url:=is_standalone_url(text,services)
		lines:=text.split('\n')
		distribute:=e.selections.len>1 && lines.len==e.selections.len
		for ix,selection in e.selections {
			insert:=if distribute {lines[ix].clone()} else {text.clone()}
			range:=Range{selection.start,selection.end}
			if e.language_at(selection.head())==.markdown {edits<<edit_for_markdown_paste(&e,range,&insert,clipboard_url,services)}
			else {edits<<Edit{range:range,insert:insert}}
		}
	}
	e.apply_edits(edits,indent_mode,original,collapse)
	e.completion_trigger_in_words=e.show_edit_predictions_in_menu || !had_prediction
	e.completion_input=text.clone()
}

pub struct ImagePasteJob {
	lifetime arc.Weak[EditorLifetime] @[required]
pub:
	filename string
	path string
	bytes []u8
}
pub fn (job &ImagePasteJob) editor_alive() bool {
	if value:=job.lifetime.upgrade() {
		mut owner:=value
		owner.drop()
		return true
	}
	return false
}
pub fn (job ImagePasteJob) finish(mut editor Editor,services &Services) ! {
	services.create_image(services.id,&job.path,&job.bytes)!
	owner:=job.lifetime.upgrade() or {return error('editor was released before image insertion')}
	if !arc.ptr_eq(&owner,&editor.lifetime) {return error('image paste belongs to another editor')}
	editor.insert_image_snippet(&job.filename)
}
pub fn unused_image_path(directory &string,extension &string,services &Services) ?(string,string) {
	mut filename:='image.${*extension}'
	mut counter:=u32(1)
	for {
		if filename.contains('\x00') || filename.starts_with('/') {return none}
		candidate:=if directory.len==0 {filename.clone()} else {'${directory.trim_right('/')}/${filename}'}
		if !services.path_exists(services.id,&candidate) {return filename,candidate}
		filename='image_${counter}.${*extension}';counter++
	}
	return none
}
pub fn (mut e Editor) paste(item ?ClipboardItem,services &Services) ?ImagePasteJob {
	if clipboard:=item {return e.paste_item(&clipboard,services)}
	return none
}
pub fn (mut e Editor) paste_item(item &ClipboardItem,services &Services) ?ImagePasteJob {
	if e.read_only {return none}
	for entry in item.entries {
		if entry is ImageEntry {
			if entry.bytes.len==0 {continue}
			markdown:=e.selections.len>0 && e.language_at(e.selections[0].head())==.markdown
			if markdown && e.singleton && e.project_available && e.worktree_available && e.file_path!=none {
				if directory:=e.image_directory_snapshot() {
					if filename,path:=unused_image_path(&directory,&entry.extension,services) {
						return ImagePasteJob{lifetime:e.lifetime.downgrade(),filename:filename,path:path,bytes:entry.bytes.clone()}
					}
				}
			}
			break
		}
	}
	for entry in item.entries {
		if entry is TextEntry {e.do_paste(&entry.text,metadata_of(&entry),true,services);return none}
	}
	empty:='';e.do_paste(&empty,none,true,services)
	return none
}
fn (e &Editor) image_directory_snapshot() ?string {if directory:=e.image_directory {return directory.clone()};return none}
pub fn (mut e Editor) insert_image_snippet(filename &string) {
	mut ranges:=[]Range{cap:e.selections.len}
	for selection in e.selections {ranges<<Range{selection.start,selection.end}}
	// Snippet parsing/insertion is a sibling Editor operation. The owned request
	// retains both tab stops exactly; a host consumes it through take_snippet.
	e.last_snippet=SnippetRequest{template:'![$1](${*filename})$0',ranges:ranges}
}
pub fn (mut e Editor) take_snippet() ?SnippetRequest {result:=e.last_snippet;e.last_snippet=none;return result}

fn item_for_text(text string,metadata []ClipboardSelection) ClipboardItem {
	return ClipboardItem{entries:[Entry(TextEntry{text:text,metadata:metadata})]}
}
fn normalized_selections(selections []Selection) []Selection {
	mut result:=[]Selection{cap:selections.len}
	for selection in selections {
		if result.len>0 {
			previous:=result[result.len-1]
			// Native should_merge leaves adjacent nonempty ranges distinct, but
			// merges overlap, equal starts, and cursors on a shared boundary.
			overlap:=selection.start<previous.end || selection.start==previous.start
			cursor_boundary:=(selection.is_empty() || previous.is_empty()) && selection.start==previous.end
			if overlap || cursor_boundary {
				end:=if selection.end>previous.end {selection.end} else {previous.end}
				result[result.len-1]=Selection{start:previous.start,end:end,reversed:previous.reversed}
				continue
			}
		}
		result<<selection
	}
	return result
}
pub fn (mut e Editor) cut_common(cut_empty_line bool) ClipboardItem {
	mut result:=strings.new_builder(64)
	mut selections:=[]Selection{cap:e.selections.len}
	mut metadata:=[]ClipboardSelection{cap:e.selections.len}
	mut edits:=[]Edit{}
	mut first:=true;mut previous_entire:=false
	for selection in e.selections {
		entire:=(selection.is_empty() && cut_empty_line)||e.line_mode
		mut start:=selection.start;mut end:=selection.end
		if entire {
			start=e.offset(Point{e.point(start).row,0})
			if !(start!=end && e.point(end).column==0) {end=e.offset(Point{e.point(end).row+1,0})}
		}
		if !first && !previous_entire {result.write_u8(`\n`)}
		first=false;previous_entire=entire
		result.write_string(e.text[start..end])
		metadata<<for_buffer(end-start,entire,Range{start,end},&e)
		selections<<Selection{start:start,end:end,reversed:selection.reversed}
	}
	// Native select() coalesces expanded ranges before insert("") deletes them.
	// Clipboard text/metadata still describe every original selection.
	normalized:=normalized_selections(selections)
	for selection in normalized {edits<<Edit{range:Range{selection.start,selection.end}}}
	e.transactions++;e.selections=normalized
	e.apply_edits(edits,false,[]?u32{},true)
	return item_for_text(result.str(),metadata)
}
pub fn (mut e Editor) cut() ?ClipboardItem {if e.read_only {return none};return e.cut_common(true)}

pub struct KillRing implements IClone {
pub mut:
	text string
	metadata ?[]ClipboardSelection
	row u32
	column u32
	buffer_id u64
	can_append bool
}
pub struct ClipboardContext {pub mut: ring ?KillRing}
fn (cx &ClipboardContext) ring_snapshot() ?KillRing {if ring:=cx.ring {return ring.clone()};return none}
pub fn kill_ring_metadata_for_text(metadata []ClipboardSelection,text_len int) ?[]ClipboardSelection {
	if metadata.len==0 {return none}
	if metadata.len==1 {return metadata}
	return [ClipboardSelection{len:text_len,first_line_indent:metadata[0].first_line_indent}]
}
pub fn (mut e Editor) kill_ring_cut(mut cx ClipboardContext) {
	if e.read_only || e.selections.len==0 {return}
	first:=e.selections[0];point:=e.point(first.start)
	buffer_id:=e.source_buffer_id_at(&e,first.start) or {return}
	can_append:=e.selections.len==1 && first.is_empty()
	mut selections:=[]Selection{cap:e.selections.len}
	for s in e.selections {
		mut end:=s.end
		if s.is_empty() {end=e.display_line_end(&e,end)}
		if s.start==end {end=e.next_display_line_start(&e,end)}
		selections<<Selection{start:s.start,end:end,reversed:s.reversed}
	}
	// Native move_with normalizes the expanded display selections before the
	// clipboard capture. Keep the original selection count for can_append.
	e.selections=normalized_selections(selections)
	item:=e.cut_common(false)
	for entry in item.entries {
		if entry is TextEntry {
			mut text:=entry.text.clone();mut metadata:=metadata_of(&entry)
			if previous:=cx.ring_snapshot() {
				if can_append && previous.can_append && previous.buffer_id==buffer_id && previous.row==point.row && previous.column==point.column {
					mut entries:=[]ClipboardSelection{}
					if prior:=previous.metadata {entries<<prior.clone()}
					if current:=metadata {entries<<current.clone()}
					text=previous.text+text
					metadata=kill_ring_metadata_for_text(entries,text.len)
				}
			}
			cx.ring=KillRing{text:text,metadata:metadata,row:point.row,column:point.column,buffer_id:buffer_id,can_append:can_append}
			return
		}
	}
}
pub fn (mut e Editor) kill_ring_yank(mut cx ClipboardContext,services &Services) {
	mut ring:=cx.ring_snapshot() or {return}
	ring.can_append=false
	text:=ring.text.clone();metadata:=if entries:=ring.metadata {?[]ClipboardSelection(entries.clone())} else {?[]ClipboardSelection(none)}
	cx.ring=ring
	e.do_paste(&text,metadata,false,services)
}

pub fn (e &Editor) copy_and_trim() ClipboardItem {return e.do_copy(true)}
pub fn (e &Editor) copy() ClipboardItem {return e.do_copy(false)}
pub fn (e &Editor) diff_clipboard_with_selection(clipboard &ClipboardItem) ?DiffRequest {
	if e.selections.len==0 {return none}
	for entry in clipboard.entries {if entry is TextEntry {return DiffRequest{clipboard_text:entry.text.clone()}}}
	return none
}
pub fn (e &Editor) do_copy(strip_indents bool) ClipboardItem {
	mut text:=strings.new_builder(64)
	mut metadata:=[]ClipboardSelection{cap:e.selections.len}
	mut first:=true;mut previous_entire:=false
	max:=e.point(e.text.len)
	for selection in e.selections {
		mut start:=e.point(selection.start);mut end:=e.point(selection.end)
		entire:=selection.is_empty()||e.line_mode
		mut trailing_newline:=false
		if entire {
			start=Point{start.row,0}
			if end.row+1<=max.row {end=Point{end.row+1,0}}
			else {end=Point{end.row,e.line_len(end.row)};trailing_newline=true}
		}
		mut ranges:=[]Range{}
		if strip_indents && end.row>start.row {
			indent:=e.indent(start.row)
			if indent==0 || start.column>indent {ranges<<Range{e.offset(start),e.offset(end)}}
			else {
				ranges<<Range{e.offset(Point{start.row,indent}),e.offset(Point{start.row,e.line_len(start.row)})}
				for row in start.row+1..end.row+1 {
					len:=if row==end.row {end.column} else {e.line_len(row)}
					if len==0 {at:=e.offset(Point{row,0});ranges<<Range{at,at};continue}
					if e.indent(row)>=indent {ranges<<Range{e.offset(Point{row,indent}),e.offset(Point{row,len})}}
					else {ranges=[]Range{len:1,init:Range{e.offset(start),e.offset(end)}};break}
				}
			}
		} else {ranges<<Range{e.offset(start),e.offset(end)}}
		multiline:=ranges.len>1;mut len:=0
		for range in ranges {
			if first {first=false}
			else if multiline||!previous_entire {text.write_u8(`\n`);if multiline {len++}}
			text.write_string(e.text[range.start..range.end]);len+=range.end-range.start
			if trailing_newline {text.write_u8(`\n`);len++}
		}
		previous_entire=entire && !multiline
		metadata<<for_buffer(len,entire,Range{e.offset(start),e.offset(end)},e)
	}
	return item_for_text(text.str(),metadata)
}

pub fn metadata_json(metadata &[]ClipboardSelection) string {return json2.encode(*metadata)}
struct MetadataLineRange {
	start u32 @[required]
	end u32 @[required]
}
struct ClipboardSelectionWire {
	len int @[required]
	is_entire_line bool @[required]
	first_line_indent u32 @[required]
	file_path ?string
	line_range ?MetadataLineRange
}
pub fn metadata_from_json(text &string) ?[]ClipboardSelection {
	entries:=json2.decode[[]ClipboardSelectionWire](*text,strict:true) or {return none}
	mut result:=[]ClipboardSelection{cap:entries.len}
	for entry in entries {
		if entry.len<0 {return none}
		mut rows:=?LineRange(none)
		if range:=entry.line_range {rows=LineRange{range.start,range.end}}
		result<<ClipboardSelection{len:entry.len,is_entire_line:entry.is_entire_line,first_line_indent:entry.first_line_indent,file_path:entry.file_path,line_range:rows}
	}
	return result
}
