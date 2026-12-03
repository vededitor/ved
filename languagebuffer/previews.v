// SPDX-License-Identifier: GPL-3.0-or-later
module languagebuffer

import sync.arc

pub fn (text &HighlightedText) to_styled_text(default_style Style) StyledText{return StyledText{text:text.text.clone(),default_style:default_style,highlights:text.highlights.clone()}}
pub fn (text HighlightedText) first_line_preview() (HighlightedText,bool){
	end:=text.text.index('\n') or{text.text.len};mut start:=0
	for ch in text.text[..end].runes(){if !rust_is_whitespace(ch){break};start+=ch.str().len}
	if text.highlights.len>0{start=min(start,text.highlights[0].range.start)}
	mut highlights:=[]StyledRange{}
	for span in text.highlights{if span.range.end<=start{continue};if span.range.start>=end{break};range:=OffsetRange{max(0,span.range.start-start),max(0,min(span.range.end,end)-start)};if range.len()>0{highlights<<StyledRange{range:range,style:span.style}}}
	return HighlightedText{text:text.text[start..end].clone(),highlights:highlights},text.text.len>end
}
pub fn (builder HighlightedTextBuilder) build() HighlightedText{return HighlightedText{text:builder.text,highlights:builder.highlights}}
pub fn (mut builder HighlightedTextBuilder) push_styled(value &string,style Style){start:=builder.text.len;builder.text+=*value;if builder.text.len>start{builder.highlights<<StyledRange{range:OffsetRange{start,builder.text.len},style:style}}}
pub fn (mut builder HighlightedTextBuilder) push_plain(value &string){builder.text+=*value}
fn overlay_style(base Style, over Style) Style { return Style{foreground: if over.foreground != none { over.foreground } else { base.foreground }, background: if over.background != none { over.background } else { base.background }, bold: if over.bold != none { over.bold } else { base.bold }, italic: if over.italic != none { over.italic } else { base.italic }, underline: if over.underline != none { over.underline } else { base.underline }} }
fn highlighted_chunks['a](range OffsetRange,text &'a TextSnapshot,syntax &SyntaxSnapshot) InternalBufferChunks['a]{return new_buffer_chunks(text,range,capture_highlights(text,syntax,range),true,false,none)}
pub fn (mut builder HighlightedTextBuilder) add_text_from_buffer_range(range OffsetRange,text &TextSnapshot,syntax &SyntaxSnapshot,override ?Style,theme &Theme){
	mut chunks:=highlighted_chunks(range,text,syntax)
	for{chunk:=chunks.next() or{break};start:=builder.text.len;builder.text+=*chunk.text;mut style:=?Style(none)
		if id:=chunk.syntax_highlight_id{if base:=theme.syntax[id]{style=if over:=override{overlay_style(base,over)}else{base}}}
		if style==none{style=override}
		if chosen:=style{builder.highlights<<StyledRange{range:OffsetRange{start,builder.text.len},style:chosen}}
	}
}
pub fn unchanged_preview(snapshot &BufferSnapshot) EditPreview{return EditPreview{old_snapshot:snapshot.text.clone(),applied_edits_snapshot:snapshot.text.clone(),syntax_snapshot:snapshot.syntax.clone(),adapters:snapshot.adapters}}
pub fn (preview &EditPreview) as_unified_diff(file ?FileHandle,edits &[]AnchorEdit) ?string{
	if edits.len==0{return none}
	first:=(*edits)[0].range;last:=(*edits)[edits.len-1].range
	start_point:=first.start.to_point(&preview.old_snapshot);old_end:=last.end.to_point(&preview.old_snapshot);right:=Anchor{...last.end,bias:.right};new_end:=right.to_point(&preview.applied_edits_snapshot)
	start:=Point{row:if start_point.row>3{start_point.row-3}else{u32(0)}}
	old_range:=PointRange{start,Point{row:old_end.row+4}.min(preview.old_snapshot.max_point())}.to_offset(&preview.old_snapshot)
	new_range:=PointRange{start,Point{row:new_end.row+4}.min(preview.applied_edits_snapshot.max_point())}.to_offset(&preview.applied_edits_snapshot)
	body:=preview.adapters.unified_diff(preview.old_snapshot.view(old_range),preview.applied_edits_snapshot.view(new_range),start.row,start.row)
	if value:=file{path:=value.path();return '--- a/${*path}\n+++ b/${*path}\n${body}'}
	return body
}
pub fn (preview &EditPreview) compute_visible_range(edits &[]AnchorEdit) ?PointRange {
	if edits.len==0{return none}
	first:=Anchor{...(*edits)[0].range.start,bias:.left};last:=Anchor{...(*edits)[edits.len-1].range.end,bias:.right}
	start:=first.to_point(&preview.applied_edits_snapshot);end:=last.to_point(&preview.applied_edits_snapshot)
	return PointRange{Point{row:start.row},Point{row:end.row,column:preview.applied_edits_snapshot.line_len(end.row)}}
}
pub fn (preview &EditPreview) highlight_edits(current &BufferSnapshot,edits &[]AnchorEdit,include_deletions bool,theme &Theme) HighlightedText{
	visible:=preview.compute_visible_range(edits) or{return HighlightedText{}}
	span:=visible.to_offset(&preview.applied_edits_snapshot);mut offset:=span.start;mut builder:=HighlightedTextBuilder{}
	for i in 0..edits.len{edit:=&(*edits)[i];right:=Anchor{...edit.range.end,bias:.right};end:=right.to_offset(&preview.applied_edits_snapshot);start:=end-edit.text.len
		if offset<start{builder.add_text_from_buffer_range(OffsetRange{offset,start},&preview.applied_edits_snapshot,&preview.syntax_snapshot,none,theme)}
		old:=edit.range.to_offset(&current.text)
		if include_deletions&&old.len()>0{builder.add_text_from_buffer_range(old,&current.text,&current.syntax,theme.deletion,theme)}
		if edit.text.len>0{builder.add_text_from_buffer_range(OffsetRange{start,end},&preview.applied_edits_snapshot,&preview.syntax_snapshot,theme.insertion,theme)}
		offset=end
	}
	builder.add_text_from_buffer_range(OffsetRange{offset,span.end},&preview.applied_edits_snapshot,&preview.syntax_snapshot,none,theme)
	return builder.build()
}
pub fn (preview &EditPreview) build_result_buffer(id u64,mut cx Context) !Buffer{
	mut buffer:=local_normalized(preview.applied_edits_snapshot.bytes().clone(),preview.applied_edits_snapshot.line_ending,id,mut cx)!
	if preview.syntax_snapshot.layers.len>0{buffer.set_language_async(preview.syntax_snapshot.layers[0].language.clone(),mut cx)}
	return buffer
}
pub fn (preview &'a EditPreview) result_text_snapshot['a]() &'a TextSnapshot{return &preview.applied_edits_snapshot}
pub fn (preview &'a EditPreview) result_syntax_snapshot['a]() &'a SyntaxSnapshot{return &preview.syntax_snapshot}
pub fn (preview &EditPreview) anchor_to_offset_in_result(anchor Anchor) int{return Anchor{...anchor,bias:.right}.to_offset(&preview.applied_edits_snapshot)}

pub struct PreviewWork {
	old TextSnapshot
	branch TextState
	syntax SyntaxSnapshot
	language ?Language
	registry ?LanguageRegistry
	file ?FileHandle
	edits []AnchorEdit
	adapters NativeAdapters
}
pub fn (buffer &Buffer) preview_edits(edits []AnchorEdit,cx &Context) !PreviewWork{return PreviewWork{old:buffer.text.snapshot.clone(),branch:cx.adapters.text.branch(&buffer.text)!,syntax:buffer.syntax.clone(),language:buffer.language(),registry:buffer.language_registry(),file:buffer.file(),edits:edits,adapters:cx.adapters}}
pub fn (work PreviewWork) run() !EditPreview{
	language_owner:=work.language_owner();registry_owner:=work.registry_owner();file_owner:=work.file_owner()
	mut branch:=work.branch;mut syntax:=work.syntax
	if work.edits.len>0{
		if language:=clone_optional_language(&language_owner){parsed:=work.adapters.snapshot.parse(ParseInput{text:work.old.clone(),syntax:syntax.clone(),language:language.clone(),registry:clone_optional_registry(&registry_owner),file:clone_optional_file(&file_owner)})!;if !parsed.complete{return error('languagebuffer: preview pre-edit parse incomplete')};syntax=parsed.syntax}
		mut edits:=[]TextEdit{};for i in 0..work.edits.len{edit:=&work.edits[i];edits<<TextEdit{range:edit.range.to_offset(&work.old),text:edit.text.clone()}}
		work.adapters.text.edit(mut branch,edits)!
		syntax=work.adapters.snapshot.interpolate(&syntax,&branch.snapshot)
		if language:=clone_optional_language(&language_owner){parsed:=work.adapters.snapshot.parse(ParseInput{text:branch.snapshot.clone(),syntax:syntax.clone(),language:language.clone(),registry:clone_optional_registry(&registry_owner),file:clone_optional_file(&file_owner)})!;if !parsed.complete{return error('languagebuffer: preview post-edit parse incomplete')};syntax=parsed.syntax}
	}
	return EditPreview{old_snapshot:work.old,applied_edits_snapshot:branch.snapshot,syntax_snapshot:syntax,adapters:work.adapters.snapshot}
}
pub struct SnapshotEditWork {
	snapshot BufferSnapshot
	edited EditedTextSnapshot
	registry ?LanguageRegistry
	adapters SnapshotAdapters
}
pub fn (mut buffer Buffer) snapshot_with_edits(edits []TextEdit,cx &Context) !SnapshotEditWork{return SnapshotEditWork{snapshot:buffer.snapshot(),edited:cx.adapters.text.edited_snapshot(&buffer.text,edits)!,registry:buffer.language_registry(),adapters:buffer.adapters}}
pub fn (work SnapshotEditWork) run() !EditedBufferSnapshot{
	mut syntax:=work.snapshot.syntax.clone()
	if language:=work.snapshot.language(){parsed:=work.adapters.parse(ParseInput{text:work.snapshot.text.clone(),syntax:syntax.clone(),language:language.clone(),registry:work.registry_owner(),file:work.snapshot.file()})!;if !parsed.complete{return error('languagebuffer: edited snapshot pre-parse incomplete')};syntax=parsed.syntax}
	syntax=work.adapters.interpolate(&syntax,&work.edited.snapshot)
	if language:=work.snapshot.language(){parsed:=work.adapters.parse(ParseInput{text:work.edited.snapshot.clone(),syntax:syntax.clone(),language:language.clone(),registry:work.registry_owner(),file:work.snapshot.file()})!;if !parsed.complete{return error('languagebuffer: edited snapshot post-parse incomplete')};syntax=parsed.syntax}
	cache:=new_tree_sitter_data(&work.edited.snapshot,&work.adapters)
	return EditedBufferSnapshot{text:work.edited.clone(),snapshot_value:BufferSnapshot{...work.snapshot,text:work.edited.snapshot.clone(),syntax:syntax,tree_sitter_data:arc.new(cache)}}
}
pub fn (mut buffer Buffer) fast_forward(edited EditedBufferSnapshot,mut cx Context){
	base:=edited.text.base_version.clone();did_edit:=edited.text.did_edit
	cx.adapters.text.fast_forward(mut buffer.text,edited.text) or{panic(err)}
	if language_equal(edited.snapshot_value.language(),buffer.language()){
		buffer.parse_task.clear();buffer.did_finish_parsing(edited.snapshot_value.syntax,none,false,mut cx)
		if did_edit{cx.emit(BufferEvent{kind:.edited,source:.user})}
	}else{buffer.did_edit(&base,false,.user,mut cx)}
}
pub fn (edited &'a EditedBufferSnapshot) snapshot['a]() &'a BufferSnapshot{return &edited.snapshot_value}
pub fn (edited &'a EditedBufferSnapshot) base_version['a]() &'a Version{return &edited.text.base_version}

fn (work &PreviewWork) language_owner() ?Language {if value:=work.language{return value.clone()};return none}
fn (work &PreviewWork) registry_owner() ?LanguageRegistry {if value:=work.registry{return value.clone()};return none}
fn (work &PreviewWork) file_owner() ?FileHandle {if value:=work.file{return value.clone()};return none}
fn (work &SnapshotEditWork) registry_owner() ?LanguageRegistry {if value:=work.registry{return value.clone()};return none}
