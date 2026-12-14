// SPDX-License-Identifier: GPL-3.0-or-later
// crates/docs_preprocessor/src/main.rs, Zed 1ee5d079e0c70319134f3579db345be210b808bb.
module docspreprocessor

import tooling.aidiscovery
import modules.settings.keymapfile
import os

pub enum OperatingSystem {
	macos
	linux
	windows
}

pub enum KeymapOverlay {
	jetbrains
}

pub enum BookItemKind {
	chapter
	part_title
	separator
}

// The mdBook adapter flattens chapters in preorder, as Book::for_each_mut does.
// Parent names and source paths retain the hierarchy needed by diagnostics.
pub struct Chapter implements IClone {
pub:
	name         string
	parent_names []string
	path         ?string
	source_path  ?string
pub mut:
	content string
}

pub struct BookItem implements IClone {
pub:
	kind BookItemKind
	name string
pub mut:
	chapter Chapter
}

pub struct Book implements IClone {
pub mut:
	items []BookItem
}

pub struct ActionDef implements IClone {
pub:
	name                string
	human_name          string
	schema              ?keymapfile.JsonValue
	deprecated_aliases  []string
	deprecation_message ?string
	docs                ?string
}

pub struct ActionManifest implements IClone {
pub mut:
	actions            []ActionDef
	schema_definitions keymapfile.JsonValue = keymapfile.JsonValue{ kind: .object_value }
}

// Explicitly owned immutable resources replace Rust's LazyLock globals. A host
// loads them once and borrows them for each preprocessing operation.
pub struct Resources implements IClone, Owned, Drop {
pub mut:
	manifest        ActionManifest
	macos           keymapfile.KeymapFile
	linux           keymapfile.KeymapFile
	windows         keymapfile.KeymapFile
	jetbrains_macos keymapfile.KeymapFile
	jetbrains_linux keymapfile.KeymapFile
}

// Explicit destruction also makes every returned resource view borrow this
// owner in current upstream V. Replacing the owned fields destroys their old
// storage; the compiler does not recursively release fields after custom Drop.
fn (mut resources Resources) drop() {
	resources.manifest = ActionManifest{}
	resources.macos = keymapfile.KeymapFile{}
	resources.linux = keymapfile.KeymapFile{}
	resources.windows = keymapfile.KeymapFile{}
	resources.jetbrains_macos = keymapfile.KeymapFile{}
	resources.jetbrains_linux = keymapfile.KeymapFile{}
}

pub enum ErrorKind {
	action_not_found
	deprecated_action
	invalid_frontmatter
	invalid_settings_json
	unknown_overlay
}

pub struct PreprocessorError implements IClone {
pub:
	kind        ErrorKind
	value       string
	replacement string
	file        string
	line        int
	snippet     string
	detail      string
}

pub fn (e &PreprocessorError) str() string {
	return match e.kind {
		.action_not_found { 'Action not found: ${e.value}' }
		.deprecated_action { 'Deprecated action used: ${e.value} should be ${e.replacement}' }
		.invalid_frontmatter { 'Invalid frontmatter line: ${e.value}' }
		.invalid_settings_json {
			'Invalid settings JSON at ${e.file}:${e.line}\nError: ${e.detail}\n\n${e.snippet}'
		}
		.unknown_overlay { "Unknown keymap overlay: '${e.value}'. Supported overlays: jetbrains" }
	}
}

fn add_error(mut errors []PreprocessorError, issue PreprocessorError) {
	for existing in errors {
		if existing == issue { return }
	}
	errors << issue
}

pub fn new_for_not_found_action(resources &Resources, name string) PreprocessorError {
	for action in resources.manifest.actions {
		for alias in action.deprecated_aliases {
			if alias == name {
				return PreprocessorError{ kind: .deprecated_action, value: name, replacement: action.name.clone() }
			}
		}
	}
	return PreprocessorError{ kind: .action_not_found, value: name }
}

pub fn new_for_invalid_settings_json(chapter &Chapter, location int, snippet string, detail string) PreprocessorError {
	prefix := chapter.content[..location]
	mut lines := prefix.count('\n')
	if prefix.len > 0 && !prefix.ends_with('\n') { lines++ }
	path := chapter.path or { panic('chapter has path') }
	return PreprocessorError{ kind: .invalid_settings_json, file: path.clone(), line: lines + 1, snippet: snippet, detail: detail }
}

// An owning handle to a source-external compiled JSON schema. Its destructor
// releases the native validator exactly once, including error exits.
pub struct Validator implements Drop {
pub:
	id       u64
	validate fn (u64, &keymapfile.JsonValue) []string = missing_validation
	release  fn (u64) = no_validator_release
}

fn (mut validator Validator) drop() { validator.release(validator.id) }

fn no_validator_release(_ u64) {}

fn missing_validation(_ u64, _ &keymapfile.JsonValue) []string {
	return ['missing jsonschema validator adapter']
}

pub struct RenderOptions implements IClone {
pub:
	default_description ?string
	default_title       ?string
	redirects           []aidiscovery.Redirect
	has_redirects       bool
}

pub struct RenderContext implements IClone {
pub:
	book        Book
	destination string
pub mut:
	outputs map[string]RenderOptions
}

pub struct Environment implements IClone {
pub:
	ci                  bool
	amplitude_key       string
	consent_io_instance string
	docs_channel        string = 'stable'
	site_url            ?string
}

pub fn current_environment() Environment {
	return Environment{
		ci:                  os.getenv_opt('CI') != none
		amplitude_key:       os.getenv('DOCS_AMPLITUDE_API_KEY')
		consent_io_instance: os.getenv('DOCS_CONSENT_IO_INSTANCE')
		docs_channel:        os.getenv_opt('DOCS_CHANNEL') or { 'stable' }
		site_url:            os.getenv_opt('MDBOOK_BOOK__SITE_URL')
	}
}

// Missing sibling APIs are explicit typed callbacks; no successful validation
// or rendering is synthesized when those services have not been attached.
pub struct Host {
pub:
	setup_logging        fn (LogSetup)                         = default_log_setup
	log                  fn (&LogEvent)                        = stderr_log
	asset                fn (&string) !string                  = missing_asset
	read_file            fn (&string) !string                  = read_file
	warning              fn (&string)                          = warning
	settings_schema      fn () !keymapfile.JsonValue           = missing_settings_schema
	compile_schema       fn (&keymapfile.JsonValue) !Validator = missing_compile_schema
	validate_typed       fn (&string, &keymapfile.JsonValue) ! = missing_typed
	keymap_host          keymapfile.Host
	parse_preprocessor   fn (&string) !Book          = missing_preprocessor
	serialize_book       fn (&Book) !string          = missing_book_serializer
	parse_render_context fn (&string) !RenderContext = missing_render_context
	render               fn (mut RenderContext) !    = missing_renderer
	load_resources       fn () !Resources            = missing_resources
}

fn missing_asset(_ &string) !string { return error('missing SettingsAssets adapter') }

fn read_file(path &string) !string { return os.read_file(*path)! }

fn warning(message &string) { eprintln(*message) }

fn missing_settings_schema() !keymapfile.JsonValue {
	return error('missing SettingsStore::json_schema adapter')
}

fn missing_compile_schema(_ &keymapfile.JsonValue) !Validator {
	return error('missing jsonschema::validator_for adapter')
}

fn missing_typed(label &string, _ &keymapfile.JsonValue) ! {
	return error('missing ${*label} deserialization adapter')
}

fn missing_preprocessor(_ &string) !Book {
	return error('missing mdbook::CmdPreprocessor::parse_input adapter')
}

fn missing_book_serializer(_ &Book) !string {
	return error('missing mdbook::Book serialization adapter')
}

fn missing_render_context(_ &string) !RenderContext {
	return error('missing mdbook::RenderContext adapter')
}

fn missing_renderer(mut _ RenderContext) ! {
	return error('missing mdbook::HtmlHandlebars renderer adapter')
}

fn missing_resources() !Resources { return error('missing initialized docs resources') }

pub struct CommandOutput {
pub:
	exit_code int
	stdout    string
}

pub fn run(args &[]string, input &string, environment &Environment, host &Host) !CommandOutput {
	host.setup_logging(.initialize)
	host.setup_logging(.stderr_output)
	if args.len > 0 && args[0] == 'supports' {
		if args.len < 2 { return error('Required argument') }
		return CommandOutput{ exit_code: if args[1] == 'not-supported' { 1 } else { 0 } }
	}
	if args.len > 0 && args[0] == 'postprocess' {
		mut context := host.parse_render_context(input)!
		handle_postprocessing(mut context, environment, host)!
		return CommandOutput{}
	}
	book := host.parse_preprocessor(input)!
	resources := host.load_resources()!
	processed := handle_preprocessing(book, &resources, host)!
	return CommandOutput{ stdout: host.serialize_book(&processed)! }
}

pub fn for_each_chapter_mut(mut book Book, func fn (mut Chapter)) {
	for mut item in book.items {
		if item.kind == .chapter { func(mut item.chapter) }
	}
}

pub fn chapter_breadcrumbs(chapter &Chapter) string {
	mut names := chapter.parent_names.clone()
	names << chapter.name.clone()
	path := if value := chapter.source_path { 'Some("${value}")' } else { 'None' }
	return '[${path}] ${names.join(' > ')}'
}
