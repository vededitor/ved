// SPDX-License-Identifier: GPL-3.0-or-later
module diagnosticset

import modules.language.languagediagnostic
import json2
import sync.arc

#include "@VMODROOT/modules/language/diagnosticset/ownership_checks/snapshot.h"
fn C.diagnosticset_compare(int)
fn C.diagnosticset_compare_count(int) int
fn C.diagnosticset_reset_comparisons(int)
fn C.diagnosticset_delta(int) u64
fn C.diagnosticset_set_delta(int,u64)
fn C.diagnosticset_release(int)
fn C.diagnosticset_release_count(int) int

fn fixture_release(id u64) { C.diagnosticset_release(int(id)) }
fn fixture_compare(id u64,left &Anchor,right &Anchor) int {
 C.diagnosticset_compare(int(id))
 if left.limit!=right.limit {
  if left.limit==.minimum || right.limit==.maximum { return -1 }
  return 1
 }
 if left.limit!=.ordinary { return 0 }
 if left.offset!=right.offset { return if left.offset<right.offset { -1 } else { 1 } }
 if left.bias==right.bias { return 0 }
 return if left.bias==.left { -1 } else { 1 }
}
fn fixture_anchor_offset(id u64,offset u64,bias Bias) Anchor { return Anchor{buffer_id:77,offset:offset-C.diagnosticset_delta(int(id)),bias:bias} }
fn fixture_anchor_point(id u64,point PointUtf16,bias Bias) Anchor { return fixture_anchor_offset(id,point.row*1024+point.column,bias) }
fn fixture_offset(id u64,anchor &Anchor) u64 { return anchor.offset+C.diagnosticset_delta(int(id)) }
fn fixture_point(id u64,anchor &Anchor) PointUtf16 { offset:=fixture_offset(id,anchor); return PointUtf16{row:offset/1024,column:offset%1024} }
fn fixture_buffer(id u64) BufferSnapshot {
 C.diagnosticset_set_delta(int(id),0)
 return BufferSnapshot{resource:arc.new(snapshot_resource(id,fixture_release)),remote_id:77,functions:SnapshotFunctions{compare:fixture_compare,anchor_point:fixture_anchor_point,anchor_offset:fixture_anchor_offset,point:fixture_point,offset:fixture_offset}}
}
fn fixture_diagnostic(group u64,primary bool,message string) languagediagnostic.Diagnostic {
 return languagediagnostic.Diagnostic{message:languagediagnostic.plain(message),group_id:group,is_primary:primary}
}
fn fixture_entry(start u64,end u64,group u64,primary bool) DiagnosticEntry[Anchor] {
 return new_entry(languagediagnostic.Range[Anchor]{start:Anchor{buffer_id:77,offset:start},end:Anchor{buffer_id:77,offset:end}},fixture_diagnostic(group,primary,'diagnostic ${group}'))
}
fn fixture_point_entry(start u64,end u64,group u64) DiagnosticEntry[PointUtf16] {
 return new_entry(languagediagnostic.Range[PointUtf16]{start:PointUtf16{column:start},end:PointUtf16{column:end}},fixture_diagnostic(group,true,'diagnostic ${group}'))
}
struct MappingState { mut: starts []u64 }
fn map_offsets(mut state MappingState,range &languagediagnostic.Range[u64]) languagediagnostic.Range[int] {
 state.starts << range.start
 return languagediagnostic.Range[int]{start:int(range.start)+100,end:int(range.end)+100}
}
fn foreign_location(uri string) languagediagnostic.LspLocation { return languagediagnostic.LspLocation{uri:uri,range:languagediagnostic.Range[languagediagnostic.Position]{start:languagediagnostic.Position{line:4,character:2},end:languagediagnostic.Position{line:4,character:5}}} }
fn test_mapping_consumes_entry_and_maps_related_locations_in_order() {
 diagnostic:=languagediagnostic.Diagnostic{message:languagediagnostic.plain('mapped'),source:'server',registration_id:'registration',code:languagediagnostic.NumberOrString('E7'),code_description:'https://example.test/E7',severity:.warning,group_id:7,is_primary:true,is_disk_based:true,is_unnecessary:true,source_kind:.pulled,data:json2.decode[json2.Any]('{"items":[1,true,"owned"]}')!,underline:false}
 observer:=diagnostic.message.as_shared_string().downgrade()
 entry:=DiagnosticEntry[u64]{range:languagediagnostic.Range[u64]{start:1,end:3},diagnostic:shared_diagnostic(diagnostic),related_information:[arc.new(RelatedList[u64]{items:[languagediagnostic.RelatedInformation[u64]{location:languagediagnostic.RelatedLocation[u64]{in_buffer:languagediagnostic.Range[u64]{start:4,end:8}},message:'same file'},languagediagnostic.RelatedInformation[u64]{location:languagediagnostic.RelatedLocation[u64]{in_another_file:foreign_location('file:///other')},message:'different file'},languagediagnostic.RelatedInformation[u64]{location:languagediagnostic.RelatedLocation[u64]{in_buffer:languagediagnostic.Range[u64]{start:9,end:10}},message:'second same file'}]})]}
 related_observer:=entry.related_information[0].downgrade()
 mut state:=MappingState{}
 converted:=map_coordinates(entry,mut state,map_offsets)
 assert related_observer.upgrade()==none
 assert state.starts==[u64(1),4,9]
 assert converted.range.start==101 && converted.range.end==103
 assert converted.diagnostic.borrow().group_id==7 && !converted.diagnostic.borrow().underline
 assert converted.diagnostic.borrow().source or { panic('source') }=='server'
 information:=converted.related_information[0].get()
 local:=information.items[0].location.in_buffer or { panic('mapped location') }
 assert local.start==104 && local.end==108
 other:=information.items[1].location.in_another_file or { panic('foreign location') }
 assert other.uri=='file:///other' && other.range.start.line==4
 assert information.items[2].message=='second same file'
 drop_owned(converted)
 assert observer.upgrade()==none
}
fn test_reference_equality_and_to_owned_exclude_related_information() {
 buffer:=fixture_buffer(1)
 base:=fixture_entry(1,4,1,true)
 owned:=DiagnosticEntry[Anchor]{range:base.range.clone(),diagnostic:shared_diagnostic(clone_diagnostic(base.diagnostic.borrow())),related_information:[arc.new(RelatedList[Anchor]{})]}
 reference:=resolve_entry(&base,&buffer,anchor_from_anchor)
 assert ref_eq_entry(&reference,&owned)
 assert entry_eq_ref(&owned,&reference)
 independent:=reference.to_owned()
 assert independent.related_information.len==0
 assert diagnostic_equal(independent.diagnostic.borrow(),base.diagnostic.borrow())
 changed:=new_entry(owned.range.clone(),languagediagnostic.Diagnostic{message:languagediagnostic.plain_with_adapter_markdown('diagnostic 1','**diagnostic 1**'),group_id:1,is_primary:true})
 assert !ref_eq_entry(&reference,&changed)
}
fn test_lsp_stub_preserves_markup_related_uris_and_json() {
 markup:=languagediagnostic.MarkupContent{kind:.markdown,value:'  **message**  '}
 message:=languagediagnostic.from_lsp_markup(&markup)
 entry:=DiagnosticEntry[PointUtf16]{range:languagediagnostic.Range[PointUtf16]{start:PointUtf16{row:2,column:3},end:PointUtf16{row:2,column:8}},diagnostic:shared_diagnostic(languagediagnostic.Diagnostic{message:message,code:languagediagnostic.NumberOrString(27),source:'server',severity:.information,data:json2.decode[json2.Any]('{"key":[1,"value"]}')!}),related_information:[arc.new(RelatedList[PointUtf16]{items:[languagediagnostic.RelatedInformation[PointUtf16]{location:languagediagnostic.RelatedLocation[PointUtf16]{in_buffer:languagediagnostic.Range[PointUtf16]{start:PointUtf16{column:1},end:PointUtf16{column:2}}},message:'local'},languagediagnostic.RelatedInformation[PointUtf16]{location:languagediagnostic.RelatedLocation[PointUtf16]{in_another_file:foreign_location('file:///foreign')},message:'remote'}]})]}
 uri:='file:///current'
 stub:=to_lsp_diagnostic_stub(&entry,&uri)!
 assert stub.range.start.line==2 && stub.range.end.character==8
 assert stub.severity or { panic('severity') }==.information
 assert stub.source or { panic('source') }=='server'
 match stub.message { languagediagnostic.MarkupContent { assert stub.message.value=='  **message**  ' && stub.message.kind==.markdown } else { assert false } }
 locations:=stub.related_information or { panic('related') }
 assert locations.len==2 && locations[0].location.uri==uri && locations[1].location.uri=='file:///foreign'
 assert locations[0].message=='local' && locations[1].location.range.start.line==4
 assert stub.code_description==none && stub.tags==none
 assert stub.data==entry.diagnostic.borrow().data
}
fn test_lsp_optional_empty_related_and_coordinate_failure() {
 uri:='file:///file'
 none_entry:=fixture_point_entry(0,1,1)
 absent:=to_lsp_diagnostic_stub(&none_entry,&uri)!
 assert absent.related_information==none
 empty_entry:=DiagnosticEntry[PointUtf16]{range:none_entry.range.clone(),diagnostic:shared_diagnostic(clone_diagnostic(none_entry.diagnostic.borrow())),related_information:[arc.new(RelatedList[PointUtf16]{})]}
 empty:=to_lsp_diagnostic_stub(&empty_entry,&uri)!
 locations:=empty.related_information or { panic('Some empty') }
 assert locations.len==0
 invalid:=new_entry(languagediagnostic.Range[PointUtf16]{start:PointUtf16{row:u64(1)<<32},end:PointUtf16{}},fixture_diagnostic(1,true,'invalid'))
 to_lsp_diagnostic_stub(&invalid,&uri) or { assert err.msg().contains('LSP u32'); return }
 assert false
}
fn test_new_set_sorts_start_then_reverse_end_and_maps_related() {
 buffer:=fixture_buffer(2)
 related:=DiagnosticEntry[PointUtf16]{range:languagediagnostic.Range[PointUtf16]{start:PointUtf16{column:4},end:PointUtf16{column:9}},diagnostic:shared_diagnostic(fixture_diagnostic(49,true,'related')),related_information:[arc.new(RelatedList[PointUtf16]{items:[languagediagnostic.RelatedInformation[PointUtf16]{location:languagediagnostic.RelatedLocation[PointUtf16]{in_buffer:languagediagnostic.Range[PointUtf16]{start:PointUtf16{row:1,column:3},end:PointUtf16{row:1,column:7}}},message:'location'}]})]}
 mut input:=[]DiagnosticEntry[PointUtf16]{}
 input << fixture_point_entry(4,5,45)
 input << fixture_point_entry(1,2,12)
 input << related
 set:=new_set(input,&buffer)
 assert set.len()==3 && !set.is_empty()
 mut iterator:=set.iter()
 first:=iterator.next() or { panic('first') }
 assert first.borrow().diagnostic.borrow().group_id==12
 second:=iterator.next() or { panic('second') }
 assert second.borrow().diagnostic.borrow().group_id==49 && second.borrow().range.end.offset==9
 related_range:=second.borrow().related_information[0].get().items[0].location.in_buffer or { panic('related anchor') }
 assert related_range.start.offset==1027 && related_range.end.offset==1031
 assert iterator.next() or { panic('third') }.borrow().diagnostic.borrow().group_id==45
 assert iterator.next()==none
 empty:=from_sorted_entries([]DiagnosticEntry[Anchor]{},&buffer)
 assert empty.is_empty() && empty.len()==0
}
fn test_range_boundaries_forward_reverse_and_zero_width() {
 buffer:=fixture_buffer(3)
 set:=from_sorted_entries([fixture_entry(0,10,0,true),fixture_entry(1,4,1,true),fixture_entry(4,6,2,true),fixture_entry(4,4,3,true),fixture_entry(7,8,4,true)],&buffer)
 mut strict:=set.range(languagediagnostic.Range[u64]{start:4,end:7},&buffer,false,false,offset_to_offset,offset_from_anchor)
 mut ids:=[]u64{}
 for { entry:=strict.next() or { break }; ids << entry.diagnostic.borrow().group_id }
 assert ids==[u64(0),2]
 mut inclusive:=set.entries_in_range(languagediagnostic.Range[u64]{start:4,end:7},&buffer,true,false,offset_to_offset)
 mut inclusive_ids:=[]u64{}
 for { entry:=inclusive.next() or { break }; inclusive_ids << entry.borrow().diagnostic.borrow().group_id }
 assert inclusive_ids==[u64(0),1,2,3,4]
 mut reversed:=set.entries_in_range(languagediagnostic.Range[u64]{start:4,end:7},&buffer,false,true,offset_to_offset)
 assert reversed.next() or { panic('reverse first') }.borrow().diagnostic.borrow().group_id==2
 assert reversed.next() or { panic('reverse second') }.borrow().diagnostic.borrow().group_id==0
 assert reversed.next()==none
 mut point:=set.entries_in_range(languagediagnostic.Range[u64]{start:4,end:4},&buffer,false,false,offset_to_offset)
 assert point.next() or { panic('containing point') }.borrow().diagnostic.borrow().group_id==0
 assert point.next()==none
}
fn test_augmented_tree_prunes_irrelevant_ranges_and_uses_current_snapshot() {
 buffer:=fixture_buffer(4)
 mut entries:=[]DiagnosticEntry[Anchor]{}
 for index in 0 .. 256 { entries << fixture_entry(u64(index*10),u64(index*10+2),u64(index),true) }
 set:=from_sorted_entries(entries,&buffer)
 C.diagnosticset_reset_comparisons(4)
 mut matches:=set.entries_in_range(languagediagnostic.Range[u64]{start:1000,end:1001},&buffer,false,false,offset_to_offset)
 entry:=matches.next() or { panic('intersection') }
 assert entry.borrow().diagnostic.borrow().group_id==100
 assert matches.next()==none
 assert C.diagnosticset_compare_count(4)<50
 current:=fixture_buffer(5)
 C.diagnosticset_set_delta(5,100)
 mut shifted:=set.range(languagediagnostic.Range[u64]{start:1100,end:1101},&current,false,false,offset_to_offset,offset_from_anchor)
 resolved:=shifted.next() or { panic('edited coordinates') }
 assert resolved.range.start==1100 && resolved.range.end==1102
 assert resolved.diagnostic.borrow().group_id==100
}
fn test_groups_primary_order_existing_prefix_and_group_resolution() {
 buffer:=fixture_buffer(6)
 set:=from_sorted_entries([fixture_entry(1,2,1,false),fixture_entry(2,3,2,true),fixture_entry(3,4,3,false),fixture_entry(5,6,1,true),fixture_entry(9,10,2,false)],&buffer)
 prefix_entry:=fixture_entry(99,100,99,true)
 prefix:=resolve_entry(&prefix_entry,&buffer,anchor_from_anchor)
 mut output:=[]ServerGroup{}
 output << ServerGroup{language_server_id:99,group:DiagnosticGroup[Anchor]{entries:[prefix],primary_ix:0}}
 set.groups(7,mut output,&buffer)
 assert output.len==3
 assert output[0].language_server_id==99 && output[0].group.entries[0].range.start.offset==99
 assert output[1].group.entries[output[1].group.primary_ix].diagnostic.borrow().group_id==2
 assert output[2].group.entries[output[2].group.primary_ix].diagnostic.borrow().group_id==1
 assert output[2].group.primary_ix==1
 assert output[2].group.entries[0].range.start.offset==1
 resolved:=resolve_group(&output[2].group,&buffer,offset_from_anchor)
 assert resolved.primary_ix==1 && resolved.entries[1].range.start==5
 mut group:=set.group(1,&buffer,point_from_anchor)
 first:=group.next() or { panic('group first') }
 second:=group.next() or { panic('group second') }
 assert first.range.start.column==1 && second.range.start.column==5
 assert group.next()==none
}
fn test_cheap_clones_hold_messages_until_final_owner_drops() {
 buffer:=fixture_buffer(7)
 entry:=fixture_entry(1,2,1,true)
 observer:=entry.diagnostic.borrow().message.as_shared_string().downgrade()
 set:=from_sorted_entries([entry],&buffer)
 clone:=set.clone()
 assert set.data.strong_count()==2
 drop_owned(set)
 if retained:=observer.upgrade() { drop_owned(retained) } else { assert false }
 mut iterator:=clone.iter()
 lease:=iterator.next() or { panic('surviving clone') }
 assert lease.borrow().range.start.offset==1
 drop_owned(lease)
 drop_owned(iterator)
 drop_owned(clone)
 assert observer.upgrade()==none
 drop_owned(buffer)
 assert C.diagnosticset_release_count(7)==1
}
fn test_summary_zero_extrema_count_and_last_item_coordinates() {
 buffer:=fixture_buffer(8)
 mut total:=zero_summary(&buffer)
 assert total.start.limit==.minimum && total.end.limit==.maximum
 assert total.min_start.limit==.maximum && total.max_end.limit==.minimum && total.count==0
 first:=fixture_entry(1,10,1,true)
 second:=fixture_entry(3,4,2,true)
 one:=entry_summary(&first)
 two:=entry_summary(&second)
 total.add_summary(&one,&buffer)
 total.add_summary(&two,&buffer)
 assert total.count==2 && total.min_start.offset==1 && total.max_end.offset==10
 assert total.start.offset==3 && total.end.offset==4
}

fn fixture_escaped_reference() DiagnosticEntryRef[Anchor] {
 buffer:=fixture_buffer(11)
 entry:=fixture_entry(1,2,11,true)
 return resolve_entry(&entry,&buffer,anchor_from_anchor)
}
fn fixture_escaped_range_iterator() (RangeIterator,arc.Weak[string]) {
 buffer:=fixture_buffer(12)
 entry:=fixture_entry(1,4,12,true)
 observer:=entry.diagnostic.borrow().message.as_shared_string().downgrade()
 mut entries:=[]DiagnosticEntry[Anchor]{}
 entries << entry
 set:=from_sorted_entries(entries,&buffer)
 return set.entries_in_range(languagediagnostic.Range[u64]{start:2,end:3},&buffer,false,false,offset_to_offset),observer
}
fn fixture_escaped_plain_iterator() EntryIterator {
 buffer:=fixture_buffer(13)
 set:=from_sorted_entries([fixture_entry(3,5,13,true)],&buffer)
 return set.iter()
}
fn test_owning_reference_guard_safely_outlives_original_entry() {
 reference:=fixture_escaped_reference()
 observer:=reference.diagnostic.borrow().message.as_shared_string().downgrade()
 assert C.diagnosticset_release_count(11)==1
 assert *reference.diagnostic.borrow().message.as_str()=='diagnostic 11'
 owned:=reference.to_owned()
 drop_owned(reference)
 assert *owned.diagnostic.borrow().message.as_str()=='diagnostic 11'
 drop_owned(owned)
 assert observer.upgrade()==none
}
fn test_escaped_iterators_and_entry_leases_retain_exact_owners() {
 mut iterator,observer:=fixture_escaped_range_iterator()
 assert C.diagnosticset_release_count(12)==0
 lease:=iterator.next() or { panic('retained iterator') }
 assert lease.borrow().range.start.offset==1
 drop_owned(iterator)
 assert C.diagnosticset_release_count(12)==1
 assert *lease.borrow().diagnostic.borrow().message.as_str()=='diagnostic 12'
 if retained:=observer.upgrade() { drop_owned(retained) } else { assert false }
 drop_owned(lease)
 assert observer.upgrade()==none
 mut plain:=fixture_escaped_plain_iterator()
 assert C.diagnosticset_release_count(13)==1
 plain_lease:=plain.next() or { panic('plain iterator') }
 drop_owned(plain)
 assert *plain_lease.borrow().diagnostic.borrow().message.as_str()=='diagnostic 13'
}
