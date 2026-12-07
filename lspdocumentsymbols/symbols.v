module lspdocumentsymbols

import sync.arc
import encoding.utf8

pub struct Version implements IClone {pub: clocks map[u64]u64}
pub fn (version &Version) changed_since(other &Version) bool {
	for replica,counter in version.clocks {if counter>(other.clocks[replica] or {u64(0)}) {return true}}
	return false
}
pub struct PointUtf16 {pub: row int column int}
pub struct PointRange {pub: start PointUtf16 end PointUtf16}
pub enum Bias {left right}
pub struct Anchor {pub: offset int bias Bias}
pub struct AnchorRange {pub: start Anchor end Anchor}
pub struct ByteRange {pub: start int end int}
pub struct DocumentSymbol implements IClone {pub: name string range PointRange selection_range PointRange children []DocumentSymbol}
pub struct OutlineItem implements IClone {
pub:
	depth int
	range AnchorRange
	selection_range AnchorRange
	source_range_for_text AnchorRange
	text arc.Arc[string]
	name_ranges []ByteRange
	highlight_ranges []ByteRange
	body_range ?AnchorRange
	annotation_range ?AnchorRange
}
pub struct Snapshot implements IClone {pub: text string}
pub fn (snapshot &Snapshot) point_utf16_to_offset(point PointUtf16) int {
	mut offset:=0;mut row:=0
	for offset<snapshot.text.len && row<point.row {if snapshot.text[offset]==`\n` {row++};offset++}
	mut column:=0
	for ch in snapshot.text[offset..].runes() {
		if ch==`\n` || column>=point.column {break}
		units:=if ch>0xffff {2}else{1}
		if column+units>point.column {break}
		column+=units;offset+=ch.length_in_bytes()
	}
	return offset
}
pub fn (snapshot &Snapshot) clip_point_utf16(point PointUtf16,bias Bias) PointUtf16 {
	mut offset:=0;mut row:=0;mut line_start:=0
	for offset<snapshot.text.len && row<point.row {if snapshot.text[offset]==`\n` {row++;line_start=offset+1};offset++}
	mut column:=0
	if row<point.row {
		for ch in snapshot.text[line_start..].runes() {column+=if ch>0xffff {2}else{1}}
		return PointUtf16{row,column}
	}
	for ch in snapshot.text[offset..].runes() {
		if ch==`\n` || column>=point.column {break}
		units:=if ch>0xffff {2}else{1}
		if column+units>point.column {if bias==.right {column+=units};break}
		column+=units
	}
	return PointUtf16{row,column}
}
pub fn (snapshot &Snapshot) anchor_after(point PointUtf16) Anchor {return Anchor{snapshot.point_utf16_to_offset(point),.right}}
pub fn (snapshot &Snapshot) anchor_before(point PointUtf16) Anchor {return Anchor{snapshot.point_utf16_to_offset(point),.left}}
pub struct Buffer implements Drop {pub: id u64 release fn(u64)=no_release}
fn no_release(_ u64) {}
pub fn (mut buffer Buffer) drop(){buffer.release(buffer.id)}
pub struct TaskHandle implements Drop {pub: id u64 release fn(u64)=no_release}
pub fn (mut task TaskHandle) drop(){task.release(task.id)}
pub struct SymbolsTask {pub: ready bool values []OutlineItem shared arc.Arc[TaskHandle]}
pub fn (task &SymbolsTask) task_id() ?u64 {if task.ready {return none};return task.shared.get().id}
pub struct RunningFetch implements IClone {pub: id u64 version Version servers map[u64]bool task arc.Arc[TaskHandle]}
pub struct DocumentSymbolsData implements IClone {
pub mut:
	symbols map[u64][]OutlineItem
	fetched_servers map[u64]bool
	symbols_update ?RunningFetch
}
pub fn (mut data DocumentSymbolsData) remove_server_data(server u64) {
	data.symbols.delete(server)
	data.fetched_servers.delete(server)
	if data.running_contains(server) {data.symbols_update=none}
}
pub fn (mut data DocumentSymbolsData) evict(server ?u64) {
	if id:=server {data.remove_server_data(id)} else {data.symbols.clear();data.fetched_servers.clear();data.symbols_update=none}
}
pub struct LspData implements IClone {pub mut: buffer_version Version has_document_symbols bool document_symbols DocumentSymbolsData}
pub struct LspStore {pub mut: lsp_data map[u64]LspData}
pub struct FetchJob {
pub:
	buffer arc.Arc[Buffer]
	fetch_id u64
	query_version Version
	queried_servers map[u64]bool
	for_servers ?map[u64]bool
}
pub struct DecodedResponse implements IClone {pub: server_id u64 symbols []DocumentSymbol error_message ?string}
pub struct RemoteBatch implements IClone {pub: available bool responses []DecodedResponse}
pub struct Fetched {pub: available bool symbols map[u64][]DocumentSymbol}
// GPUI scheduling, RPC, native LSP requests and versioned buffer reads are the
// missing sibling operations. schedule owns FetchJob, waits via run_fetch and
// resolves its shared task. task handles are actual Arc owners with Drop.
pub interface Host {
mut:
	version(buffer u64) Version
	snapshot(buffer u64) Snapshot
	current_servers(buffer u64) map[u64]bool
	next_fetch_id() u64
	schedule(job FetchJob) arc.Arc[TaskHandle]
	await_symbols(task &TaskHandle) ![]OutlineItem
	delay_milliseconds(milliseconds int)
	emit_refresh(server ?u64)
	downstream_refresh(server ?u64) !
	upstream_project() ?u64
	capable_for_proto(buffer u64) bool
	request_timeout() int
	request_remote(project u64,buffer u64,server_filter ?u64,timeout int) !RemoteBatch
	store_alive() bool
	request_local(buffer u64,for_servers ?map[u64]bool) []DecodedResponse
	log_error(message string)
}
pub fn (mut store LspStore) refresh_document_symbols(server ?u64,mut host Host) {
	for id in store.lsp_data.keys() {
		mut data:=store.lsp_data[id].clone()
		data.document_symbols.evict(server)
		store.lsp_data[id]=data
	}
	host.emit_refresh(server)
	host.downstream_refresh(server) or {host.log_error('sending refresh document symbols downstream: '+err.msg())}
}
pub fn handle_refresh_document_symbols(mut store LspStore,server ?u64,mut host Host) {
	store.refresh_document_symbols(server,mut host)
}
fn subset(wanted &map[u64]bool,available &map[u64]bool) bool {for id,_ in *wanted {if id !in *available {return false}};return true}
fn missing_servers_to_query(mut data DocumentSymbolsData,current &map[u64]bool) ?map[u64]bool {
	if current.len==0 {return none}
	for id in data.symbols.keys() {if id !in *current {data.symbols.delete(id)}}
	for id in data.fetched_servers.keys() {if id !in *current {data.fetched_servers.delete(id)}}
	mut missing:=map[u64]bool{}
	for id,_ in *current {if id !in data.fetched_servers {missing[id]=true}}
	if missing.len==0 {return none}
	return missing
}
fn same_item(a &OutlineItem,b &OutlineItem) bool {
	return a.depth==b.depth && a.range==b.range && a.selection_range==b.selection_range && a.source_range_for_text==b.source_range_for_text && *a.text.get()==*b.text.get() && a.name_ranges==b.name_ranges && a.highlight_ranges==b.highlight_ranges && a.body_range==b.body_range && a.annotation_range==b.annotation_range
}
fn cached_items(data &DocumentSymbolsData) []OutlineItem {
	mut result:=[]OutlineItem{}
	for _,items in data.symbols {
		for item in items {
			mut present:=false
			for previous in result {if same_item(&previous,&item) {present=true;break}}
			if !present {result<<item.clone()}
		}
	}
	result.sort_with_compare(fn(a &OutlineItem,b &OutlineItem) int {if a.range.start.offset<b.range.start.offset {return -1};if a.range.start.offset>b.range.start.offset {return 1};return 0})
	return result
}
// Returns a task resolving to this buffer's document symbol outline items.
// Results are cached per buffer version and concurrent requests share work.
// Items contain text and ranges without syntax highlights. Callers apply
// highlighting using the buffer's tree-sitter data and the active theme.
pub fn (mut store LspStore) fetch_document_symbols(buffer &arc.Arc[Buffer],mut host Host) SymbolsTask {
	id:=buffer.get().id
	version:=host.version(id)
	current_servers:=host.current_servers(id)
	mut data:=if id in store.lsp_data {store.lsp_data[id].clone()} else {LspData{buffer_version:version.clone()}}
	mut servers_to_query:=?map[u64]bool(none)
	if id in store.lsp_data {
		if data.has_document_symbols && !version.changed_since(&data.buffer_version) {
			if missing:=missing_servers_to_query(mut data.document_symbols,&current_servers) {servers_to_query=missing}
			else {
				values:=cached_items(&data.document_symbols)
				store.lsp_data[id]=data
				return SymbolsTask{ready:true,values:values,shared:arc.new(TaskHandle{})}
			}
		}
		if running:=data.document_symbols.symbols_update {
			covered:=if missing:=servers_to_query {subset(&missing,&running.servers)} else {true}
			if !version.changed_since(&running.version) && covered {return SymbolsTask{shared:running.task.clone()}}
		}
	}
	if version.changed_since(&data.buffer_version) {data=LspData{buffer_version:version.clone()}}
	data.has_document_symbols=true
	fetch_id:=host.next_fetch_id()
	queried:=if servers:=servers_to_query {servers.clone()} else {current_servers.clone()}
	for_servers:=if servers:=servers_to_query {?map[u64]bool(servers.clone())} else {none}
	task:=host.schedule(FetchJob{buffer.clone(),fetch_id,version.clone(),queried.clone(),for_servers})
	data.document_symbols.symbols_update=RunningFetch{fetch_id,version.clone(),queried,task.clone()}
	store.lsp_data[id]=data
	return SymbolsTask{shared:task}
}
pub fn await_task(task &SymbolsTask,mut host Host) []OutlineItem {
	if task.ready {return task.values.clone()}
	return host.await_symbols(task.shared.get()) or {host.log_error(err.msg().clone());[]OutlineItem{}}
}
pub fn (data &DocumentSymbolsData) running_id() ?u64 {if running:=data.symbols_update {return running.id};return none}
fn (data &DocumentSymbolsData) running_contains(server u64) bool {if running:=data.symbols_update {return server in running.servers};return false}
fn take_finished(mut data DocumentSymbolsData,fetch_id u64) bool {
	if id:=data.running_id() {if id==fetch_id {data.symbols_update=none;return true}}
	return false
}
pub fn run_fetch(job &FetchJob,mut store LspStore,mut host Host) ![]OutlineItem {
	host.delay_milliseconds(30)
	fetched:=store.fetch_document_symbols_for_buffer(job.buffer.get().id,job.for_servers,mut host) or {
		if job.buffer.get().id in store.lsp_data {
			mut data:=store.lsp_data[job.buffer.get().id].clone()
			take_finished(mut data.document_symbols,job.fetch_id)
			store.lsp_data[job.buffer.get().id]=data
		}
		return error('fetching document symbols: '+err.msg())
	}
	return complete_fetch(job,&fetched,mut store,mut host)
}
pub fn complete_fetch(job &FetchJob,fetched &Fetched,mut store LspStore,mut host Host) []OutlineItem {
	id:=job.buffer.get().id
	snapshot:=host.snapshot(id)
	current_version:=host.version(id)
	mut data:=if id in store.lsp_data {store.lsp_data[id].clone()} else {LspData{buffer_version:current_version.clone()}}
	if current_version.changed_since(&data.buffer_version) {data=LspData{buffer_version:current_version.clone()}}
	data.has_document_symbols=true
	if take_finished(mut data.document_symbols,job.fetch_id) && fetched.available {
		mut converted:=map[u64][]OutlineItem{}
		for server,symbols in fetched.symbols {
			mut items:=[]OutlineItem{}
			flatten_document_symbols(&symbols,&snapshot,0,mut items)
			converted[server]=items
		}
		if data.buffer_version.clocks==job.query_version.clocks {
			for server,items in converted {data.document_symbols.symbols[server]=items.clone()}
			for server,_ in job.queried_servers {data.document_symbols.fetched_servers[server]=true}
		} else if !data.buffer_version.changed_since(&job.query_version) {
			data.buffer_version=job.query_version.clone()
			data.document_symbols.symbols=converted
			data.document_symbols.fetched_servers=job.queried_servers.clone()
		}
	}
	items:=cached_items(&data.document_symbols)
	store.lsp_data[id]=data
	return items
}
pub fn (mut store LspStore) fetch_document_symbols_for_buffer(buffer u64,for_servers ?map[u64]bool,mut host Host) !Fetched {
	if project:=host.upstream_project() {
		if !host.capable_for_proto(buffer) {return Fetched{}}
		timeout:=host.request_timeout()
		filter:=if servers:=for_servers {if servers.len==1 {?u64(servers.keys()[0])} else {none}} else {none}
		responses:=host.request_remote(project,buffer,filter,timeout)!
		if !host.store_alive() || !responses.available {return Fetched{}}
		mut has_errors:=false
		mut result:=map[u64][]DocumentSymbol{}
		for response in responses.responses {
			if message:=response.error_message {has_errors=true;host.log_error('Failed to fetch document symbols: '+message)}
			else {result[response.server_id]=response.symbols.clone()}
		}
		if has_errors && result.len==0 {return error('Failed to fetch document symbols')}
		return Fetched{true,result}
	}
	mut result:=map[u64][]DocumentSymbol{}
	for response in host.request_local(buffer,for_servers) {result[response.server_id]=response.symbols.clone()}
	return Fetched{true,result}
}

pub fn flatten_document_symbols(symbols &[]DocumentSymbol,snapshot &Snapshot,depth int,mut output []OutlineItem) {
	for symbol in *symbols {
		mut lines:=[]string{}
		for line in symbol.name.split('\n') {trimmed:=trim_symbol_line(&line);if trimmed!='' {lines<<trimmed}}
		name:=lines.join(' ')
		start:=snapshot.clip_point_utf16(symbol.range.start,.right)
		end:=snapshot.clip_point_utf16(symbol.range.end,.left)
		selection_start:=snapshot.clip_point_utf16(symbol.selection_range.start,.right)
		selection_end:=snapshot.clip_point_utf16(symbol.selection_range.end,.left)
		range:=AnchorRange{snapshot.anchor_after(start),snapshot.anchor_before(end)}
		selection:=AnchorRange{snapshot.anchor_after(selection_start),snapshot.anchor_before(selection_end)}
		label:=enriched_symbol_text(&name,start,selection_start,selection_end,snapshot) or {Label{name.clone(),[ByteRange{0,name.len}],selection}}
		output<<OutlineItem{depth:depth,range:range,selection_range:selection,source_range_for_text:label.source_range,text:arc.new(label.text.clone()),name_ranges:label.name_ranges.clone()}
		if symbol.children.len>0 {flatten_document_symbols(&symbol.children,snapshot,depth+1,mut output)}
	}
}
fn trim_symbol_line(text &string) string {
	mut start:=0;mut end:=0;mut offset:=0;mut found:=false
	for ch in text.runes() {
		width:=ch.length_in_bytes()
		if !utf8.is_space(ch) {if !found {start=offset;found=true};end=offset+width}
		offset+=width
	}
	return if found {text[start..end]}else{''.to_owned()}
}
pub struct Label {pub: text string name_ranges []ByteRange source_range AnchorRange}
// Include text from the symbol's range start through its selection end to
// enrich labels such as "Foo" into "struct Foo". Only the same-line prefix
// participates, so attributes and decorators on previous lines stay excluded.
pub fn enriched_symbol_text(name &string,range_start PointUtf16,selection_start PointUtf16,selection_end PointUtf16,snapshot &Snapshot) ?Label {
	text_start:=if range_start.row==selection_start.row {range_start} else {PointUtf16{selection_start.row,0}}
	start:=snapshot.point_utf16_to_offset(text_start)
	end:=snapshot.point_utf16_to_offset(selection_end)
	if start>=end {return none}
	raw:=snapshot.text[start..end]
	mut leading:=0
	for ch in raw.runes() {if !utf8.is_space(ch) {break};leading+=ch.length_in_bytes()}
	trimmed:=raw[leading..]
	if trimmed.len<=name.len || !trimmed.ends_with(*name) {return none}
	return Label{trimmed.clone(),[ByteRange{trimmed.len-name.len,trimmed.len}],AnchorRange{Anchor{start+leading,.right},Anchor{end,.left}}}
}
