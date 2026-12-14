// SPDX-License-Identifier: GPL-3.0-or-later
module keymapeditor

// Source-external APIs. Callbacks borrow inputs; retained data must be cloned.
pub struct Host {
pub:
	action_registry             fn () ActionRegistryMetadata                  = missing_action_registry
	allocate                    fn (NativeKind) !NativeHandle                 = missing_allocate
	editor_resources            fn () !NativeResources                        = missing_editor_resources
	modal_resources             fn (bool) !ModalResources                     = missing_modal_resources
	arguments_resources         fn () !ArgumentResources                      = missing_arguments_resources
	apply_effect                fn (&Effect) !                                = missing_effect
	start_request               fn (&Request) !NativeHandle                   = missing_start
	workspace_filesystem        fn (&WeakHandle) !NativeHandle                = missing_workspace_filesystem
	create_worktree             fn (&WeakHandle, &string, bool) !NativeHandle = missing_create_worktree
	project_for_workspace       fn (&WeakHandle) !WeakHandle                  = missing_project
	mutation_context            fn (&WeakHandle) !MutationContext             = missing_mutation_context
	parse_predicate             fn (&string) !Predicate                       = missing_predicate
	predicate_superset          fn (&Predicate, &Predicate) bool              = missing_superset
	normalize_query             fn (&string) string                             = missing_string_operation
	humanize_action             fn (&string) string                             = missing_string_operation
	keystroke_text              fn (&[]Keystroke) string                        = missing_keystroke_text
	fuzzy_match                 fn (&[]StringCandidate, &string) ![]StringMatch = missing_fuzzy
	validate_json               fn (&string) !                              = missing_validate_json
	build_action                fn (&string, &string, bool) !               = missing_build_action
	load_catalog                fn (&WeakHandle) !CatalogMetadata           = missing_catalog
	load_language               fn (&WeakHandle, &string) !NativeHandle     = missing_language
	fallback_language           fn (&string, &string) !NativeHandle         = missing_fallback_language
	highlight_text              fn (&NativeHandle, &string) []HighlightSpan = missing_highlight
	keymap_asset_paths          fn () AssetPaths           = missing_asset_paths
	load_asset                  fn (&string) !string       = missing_asset
	parse_keymap_contexts       fn (&string) ![]string     = missing_keymap_contexts
	load_keymap                 fn (&NativeHandle) !string = missing_load_keymap
	infer_indent                fn (&string) int           = missing_infer_indent
	update_keymap               fn (&BindingOperation, &string, int, &MutationContext) !string = missing_update_keymap
	operation_telemetry         fn (&BindingOperation, &string) Telemetry                      = missing_telemetry
	write_keymap                fn (&NativeHandle, &string) !             = missing_write_keymap
	create_temp_directory       fn () !TemporaryDirectory                 = missing_temp_directory
	create_file                 fn (&NativeHandle, &string, bool, bool) ! = missing_create_file
	open_buffer                 fn (&WeakHandle, &string) !NativeHandle   = missing_open_buffer
	normalized_action_file_name fn (&string) string                       = missing_string_operation
	sql_execute                 fn (&SqlRequest) !                        = missing_sql_execute
	sql_lookup                  fn (&SqlRequest) ![]u64                   = missing_sql_lookup
	cleanup_items               fn (&SqlRequest, &string) !               = missing_cleanup
}

fn missing_allocate(_ NativeKind) !NativeHandle {
	return error('missing native resource allocation adapter')
}

fn missing_editor_resources() !NativeResources {
	return error('missing keymap editor resource adapter')
}

fn missing_modal_resources(_ bool) !ModalResources {
	return error('missing keybinding modal resource adapter')
}

fn missing_arguments_resources() !ArgumentResources {
	return error('missing arguments editor resource adapter')
}

fn missing_effect(_ &Effect) ! { return error('missing GPUI effect adapter') }

fn missing_start(_ &Request) !NativeHandle { return error('missing native request/timer adapter') }

fn missing_predicate(_ &string) !Predicate {
	return error('missing KeyBindingContextPredicate parser')
}

fn missing_superset(_ &Predicate, _ &Predicate) bool {
	panic('missing GPUI predicate superset adapter')
}

fn missing_string_operation(_ &string) string {
	panic('missing native action/query string adapter')
}

fn missing_keystroke_text(_ &[]Keystroke) string {
	panic('missing platform keystroke formatting adapter')
}

fn missing_fuzzy(_ &[]StringCandidate, _ &string) ![]StringMatch {
	return error('missing fuzzy::match_strings adapter')
}

fn missing_validate_json(_ &string) ! { return error('missing JSON action-argument parser') }

fn missing_build_action(_ &string, _ &string, _ bool) ! {
	return error('missing action construction/schema validation adapter')
}

fn missing_catalog(_ &WeakHandle) !CatalogMetadata {
	return error('missing keymap/action catalog adapter')
}

fn missing_language(_ &WeakHandle, _ &string) !NativeHandle {
	return error('missing language registry adapter')
}

fn missing_fallback_language(_ &string, _ &string) !NativeHandle {
	return error('missing fallback language constructor')
}

fn missing_highlight(_ &NativeHandle, _ &string) []HighlightSpan {
	panic('missing Language::highlight_text adapter')
}

fn missing_asset_paths() AssetPaths {
	panic('missing DEFAULT_KEYMAP_PATH, VIM_KEYMAP_PATH and BaseKeymap::OPTIONS adapter')
}

fn missing_asset(_ &string) !string { return error('missing SettingsAssets loader') }

fn missing_keymap_contexts(_ &string) ![]string {
	return error('missing KeymapFile::parse and sections adapter')
}

fn missing_load_keymap(_ &NativeHandle) !string {
	return error('missing KeymapFile::load_keymap_file adapter')
}

fn missing_infer_indent(_ &string) int { panic('missing settings::infer_json_indent_size adapter') }

fn missing_update_keymap(_ &BindingOperation, _ &string, _ int, _ &MutationContext) !string {
	return error('missing settings::KeymapFile::update_keybinding adapter')
}

fn missing_mutation_context(_ &WeakHandle) !MutationContext {
	return error('missing filesystem, keyboard mapper and deprecated-action metadata adapter')
}

fn missing_telemetry(_ &BindingOperation, _ &string) Telemetry {
	panic('missing KeybindUpdateOperation::generate_telemetry adapter')
}

fn missing_write_keymap(_ &NativeHandle, _ &string) ! {
	return error('missing keymap file write adapter')
}

fn missing_temp_directory() !TemporaryDirectory {
	return error('missing temporary directory adapter')
}

fn missing_create_file(_ &NativeHandle, _ &string, _ bool, _ bool) ! {
	return error('missing filesystem create-file adapter')
}

fn missing_open_buffer(_ &WeakHandle, _ &string) !NativeHandle {
	return error('missing project open-local-buffer adapter')
}

fn missing_sql_execute(_ &SqlRequest) ! {
	return error('missing KeybindingEditorDb execute adapter')
}

fn missing_sql_lookup(_ &SqlRequest) ![]u64 {
	return error('missing KeybindingEditorDb lookup adapter')
}

fn missing_cleanup(_ &SqlRequest, _ &string) ! {
	return error('missing workspace::delete_unloaded_items adapter')
}

fn missing_project(_ &WeakHandle) !WeakHandle {
	return error('missing Workspace::project weak-handle adapter')
}

fn missing_workspace_filesystem(_ &WeakHandle) !NativeHandle {
	return error('missing Workspace filesystem lookup adapter')
}

fn missing_create_worktree(_ &WeakHandle, _ &string, _ bool) !NativeHandle {
	return error('missing Project::create_worktree adapter')
}

fn missing_action_registry() ActionRegistryMetadata {
	panic('missing App action registry metadata adapter')
}
