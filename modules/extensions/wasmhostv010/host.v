module wasmhostv010

import sync.arc
import json2
import modules.foundation.relpath

pub struct Maybe[T] {
pub:
	value ?T
}

pub const min_version = '0.1.0'

pub struct Command {
pub:
	command string
	args    []string
	env     map[string]string
}

pub struct LatestCommand {
pub:
	command string
	args    []string
	env     map[string]string
}

pub fn command_from(value Command) LatestCommand {
	return LatestCommand{ command: value.command.clone(), args: value.args.clone(), env: value.env.clone() }
}

pub struct SettingsLocation implements IClone {
pub:
	worktree_id u64
	path        string
}

pub struct LatestSettingsLocation {
pub:
	worktree_id u64
	path        string
}

pub fn settings_location_from(value SettingsLocation) LatestSettingsLocation {
	// Passing the path here causes project settings reads to fail,
	// since the extension passes the absolute path to the worktree,
	// not a relative one like the settings API expects.
	//
	// This has been fixed in the API itself as of v0.2.0. Align the behavior
	// here so that older extensions can also read project settings.
	return LatestSettingsLocation{ worktree_id: value.worktree_id, path: '' }
}

pub enum StatusKind {
	none
	downloading
	checking_for_update
	failed
}

pub struct InstallationStatus {
pub:
	kind          StatusKind
	error_message string
}

pub struct LatestInstallationStatus {
pub:
	kind          StatusKind
	error_message string
}

pub fn installation_status_from(value InstallationStatus) LatestInstallationStatus {
	return match value.kind {
		.none { LatestInstallationStatus{ kind: .none } }
		.downloading { LatestInstallationStatus{ kind: .downloading } }
		.checking_for_update { LatestInstallationStatus{ kind: .checking_for_update } }
		.failed {
			LatestInstallationStatus{ kind: .failed, error_message: value.error_message.clone() }
		}
	}
}

pub enum DownloadedFileType {
	gzip
	gzip_tar
	zip
	uncompressed
}

pub enum LatestDownloadedFileType {
	gzip
	gzip_tar
	zip
	uncompressed
}

pub fn downloaded_file_type_from(value DownloadedFileType) LatestDownloadedFileType {
	return match value {
		.gzip { .gzip }
		.gzip_tar { .gzip_tar }
		.zip { .zip }
		.uncompressed { .uncompressed }
	}
}

pub struct Range {
pub:
	start u32
	end   u32
}

pub struct LatestRange {
pub:
	start u32
	end   u32
}

pub fn range_from(value Range) LatestRange {
	return LatestRange{ start: value.start, end: value.end }
}

pub struct Literal {
pub:
	text           string
	highlight_name ?string
}

pub struct LatestLiteral {
pub:
	text           string
	highlight_name ?string
}

pub type Span = Range | Literal
pub type LatestSpan = LatestRange | LatestLiteral

pub fn literal_from(value Literal) LatestLiteral {
	return LatestLiteral{
		text:           value.text.clone()
		highlight_name: if option_text := value.highlight_name {
			?string(option_text.clone())
		} else {
			none
		}
	}
}

pub fn span_from(value Span) LatestSpan {
	return match value {
		Range { LatestSpan(range_from(value)) }
		Literal { LatestSpan(literal_from(value)) }
	}
}

pub struct CodeLabel {
pub:
	code         string
	spans        []Span
	filter_range Range
}

pub struct LatestCodeLabel {
pub:
	code         string
	spans        []LatestSpan
	filter_range LatestRange
}

pub fn code_label_from(value CodeLabel) LatestCodeLabel {
	mut spans := []LatestSpan{}
	for span in value.spans {
		match span {
			Range { spans << LatestSpan(range_from(span)) }
			Literal {
				spans << LatestSpan(LatestLiteral{
					text:           span.text.clone()
					highlight_name: if option_text := span.highlight_name {
						?string(option_text.clone())
					} else {
						none
					}
				})
			}
		}
	}
	return LatestCodeLabel{ code: value.code.clone(), spans: spans, filter_range: range_from(value.filter_range) }
}

pub enum CompletionTag {
	text
	method
	function
	constructor
	field
	variable
	class
	interface_type
	module_type
	property
	unit
	value
	enum_type
	keyword
	snippet
	color
	file
	reference
	folder
	enum_member
	constant
	struct_type
	event
	operator
	type_parameter
	other
}

pub struct LatestCompletionKind {
pub:
	tag         CompletionTag
	other_value int
}

pub struct CompletionKind {
pub:
	tag         CompletionTag
	other_value int
}

pub fn completion_kind_from(value LatestCompletionKind) CompletionKind {
	return CompletionKind{
		tag:         value.tag
		other_value: if value.tag == .other {
			value.other_value
		} else {
			0
		}
	}
}

pub enum InsertTag {
	plain_text
	snippet
	other
}

pub struct LatestInsertTextFormat {
pub:
	tag         InsertTag
	other_value int
}

pub struct InsertTextFormat {
pub:
	tag         InsertTag
	other_value int
}

pub fn insert_text_format_from(value LatestInsertTextFormat) InsertTextFormat {
	return InsertTextFormat{
		tag:         value.tag
		other_value: if value.tag == .other {
			value.other_value
		} else {
			0
		}
	}
}

pub struct LatestCompletion {
pub:
	label              string
	detail             ?string
	kind               ?LatestCompletionKind
	insert_text_format ?LatestInsertTextFormat
}

pub struct Completion {
pub:
	label              string
	detail             ?string
	kind               ?CompletionKind
	insert_text_format ?InsertTextFormat
}

pub fn completion_from(value LatestCompletion) Completion {
	mut kind := ?CompletionKind(none)
	if k := value.kind { kind = completion_kind_from(k) }
	mut format := ?InsertTextFormat(none)
	if f := value.insert_text_format { format = insert_text_format_from(f) }
	return Completion{
		label:              value.label.clone()
		detail:             if option_text := value.detail {
			?string(option_text.clone())
		} else {
			none
		}
		kind:               kind
		insert_text_format: format
	}
}

pub enum SymbolTag {
	file
	module_type
	namespace
	package
	class
	method
	property
	field
	constructor
	enum_type
	interface_type
	function
	variable
	constant
	string_type
	number
	boolean
	array
	object
	key
	null_type
	enum_member
	struct_type
	event
	operator
	type_parameter
	other
}

pub struct LatestSymbolKind {
pub:
	tag         SymbolTag
	other_value int
}

pub struct SymbolKind {
pub:
	tag         SymbolTag
	other_value int
}

pub fn symbol_kind_from(value LatestSymbolKind) SymbolKind {
	return SymbolKind{
		tag:         value.tag
		other_value: if value.tag == .other {
			value.other_value
		} else {
			0
		}
	}
}

pub struct LatestSymbol {
pub:
	name string
	kind LatestSymbolKind
}

pub struct Symbol {
pub:
	name string
	kind SymbolKind
}

pub fn symbol_from(value LatestSymbol) Symbol {
	return Symbol{ name: value.name.clone(), kind: symbol_kind_from(value.kind) }
}

pub struct LinkerHandle implements Drop {
pub:
	id      u64
	release fn (u64) = ignore_release
}

pub fn (mut handle LinkerHandle) drop() { handle.release(handle.id) }

pub struct LinkerCache {
mut:
	value ?arc.Arc[LinkerHandle]
}

pub interface LinkerHost {
mut:
	build_linker() !LinkerHandle
}

pub fn linker(mut cache LinkerCache, mut host LinkerHost) !arc.Arc[LinkerHandle] {
	if existing := cache.existing() { return existing }
	owner := arc.new(host.build_linker()!)
	cache.value = owner.clone()
	return owner
}

pub enum HttpMethod {
	get
	post
	put
	delete
	head
	options
	patch
}

pub fn http_method_from(value HttpMethod) string {
	return match value {
		.get { 'GET' }
		.post { 'POST' }
		.put { 'PUT' }
		.delete { 'DELETE' }
		.head { 'HEAD' }
		.options { 'OPTIONS' }
		.patch { 'PATCH' }
	}
}

pub enum RedirectKind {
	no_follow
	follow_limit
	follow_all
}

pub struct RedirectPolicy {
pub:
	kind  RedirectKind
	limit u32
}

pub struct Header implements IClone {
pub:
	name          string
	value         string
	value_is_text bool = true
}

pub struct HttpRequest {
pub:
	method          HttpMethod
	url             string
	headers         []Header
	body            ?[]u8
	redirect_policy RedirectPolicy
}

pub struct NativeRequest {
pub:
	method          string
	url             string
	headers         []Header
	body            []u8
	redirect_policy RedirectPolicy
}

pub struct HttpResponse {
pub:
	body    []u8
	headers []Header
}

pub struct HttpHandle implements Drop {
pub:
	id      u64
	release fn (u64) = ignore_release
}

pub fn (mut handle HttpHandle) drop() { handle.release(handle.id) }

pub fn ignore_release(_ u64) {}

pub struct NativeResponse {
pub:
	status  int
	headers []Header
	stream  arc.Arc[HttpHandle]
}

pub struct GuestResult[T] {
pub:
	value         ?T
	error_message ?string
}

pub type RequestValidator = fn (request &NativeRequest) !

pub fn unavailable_request_validator(_ &NativeRequest) ! {
	return error('native HTTP request builder adapter is not connected')
}

pub fn convert_request(request &HttpRequest, validate RequestValidator) !NativeRequest {
	for header in request.headers {
		if header.name.len == 0 { return error('invalid HTTP header') }
		for byte in header.name.bytes() {
			if !(byte >= `a` && byte <= `z`) && !(byte >= `A` && byte <= `Z`)
				&& !(byte >= `0` && byte <= `9`)
				&& byte !in [u8(33), 35, 36, 37, 38, 39, 42, 43, 45, 46, 94, 95, 96, 124, 126] {
				return error('invalid HTTP header')
			}
		}
		for byte in header.value.bytes() {
			if (byte < 32 && byte != 9) || byte == 127 { return error('invalid HTTP header') }
		}
	}
	mut body := []u8{}
	if bytes := request.body { body = bytes.clone() }
	converted := NativeRequest{ method: http_method_from(request.method), url: request.url.clone(), headers: request.headers.clone(), body: body, redirect_policy: request.redirect_policy }
	// The native http::Request builder owns URI parsing and any platform-specific
	// header validation. Its errors occur during conversion, before HTTP send.
	validate(&converted)!
	return converted
}

pub struct BinarySettings {
pub:
	path      ?string
	arguments ?[]string
}

pub struct LspSettings {
pub:
	binary                 ?BinarySettings
	settings               ?string
	initialization_options ?string
}

// NativeHost is the missing Wasmtime table, HTTP, worktree, settings and filesystem boundary.
// It borrows requests and returns owning responses; retained native streams have real Arc owners.
pub interface NativeHost {
mut:
	validate_resource(resource u32, kind &string) !
	kv_insert(resource u32, key &string, value &string) !
	worktree_id(resource u32) !u64
	worktree_root(resource u32) !string
	worktree_read(resource u32, path &string) !string
	worktree_environment(resource u32) !map[string]string
	worktree_which(resource u32, name &string) !Maybe[string]
	request_validator() RequestValidator
	send(request &NativeRequest) !NativeResponse
	read_all(stream u64) ![]u8
	read_chunk(stream u64, capacity int) ![]u8
	language_settings(location ?SettingsLocation, language ?string) !u32
	lsp_settings(location ?SettingsLocation, name ?string) !LspSettings
	update_status(source u64, server_name &string, status &LatestInstallationStatus)
	create_dir(path &string) !
	writable_path(extension_id &string, path &string) !string
	write_file(path &string, bytes &[]u8) !
	extract(path &string, kind DownloadedFileType, bytes &[]u8) !
	make_executable(path &string) !
}

pub struct State {
pub:
	extension_id  string
	work_dir      string
	status_source u64
pub mut:
	host NativeHost
mut:
	streams       map[u32]arc.Arc[HttpHandle]
	next_resource u32 = 1
}

pub fn (mut state State) insert(resource u32, key string, value string) !GuestResult[bool] {
	borrowed_literal_0 := 'key-value-store'

	state.host.validate_resource(resource, &borrowed_literal_0)!
	state.host.kv_insert(resource, &key, &value) or { return GuestResult[bool]{ error_message: err.msg() } }
	return GuestResult[bool]{ value: true }
}

pub fn (mut state State) drop_key_value_store(_ u32) {
	// We only ever hand out borrows of key-value stores.
}

pub fn (mut state State) id(resource u32) !u64 { return state.host.worktree_id(resource) }

pub fn (mut state State) root_path(resource u32) !string {
	return state.host.worktree_root(resource)
}

pub fn (mut state State) read_text_file(resource u32, path string) !GuestResult[string] {
	borrowed_literal_1 := 'worktree'

	state.host.validate_resource(resource, &borrowed_literal_1)!
	value := state.host.worktree_read(resource, &path) or { return GuestResult[string]{ error_message: err.msg() } }
	return GuestResult[string]{ value: value }
}

pub fn (mut state State) shell_env(resource u32) !map[string]string {
	return state.host.worktree_environment(resource)
}

pub fn (mut state State) which(resource u32, name string) !Maybe[string] {
	return state.host.worktree_which(resource, &name)
}

pub fn (mut state State) drop_worktree(_ u32) {
	// We only ever hand out borrows of worktrees.
}

pub fn convert_response(response &NativeResponse, mut host NativeHost) !HttpResponse {
	mut headers := []Header{}
	for header in response.headers {
		headers << Header{
			name:  header.name.clone()
			value: if header.value_is_text {
				header.value.clone()
			} else {
				''
			}
		}
	}
	body := host.read_all(response.stream.get().id)!
	return HttpResponse{ body: body, headers: headers }
}

pub fn (mut state State) fetch(request HttpRequest) GuestResult[HttpResponse] {
	validate := state.host.request_validator()
	converted := convert_request(&request, validate) or { return GuestResult[HttpResponse]{ error_message: err.msg() } }
	response := state.host.send(&converted) or { return GuestResult[HttpResponse]{ error_message: err.msg() } }
	return finish_buffered_response(response, &request.url, mut state.host)
}

fn finish_buffered_response(response NativeResponse, url &string, mut host NativeHost) GuestResult[HttpResponse] {
	if response.status >= 400 && response.status <= 599 {
		return GuestResult[HttpResponse]{ error_message: "failed to fetch '${*url}': status code ${response.status}" }
	}
	result := convert_response(&response, mut host) or { return GuestResult[HttpResponse]{ error_message: err.msg() } }
	return GuestResult[HttpResponse]{ value: result }
}

pub fn (mut state State) fetch_stream(request HttpRequest) !GuestResult[u32] {
	// Request conversion is a Wasmtime trap; the send result is a guest error.
	validate := state.host.request_validator()
	converted := convert_request(&request, validate)!
	response := state.host.send(&converted) or { return GuestResult[u32]{ error_message: err.msg() } }
	return retain_response_stream(response, mut state)
}

fn retain_response_stream(response NativeResponse, mut state State) GuestResult[u32] {
	if state.next_resource == 0 {
		return GuestResult[u32]{ error_message: 'resource table exhausted' }
	}
	resource := state.next_resource
	state.next_resource++
	state.streams[resource] = response.stream.clone()
	return GuestResult[u32]{ value: resource }
}

pub fn (mut state State) next_chunk(resource u32) !GuestResult[[]u8] {
	if resource !in state.streams { return error('invalid HTTP response stream resource') }
	retained := state.streams[resource].clone()
	return read_owned_chunk(retained, mut state.host)
}

fn read_owned_chunk(retained arc.Arc[HttpHandle], mut host NativeHost) GuestResult[[]u8] {
	buffer := host.read_chunk(retained.get().id, 8192) or { return GuestResult[[]u8]{ error_message: err.msg() } } // 8KB buffer
	if buffer.len == 0 { return GuestResult[[]u8]{} }
	return GuestResult[[]u8]{ value: buffer }
}

pub fn (mut state State) drop_http_stream(_ u32) {
	// The v0.1.0 host drop implementation is intentionally a no-op; the owning table lives in State.
}

pub fn (mut state State) get_settings(location ?SettingsLocation, category string, key ?string) GuestResult[string] {
	mut valid_location := ?SettingsLocation(none)
	if selected := location {
		if normalized := relpath.new_path(&selected.path, .unix) {
			owned_path := normalized.into_owned()
			valid_location = SettingsLocation{ worktree_id: selected.worktree_id, path: owned_path.text() }
		}
	}
	if category == 'language' {
		tab_size := state.host.language_settings(valid_location, key) or { return GuestResult[string]{ error_message: err.msg() } }
		return GuestResult[string]{ value: '{"tab_size":${tab_size}}' }
	} else if category == 'lsp' {
		settings := state.host.lsp_settings(valid_location, key) or { return GuestResult[string]{ error_message: err.msg() } }
		mut binary_json := 'null'.to_owned()
		if binary := settings.binary {
			path := if value := binary.path { json2.encode(value) } else { 'null' }
			encoded_arguments := if value := binary.arguments {
				json2.encode(value)
			} else {
				'null'
			}
			binary_json = '{"path":${path},"arguments":${encoded_arguments}}'
		}
		raw_settings := settings.settings or { 'null' }
		options := settings.initialization_options or { 'null' }
		return GuestResult[string]{ value: '{"binary":${binary_json},"settings":${raw_settings},"initialization_options":${options}}' }
	}
	return GuestResult[string]{ error_message: 'Unknown settings category: ${category}' }
}

pub fn (mut state State) set_language_server_installation_status(server_name string, status InstallationStatus) {
	converted := installation_status_from(status)
	state.host.update_status(state.status_source, &server_name, &converted)
}

pub fn (mut state State) download_file(url string, path string, file_type DownloadedFileType) GuestResult[bool] {
	work_dir := '${state.work_dir.trim_right('/')}/${state.extension_id}'
	state.host.create_dir(&work_dir) or { return GuestResult[bool]{ error_message: err.msg() } }
	destination := state.host.writable_path(&state.extension_id, &path) or { return GuestResult[bool]{ error_message: err.msg() } }
	request := NativeRequest{ method: 'GET', url: url.clone(), redirect_policy: RedirectPolicy{ kind: .follow_all } }
	validate := state.host.request_validator()
	validate(&request) or { return GuestResult[bool]{ error_message: 'downloading release: ${err.msg()}' } }
	response := state.host.send(&request) or { return GuestResult[bool]{ error_message: 'downloading release: ${err.msg()}' } }
	return finish_download(response, &destination, &path, file_type, mut state.host)
}

fn finish_download(response NativeResponse, destination &string, path &string, file_type DownloadedFileType, mut host NativeHost) GuestResult[bool] {
	if response.status < 200 || response.status >= 300 {
		return GuestResult[bool]{ error_message: 'download failed with status ${response.status}' }
	}
	body := host.read_all(response.stream.get().id) or { return GuestResult[bool]{ error_message: err.msg() } }
	if file_type == .uncompressed {
		host.write_file(destination, &body) or { return GuestResult[bool]{ error_message: err.msg() } }
	} else {
		host.extract(destination, file_type, &body) or {
			message := if file_type == .zip {
				'unzipping ${*path} archive: ${err.msg()}'
			} else {
				err.msg()
			}
			return GuestResult[bool]{ error_message: message }
		}
	}
	return GuestResult[bool]{ value: true }
}

pub fn (mut state State) make_file_executable(path string) !GuestResult[bool] {
	destination := state.host.writable_path(&state.extension_id, &path)!
	state.host.make_executable(&destination) or { return GuestResult[bool]{ error_message: 'setting permissions for path ${destination}: ${err.msg()}' } }
	return GuestResult[bool]{ value: true }
}

fn (cache &LinkerCache) existing() ?arc.Arc[LinkerHandle] {
	if cache.value != none { return cache.value.clone() }
	return none
}
