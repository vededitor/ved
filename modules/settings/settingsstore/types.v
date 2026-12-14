// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Rust settings_store.rs translated to V.
module settingsstore

import sync.arc

pub const lsp_settings_schema_url_prefix = 'zed://schemas/settings/lsp/'
// GPUI resolves these aliases; they do not occur in the platform font inventory.
// BEGIN settings_store source comments L48-L48
// GPUI accepts these virtual font aliases although the native platform font list
// does not contain them; user schemas add and deduplicate them.
// END settings_store source comments
pub const virtual_font_names = ['.SystemUIFont', '.ZedMono', '.ZedSans', 'Zed Plex Mono',
	'Zed Plex Sans']

// Json retains every value crossing the unported serde/schemars boundary.
// Parsing, serialization and SettingsContent.MergeFrom remain typed dependencies.
pub enum JsonKind {
	null_value
	boolean
	number
	string_value
	array_value
	object_value
}

pub struct Json implements IClone {
pub mut:
	kind       JsonKind
	boolean    bool
	number     string
	text       string
	items      []Json
	properties map[string]Json
}

pub fn json_object(properties map[string]Json) Json {
	return Json{ kind: .object_value, properties: properties }
}

pub fn json_string(text string) Json { return Json{ kind: .string_value, text: text } }

pub fn json_strings(texts &[]string) Json {
	mut values := []Json{}
	for text in texts { values << json_string(text.clone()) }
	return Json{ kind: .array_value, items: values }
}

pub struct Content implements IClone {
pub mut:
	data Json
	// This is the SaturatingBool projection of project.disable_ai. The native
	// parser/merger keeps it consistent with data; the store's OR pass is local.
	disable_ai bool
}

pub enum ProfileBase {
	user
	defaults
}

pub struct Profile implements IClone {
pub:
	name     string
	base     ProfileBase
	settings Content
}

pub struct UserSettings implements IClone {
pub mut:
	content  Content
	profiles []Profile
	// Native content parsing selects the current release channel and OS.
	release_channel []Content
	platform        []Content
}

pub enum RootKind {
	user
	settings
	project
	optional_settings
}

pub enum ParseKind {
	success
	unchanged
	failed
}

pub enum MigrationKind {
	not_needed
	succeeded
	failed
}

pub struct ParseStatus implements IClone {
pub:
	kind       ParseKind
	error_text string
}

// BEGIN settings_store source comments L1515-L1519
// Migration can be unnecessary, successful in memory with a disk update still
// needed, or failed with an error while the original settings are parsed instead.
// END settings_store source comments
pub struct MigrationStatus implements IClone {
pub:
	kind       MigrationKind
	error_text string
}

// Parsing and migration have independent outcomes: partial parsing can retain
// usable settings while recording an error; migration never edits disk here.
// BEGIN settings_store source comments L1504-L1509
// Keep the parse result and attempted migration result together; parsing may
// inspect migrated text or fall back to the original text after migration fails.
// END settings_store source comments
pub struct SettingsParseResult implements IClone {
pub:
	parse_status     ParseStatus
	migration_status MigrationStatus
}

pub fn default_parse_result() SettingsParseResult { return SettingsParseResult{} }

// BEGIN settings_store source comments L1541-L1541
// Convert the two statuses to a lossy result: successful migration returns true,
// no migration returns false, and a parse error takes precedence over migration.
// END settings_store source comments
pub fn (result SettingsParseResult) result() !bool {
	// Parse errors take precedence over migration errors in this lossy result.
	if result.parse_status.kind == .failed {
		return error('Failed to parse settings: ${result.parse_status.error_text}')
	}
	if result.migration_status.kind == .failed {
		return error('Failed to migrate settings: ${result.migration_status.error_text}')
	}
	return result.migration_status.kind == .succeeded
}

pub fn (result SettingsParseResult) unwrap() bool { return result.result() or { panic(err) } }

pub fn (result SettingsParseResult) expect(message &string) bool {
	return result.result() or { panic('${*message}: ${err}') }
}

pub fn (result SettingsParseResult) ok() ?bool { return result.result() or { return none } }

// BEGIN settings_store source comments L1565-L1565
// User action is required for parse or migration errors, and also when an
// in-memory migration succeeded and its file still needs updating.
// END settings_store source comments
pub fn (result &SettingsParseResult) requires_user_action() bool {
	return result.parse_status.kind == .failed || result.migration_status.kind != .not_needed
}

pub fn (result &SettingsParseResult) parse_error() ?string {
	if result.parse_status.kind == .failed { return result.parse_status.error_text.clone() }
	return none
}

pub struct ParsedRoot implements IClone {
pub:
	// A zero-or-one owned array faithfully represents Option without borrowing
	// data from a parser invocation. Partial results can coexist with Failed.
	contents []Content
	users    []UserSettings
	status   ParseStatus
}

pub struct Migration implements IClone {
pub:
	changed bool
	text    string
}

pub struct ParsedSettings implements IClone {
pub:
	parsed ParsedRoot
	result SettingsParseResult
}

pub enum FileKind {
	default_file
	global
	user
	server
	project
}

// Sorted in precedence order: projects first, then server/user/global/default.
// Project worktrees ascend and their paths descend, matching the Rust Ord impl.
// BEGIN settings_store source comments L185-L185
// Project settings identify a worktree and relative directory for both local and
// SSH projects.
// END settings_store source comments
pub struct SettingsFile implements IClone {
pub:
	kind        FileKind
	worktree_id u64
	path        string
}

// BEGIN settings_store source comments L195-L195
// Order files by precedence: project paths first, then server, user, global and
// default. Project worktrees ascend while their relative paths descend.
// END settings_store source comments
pub fn (file &SettingsFile) compare(other &SettingsFile) int {
	if file.kind == .project && other.kind == .project {
		if file.worktree_id < other.worktree_id { return -1 }
		if file.worktree_id > other.worktree_id { return 1 }
		return compare_text(&other.path, &file.path)
	}
	left := file_precedence(file.kind)
	right := file_precedence(other.kind)
	return if left < right {
		-1
	} else if left > right {
		1
	} else {
		0
	}
}

pub fn (file &SettingsFile) partial_compare(other &SettingsFile) ?int { return file.compare(other) }

fn file_precedence(kind FileKind) int {
	return match kind {
		.project { 0 }
		.server { 1 }
		.user { 2 }
		.global { 3 }
		.default_file { 4 }
	}
}

fn compare_text(left &string, right &string) int {
	return if *left < *right {
		-1
	} else if *left > *right {
		1
	} else {
		0
	}
}

fn same_file(left &SettingsFile, right &SettingsFile) bool { return left.compare(right) == 0 }

pub enum LocalSettingsKind {
	settings
	tasks
	editorconfig
	debug_config
}

fn (kind LocalSettingsKind) debug_name() string {
	return match kind {
		.settings { 'Settings' }
		.tasks { 'Tasks' }
		.editorconfig { 'Editorconfig' }
		.debug_config { 'Debug' }
	}
}

pub struct LocalSettingsPath implements IClone {
pub:
	path             string
	outside_worktree bool
}

pub fn (path &LocalSettingsPath) is_outside_worktree() bool { return path.outside_worktree }

pub fn (path &LocalSettingsPath) to_proto() string { return path.path.clone() }

pub fn local_settings_path_from_proto(path &string, outside bool, host &Host) !LocalSettingsPath {
	if !outside { host.api().validate_relative_path(host.id(), path)! }
	return LocalSettingsPath{ path: path.clone(), outside_worktree: outside }
}

pub struct SettingsLocation implements IClone {
pub:
	worktree_id u64
	path        string
}

// A path prefix is a component prefix, never a textual prefix such as srcx/src.
pub fn path_starts_with(path &string, parent &string) bool {
	return parent.len == 0 || *path == *parent || (path.starts_with(*parent)
		&& path.len > parent.len && (*path)[parent.len] == `/`)
}

pub struct LocalContent implements IClone {
pub:
	worktree_id u64
	path        string
	content     Content
}

pub struct FileError implements IClone {
pub:
	file   SettingsFile
	result SettingsParseResult
}

pub enum InvalidKind {
	local_settings
	user_settings
	server_settings
	default_settings
	editorconfig
	tasks
	debug_config
}

pub struct InvalidSettingsError implements IError, IClone {
pub:
	kind    InvalidKind
	path    LocalSettingsPath
	message string
}

pub fn (value &InvalidSettingsError) msg() string { return value.message.clone() }

pub fn (value &InvalidSettingsError) code() int { return int(value.kind) }

// A boxed Any in Rust is an owned interface payload in V. Arc clones retain
// the actual payload; arbitrary values do not become serialized approximations.
pub interface SettingPayload {
	setting_type_id() string
}

struct ValueCore {
	payload SettingPayload
}

pub struct Value implements Owned, IClone, Drop {
	core arc.Arc[ValueCore]
}

pub fn new_value(payload SettingPayload) Value {
	return Value{ core: arc.new(ValueCore{ payload: payload }) }
}

pub fn (value &Value) clone() Value { return Value{ core: value.core.clone() } }

pub fn (value &Value) type_id() string { return value.core.get().payload.setting_type_id() }

pub fn (value &'a Value) payload['a]() &'a SettingPayload { return &value.core.get().payload }

@[markused]
pub fn (mut value Value) drop() { value.core.drop() }

// BEGIN settings_store source comments L58-L60
// A registration may name a JSON key and fallback key. An empty key list selects
// the root settings object when the concrete native settings type deserializes.
// END settings_store source comments
// BEGIN settings_store source comments L66-L82
// A concrete setting is loaded from merged JSON files. Its preserved_keys metadata
// identifies keys such as version tags that must be written even when equal to a
// default. The from_settings callback reads documented defaults and must panic if
// a required default is absent; defaults should be added to default.json.
// END settings_store source comments
pub struct RegisteredSetting implements IClone {
pub:
	type_id   string
	type_name string
	// A registered Settings.from_settings implementation must panic if required
	// defaults are absent; that requirement belongs to the concrete settings type.
	from_settings fn (&Content) Value = missing_from_settings
	// SettingsKey.KEY/FALLBACK_KEY and Settings.PRESERVED_KEYS are metadata for
	// native concrete settings implementations; the store never guesses them.
	key            []string
	fallback_key   []string
	preserved_keys []string
}

fn missing_from_settings(_ &Content) Value {
	panic('missing Settings.from_settings implementation')
}

pub struct LocalValue implements IClone {
pub:
	worktree_id u64
	path        string
	value       Value
}

pub struct SettingValue implements Owned, IClone {
pub:
	registration RegisteredSetting
pub mut:
	global_value []Value
	local_values []LocalValue
}

pub fn (setting &SettingValue) setting_type_name() string {
	return setting.registration.type_name.clone()
}

pub fn (setting &SettingValue) from_settings(content &Content) Value {
	return setting.registration.from_settings(content)
}

pub fn (setting &SettingValue) all_local_values() []LocalValue {
	return setting.local_values.clone()
}

pub fn (setting &SettingValue) value_for_path(location ?SettingsLocation) Value {
	if path := location {
		for index := setting.local_values.len - 1; index >= 0; index-- {
			local := &setting.local_values[index]
			if path.worktree_id == local.worktree_id && path_starts_with(&path.path, &local.path) {
				return local.value.clone()
			}
		}
	}
	if setting.global_value.len == 0 {
		panic('no default value for setting ${setting.registration.type_name}')
	}
	return setting.global_value[0].clone()
}

pub fn (mut setting SettingValue) set_global_value(value Value) {
	if value.type_id() != setting.registration.type_id { panic('wrong value type for setting') }
	setting.global_value = [value]
}

pub fn (mut setting SettingValue) set_local_value(root_id u64, path string, value Value) {
	if value.type_id() != setting.registration.type_id { panic('wrong value type for setting') }
	mut low := 0
	mut high := setting.local_values.len
	for low < high {
		mid := low + (high - low) / 2
		item := &setting.local_values[mid]
		if item.worktree_id < root_id || (item.worktree_id == root_id && item.path < path) {
			low = mid + 1
		} else {
			high = mid
		}
	}
	replacement := LocalValue{ worktree_id: root_id, path: path.clone(), value: value }
	if low < setting.local_values.len && setting.local_values[low].worktree_id == root_id && setting.local_values[low].path == path {
		setting.local_values[low] = replacement
	} else {
		setting.local_values.insert(low, replacement)
	}
}

pub fn (mut setting SettingValue) clear_local_values(root_id u64) {
	mut retained := []LocalValue{}
	for local in setting.local_values {
		if local.worktree_id != root_id { retained << local.clone() }
	}
	setting.local_values = retained
}

pub fn (setting &SettingValue) has_local_values(root_id u64) bool {
	mut low := 0
	mut high := setting.local_values.len
	for low < high {
		mid := low + (high - low) / 2
		if setting.local_values[mid].worktree_id < root_id { low = mid + 1 } else { high = mid }
	}
	return low < setting.local_values.len && setting.local_values[low].worktree_id == root_id
}

pub struct FieldValue implements IClone {
pub:
	file   SettingsFile
	values []Json
}

pub struct TextEdit implements IClone {
pub:
	start       int
	end         int
	replacement string
}

// BEGIN settings_store source comments L285-L285
// Runtime schema parameters supply installed languages, fonts, themes, adapters
// and action metadata through a scoped borrowed parameter.
// END settings_store source comments
pub struct SettingsJsonSchemaParams implements IClone {
pub:
	language_names       []string
	font_names           []string
	theme_names          []string
	icon_theme_names     []string
	lsp_adapter_names    []string
	action_names         []string
	action_documentation map[string]string
	deprecations         map[string]string
	deprecation_messages map[string]string
}

pub enum SchemaType {
	user
	project
	language_settings
	language_to_settings
	file_type_patterns
	file_type_map
	lsp_settings
	lsp_settings_map
	font_family
	theme
	icon_theme
	command_alias
}

pub struct SchemaOptions implements Copy {
pub:
	draft_2019_09         bool = true
	deny_unknown_fields   bool = true
	allow_trailing_commas bool = true
}
