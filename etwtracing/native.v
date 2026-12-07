module etwtracing

import sync.arc

// NativeApi owns its retained state. Returned IDs represent owned native
// references. Path join and Debug formatting use the host standard library
// semantics; in particular, Windows path separators and escaped control
// characters must not be approximated by the V adapter. Serde adapters honor
// the source internally tagged status/command JSON representation.
// split_socket returns owned halves and leaves an owned empty
// stream wrapper whose release must not close those halves.
pub interface NativeApi {
	supported() bool
	release_resource(kind ResourceKind, id u64)
	remove_file(path &string) !
	temp_dir() string
	path_join(base &string, name &string) string
	debug_string(value &string) string
	process_id() u32
	current_exe() !string
	bind_socket(path &string) !u64
	accept_socket(listener u64) !u64
	split_socket(socket u64) SplitIds
	connect_socket(path &string) !u64
	launch_elevated(operation &string, file &string, args &string, hidden bool) u64
	co_initialize_multithreaded() !
	create_instance(name &string, class_id ClassId, class_context u32) !u64
	profile_load_file(profile u64, name &string, context &string) ComCall
	profile_load_string(profile u64, xml &string) ComCall
	collection_add(collection u64, profile u64, variant_bool i16) ComCall
	control_start(control u64, collection u64) ComCall
	control_cancel(control u64) ComCall
	control_save(control u64, path &string, collection u64) ComCall
	cast(resource u64, kind ResourceKind) ?u64
	format_error(hresult i32, source u64) ?FormattedError
	parsing_line(source u64) ?u32
	parsing_column(source u64) ?u32
	info_string(source u64, field InfoString) ?string
	control_object_type(source u64) ?ObjectType
	control_hresult(source u64) ?HResult
	inner_error(source u64) ?u64
	serialize(message &WireMessage) !string
	deserialize(line &string, domain MessageDomain) !WireMessage
	write_all(writer u64, text &string) !
	flush(writer u64) !
	read_line(reader u64) !string
	log_error(message &string)
}

struct NativeState implements Owned, Drop {
mut:
	api      []NativeApi
	released bool
}

fn (mut state NativeState) drop() {
	if state.released { return }
	state.released = true
	for state.api.len > 0 { drop_owned(state.api.pop()) }
	unsafe { state.api.free() }
}

pub struct Runtime implements Owned, Drop {
mut:
	state arc.Arc[NativeState]
}

// The erased backend must own its captures and must not retain any V argument
// borrow. Calls must be thread-safe; synchronize individual native resources.
// Blocking reads/accepts must not hold a lock required by a different resource
// or by writes needed to complete that read. Runtime adds no global call lock.
@[unsafe]
pub fn native_runtime(api NativeApi) Runtime {
	return Runtime{ state: arc.new(NativeState{ api: [api] }) }
}

pub fn (runtime &Runtime) clone() Runtime { return Runtime{ state: runtime.state.clone() } }

pub fn (runtime &Runtime) strong_count() u64 { return runtime.state.strong_count() }

pub fn (mut runtime Runtime) drop() { runtime.state.drop() }

fn (runtime &Runtime) native_supported() bool {
	state := runtime.state.get()
	return state.api[0].supported()
}

fn (runtime &Runtime) native_release_resource(kind ResourceKind, id u64) {
	state := runtime.state.get()
	state.api[0].release_resource(kind, id)
}

fn (runtime &Runtime) native_remove_file(path &string) ! {
	state := runtime.state.get()
	return state.api[0].remove_file(path)
}

fn (runtime &Runtime) native_temp_dir() string {
	state := runtime.state.get()
	return state.api[0].temp_dir()
}

fn (runtime &Runtime) native_path_join(base &string, name &string) string {
	state := runtime.state.get()
	return state.api[0].path_join(base, name)
}

fn (runtime &Runtime) native_debug_string(value &string) string {
	state := runtime.state.get()
	return state.api[0].debug_string(value)
}

fn (runtime &Runtime) native_process_id() u32 {
	state := runtime.state.get()
	return state.api[0].process_id()
}

fn (runtime &Runtime) native_current_exe() !string {
	state := runtime.state.get()
	return state.api[0].current_exe()
}

fn (runtime &Runtime) native_bind_socket(path &string) !u64 {
	state := runtime.state.get()
	return state.api[0].bind_socket(path)
}

fn (runtime &Runtime) native_accept_socket(listener u64) !u64 {
	state := runtime.state.get()
	return state.api[0].accept_socket(listener)
}

fn (runtime &Runtime) native_split_socket(socket u64) SplitIds {
	state := runtime.state.get()
	return state.api[0].split_socket(socket)
}

fn (runtime &Runtime) native_connect_socket(path &string) !u64 {
	state := runtime.state.get()
	return state.api[0].connect_socket(path)
}

fn (runtime &Runtime) native_launch_elevated(operation &string, file &string, args &string, hidden bool) u64 {
	state := runtime.state.get()
	return state.api[0].launch_elevated(operation, file, args, hidden)
}

fn (runtime &Runtime) native_co_initialize_multithreaded() ! {
	state := runtime.state.get()
	return state.api[0].co_initialize_multithreaded()
}

fn (runtime &Runtime) native_create_instance(name &string, class_id ClassId, class_context u32) !u64 {
	state := runtime.state.get()
	return state.api[0].create_instance(name, class_id, class_context)
}

fn (runtime &Runtime) native_profile_load_file(profile u64, name &string, context &string) ComCall {
	state := runtime.state.get()
	return state.api[0].profile_load_file(profile, name, context)
}

fn (runtime &Runtime) native_profile_load_string(profile u64, xml &string) ComCall {
	state := runtime.state.get()
	return state.api[0].profile_load_string(profile, xml)
}

fn (runtime &Runtime) native_collection_add(collection u64, profile u64, variant_bool i16) ComCall {
	state := runtime.state.get()
	return state.api[0].collection_add(collection, profile, variant_bool)
}

fn (runtime &Runtime) native_control_start(control u64, collection u64) ComCall {
	state := runtime.state.get()
	return state.api[0].control_start(control, collection)
}

fn (runtime &Runtime) native_control_cancel(control u64) ComCall {
	state := runtime.state.get()
	return state.api[0].control_cancel(control)
}

fn (runtime &Runtime) native_control_save(control u64, path &string, collection u64) ComCall {
	state := runtime.state.get()
	return state.api[0].control_save(control, path, collection)
}

fn (runtime &Runtime) native_cast(resource u64, kind ResourceKind) ?u64 {
	state := runtime.state.get()
	return state.api[0].cast(resource, kind)
}

fn (runtime &Runtime) native_format_error(hresult i32, source u64) ?FormattedError {
	state := runtime.state.get()
	return state.api[0].format_error(hresult, source)
}

fn (runtime &Runtime) native_parsing_line(source u64) ?u32 {
	state := runtime.state.get()
	return state.api[0].parsing_line(source)
}

fn (runtime &Runtime) native_parsing_column(source u64) ?u32 {
	state := runtime.state.get()
	return state.api[0].parsing_column(source)
}

fn (runtime &Runtime) native_info_string(source u64, field InfoString) ?string {
	state := runtime.state.get()
	return state.api[0].info_string(source, field)
}

fn (runtime &Runtime) native_control_object_type(source u64) ?ObjectType {
	state := runtime.state.get()
	return state.api[0].control_object_type(source)
}

fn (runtime &Runtime) native_control_hresult(source u64) ?HResult {
	state := runtime.state.get()
	return state.api[0].control_hresult(source)
}

fn (runtime &Runtime) native_inner_error(source u64) ?u64 {
	state := runtime.state.get()
	return state.api[0].inner_error(source)
}

fn (runtime &Runtime) native_serialize(message &WireMessage) !string {
	state := runtime.state.get()
	return state.api[0].serialize(message)
}

fn (runtime &Runtime) native_deserialize(line &string, domain MessageDomain) !WireMessage {
	state := runtime.state.get()
	return state.api[0].deserialize(line, domain)
}

fn (runtime &Runtime) native_write_all(writer u64, text &string) ! {
	state := runtime.state.get()
	return state.api[0].write_all(writer, text)
}

fn (runtime &Runtime) native_flush(writer u64) ! {
	state := runtime.state.get()
	return state.api[0].flush(writer)
}

fn (runtime &Runtime) native_read_line(reader u64) !string {
	state := runtime.state.get()
	return state.api[0].read_line(reader)
}

fn (runtime &Runtime) native_log_error(message &string) {
	state := runtime.state.get()
	state.api[0].log_error(message)
}

struct ResourceState implements Owned, Drop {
	kind ResourceKind
	id   u64
mut:
	runtime Runtime
}

fn (mut state ResourceState) drop() {
	state.runtime.native_release_resource(state.kind, state.id)
	state.runtime.drop()
}

pub struct Resource implements Owned, Drop {
mut:
	state arc.Arc[ResourceState]
}

fn resource(runtime &Runtime, kind ResourceKind, id u64) Resource {
	return Resource{ state: arc.new(ResourceState{ runtime: runtime.clone(), kind: kind, id: id }) }
}

// Adopt one owned native reference acquired by an external adapter. The
// runtime's release_resource implementation must understand this kind and ID.
@[unsafe]
pub fn (runtime &Runtime) adopt(kind ResourceKind, id u64) Resource {
	return resource(runtime, kind, id)
}

pub fn (resource &Resource) clone() Resource { return Resource{ state: resource.state.clone() } }

pub fn (resource &Resource) id() u64 { return resource.state.get().id }

pub fn (resource &Resource) kind() ResourceKind { return resource.state.get().kind }

fn (resource &'a Resource) runtime['a]() &'a Runtime { return &resource.state.get().runtime }

pub fn (mut resource Resource) drop() { resource.state.drop() }

fn (source &Resource) cast(kind ResourceKind) ?Resource {
	runtime := source.runtime()
	id := runtime.native_cast(source.id(), kind) or { return none }
	return resource(runtime, kind, id)
}
