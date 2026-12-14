// SPDX-License-Identifier: GPL-3.0-or-later
module diagnosticset

import modules.language.languagediagnostic
import json2
import sync.arc

// A concrete owning read guard keeps diagnostics alive across generic result
// boundaries. Only its lifetime-checked borrow method exposes the payload.
pub struct DiagnosticHandle implements Owned, Drop {
mut:
 owner arc.Arc[languagediagnostic.Diagnostic]
}
pub fn shared_diagnostic(value languagediagnostic.Diagnostic) DiagnosticHandle { return DiagnosticHandle{owner:arc.new(value)} }
pub fn (value &DiagnosticHandle) clone() DiagnosticHandle { return DiagnosticHandle{owner:value.owner.clone()} }
pub fn (value &'a DiagnosticHandle) borrow['a]() &'a languagediagnostic.Diagnostic { return value.owner.get() }
@[markused]
pub fn (mut value DiagnosticHandle) drop() { value.owner.drop() }

pub struct RelatedList[T] implements Owned {
pub:
 items []languagediagnostic.RelatedInformation[T]
}
pub struct DiagnosticEntry[T] implements Owned, Drop {
pub mut:
 range languagediagnostic.Range[T]
 diagnostic DiagnosticHandle @[required]
 // Zero owners means None; one owner preserves Some, including Some([]).
 related_information []arc.Arc[RelatedList[T]]
mut:
 released bool
}
@[markused]
pub fn (mut entry DiagnosticEntry[T]) drop() {
 if entry.released { return }
 entry.released=true
 for entry.related_information.len>0 {
  mut owner:=entry.related_information.pop()
  owner.drop()
 }
 unsafe { entry.related_information.free() }
 drop_owned(entry.diagnostic)
 drop_owned(entry.range)
}
pub fn new_entry[T](range languagediagnostic.Range[T],diagnostic languagediagnostic.Diagnostic) DiagnosticEntry[T] {
 return DiagnosticEntry[T]{range:range,diagnostic:shared_diagnostic(diagnostic)}
}
pub fn (entry &DiagnosticEntry[T]) clone[T]() DiagnosticEntry[T] {
 mut related := []arc.Arc[RelatedList[T]]{}
 for index in 0 .. entry.related_information.len { related << entry.related_information[index].clone() }
 return DiagnosticEntry[T]{range:entry.range.clone(),diagnostic:shared_diagnostic(clone_diagnostic(entry.diagnostic.borrow())),related_information:related}
}

// Mutable C is the state of Rust's FnMut. Calls happen first for the primary
// range and then in order for each related location in this same buffer.
pub fn map_coordinates[T,O,C](entry DiagnosticEntry[T],mut context C,map_range fn (mut C,&languagediagnostic.Range[T]) languagediagnostic.Range[O]) DiagnosticEntry[O] {
 mut owned:=take_entry(entry)
 defer { owned.drop() }
 range := map_range(mut context,&owned.range)
 mut owners := []arc.Arc[RelatedList[O]]{}
 assert owned.related_information.len <= 1
 if owned.related_information.len == 1 {
  mut information := []languagediagnostic.RelatedInformation[O]{}
  source := owned.related_information[0].get()
  for index in 0 .. source.items.len {
   item := &source.items[index]
   information << languagediagnostic.RelatedInformation[O]{location:languagediagnostic.RelatedLocation[O]{in_buffer:if local:=copy_related_range(item) { map_range(mut context,&local) } else { none },in_another_file:if other:=copy_related_other(item) { other.clone() } else { none }},message:item.message.clone()}
  }
  owners << arc.new(RelatedList[O]{items:information})
 }
 return DiagnosticEntry[O]{range:range,diagnostic:owned.diagnostic.clone(),related_information:owners}
}
pub struct DiagnosticEntryRef[T] implements Owned {
pub:
 range languagediagnostic.Range[T]
 diagnostic DiagnosticHandle @[required]
}
pub fn ref_eq_entry[T](entry &DiagnosticEntryRef[T],other &DiagnosticEntry[T]) bool {
 return entry.range == other.range && diagnostic_equal(entry.diagnostic.borrow(),other.diagnostic.borrow())
}
pub fn entry_eq_ref[T](entry &DiagnosticEntry[T],other &DiagnosticEntryRef[T]) bool { return ref_eq_entry(other,entry) }
pub fn (entry &DiagnosticEntryRef[T]) to_owned[T]() DiagnosticEntry[T] {
 return new_entry(entry.range.clone(),clone_diagnostic(entry.diagnostic.borrow()))
}
pub fn resolve_ref[O](entry &DiagnosticEntryRef[Anchor],buffer &BufferSnapshot,convert fn (&Anchor,&BufferSnapshot) O) DiagnosticEntryRef[O] {
 return DiagnosticEntryRef[O]{range:languagediagnostic.Range[O]{start:convert(&entry.range.start,buffer),end:convert(&entry.range.end,buffer)},diagnostic:entry.diagnostic.clone()}
}
pub fn resolve_entry[O](entry &DiagnosticEntry[Anchor],buffer &BufferSnapshot,convert fn (&Anchor,&BufferSnapshot) O) DiagnosticEntryRef[O] {
 return DiagnosticEntryRef[O]{range:languagediagnostic.Range[O]{start:convert(&entry.range.start,buffer),end:convert(&entry.range.end,buffer)},diagnostic:entry.diagnostic.clone()}
}
pub struct DiagnosticGroup[T] implements Owned {
pub:
 entries []DiagnosticEntryRef[T]
 primary_ix int
}
pub fn resolve_group[O](group &DiagnosticGroup[Anchor],buffer &BufferSnapshot,convert fn (&Anchor,&BufferSnapshot) O) DiagnosticGroup[O] {
 mut entries:=[]DiagnosticEntryRef[O]{}
 for index in 0 .. group.entries.len { entries << resolve_ref(&group.entries[index],buffer,convert) }
 return DiagnosticGroup[O]{entries:entries,primary_ix:group.primary_ix}
}
fn copy_code(code &languagediagnostic.NumberOrString) languagediagnostic.NumberOrString {
 return match code { int { code } string { code.clone() } }
}
fn copy_array(items &[]json2.Any) json2.Any {
 mut result:=[]json2.Any{cap:items.len}
 for index in 0 .. items.len { result << copy_json(&(*items)[index]) }
 return json2.Any(result)
}
fn copy_json(value &json2.Any) json2.Any {
 return match value {
  []json2.Any {
   copy_array(value)
  }
  map[string]json2.Any {
   mut object:=map[string]json2.Any{}
   for key,item in value { insert_json(mut object,key.clone(),copy_json(&item)) }
   json2.Any(object)
  }
  string { json2.Any(value.clone()) }
  else { *value }
 }
}
fn insert_json(mut object map[string]json2.Any,key string,value json2.Any) { object[key]=value }

pub fn clone_diagnostic(value &languagediagnostic.Diagnostic) languagediagnostic.Diagnostic {
 return languagediagnostic.Diagnostic{source:if item:=value.source { item.clone() } else { none },registration_id:if item:=value.registration_id { item.clone() } else { none },code:if item:=value.code { copy_code(&item) } else { none },code_description:if item:=value.code_description { item.clone() } else { none },severity:value.severity,message:value.message.clone(),group_id:value.group_id,is_primary:value.is_primary,is_disk_based:value.is_disk_based,is_unnecessary:value.is_unnecessary,source_kind:value.source_kind,data:if item:=value.data { copy_json(&item) } else { none },underline:value.underline}
}
pub fn diagnostic_equal(left &languagediagnostic.Diagnostic,right &languagediagnostic.Diagnostic) bool {
 return left.source == right.source && left.registration_id == right.registration_id && left.code == right.code && left.code_description == right.code_description && left.severity == right.severity && left.message.serialize() == right.message.serialize() && left.group_id == right.group_id && left.is_primary == right.is_primary && left.is_disk_based == right.is_disk_based && left.is_unnecessary == right.is_unnecessary && left.source_kind == right.source_kind && left.data == right.data && left.underline == right.underline
}
pub struct LspRelatedInformation implements Owned {
pub:
 location languagediagnostic.LspLocation
 message string
}
pub struct LspDiagnostic implements Owned {
pub:
 range languagediagnostic.Range[languagediagnostic.Position]
 code ?languagediagnostic.NumberOrString
 severity ?languagediagnostic.DiagnosticSeverity
 source ?string
 message languagediagnostic.LspMessage
 data ?json2.Any
 related_information ?[]LspRelatedInformation
 code_description ?string
 tags ?[]int
}
pub fn to_lsp_diagnostic_stub(entry &DiagnosticEntry[PointUtf16],uri &string) !LspDiagnostic {
 range := range_to_lsp(&entry.range)!
 assert entry.related_information.len <= 1
 mut locations := []LspRelatedInformation{}
 if entry.related_information.len == 1 {
  source:=entry.related_information[0].get()
  for index in 0 .. source.items.len {
   item:=&source.items[index]
   if local:=copy_related_range(item) {
    locations << LspRelatedInformation{location:languagediagnostic.LspLocation{uri:uri.clone(),range:range_to_lsp(&local)!},message:item.message.clone()}
   } else if other:=copy_related_other(item) {
    locations << LspRelatedInformation{location:other.clone(),message:item.message.clone()}
   } else { return error('RelatedLocation must identify this buffer or another file') }
  }
 }
 return LspDiagnostic{range:range,code:if value:=entry.diagnostic.borrow().code { copy_code(&value) } else { none },severity:entry.diagnostic.borrow().severity,source:if value:=entry.diagnostic.borrow().source { value.clone() } else { none },message:entry.diagnostic.borrow().message.to_lsp_message(),data:if value:=entry.diagnostic.borrow().data { copy_json(&value) } else { none },related_information:optional_locations(locations,entry.related_information.len == 1)}
}

fn optional_locations(locations []LspRelatedInformation,present bool) ?[]LspRelatedInformation {
 if present { return locations }
 drop_owned(locations)
 return none
}

fn copy_related_range[T](item &languagediagnostic.RelatedInformation[T]) ?languagediagnostic.Range[T] {
 return (item.location.in_buffer or { return none }).clone()
}
fn copy_related_other[T](item &languagediagnostic.RelatedInformation[T]) ?languagediagnostic.LspLocation {
 return (item.location.in_another_file or { return none }).clone()
}

fn take_entry[T](entry DiagnosticEntry[T]) DiagnosticEntry[T] { return entry }
