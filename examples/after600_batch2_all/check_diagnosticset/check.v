// Public ownership integration control from modules/language/diagnosticset/ownership_fixtures/positive.v.txt.
module check_diagnosticset
import modules.language.diagnosticset
import modules.language.languagediagnostic
fn anchor_cmp(_ u64,a &diagnosticset.Anchor,b &diagnosticset.Anchor) int {
 if a.limit!=b.limit { if a.limit==.minimum || b.limit==.maximum { return -1 }; return 1 }
 if a.offset==b.offset { return int(a.bias)-int(b.bias) }
 return if a.offset<b.offset { -1 } else { 1 }
}
fn at_offset(_ u64,offset u64,bias diagnosticset.Bias) diagnosticset.Anchor { return diagnosticset.Anchor{offset:offset,bias:bias} }
fn read_offset(_ u64,anchor &diagnosticset.Anchor) u64 { return anchor.offset }
fn escaped() diagnosticset.DiagnosticEntryRef[diagnosticset.Anchor] {
 buffer:=diagnosticset.BufferSnapshot{}
 entry:=diagnosticset.new_entry(languagediagnostic.Range[diagnosticset.Anchor]{},languagediagnostic.Diagnostic{message:languagediagnostic.plain('escaped safely'.to_owned())})
 return diagnosticset.resolve_entry(&entry,&buffer,diagnosticset.anchor_from_anchor)
}
pub fn run() {
 retained:=escaped()
 assert *retained.diagnostic.borrow().message.as_str()=='escaped safely'

 buffer:=diagnosticset.BufferSnapshot{functions:diagnosticset.SnapshotFunctions{compare:anchor_cmp,anchor_offset:at_offset,offset:read_offset}}
 entry:=diagnosticset.new_entry(languagediagnostic.Range[diagnosticset.Anchor]{start:diagnosticset.Anchor{offset:1},end:diagnosticset.Anchor{offset:4}},languagediagnostic.Diagnostic{message:languagediagnostic.plain('owned diagnostic'),is_primary:true})
 mut entries:=[]diagnosticset.DiagnosticEntry[diagnosticset.Anchor]{}
 entries << entry
 set:=diagnosticset.from_sorted_entries(entries,&buffer)
 clone:=set.clone()
 drop_owned(set)
 mut iterator:=clone.range(languagediagnostic.Range[u64]{start:2,end:3},&buffer,false,false,diagnosticset.offset_to_offset,diagnosticset.offset_from_anchor)
 reference:=iterator.next() or { panic('intersection') }
 assert reference.range.start==1 && reference.range.end==4
 owned:=reference.to_owned()
 assert *owned.diagnostic.borrow().message.as_str()=='owned diagnostic'
}
