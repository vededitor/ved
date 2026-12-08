module extensioncli

import sync.arc

pub enum Feature { themes icon_themes languages language_servers context_servers slash_commands snippets debug_adapters language_model_providers }

pub struct LanguageServerEntry implements Owned, IClone {
pub:
	languages []string
	opt_in_languages []string
}
pub struct DebugAdapterEntry implements Owned, IClone {
pub:
	name string
	schema_path string
}
pub struct Manifest implements Owned, IClone {
pub:
	name string
	version string
	description ?string
	authors []string
	schema_version u32
	repository ?string
	languages []string
	grammars []string
	themes []string
	icon_themes []string
	snippets []string
	language_model_providers []string
	language_servers map[string]LanguageServerEntry
	context_servers []string
	slash_commands []string
	debug_adapters []DebugAdapterEntry
pub mut:
	wasm_api_version ?string
}

pub struct TestingContext implements Owned {
	known_resources map[string]bool
}
pub struct Args implements Owned, IClone {
pub:
	// The path to the extension directory
	source_dir string
	// The output directory to place the packaged extension.
	output_dir string
	// The path to a directory where build dependencies are downloaded
	scratch_dir string
}
pub struct CompileOptions implements Copy {
pub:
	release bool
	unbounded_concurrency bool
}
pub struct LanguageConfig implements Owned, IClone {
pub:
	name string
	grammar ?string
}
pub struct Language implements Owned, IClone {
pub:
	handle u64
	name string
}
pub struct DirectoryEntry implements Owned, IClone {
pub:
	path string
	utf8_name bool = true
}
pub struct Theme implements Owned, IClone {
pub:
	name string
	deprecated_scrollbar_thumb_background bool
}
pub struct ThemeFamily implements Owned, IClone {
pub:
	name string
	themes []Theme
}
pub struct ProcessSpec implements Owned, IClone {
pub:
	command string
	cwd string
	args []string
}
pub struct ProcessOutput implements Owned, IClone {
pub:
	success bool
	stderr string
}
pub struct ApiManifest implements Owned, IClone {
pub:
	name string
	version string
	description ?string
	authors []string
	schema_version u32
	repository string
	wasm_api_version ?string
	provides []Feature
}

pub struct Host implements Owned {
pub:
	package_version string
	os_name string
	architecture string
	init_wasm_store fn () ! = missing_wasm_store
	canonicalize fn (&string) !string = missing_path
	current_dir fn () !string = missing_current
	create_dir fn (&string) ! = missing_create
	load_manifest fn (&string) !Manifest = missing_manifest
	compile_extension fn (&string, mut Manifest, &CompileOptions, &string, &string) ! = missing_compile
	load_bytes fn (&string) ![]u8 = missing_bytes
	load_text fn (&string) !string = missing_text
	read_dir fn (&string) ![]DirectoryEntry = missing_entries
	load_grammar fn (&string, &[]u8) !Language = missing_grammar
	load_language_config fn (&string) !LanguageConfig = missing_language
	load_semantic_token_rules fn (&string) ! = missing_rules
	parse_tasks fn (&[]u8) ! = missing_tasks
	is_query_file fn (&string) bool = missing_query_name
	validate_query fn (&Language, &string) ! = missing_query
	parse_theme fn (&[]u8) !ThemeFamily = missing_theme
	parse_snippets fn (&[]u8, &string) ![]string = missing_snippets
	build_schema_path fn (&DebugAdapterEntry) !string = schema_path
	join_schema_checks fn ([]SchemaJob) ! = missing_schema_executor
	remove_dir fn (&string, bool, bool) ! = missing_remove
	copy_resources fn (&Manifest, &string, &string) ! = missing_copy
	run fn (&ProcessSpec) !ProcessOutput = missing_run
	write_file fn (&string, &[]u8) ! = missing_write
	log fn (&string) = silent_log
}
pub fn shared_host(host Host) arc.Arc[Host] { return arc.new(host) }
fn missing_wasm_store() ! { return error('WasmStore initialization host unavailable') }
fn missing_path(_ &string) !string { return error('canonicalize host unavailable') }
fn missing_current() !string { return error('current_dir host unavailable') }
fn missing_create(_ &string) ! { return error('create_dir host unavailable') }
fn missing_manifest(_ &string) !Manifest { return error('ExtensionManifest::load host unavailable') }
fn missing_compile(_ &string, mut _ Manifest, _ &CompileOptions, _ &string, _ &string) ! { return error('ExtensionBuilder::compile_extension host unavailable') }
fn missing_bytes(_ &string) ![]u8 { return error('load_bytes host unavailable') }
fn missing_text(_ &string) !string { return error('load host unavailable') }
fn missing_entries(_ &string) ![]DirectoryEntry { return error('read_dir host unavailable') }
fn missing_grammar(_ &string, _ &[]u8) !Language { return error('WasmStore::load_language host unavailable') }
fn missing_language(_ &string) !LanguageConfig { return error('LanguageConfig::load host unavailable') }
fn missing_rules(_ &string) ! { return error('SemanticTokenRules::load host unavailable') }
fn missing_tasks(_ &[]u8) ! { return error('TaskTemplates parser unavailable') }
fn missing_query_name(name &string) bool { return *name in ['highlights.scm','brackets.scm','outline.scm','indents.scm','injections.scm','overrides.scm','redactions.scm','runnables.scm','debugger.scm','textobjects.scm'] }
fn missing_query(_ &Language, _ &string) ! { return error('tree_sitter::Query::new host unavailable') }
fn missing_theme(_ &[]u8) !ThemeFamily { return error('deserialize_user_theme host unavailable') }
fn missing_snippets(_ &[]u8, _ &string) ![]string { return error('VsSnippetsFile parser/file_to_snippets host unavailable') }
fn missing_schema_executor(_ []SchemaJob) ! { return error('futures::try_join_all schema executor unavailable') }
fn schema_path(entry &DebugAdapterEntry) !string { if entry.schema_path.len == 0 { return error('debug adapter schema path is missing') }; return entry.schema_path.clone() }
fn missing_remove(_ &string, _ bool, _ bool) ! { return error('remove_dir host unavailable') }
fn missing_copy(_ &Manifest, _ &string, _ &string) ! { return error('copy_extension_resources host unavailable') }
fn missing_run(_ &ProcessSpec) !ProcessOutput { return error('process host unavailable') }
fn missing_write(_ &string, _ &[]u8) ! { return error('write host unavailable') }
fn silent_log(_ &string) {}
