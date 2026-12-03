// SPDX-License-Identifier: GPL-3.0-or-later
module languagebuffer

import sync.arc

struct DiagnosticIndex {
	server u64
	index int
	start int
	severity int
	group u64
}
// Cursors borrow their source; yielded diagnostics own immutable payload copies.
pub struct DiagnosticRef implements Owned {
	entry DiagnosticEntry
pub:
	server_id u64
	range OffsetRange
}
fn (entry &DiagnosticRef) get() &DiagnosticEntry{return &entry.entry}
pub struct Diagnostics['a] {
	snapshot &'a BufferSnapshot
	entries []DiagnosticIndex
mut:
	index int
}
pub fn (mut entries Diagnostics['a]) next['a]() ?DiagnosticRef{
	if entries.index>=entries.entries.len{return none};location:=entries.entries[entries.index];entries.index++
	entry:=unsafe { &entries.snapshot.diagnostics[location.server].entries[location.index] }
	return DiagnosticRef{entry:entry.clone(),server_id:location.server,range:entry.range.to_offset(&entries.snapshot.text)}
}
pub fn (snapshot &BufferSnapshot) has_diagnostics() bool{return snapshot.diagnostics.len>0}
pub fn (snapshot &'a BufferSnapshot) diagnostics_in_range['a](range OffsetRange,reversed bool) Diagnostics['a]{return snapshot.diagnostic_entries_in_range_with_server_id(range,reversed)}
pub fn (snapshot &'a BufferSnapshot) diagnostic_entries_in_range['a](range OffsetRange,reversed bool) Diagnostics['a]{return snapshot.diagnostic_entries_in_range_with_server_id(range,reversed)}
pub fn (snapshot &'a BufferSnapshot) diagnostic_entries_in_range_with_server_id['a](range OffsetRange,reversed bool) Diagnostics['a]{
	mut entries:=[]DiagnosticIndex{};mut ids:=snapshot.diagnostics.keys();ids.sort()
	for server in ids{set:=unsafe { &snapshot.diagnostics[server] };for index in 0..set.entries.len{entry:=&set.entries[index];resolved:=entry.range.to_offset(&snapshot.text);if resolved.start<=range.end&&resolved.end>=range.start{entries<<DiagnosticIndex{server:server,index:index,start:resolved.start,severity:int(entry.diagnostic.severity),group:entry.diagnostic.group_id}}}}
	entries.sort_with_compare(fn [reversed](a &DiagnosticIndex,b &DiagnosticIndex)int{
		mut comparison:=if a.start<b.start{-1}else if a.start>b.start{1}else if a.severity<b.severity{-1}else if a.severity>b.severity{1}else if a.group<b.group{-1}else if a.group>b.group{1}else{0}
		if reversed{comparison = -comparison}
		if comparison!=0{return comparison}
		if a.server!=b.server{return if a.server<b.server{-1}else{1}}
		return if reversed{b.index-a.index}else{a.index-b.index}
	})
	return Diagnostics['a]{snapshot:snapshot,entries:entries}
}
pub struct BufferDiagnosticRef implements Owned {
	entry DiagnosticEntry
}
fn (entry &BufferDiagnosticRef) get() &DiagnosticEntry{return &entry.entry}
pub struct BufferDiagnostics['a] {
	buffer &'a Buffer
	entries []DiagnosticIndex
mut:
	index int
}
pub fn (mut entries BufferDiagnostics['a]) next['a]() ?BufferDiagnosticRef{if entries.index>=entries.entries.len{return none};location:=entries.entries[entries.index];entries.index++;return BufferDiagnosticRef{entry:entries.buffer.diagnostics[location.server].entries[location.index].clone()}}
pub fn (buffer &'a Buffer) buffer_diagnostics['a](server_id ?u64) BufferDiagnostics['a]{
	mut ids:=buffer.diagnostics.keys();ids.sort();mut entries:=[]DiagnosticIndex{}
	for server in ids{if requested:=server_id{if server!=requested{continue}};for index in 0..buffer.diagnostics[server].entries.len{entries<<DiagnosticIndex{server:server,index:index}}}
	return BufferDiagnostics['a]{buffer:buffer,entries:entries}
}
struct DiagnosticGroupLocation implements IClone {
	server u64
	indices []int
	primary int
	start int
}
pub struct DiagnosticGroupView implements Owned {
	entries []DiagnosticEntry
pub:
	server_id u64
	primary_index int
}
fn (group &DiagnosticGroupView) entry(index int) &DiagnosticEntry{return &group.entries[index]}
pub fn (group &DiagnosticGroupView) len() int{return group.entries.len}
pub struct DiagnosticGroups['a] {
	snapshot &'a BufferSnapshot
	locations []DiagnosticGroupLocation
mut:
	index int
}
pub fn (mut groups DiagnosticGroups['a]) next['a]() ?DiagnosticGroupView{
	if groups.index>=groups.locations.len{return none}
	location:=&groups.locations[groups.index];groups.index++
	mut entries:=[]DiagnosticEntry{cap:location.indices.len}
	for index in location.indices{entries<<groups.snapshot.diagnostics[location.server].entries[index].clone()}
	return DiagnosticGroupView{entries:entries,server_id:location.server,primary_index:location.primary}
}
pub fn (snapshot &'a BufferSnapshot) diagnostic_groups['a](server_id ?u64) DiagnosticGroups['a]{
	mut locations:=[]DiagnosticGroupLocation{};mut ids:=snapshot.diagnostics.keys();ids.sort()
	for server in ids{
		if requested:=server_id{if server!=requested{continue}}
		set:=unsafe { &snapshot.diagnostics[server] };mut groups:=map[u64][]int{}
		for i in 0..set.entries.len{group:=set.entries[i].diagnostic.group_id;mut indices:=groups[group] or{[]int{}};indices<<i;groups[group]=indices}
		for _,indices in groups{mut primary:=-1;for i,index in indices{if set.entries[index].diagnostic.primary{primary=i;break}};if primary<0{continue};locations<<DiagnosticGroupLocation{server:server,indices:indices.clone(),primary:primary,start:set.entries[indices[primary]].range.start.to_offset(&snapshot.text)}}
	}
	locations.sort_with_compare(fn(a &DiagnosticGroupLocation,b &DiagnosticGroupLocation)int{if a.start!=b.start{return a.start-b.start};return if a.server<b.server{-1}else if a.server>b.server{1}else{0}})
	return DiagnosticGroups['a]{snapshot:snapshot,locations:locations}
}
pub fn (snapshot &'a BufferSnapshot) diagnostic_group['a](group_id u64) Diagnostics['a]{
	mut entries:=[]DiagnosticIndex{};mut ids:=snapshot.diagnostics.keys();ids.sort()
	for server in ids{for i in 0..snapshot.diagnostics[server].entries.len{if snapshot.diagnostics[server].entries[i].diagnostic.group_id==group_id{entries<<DiagnosticIndex{server:server,index:i}}}}
	return Diagnostics['a]{snapshot:snapshot,entries:entries}
}
// Selection results retain the existing Arc array after the cursor is dropped.
pub struct SelectionView implements Drop, Owned {
	selections arc.Arc[[]Selection]
	start int
	end int
pub:
	replica_id u32
	line_mode bool
	cursor_shape CursorShape
}
fn (mut view SelectionView) drop() { view.selections.drop() }
fn (view &SelectionView) values() &[]Selection{return &(*view.selections.get())[view.start..view.end]}
pub struct SelectionViews['a] {
	snapshot &'a BufferSnapshot
	range AnchorRange
	replicas []u32
mut:
	index int
}
pub fn (mut views SelectionViews['a]) next['a]() ?SelectionView{
	if views.index>=views.replicas.len{return none};replica:=views.replicas[views.index];views.index++
	set:=unsafe { &views.snapshot.remote_selections[replica] };values:=set.selections.get();mut start:=0;mut end:=0
	for start<values.len&&(*values)[start].end.cmp(views.range.start,&views.snapshot.text)<0{start++}
	for end<values.len&&(*values)[end].start.cmp(views.range.end,&views.snapshot.text)<=0{end++}
	return SelectionView{selections:set.selections.clone(),start:start,end:max(start,end),replica_id:replica,line_mode:set.line_mode,cursor_shape:set.cursor_shape}
}
pub fn (snapshot &'a BufferSnapshot) selections_in_range['a](range AnchorRange,include_local bool) SelectionViews['a]{
	mut ids:=snapshot.remote_selections.keys();ids.sort();mut selected:=[]u32{}
	for replica in ids{if (include_local||replica!=snapshot.text.replica_id)&&snapshot.remote_selections[replica].selections.get().len>0{selected<<replica}}
	return SelectionViews['a]{snapshot:snapshot,range:range,replicas:selected}
}

// Copies are explicit at the boundary; raw map-entry pointers remain private.
pub fn (entry &DiagnosticRef) copy_value() DiagnosticEntry {return entry.entry.clone()}
pub fn (entry &BufferDiagnosticRef) copy_value() DiagnosticEntry {return entry.entry.clone()}
pub fn (group &DiagnosticGroupView) entry_owned(index int) DiagnosticEntry {return group.entry(index).clone()}
pub fn (view &SelectionView) len() int {return view.end-view.start}
pub fn (view &SelectionView) at(index int) Selection {assert index>=0&&index<view.len();return (*view.values())[index]}
pub fn (view &SelectionView) copy_value() []Selection {return view.values().clone()}
