module editfilebenchmark

import json2

pub struct ChunkEnds['a] {
	text &'a string
	chunk_size int
mut:
	end int
}
pub fn chunk_ends['a](text &'a string, chunk_size int) ChunkEnds['a] { return ChunkEnds['a]{text:text,chunk_size:chunk_size} }
pub fn (mut iterator ChunkEnds['a]) next['a]() ?int {
	if iterator.end==iterator.text.len { return none }
	iterator.end=int_min(iterator.end+iterator.chunk_size,iterator.text.len)
	for iterator.end>0 && iterator.end<iterator.text.len && ((*iterator.text)[iterator.end]&0xc0)==0x80 { iterator.end-- }
	return iterator.end
}
fn int_min(a int,b int) int { return if a<b {a} else {b} }
fn int_max(a int,b int) int { return if a>b {a} else {b} }

pub fn streamed_partial_payloads(edits &[]EditOp) []Payload {
	mut payloads:=[Payload{},Payload{}]
	for index,edit in edits {
		mut completed:=[]PartialEdit{}
		for previous in 0..index { completed<<PartialEdit{old_text:edits[previous].old_text.clone(),new_text:edits[previous].new_text.clone()} }
		mut old_ends:=chunk_ends(&edit.old_text,old_text_chunk_size)
		for {
			end:=old_ends.next() or { break }
			mut current:=completed.clone()
			current<<PartialEdit{old_text:edit.old_text[..end]}
			payloads<<Payload{has_edits:true,edits:current}
		}
		mut empty_new:=completed.clone()
		empty_new<<PartialEdit{old_text:edit.old_text.clone(),new_text:''}
		payloads<<Payload{has_edits:true,edits:empty_new}
		mut new_ends:=chunk_ends(&edit.new_text,new_text_chunk_size)
		for {
			end:=new_ends.next() or { break }
			mut current:=completed.clone()
			current<<PartialEdit{old_text:edit.old_text.clone(),new_text:edit.new_text[..end]}
			payloads<<Payload{has_edits:true,edits:current}
		}
	}
	return payloads.clone()
}
fn quote(value &string) string { return json2.Any(value.clone()).json_str() }
pub fn (payload &Payload) json() string {
	mut text:='{"path":'+quote(&payload.path)
	if payload.has_edits {
		mut edits:=[]string{}
		for edit in payload.edits {
			mut fields:='{"old_text":'+quote(&edit.old_text)
			if new_text:=edit.new_text { fields+=',"new_text":'+quote(&new_text) }
			edits<<fields+'}'
		}
		text+=',"edits":['+edits.join(',')+']'
	}
	return text+'}'
}
fn complete_payload(edits &[]EditOp) Payload {
	mut complete:=[]PartialEdit{}
	for edit in edits { complete<<PartialEdit{old_text:edit.old_text.clone(),new_text:edit.new_text.clone()} }
	return Payload{has_edits:true,edits:complete}
}
