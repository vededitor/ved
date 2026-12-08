module extensionbuilder

import sync.arc

pub const rust_target = 'wasm32-wasip2'
pub const wasi_sdk_version = '34'
pub const wasi_sdk_url = 'https://github.com/WebAssembly/wasi-sdk/releases/download/'
pub const default_compilation_concurrency = u64(3)

pub enum LibraryKind { none rust other }
pub struct GrammarManifestEntry implements Owned, IClone {
pub:
	name string
	repository string
	revision string
	path ?string
}
pub struct Manifest implements Owned, IClone {
pub:
	id string
	library_kind LibraryKind
	grammars []GrammarManifestEntry
pub mut:
	version ?string
}
pub struct CompilationConcurrency implements Copy {
pub:
	unbounded bool
	limit u64 = default_compilation_concurrency
}
pub fn bounded_concurrency(limit u64) !CompilationConcurrency { if limit==0 { return error('compilation concurrency must be nonzero') };return CompilationConcurrency{limit:limit} }
pub struct CompileExtensionOptions implements Copy {
pub:
	release bool
	max_concurrency CompilationConcurrency
}
pub fn dev() CompileExtensionOptions { return CompileExtensionOptions{release:false,max_concurrency:CompilationConcurrency{limit:default_compilation_concurrency}} }

pub struct ExtensionBuilder implements Owned {
pub:
	cache_dir string
	host arc.Arc[Host]
}
pub fn new_builder(host arc.Arc[Host], cache_dir string) ExtensionBuilder { return ExtensionBuilder{cache_dir:cache_dir,host:host} }
pub fn (builder &ExtensionBuilder) clone() ExtensionBuilder { return ExtensionBuilder{cache_dir:builder.cache_dir.clone(),host:builder.host.clone()} }

pub struct ProcessSpec implements Owned, IClone {
pub:
	command string
	args []string
	cwd ?string
	env map[string]string
	inherit_stdout bool
	piped_stderr bool
}
pub struct ProcessOutput implements Owned, IClone {
pub:
	success bool
	stdout []u8
	stderr string
}
pub struct FileMetadata implements Copy {
pub:
	is_file bool
	modified_ns i64
}
pub enum IoErrorKind { not_found other }
pub struct IoError { pub: kind IoErrorKind message string }
pub fn (e IoError) msg() string { return e.message }
pub fn (e IoError) code() int { return int(e.kind) }

pub enum PayloadKind { version_module version_component module_section component_section end custom_section other }
pub struct WasmPayload implements Owned, IClone {
pub:
	kind PayloadKind
	custom_name string
	has_section bool
	section_id u8
	start int
	end int
}

pub struct Host implements Owned {
pub:
	os_name string
	architecture string
	executable_suffix string
	wasi_sdk_path ?string
	populate_defaults fn (&string, mut Manifest) ! = missing_defaults
	run_plan fn (CompilationPlan) ![]CompilationResult = missing_plan
	run fn (&ProcessSpec) !ProcessOutput = missing_process
	read_text fn (&string) !string = missing_text
	read_bytes fn (&string) ![]u8 = missing_bytes
	write_bytes fn (&string, &[]u8) ! = missing_write
	create_dir_all fn (&string) ! = missing_create
	try_exists fn (&string) !bool = missing_exists
	metadata fn (&string) !FileMetadata = missing_metadata
	which fn (&string) !string = missing_which
	parse_cargo_package fn (&string) !string = missing_cargo
	parse_wasm fn (&[]u8) ![]WasmPayload = missing_wasm
	parse_wasm_version fn (&string, &[]u8) !string = missing_version
	download_to_file fn (&string, &string, bool) ! = missing_download
	remove_dir_all fn (&string) ! = missing_remove
	remove_file fn (&string) ! = missing_remove
	read_dir fn (&string) ![]string = missing_entries
	rename fn (&string, &string) ! = missing_rename
	snake_case fn (&string) !string = missing_snake
	monotonic_seconds fn () f64 = zero_time
	log_info fn (&string) = ignore_log
	log_warn fn (&string) = ignore_log
	log_error fn (&string) = ignore_log
}
pub fn shared_host(host Host) arc.Arc[Host] { return arc.new(host) }
fn missing_defaults(_ &string, mut _ Manifest) ! { return error('ExtensionManifest::populate_defaults unavailable') }
fn missing_plan(_ CompilationPlan) ![]CompilationResult { return error('futures bounded/unbounded compilation executor unavailable') }
fn missing_process(_ &ProcessSpec) !ProcessOutput { return error('process host unavailable') }
fn missing_text(_ &string) !string { return error('filesystem read_to_string unavailable') }
fn missing_bytes(_ &string) ![]u8 { return error('filesystem read unavailable') }
fn missing_write(_ &string, _ &[]u8) ! { return error('filesystem write unavailable') }
fn missing_create(_ &string) ! { return error('filesystem create_dir_all unavailable') }
fn missing_exists(_ &string) !bool { return error('filesystem try_exists unavailable') }
fn missing_metadata(_ &string) !FileMetadata { return error('filesystem metadata unavailable') }
fn missing_which(_ &string) !string { return error('which host unavailable') }
fn missing_cargo(_ &string) !string { return error('Cargo.toml parser unavailable') }
fn missing_wasm(_ &[]u8) ![]WasmPayload { return error('wasmparser::Parser unavailable') }
fn missing_version(_ &string, _ &[]u8) !string { return error('parse_wasm_extension_version unavailable') }
fn missing_download(_ &string, _ &string, _ bool) ! { return error('HTTP streaming response-to-file host unavailable') }
fn missing_remove(_ &string) ! { return error('filesystem removal unavailable') }
fn missing_entries(_ &string) ![]string { return error('filesystem read_dir unavailable') }
fn missing_rename(_ &string, _ &string) ! { return error('filesystem rename unavailable') }
fn missing_snake(_ &string) !string { return error('heck::ToSnakeCase unavailable') }
fn zero_time() f64 { return 0 }
fn ignore_log(_ &string) {}

pub struct CompilationPlan implements Owned {
pub:
	builder ExtensionBuilder
	extension_dir string
	manifest Manifest
	options CompileExtensionOptions
}
pub struct CompilationResult implements Owned, IClone {
pub:
	version ?string
}
pub fn (plan &CompilationPlan) job_count() int { return plan.manifest.grammars.len + if plan.manifest.library_kind==.rust { 1 } else { 0 } }
pub fn (plan &CompilationPlan) resolve_sdk() !string { return plan.builder.install_wasi_sdk_if_needed() }
pub fn (plan &CompilationPlan) run_job(index int, clang_path ?string) !CompilationResult {
	assert index>=0 && index<plan.job_count()
	if plan.manifest.library_kind==.rust && index==0 {
		plan.builder.info('compiling Rust extension "${plan.extension_dir}"')
		version:=plan.builder.compile_rust_extension(&plan.extension_dir,&plan.manifest,&plan.options) or { return error('compiling Rust extension: ${err}') }
		plan.builder.info('compiled Rust extension "${plan.extension_dir}"')
		return CompilationResult{version:version}
	}
	grammar_index:=index-if plan.manifest.library_kind==.rust { 1 } else { 0 }
	grammar:=&plan.manifest.grammars[grammar_index]
	snake:=plan.builder.host.get().snake_case(&grammar.name)!
	if grammar.name!=snake { return error("grammar name '${grammar.name}' must be written in snake_case: ${snake}") }
	plan.builder.info('compiling grammar ${grammar.name} for extension "${plan.extension_dir}"')
	clang:=clang_path or { return error('resolving clang path') }
	plan.builder.compile_grammar(&plan.extension_dir,&grammar.name,grammar,&clang) or { return error("compiling grammar '${grammar.name}': ${err}") }
	plan.builder.info('compiled grammar ${grammar.name} for extension "${plan.extension_dir}"')
	return CompilationResult{}
}
