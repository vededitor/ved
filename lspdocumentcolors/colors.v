module lspdocumentcolors

import sync.arc

pub struct PointUtf16 {pub: row u32 column u32}
pub struct Range {pub: start PointUtf16 end PointUtf16}
pub struct Rgba {pub: red f32 green f32 blue f32 alpha f32}
pub struct TextEdit implements IClone {pub: range Range new_text string}
pub struct ColorPresentation implements IClone {pub: label arc.Arc[string] text_edit ?TextEdit additional_text_edits []TextEdit}
pub struct DocumentColor implements IClone {
pub:
	lsp_range Range
	color Rgba
pub mut:
	resolved bool
	color_presentations []ColorPresentation
}
pub struct DocumentColors implements IClone {pub: colors []DocumentColor}
pub fn same_color(left &DocumentColor, right &DocumentColor) bool {
	if left.lsp_range != right.lsp_range || left.color != right.color || left.resolved != right.resolved || left.color_presentations.len != right.color_presentations.len {return false}
	for i, presentation in left.color_presentations {
		other := &right.color_presentations[i]
		if *presentation.label.get() != *other.label.get() || presentation.text_edit != other.text_edit || presentation.additional_text_edits != other.additional_text_edits {return false}
	}
	return true
}
fn extend_unique(mut destination []DocumentColor, incoming &[]DocumentColor) {
	for color in *incoming {
		mut found := false
		for existing in destination {if same_color(&existing, &color) {found = true; break}}
		if !found {destination << color.clone()}
	}
}
pub struct Version implements IClone {pub: clocks map[u64]u64}
pub fn (version &Version) changed_since(other &Version) bool {
	for id, value in version.clocks {if value > (other.clocks[id] or {u64(0)}) {return true}}
	return false
}
pub struct Buffer implements Drop {pub: id u64 release fn(u64) = no_release}
pub struct TaskHandle implements Drop {pub: id u64 release fn(u64) = no_release}
pub struct RequestHandle implements Drop {pub: id u64 release fn(u64) = no_release mut: closed bool}
pub struct StoreHandle implements Drop {pub: id u64 release fn(u64) = no_release}
fn no_release(_ u64) {}
pub fn (mut buffer Buffer) drop() {buffer.release(buffer.id)}
pub fn (mut task TaskHandle) drop() {task.release(task.id)}
pub fn (mut request RequestHandle) drop() {if !request.closed {request.closed=true;request.release(request.id)}}
pub fn (mut store StoreHandle) drop() {store.release(store.id)}
pub struct ColorTask {pub: ready bool values DocumentColors shared arc.Arc[TaskHandle]}
pub struct RunningFetch implements IClone {pub: id u64 version Version servers map[u64]bool task arc.Arc[TaskHandle]}
pub struct DocumentColorData implements IClone {
pub mut:
	colors map[u64][]DocumentColor
	fetched_servers map[u64]bool
	colors_update ?RunningFetch
}
pub fn (data &DocumentColorData) running_id() ?u64 {if running := data.colors_update {return running.id}; return none}
fn (data &DocumentColorData) running_queries(server u64) bool {if running := data.colors_update {return server in running.servers}; return false}
fn (data &DocumentColorData) running_covers(version &Version, missing ?map[u64]bool) bool {
	if running := data.colors_update {
		if version.changed_since(&running.version) {return false}
		if required := missing {for id, _ in required {if id !in running.servers {return false}}}
		return true
	}
	return false
}
fn (data &DocumentColorData) running_task() arc.Arc[TaskHandle] {
	if running := data.colors_update {return running.task.clone()}
	panic('no running color task')
}
pub fn (mut data DocumentColorData) remove_server_data(server u64) {
	data.colors.delete(server)
	data.fetched_servers.delete(server)
	if data.running_queries(server) {data.colors_update = none}
}
pub fn (mut data DocumentColorData) evict(server ?u64) {
	if id := server {data.remove_server_data(id)} else {data.colors.clear(); data.fetched_servers.clear(); data.colors_update = none}
}
pub struct LspData implements IClone {pub mut: buffer_version Version has_document_colors bool document_colors DocumentColorData}
pub struct LspStore {pub mut: lsp_data map[u64]LspData}
pub struct FetchJob {pub: buffer arc.Arc[Buffer] fetch_id u64 query_version Version queried_servers map[u64]bool for_servers ?map[u64]bool}
pub struct DecodedColors implements IClone {pub: server_id u64 colors []DocumentColor error_message ?string}
pub struct RemoteBatch implements IClone {pub: available bool responses []DecodedColors}
pub struct RemoteRequest {pub: buffer arc.Arc[Buffer] transport RequestHandle}
// Some ownership inference paths through native interface results do not emit
// automatic cleanup. An explicit idempotent close preserves Rust's scope drop.
pub fn (mut request RemoteRequest) close() {request.buffer.drop();request.transport.drop()}
pub struct Fetched {pub: available bool colors map[u64][]DocumentColor}
pub struct ProtoEdit implements IClone {pub: valid bool = true range Range text string}
pub struct ProtoPresentation implements IClone {pub: label string text_edit ?ProtoEdit additional_text_edits []ProtoEdit}
pub struct LocalPresentation implements IClone {pub: label string text_edit ?TextEdit additional_text_edits ?[]TextEdit}
pub struct ProtoColorInfo {pub: color Rgba start ?PointUtf16 end ?PointUtf16}
pub struct PresentationRequest {pub: project_id u64 server_id u64 buffer_id u64 color ?ProtoColorInfo}

// Native GPUI task scheduling, project settings, RPC/LSP requests, and wire-edit
// codecs are explicit missing-module boundaries. schedule owns the buffer/job;
// it executes run_fetch after the translated debounce and resolves its task.
pub interface Host {
mut:
	version(buffer u64) Version
	current_servers(buffer u64) map[u64]bool
	next_fetch_id() u64
	schedule(job FetchJob) arc.Arc[TaskHandle]
	await_colors(task &TaskHandle) !DocumentColors
	delay_milliseconds(milliseconds int)
	emit_refresh(server ?u64)
	downstream_refresh(server ?u64) !
	upstream_project() ?u64
	capable_for_proto(buffer u64) bool
	request_timeout() int
	start_remote(project u64, buffer arc.Arc[Buffer], filter ?u64, timeout int) RemoteRequest
	retain_store() ?arc.Arc[StoreHandle]
	await_remote(request_id u64, store_id u64) !RemoteBatch
	request_local(buffer u64, for_servers ?map[u64]bool) []DecodedColors
	remote_presentations(request PresentationRequest) ![]ProtoPresentation
	local_path(buffer u64) ?string
	has_local_server(buffer u64, server u64) bool
	text_document_identifier(path &string) !string
	local_presentations(server u64, uri string, color Rgba, range Range, timeout int) ![]LocalPresentation
	deserialize_edit(edit &ProtoEdit) ?TextEdit
	serialize_edit(edit TextEdit) ProtoEdit
	decode_buffer_id(raw u64) !u64
	existing_buffer(id u64) !arc.Arc[Buffer]
	log_error(message string)
}
pub fn (mut store LspStore) refresh_document_colors(server ?u64, mut host Host) {
	for id in store.lsp_data.keys() {
		mut data := store.lsp_data[id].clone()
		if data.has_document_colors {data.document_colors.evict(server)}
		store.lsp_data[id] = data
	}
	host.emit_refresh(server)
	host.downstream_refresh(server) or {host.log_error('sending refresh document colors downstream: ' + err.msg())}
}
pub fn handle_refresh_document_colors(mut store LspStore, server ?u64, mut host Host) {
	store.refresh_document_colors(server, mut host)
}
fn missing_servers(mut data DocumentColorData, current &map[u64]bool) ?map[u64]bool {
	if current.len == 0 {return none}
	for id in data.colors.keys() {if id !in *current {data.colors.delete(id)}}
	for id in data.fetched_servers.keys() {if id !in *current {data.fetched_servers.delete(id)}}
	mut missing := map[u64]bool{}
	for id, _ in *current {if id !in data.fetched_servers {missing[id] = true}}
	if missing.len == 0 {return none}
	return missing
}
fn cached_colors(data &DocumentColorData) DocumentColors {
	mut colors := []DocumentColor{}
	for _, values in data.colors {extend_unique(mut colors, &values)}
	return DocumentColors{colors}
}
pub fn (mut store LspStore) document_colors(buffer arc.Arc[Buffer], mut host Host) ?ColorTask {
	id := buffer.get().id
	version := host.version(id)
	current := host.current_servers(id)
	mut data := if id in store.lsp_data {store.lsp_data[id].clone()} else {LspData{buffer_version:version.clone()}}
	mut servers_to_query := ?map[u64]bool(none)
	if id in store.lsp_data {
		if data.has_document_colors && !version.changed_since(&data.buffer_version) {
			if missing := missing_servers(mut data.document_colors, &current) {servers_to_query = missing}
			else {
				values := cached_colors(&data.document_colors)
				store.lsp_data[id] = data
				return ColorTask{ready:true,values:values,shared:arc.new(TaskHandle{})}
			}
		}
		if data.document_colors.running_covers(&version, servers_to_query) {
			task := data.document_colors.running_task()
			store.lsp_data[id] = data
			return ColorTask{shared:task}
		}
	}
	if version.changed_since(&data.buffer_version) {data = LspData{buffer_version:version.clone()}}
	data.has_document_colors = true
	fetch_id := host.next_fetch_id()
	queried := if servers := servers_to_query {servers.clone()} else {current.clone()}
	filter := if servers := servers_to_query {?map[u64]bool(servers.clone())} else {none}
	task := host.schedule(FetchJob{buffer,fetch_id,version.clone(),queried.clone(),filter})
	data.document_colors.colors_update = RunningFetch{fetch_id,version,queried,task.clone()}
	store.lsp_data[id] = data
	return ColorTask{shared:task}
}
pub fn await_task(task &ColorTask, mut host Host) !DocumentColors {
	if task.ready {return task.values.clone()}
	return host.await_colors(task.shared.get())
}
fn take_finished(mut data DocumentColorData, id u64) bool {
	if running := data.running_id() {if running == id {data.colors_update = none; return true}}
	return false
}
pub fn run_fetch(job &FetchJob, mut store LspStore, mut host Host) !DocumentColors {
	host.delay_milliseconds(30)
	fetched := store.fetch_document_colors_for_buffer(&job.buffer, job.for_servers, mut host) or {
		if job.buffer.get().id in store.lsp_data {
			mut data := store.lsp_data[job.buffer.get().id].clone()
			take_finished(mut data.document_colors, job.fetch_id)
			store.lsp_data[job.buffer.get().id] = data
		}
		return error('fetching document colors: ' + err.msg())
	}
	// Unlike document symbols, this source rejects any changed version before
	// taking the running-fetch slot; it leaves that slot for subsequent reset.
	version := host.version(job.buffer.get().id)
	if version.clocks != job.query_version.clocks {return DocumentColors{}}
	return complete_fetch(job, &fetched, mut store, mut host)
}
pub fn complete_fetch(job &FetchJob, fetched &Fetched, mut store LspStore, mut host Host) DocumentColors {
	id := job.buffer.get().id
	version := host.version(id)
	mut data := if id in store.lsp_data {store.lsp_data[id].clone()} else {LspData{buffer_version:version.clone()}}
	if version.changed_since(&data.buffer_version) {data = LspData{buffer_version:version.clone()}}
	data.has_document_colors = true
	if take_finished(mut data.document_colors, job.fetch_id) && fetched.available {
		if data.buffer_version.clocks == job.query_version.clocks {
			for server, colors in fetched.colors {data.document_colors.colors[server] = colors.clone()}
			for server, _ in job.queried_servers {data.document_colors.fetched_servers[server] = true}
		} else if !data.buffer_version.changed_since(&job.query_version) {
			data.buffer_version = job.query_version.clone()
			data.document_colors.colors = fetched.colors.clone()
			data.document_colors.fetched_servers = job.queried_servers.clone()
		}
	}
	colors := cached_colors(&data.document_colors)
	store.lsp_data[id] = data
	return colors
}
fn collect_response(response &DecodedColors, log_errors bool, mut result map[u64][]DocumentColor, mut host Host) {
	if message := response.error_message {
		if log_errors {host.log_error(message.clone())}
		if response.server_id !in result {result[response.server_id] = []DocumentColor{}}
		return
	}
	mut colors := if response.server_id in result {result[response.server_id].clone()} else {[]DocumentColor{}}
	extend_unique(mut colors, &response.colors)
	result[response.server_id] = colors
}
fn collect_responses(responses &[]DecodedColors, log_errors bool, mut host Host) map[u64][]DocumentColor {
	mut result := map[u64][]DocumentColor{}
	for response in *responses {collect_response(&response, log_errors, mut result, mut host)}
	return result
}
pub fn (mut store LspStore) fetch_document_colors_for_buffer(buffer &arc.Arc[Buffer], for_servers ?map[u64]bool, mut host Host) !Fetched {
	if project := host.upstream_project() {
		if !host.capable_for_proto(buffer.get().id) {return Fetched{}}
		filter := if servers := for_servers {if servers.len == 1 {?u64(servers.keys()[0])} else {none}} else {none}
		mut request := host.start_remote(project, buffer.clone(), filter, host.request_timeout())
		defer {request.close()}
		mut retained_store := host.retain_store() or {return Fetched{}}
		defer {retained_store.drop()}
		responses := host.await_remote(request.transport.id, retained_store.get().id) or {
			host.log_error(err.msg().clone())
			return Fetched{available:true}
		}
		if !responses.available {return Fetched{available:true}}
		return Fetched{true,collect_responses(&responses.responses,true,mut host)}
	}
	responses := host.request_local(buffer.get().id, for_servers)
	return Fetched{true,collect_responses(&responses,false,mut host)}
}
fn decode_presentation(presentation &ProtoPresentation, mut host Host) ColorPresentation {
	mut edit := ?TextEdit(none)
	if value := presentation.text_edit {edit = host.deserialize_edit(&value)}
	mut additional := []TextEdit{}
	for value in presentation.additional_text_edits {if parsed := host.deserialize_edit(&value) {additional << parsed}}
	return ColorPresentation{arc.new(presentation.label.clone()),edit,additional}
}
pub fn (mut store LspStore) resolve_color_presentation(color DocumentColor, buffer arc.Arc[Buffer], server u64, mut host Host) !DocumentColor {
	if color.resolved {return color}
	mut result := color
	if project := host.upstream_project() {
		request := PresentationRequest{project,server,buffer.get().id,ProtoColorInfo{result.color,result.lsp_range.start,result.lsp_range.end}}
		presentations := host.remote_presentations(request) or {return error('color presentation proto request: ' + err.msg())}
		mut decoded := []ColorPresentation{}
		for presentation in presentations {decoded << decode_presentation(&presentation, mut host)}
		result.resolved = true
		result.color_presentations = decoded
		return result
	}
	path := host.local_path(buffer.get().id) or {return error('buffer with the missing path')}
	if !host.has_local_server(buffer.get().id, server) {return result}
	uri := host.text_document_identifier(&path)!
	presentations := host.local_presentations(server, uri, result.color, result.lsp_range, host.request_timeout()) or {return error('color presentation resolve LSP request: ' + err.msg())}
	mut decoded := []ColorPresentation{}
	for presentation in presentations {
		additional := if edits := presentation.additional_text_edits {edits.clone()} else {[]TextEdit{}}
		decoded << ColorPresentation{arc.new(presentation.label.clone()),presentation.text_edit,additional}
	}
	result.color_presentations = decoded
	result.resolved = true
	return result
}
pub fn handle_get_color_presentation(request PresentationRequest, mut store LspStore, mut host Host) ![]ProtoPresentation {
	id := host.decode_buffer_id(request.buffer_id)!
	buffer := host.existing_buffer(id)!
	info := request.color or {return error('invalid color resolve request')}
	start := info.start or {return error('invalid color resolve request')}
	end := info.end or {return error('invalid color resolve request')}
	color := DocumentColor{lsp_range:Range{start,end},color:info.color}
	resolved := store.resolve_color_presentation(color, buffer, request.server_id, mut host) or {return error('resolving color presentation: ' + err.msg())}
	mut output := []ProtoPresentation{}
	for presentation in resolved.color_presentations {
		mut edit := ?ProtoEdit(none)
		if value := presentation.text_edit {edit = host.serialize_edit(value.clone())}
		mut additional := []ProtoEdit{}
		for value in presentation.additional_text_edits {additional << host.serialize_edit(value.clone())}
		output << ProtoPresentation{presentation.label.get().clone(),edit,additional}
	}
	return output
}
