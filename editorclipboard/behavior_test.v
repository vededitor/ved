module editorclipboard

fn text_entry(item ClipboardItem) TextEntry {
	for entry in item.entries {if entry is TextEntry {return entry}}
	panic('missing text entry')
}
fn markdown_language_for_test(_ int) Language {return .markdown}
fn links_for_test(text &string) []Range {
	if text.starts_with('https://') && !text.contains(' ') && !text.contains('\n') {
		return [Range{0,text.len}]
	}
	if text.starts_with('prefix https://') {return [Range{7,text.len}]}
	return []Range{}
}
fn occupied_images(_ u64,path &string) bool {return path.ends_with('/image.png') || path.ends_with('/image_1.png')}
fn create_image_for_test(_ u64,path &string,bytes &[]u8) ! {
	assert *path=='assets/image_2.png'
	assert *bytes==[u8(1),2,3]
}
fn failed_image(_ u64,_ &string,_ &[]u8) ! {return error('disk unavailable')}

fn test_selection_metadata_and_json_roundtrip() {
	mut e:=new_editor('  a\n\tb'.to_owned(),[Selection{start:2,end:5}])
	e.file_path='/project/a.md'.to_owned();e.project_available=true
	source_metadata:=for_buffer(3,false,Range{2,5},&e)
	assert source_metadata.first_line_indent==2
	assert source_metadata.file_path or {panic('path')}=='/project/a.md'
	assert source_metadata.line_range or {panic('range')}==LineRange{0,1}
	values:=[source_metadata]
	encoded:=metadata_json(&values)
	decoded:=metadata_from_json(&encoded) or {panic('json')}
	assert decoded.len==1 && decoded[0].len==3
	assert decoded[0].line_range or {panic('rows')}==LineRange{0,1}
	e.project_available=false
	without_path:=for_buffer(0,true,Range{0,0},&e)
	assert without_path.file_path==none && without_path.line_range==none
	legacy:='[{"len":2,"is_entire_line":false,"first_line_indent":1}]'
	assert metadata_from_json(&legacy) or {panic('legacy')}[0].file_path==none
	for bad in ['[{}]','[{"len":-1,"is_entire_line":false,"first_line_indent":0}]','[{"len":2,"is_entire_line":null,"first_line_indent":0}]','[{"len":2,"is_entire_line":false,"first_line_indent":0,"line_range":{"start":0}}]','[{"len":"2","is_entire_line":false,"first_line_indent":0}]'] {
		assert metadata_from_json(&bad)==none
	}
}

fn test_paste_distributes_external_lines_and_tracks_completion() {
	mut e:=new_editor('aa bb'.to_owned(),[Selection{start:0,end:2},Selection{start:3,end:5}])
	e.active_edit_prediction=true;e.auto_indent_on_paste=false
	text:='X\nY'
	e.do_paste(&text,none,true,&Services{})
	assert e.text=='X Y'
	assert e.selections==[Selection{start:1,end:1},Selection{start:3,end:3}]
	assert e.last_batch.autoindent
	assert e.last_batch.original_indent_columns.len==0
	assert !e.completion_trigger_in_words && e.completion_input==text
	assert e.finalized_transactions==1 && e.transactions==1
	e.show_edit_predictions_in_menu=true
	empty:='';e.do_paste(&empty,none,true,&Services{})
	assert !e.last_batch.autoindent && e.completion_trigger_in_words
	e.read_only=true
	e.do_paste(&text,none,true,&Services{})
	assert e.transactions==2 && e.text=='X Y'
}

fn test_paste_full_lines_matching_and_mismatched_metadata() {
	mut e:=new_editor('one\ntwo'.to_owned(),[Selection{start:1,end:1},Selection{start:5,end:5}])
	text:='A\nB'
	e.do_paste(&text,[ClipboardSelection{len:2,is_entire_line:true,first_line_indent:4},ClipboardSelection{len:1,first_line_indent:2}],true,&Services{})
	assert e.text=='A\none\ntBwo'
	assert e.last_batch.original_indent_columns==[?u32(4),?u32(2)]
	assert e.last_batch.edits[0].range==Range{0,0}
	mut mismatch:=new_editor('one\ntwo'.to_owned(),[Selection{start:1,end:1},Selection{start:5,end:5}])
	mismatch.auto_indent_on_paste=false
	line:='X\n'
	mismatch.do_paste(&line,[ClipboardSelection{len:2,is_entire_line:true,first_line_indent:3}],true,&Services{})
	assert mismatch.text=='X\none\nX\ntwo'
	assert !mismatch.last_batch.autoindent
	assert mismatch.last_batch.original_indent_columns==[?u32(3),?u32(3)]
	mut yank:=new_editor('one'.to_owned(),[Selection{start:1,end:1}])
	yank.do_paste(&line,[ClipboardSelection{len:2,is_entire_line:true}],false,&Services{})
	assert yank.text=='oX\nne'
}

fn test_markdown_url_paste_and_link_boundaries() {
	services:=Services{url_links:links_for_test}
	mut e:=new_editor('label'.to_owned(),[Selection{start:0,end:5}]);e.language_at=markdown_language_for_test
	url:='https://example.org'
	e.do_paste(&url,none,true,&services)
	assert e.text=='[label](https://example.org)'
	mut existing:=new_editor('https://old.example'.to_owned(),[Selection{start:0,end:19}]);existing.language_at=markdown_language_for_test
	existing.do_paste(&url,none,true,&services)
	assert existing.text==url
	assert is_standalone_url(&url,&services)
	prefix:='prefix https://example.org';assert !is_standalone_url(&prefix,&services)
	message:='editor: Fix a bug';assert !is_standalone_url(&message,&services)
}

fn test_cut_full_line_and_mixed_selection_separators() {
	mut e:=new_editor('aa\nbb\ncc'.to_owned(),[Selection{start:1,end:1}])
	item:=e.cut() or {panic('cut')};entry:=text_entry(item)
	assert entry.text=='aa\n' && e.text=='bb\ncc'
	metadata:=entry.metadata or {panic('metadata')}
	assert metadata[0].is_entire_line && metadata[0].len==3
	mut mixed:=new_editor('abc\ndef\nghi'.to_owned(),[Selection{start:0,end:1},Selection{start:5,end:5},Selection{start:9,end:10}])
	result:=text_entry(mixed.cut_common(true))
	assert result.text=='a\ndef\nh'
	assert mixed.text=='bc\ngi'
	mixed.read_only=true;assert mixed.cut()==none
	mut line_mode:=new_editor('aa\nbb\ncc'.to_owned(),[Selection{start:1,end:3}]);line_mode.line_mode=true
	assert text_entry(line_mode.cut_common(true)).text=='aa\n'
	mut same_line:=new_editor('abc\ndef'.to_owned(),[Selection{start:1,end:1},Selection{start:2,end:2}])
	duplicated:=text_entry(same_line.cut() or {panic('cut')})
	assert duplicated.text=='abc\nabc\n' && same_line.text=='def'
	assert same_line.selections==[Selection{start:0,end:0}]
	assert (duplicated.metadata or {panic('metadata')}).len==2
}

fn test_copy_last_line_and_trim_fallback() {
	e:=new_editor('last'.to_owned(),[Selection{start:2,end:2}])
	entry:=text_entry(e.copy())
	assert entry.text=='last\n'
	data:=entry.metadata or {panic('metadata')};assert data[0].len==5 && data[0].is_entire_line
	trim:=new_editor('  one\n    two'.to_owned(),[Selection{start:0,end:13}])
	trimmed:=text_entry(trim.copy_and_trim())
	assert trimmed.text=='one\n  two'
	trim_data:=trimmed.metadata or {panic('metadata')};assert trim_data[0].len==9
	fallback:=new_editor('  one\n two'.to_owned(),[Selection{start:0,end:10}])
	assert text_entry(fallback.copy_and_trim()).text=='  one\n two'
	blank:=new_editor('  one\n\n  two'.to_owned(),[Selection{start:0,end:12}])
	assert text_entry(blank.copy_and_trim()).text=='one\n\ntwo'
	assert trim.text=='  one\n    two'
}

fn test_kill_ring_append_yank_and_metadata_collapse() {
	mut e:=new_editor('abc\ndef'.to_owned(),[Selection{start:0,end:0}])
	mut cx:=ClipboardContext{}
	e.kill_ring_cut(mut cx)
	assert e.text=='\ndef';assert cx.ring_snapshot() or {panic('ring')}.text=='abc'
	e.kill_ring_cut(mut cx)
	assert e.text=='def'
	joined:=cx.ring_snapshot() or {panic('ring')}
	assert joined.text=='abc\n' && joined.can_append
	metadata:=joined.metadata or {panic('metadata')}
	assert metadata.len==1 && metadata[0].len==4 && !metadata[0].is_entire_line
	assert metadata[0].file_path==none && metadata[0].line_range==none
	e.kill_ring_yank(mut cx,&Services{})
	assert e.text=='abc\ndef'
	assert !(cx.ring_snapshot() or {panic('ring')}).can_append
	assert kill_ring_metadata_for_text([]ClipboardSelection{},0)==none
	one:=kill_ring_metadata_for_text([ClipboardSelection{len:2,is_entire_line:true}],5) or {panic('one')}
	assert one[0].len==2 && one[0].is_entire_line
}

fn image_editor() Editor {
	mut e:=new_editor('text'.to_owned(),[Selection{start:0,end:4}])
	e.language_at=markdown_language_for_test;e.project_available=true;e.worktree_available=true
	e.file_path='/project/assets/a.md'.to_owned();e.image_directory='assets'.to_owned()
	return e
}
fn image_clipboard() ClipboardItem {
	return ClipboardItem{entries:[Entry(ImageEntry{bytes:[u8(1),2,3],extension:'png'.to_owned()}),Entry(TextEntry{text:'fallback'.to_owned()})]}
}
fn test_image_precedence_filename_collision_and_owned_bytes() {
	services:=Services{path_exists:occupied_images,create_image:create_image_for_test}
	mut e:=image_editor()
	item:=image_clipboard()
	job:=e.paste_item(&item,&services) or {panic('job')}
	assert job.editor_alive() && job.filename=='image_2.png'
	assert e.text=='text' && e.transactions==0
	job.finish(mut e,&services)!
	snippet:=e.take_snippet() or {panic('snippet')}
	assert snippet.template=='![$1](image_2.png)$0' && snippet.ranges==[Range{0,4}]
	assert e.take_snippet()==none
	assert e.image_directory_snapshot() or {panic('directory')}=='assets'
	mut plain:=new_editor('text'.to_owned(),[Selection{start:0,end:4}])
	assert plain.paste_item(&item,&services)==none
	assert plain.text=='fallback'
}
fn orphaned_job() ImagePasteJob {
	mut e:=image_editor();item:=image_clipboard()
	return e.paste_item(&item,&Services{path_exists:occupied_images}) or {panic('job')}
}
fn orphaned_job_after_probe() ImagePasteJob {
	mut e:=image_editor();item:=image_clipboard()
	job:=e.paste_item(&item,&Services{path_exists:occupied_images}) or {panic('job')}
	assert job.editor_alive()
	return job
}
fn test_image_errors_and_weak_editor_expiry() {
	orphan:=orphaned_job();assert !orphan.editor_alive()
	probed:=orphaned_job_after_probe();assert !probed.editor_alive()
	mut replacement:=image_editor()
	services:=Services{path_exists:occupied_images,create_image:create_image_for_test}
	if _:=orphan.finish(mut replacement,&services) {assert false} else {assert err.msg().contains('released')}
	assert replacement.last_snippet==none
	mut e:=image_editor();item:=image_clipboard()
	job:=e.paste_item(&item,&services) or {panic('job')}
	if _:=job.finish(mut e,&Services{create_image:failed_image}) {assert false} else {assert err.msg()=='disk unavailable'}
	assert e.last_snippet==none
	job2:=e.paste_item(&item,&services) or {panic('job')}
	if _:=job2.finish(mut replacement,&services) {assert false} else {assert err.msg().contains('another editor')}
}

fn test_clipboard_text_diff_and_readonly_image_guards() {
	mut e:=image_editor();e.read_only=true;item:=image_clipboard()
	assert e.paste_item(&item,&Services{})==none && e.transactions==0
	diff:=e.diff_clipboard_with_selection(&item) or {panic('diff')}
	assert diff.clipboard_text=='fallback'
	empty:=new_editor(''.to_owned(),[]Selection{})
	assert empty.diff_clipboard_with_selection(&item)==none
	no_text:=ClipboardItem{entries:[Entry(ImageEntry{bytes:[u8(1)],extension:'png'})]}
	assert e.diff_clipboard_with_selection(&no_text)==none
}

fn excerpt_metadata_for_test(e &Editor,range Range) FileRangeMetadata {
	assert e.adapter_id==71 && e.project_available
	start:=e.point(range.start)
	end:=e.point(range.end)
	if range.start<6 {
		rows:=if range.end<=6 {?LineRange(LineRange{start.row+10,end.row+10})} else {?LineRange(none)}
		return FileRangeMetadata{file_path:'/project/first_${e.adapter_id}.v',line_range:rows}
	}
	return FileRangeMetadata{file_path:'/project/second_${e.adapter_id}.v',line_range:LineRange{start.row-2+200,end.row-2+200}}
}
fn copied_excerpt_item() ClipboardItem {
	mut e:=new_editor('a1\na2\nb1\nb2'.to_owned(),[Selection{start:0,end:2},Selection{start:9,end:11}])
	e.adapter_id=71;e.project_available=true;e.singleton=false
	e.file_path='/wrong-global-file.v'.to_owned()
	e.file_metadata=excerpt_metadata_for_test
	return e.copy()
}
fn test_clipboard_metadata_projects_each_excerpt_and_owns_paths() {
	entry:=text_entry(copied_excerpt_item())
	assert entry.text=='a1\nb2'
	metadata:=entry.metadata or {panic('metadata')}
	assert metadata.len==2
	assert metadata[0].file_path or {panic('first path')}=='/project/first_71.v'
	assert metadata[0].line_range or {panic('first rows')}==LineRange{10,10}
	assert metadata[1].file_path or {panic('second path')}=='/project/second_71.v'
	assert metadata[1].line_range or {panic('second rows')}==LineRange{201,201}
	mut e:=new_editor('a1\na2\nb1\nb2'.to_owned(),[Selection{start:3,end:9}])
	e.adapter_id=71;e.project_available=true;e.file_metadata=excerpt_metadata_for_test
	crossing:=for_buffer(6,false,Range{3,9},&e)
	assert crossing.file_path or {panic('crossing file')}=='/project/first_71.v'
	assert crossing.line_range==none
	e.project_available=false
	unmapped:=for_buffer(6,false,Range{3,9},&e)
	assert unmapped.file_path==none && unmapped.line_range==none
}

fn wrapped_line_end_for_test(e &Editor,offset int) int {
	assert e.adapter_id==81 && offset in [1,2,3]
	return 3
}
fn wrapped_next_start_for_test(e &Editor,offset int) int {
	assert e.adapter_id==81 && offset==3
	return 4
}
fn test_kill_ring_uses_display_boundaries_before_editing() {
	mut e:=new_editor('abcdef\nrest'.to_owned(),[Selection{start:1,end:1}])
	e.adapter_id=81;e.display_line_end=wrapped_line_end_for_test;e.next_display_line_start=wrapped_next_start_for_test
	mut cx:=ClipboardContext{}
	e.kill_ring_cut(mut cx)
	assert e.text=='adef\nrest'
	assert (cx.ring_snapshot() or {panic('ring')}).text=='bc'
	assert e.last_batch.edits[0].range==Range{1,3}
	mut end:=new_editor('abc\nrest'.to_owned(),[Selection{start:3,end:3}])
	end.adapter_id=81;end.display_line_end=wrapped_line_end_for_test;end.next_display_line_start=wrapped_next_start_for_test
	end.kill_ring_cut(mut cx)
	assert end.text=='abcrest'
	assert (cx.ring_snapshot() or {panic('ring')}).text=='\n'
	mut overlapping:=new_editor('abcdef\nrest'.to_owned(),[Selection{start:1,end:1},Selection{start:2,end:2}])
	overlapping.adapter_id=81;overlapping.display_line_end=wrapped_line_end_for_test
	overlapping.kill_ring_cut(mut cx)
	assert overlapping.text=='adef\nrest'
	merged:=cx.ring_snapshot() or {panic('ring')}
	assert merged.text=='bc' && !merged.can_append
	assert (merged.metadata or {panic('metadata')}).len==1
	mut adjacent:=new_editor('abc'.to_owned(),[Selection{start:0,end:1},Selection{start:1,end:2}])
	adjacent.kill_ring_cut(mut cx)
	assert adjacent.text=='c' && adjacent.selections==[Selection{start:0,end:0}]
	separate:=cx.ring_snapshot() or {panic('ring')}
	assert separate.text=='a\nb' && !separate.can_append
	assert (separate.metadata or {panic('metadata')}).len==2
}

fn excerpt_buffer_id_for_test(e &Editor,offset int) ?u64 {
	assert offset==0
	return 1000+e.adapter_id
}
fn missing_buffer_id_for_test(_ &Editor,_ int) ?u64 {return none}
fn test_kill_ring_source_buffer_identity_prevents_cross_excerpt_append() {
	mut first:=new_editor('first'.to_owned(),[Selection{start:0,end:0}])
	first.adapter_id=91;first.source_buffer_id_at=excerpt_buffer_id_for_test
	mut cx:=ClipboardContext{}
	first.kill_ring_cut(mut cx)
	assert (cx.ring_snapshot() or {panic('ring')}).buffer_id==1091
	mut second:=new_editor('second'.to_owned(),[Selection{start:0,end:0}])
	second.adapter_id=92;second.source_buffer_id_at=excerpt_buffer_id_for_test
	assert first.buffer_id==second.buffer_id
	second.kill_ring_cut(mut cx)
	current:=cx.ring_snapshot() or {panic('ring')}
	assert current.text=='second' && current.buffer_id==1092
	mut projected:=new_editor('third'.to_owned(),[Selection{start:0,end:0}])
	projected.buffer_id=0;projected.adapter_id=93;projected.source_buffer_id_at=excerpt_buffer_id_for_test
	projected.kill_ring_cut(mut cx)
	assert projected.text=='' && (cx.ring_snapshot() or {panic('ring')}).buffer_id==1093
	mut unavailable:=new_editor('retained'.to_owned(),[Selection{start:0,end:0}])
	unavailable.source_buffer_id_at=missing_buffer_id_for_test
	unavailable.kill_ring_cut(mut cx)
	assert unavailable.text=='retained' && unavailable.transactions==0
	assert (cx.ring_snapshot() or {panic('ring')}).text=='third'
}

fn auto_indent_for_last_cursor(e &Editor,offset int) bool {
	assert e.adapter_id==101 && offset==3
	return false
}
fn unexpected_auto_indent_lookup(_ &Editor,_ int) bool {panic('external paste must not read auto-indent preference')}
fn test_metadata_paste_resolves_auto_indent_at_last_selection_head() {
	mut e:=new_editor('ab cd'.to_owned(),[Selection{start:0,end:1},Selection{start:3,end:5,reversed:true}])
	e.adapter_id=101;e.auto_indent_at=auto_indent_for_last_cursor
	text:='X\nY'
	e.do_paste(&text,[ClipboardSelection{len:1},ClipboardSelection{len:1}],true,&Services{})
	assert e.text=='Xb Y' && !e.last_batch.autoindent
	assert e.auto_indent_on_paste
	mut external:=new_editor(''.to_owned(),[Selection{start:0,end:0}])
	external.auto_indent_on_paste=false;external.auto_indent_at=unexpected_auto_indent_lookup
	plain:='external'
	external.do_paste(&plain,none,true,&Services{})
	assert external.text=='external' && external.last_batch.autoindent
}
