// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/settings/src/keymap_file.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module keymapfile

import sync.arc

pub const no_action_name = 'zed::NoAction'
pub const unbind_name = 'zed::Unbind'
pub const sequence_name = 'action::Sequence'

pub enum JsonKind {
	null_value
	string_value
	number_value
	boolean_value
	array_value
	object_value
}

// Owning JSON tree. Parallel keys/children retain IndexMap insertion order.
// Scalar text is owned; clones are independent recursive copies, not shared views.
pub struct JsonValue implements IClone {
pub mut:
	kind           JsonKind
	text           string
	boolean        bool
	keys           []string
	duplicate_keys []string
	children       []JsonValue
}

pub struct KeymapAction implements IClone {
pub:
	value JsonValue
}

pub struct UnbindTargetAction implements IClone {
pub:
	value JsonValue
}

pub struct BindingEntry implements IClone {
pub:
	keystrokes string
	action     JsonValue
}

// Permissive action values let one malformed action fail without discarding
// valid bindings in the rest of this section. Section field shapes remain typed.
pub struct KeymapSection implements IClone {
pub:
	context             string
	use_key_equivalents bool
	unbindings          []BindingEntry
	binding_entries     []BindingEntry
	unrecognized_fields []string
}

pub struct KeymapFile implements IClone {
pub:
	section_entries []KeymapSection
}

pub struct ContextRef implements IClone {
pub:
	owners []arc.Arc[ContextPredicate]
}

pub struct ContextPredicate implements IClone {
pub:
	canonical string
}

pub struct Keystroke implements IClone {
pub:
	canonical     string
	platform_text string
}

pub enum OperatingSystem {
	macos
	linux
	windows
}

pub enum ActionKind {
	native
	no_action
	unbind
	sequence
}

// A typed owning placeholder for Box<dyn Action>. The external builder supplies
// the action's type and owned payload; sequence children stay unique owners.
// Opaque native resources can instead be retained by the application's adapter.
pub struct Action implements IClone {
pub:
	kind      ActionKind
	name      string
	type_id   u64
	input     JsonValue
	has_input bool
	payload   []u8
	children  []Action
}

pub struct BuiltAction {
pub:
	action       Action
	input_string string
	has_input    bool
}

pub struct KeyBinding implements IClone {
pub:
	keystrokes          []Keystroke
	action              Action
	context             ContextRef
	use_key_equivalents bool
	action_input        string
	has_action_input    bool
pub mut:
	meta u32
}

pub interface KeyBindingValidator {
	action_type_id() u64
	validate(binding &KeyBinding) !
}

pub struct ValidatorRegistration {
pub:
	build fn () KeyBindingValidator @[required]
}

pub struct ValidatorEntry {
pub:
	type_id   u64
	validator KeyBindingValidator
}

pub struct ValidatorRegistry {
pub:
	entries []ValidatorEntry
}

pub enum LoadStatus {
	success
	some_failed_to_load
	json_parse_failure
}

pub struct KeymapFileLoadResult {
pub:
	status        LoadStatus
	key_bindings  []KeyBinding
	error_message string
}

pub struct ActionRegistration implements IClone {
pub:
	name                string
	schema              ?JsonValue
	definitions         JsonValue = JsonValue{ kind: .object_value }
	documentation       ?string
	deprecated_aliases  []string
	deprecation_message ?string
}

pub struct NamedSchema implements IClone {
pub:
	name   string
	schema ?JsonValue
}

pub struct SchemaGenerator implements IClone {
pub mut:
	draft                 string    = 'https://json-schema.org/draft/2019-09/schema'
	allow_trailing_commas bool      = true
	definitions           JsonValue = JsonValue{ kind: .object_value }
}

pub enum KeybindSource {
	user
	vim
	base
	defaults
	unknown
}

pub enum BindingKind {
	binding
	unbind
}

// A location owns its key snapshot. It never retains an unchecked projection
// into the parsed keymap's binding array.
pub struct BindingLocation implements Owned {
pub:
	index          int
	kind           BindingKind
	keystrokes_str string
}

// Optional source strings use a presence bit alongside a borrow. Even absent
// slots refer to a live caller-owned empty string; no null/raw-pointer escape.
pub struct KeybindUpdateTarget['a] {
pub:
	context              &'a string
	has_context          bool
	keystrokes           &'a []Keystroke
	action_name          &'a string
	action_arguments     &'a string
	has_action_arguments bool
}

// Operations can outlive the synchronous borrowed target supplied to their
// constructors. Each stored slot therefore owns independent strings and keys.
pub struct OwnedKeybindUpdateTarget implements IClone {
pub:
	context              string
	has_context          bool
	keystrokes           []Keystroke
	action_name          string
	action_arguments     string
	has_action_arguments bool
}

pub enum UpdateKind {
	add
	replace
	remove
}

pub struct KeybindUpdateOperation implements Owned {
pub:
	kind                  UpdateKind
	source                OwnedKeybindUpdateTarget
	target                OwnedKeybindUpdateTarget
	from                  OwnedKeybindUpdateTarget
	has_from              bool
	target_keybind_source KeybindSource = .defaults
}

pub struct Telemetry {
pub:
	new_binding     string
	removed_binding string
	source          string
}

pub struct TextEdit {
pub:
	start       int
	end         int
	replacement string
}

pub enum FileLoadStatus {
	loaded
	not_found
	failed
}

pub struct FileLoadResult {
pub:
	status        FileLoadStatus
	content       string
	error_message string
}

pub struct FileSystem {
pub:
	load            fn () FileLoadResult = missing_file_load
	initial_content fn () string         = missing_initial_content
}

// The async operation retains a clone of the shared filesystem until completion.
pub struct KeymapLoadTask implements Owned {
pub:
	filesystem arc.Arc[FileSystem]
}
