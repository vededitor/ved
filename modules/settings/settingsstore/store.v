// SPDX-License-Identifier: GPL-3.0-or-later
module settingsstore

pub struct SettingsStore implements Owned, Drop {
mut:
	host               Host
	setting_values     []SettingValue
	default_settings   ContentRef
	merged             ContentRef
	user_settings      []UserSettings
	global_settings    []Content
	extension_settings []Content
	server_settings    []Content
	language_rules     map[string]Json
	last_user_text     []string
	last_global_text   []string
	locals             []LocalContent
	editorconfig       Resource
	watchers           []Resource
	updates            []PendingUpdate
	queue_closed       bool
	dropped            bool
	file_errors        []FileError
}

pub fn new_store(host Host, default_settings &string) SettingsStore {
	return new_with_semantic_tokens(host, default_settings)
}

pub fn new_with_semantic_tokens(host Host, default_settings &string) SettingsStore {
	content := parse_default_settings(&host, default_settings) or { panic(err) }
	return from_settings_content(host, content)
}

pub fn from_settings_content(host Host, content Content) SettingsStore {
	host.api().ensure_default_semantic_rules(host.id())
	default_settings := new_content_ref(content)
	editorconfig_id := host.api().create_editorconfig(host.id())
	mut store := SettingsStore{
		host:             host.clone()
		default_settings: default_settings.clone()
		merged:           default_settings
		editorconfig:     new_resource(&host, .editorconfig, editorconfig_id)
	}
	store.load_settings_types()
	return store
}

pub fn (store &SettingsStore) observe_active_settings_profile_name() Resource {
	return new_resource(&store.host, .profile_subscription, store.host.api().observe_profile(store.host.id()))
}

// The host delivers a profile observer's event on the same foreground executor.
pub fn (mut store SettingsStore) active_profile_changed() { store.recompute_values(none) }

// A mutable generic callback could hide a store borrow inside R on this compiler.
// Transfer the unique owner instead; the caller must rebind the returned store.
// The callback is capture-free and returns both its store and independent result.
pub fn update[R](store SettingsStore, callback fn (SettingsStore) (SettingsStore, R)) (SettingsStore, R) {
	return callback(store)
}

pub fn register(mut store SettingsStore, registration RegisteredSetting) {
	store.register_setting(registration)
}

pub fn get(store &SettingsStore, type_id &string, path ?SettingsLocation) Value {
	return store.get(type_id, path)
}

pub fn get_global(store &SettingsStore, type_id &string) Value { return store.get(type_id, none) }

pub fn try_get_global(store ?&SettingsStore, type_id &string) ?Value {
	if value := store { return value.try_get(type_id, none) }
	return none
}

// The callback receives a retained owner so its payload borrow cannot escape via
// an unconstrained generic R. The callback function itself must be capture-free.
pub fn try_read_global[R](store ?&SettingsStore, type_id &string, callback fn (Value) R) ?R {
	if current := store {
		value := current.get(type_id, none)
		return callback(value)
	}
	return none
}

// A stateful Rust FnOnce reader transfers its captured state explicitly. Context
// is an ordinary owned V value, not a closure hidden inside a function pointer.
pub fn try_read_global_with_context[R, C](store ?&SettingsStore, type_id &string, context C, callback fn (C, Value) R) ?R {
	if current := store {
		value := current.get(type_id, none)
		return callback(context, value)
	}
	drop_owned(context)
	return none
}

pub fn override_global(mut store SettingsStore, type_id &string, value Value) {
	store.override_global(type_id, value)
}

// Registering a duplicate type leaves both its global and local values intact.
// BEGIN settings_store source comments L417-L417
// Register one concrete settings type; an existing registration is left intact.
// END settings_store source comments
pub fn (mut store SettingsStore) register_setting(registration RegisteredSetting) {
	store.register_setting_internal(registration)
}

fn (mut store SettingsStore) load_settings_types() {
	registrations := store.host.api().registrations(store.host.id())
	for registration in registrations { store.register_setting_internal(registration.clone()) }
}

fn (mut store SettingsStore) register_setting_internal(registration RegisteredSetting) {
	if store.setting_index(&registration.type_id) >= 0 { return }
	value := registration.from_settings(store.merged.get())
	mut setting := SettingValue{ registration: registration }
	setting.set_global_value(value)
	store.setting_values << setting
}

fn (store &SettingsStore) setting_index(type_id &string) int {
	for index, setting in store.setting_values {
		if setting.registration.type_id == *type_id { return index }
	}
	return -1
}

pub fn (store &'a SettingsStore) merged_settings['a]() &'a Content { return store.merged.get() }

// Unregistered types and missing defaults panic, as Settings::get does. Returned
// Value leases keep their actual payload alive if the store is subsequently updated.
// BEGIN settings_store source comments L453-L456
// Read the applicable typed value. An unregistered type or missing default is a
// programming error and panics. The returned Value retains its actual payload.
// END settings_store source comments
pub fn (store &SettingsStore) get(type_id &string, path ?SettingsLocation) Value {
	index := store.setting_index(type_id)
	if index < 0 { panic('unregistered setting type ${*type_id}') }
	return store.setting_values[index].value_for_path(path)
}

// BEGIN settings_store source comments L466-L468
// The optional lookup returns none for an unregistered settings type instead of
// panicking at the registration lookup.
// END settings_store source comments
pub fn (store &SettingsStore) try_get(type_id &string, path ?SettingsLocation) ?Value {
	index := store.setting_index(type_id)
	if index < 0 { return none }
	return store.setting_values[index].value_for_path(path)
}

// Returned local values are real shared owners, an ownership-safe adaptation of
// the Rust vector of references; paths are immutable independent owned strings.
// BEGIN settings_store source comments L476-L476
// Return the project-specific typed values in their worktree/path order.
// END settings_store source comments
pub fn (store &SettingsStore) get_all_locals(type_id &string) []LocalValue {
	index := store.setting_index(type_id)
	if index < 0 { panic('unregistered setting type ${*type_id}') }
	return store.setting_values[index].all_local_values()
}

// A settings-file update overwrites this temporary per-type override.
// BEGIN settings_store source comments L494-L496
// Replace this settings type's global value temporarily. Recomputing after a
// settings-file change overwrites the override.
// END settings_store source comments
pub fn (mut store SettingsStore) override_global(type_id &string, value Value) {
	index := store.setting_index(type_id)
	if index < 0 { panic('unregistered setting type ${*type_id}') }
	store.setting_values[index].set_global_value(value)
}

// Raw content is for inspection; user-facing code should use registered values.
// BEGIN settings_store source comments L504-L507
// Expose owned raw user content for inspection. User-facing code should prefer
// registered typed values, corresponding to ProjectSettings.get_global in Rust.
// END settings_store source comments
pub fn (store &SettingsStore) raw_user_settings() ?UserSettings {
	if store.user_settings.len == 0 { return none }
	return store.user_settings[0].clone()
}

// BEGIN settings_store source comments L512-L512
// Borrow the default settings content; its lifetime remains tied to the store.
// END settings_store source comments
pub fn (store &'a SettingsStore) raw_default_settings['a]() &'a Content {
	return store.default_settings.get()
}

// BEGIN settings_store source comments L517-L517
// Return the names of configured profiles from the current user settings.
// END settings_store source comments
pub fn (store &SettingsStore) configured_settings_profiles() []string {
	mut names := []string{}
	if store.user_settings.len > 0 {
		for profile in store.user_settings[0].profiles { names << profile.name.clone() }
	}
	return names
}

pub fn (mut store SettingsStore) watch_settings_files() ! {
	id := store.host.api().watch_start(store.host.id())
	mut watcher := new_resource(&store.host, .watcher, id)
	defer { watcher.drop() }
	// Await global first, user second; apply user first, global second.
	global_text := store.host.api().watch_initial(store.host.id(), id, .global)!
	user_text := store.host.api().watch_initial(store.host.id(), id, .user)!
	user_result := store.set_user_settings(&user_text)
	store.host.api().settings_changed(store.host.id(), &SettingsFile{ kind: .user }, &user_result)
	global_result := store.set_global_settings(&global_text)
	store.host.api().settings_changed(store.host.id(), &SettingsFile{ kind: .global }, &global_result)
	store.watchers = [watcher.clone()]
}

// Native stream selection supplies the next user/global notification. The held
// watcher owns both subscriptions, and replacement or store destruction cancels it.
pub fn (mut store SettingsStore) poll_settings_files() !bool {
	if store.watchers.len == 0 { return false }
	event := store.host.api().watch_next(store.host.id(), store.watchers[0].id())!
	if event.ended {
		for mut watcher in store.watchers { watcher.drop() }
		store.watchers = []Resource{}
		return false
	}
	if event.file.kind !in [.user, .global] { return true }
	result := if event.file.kind == .user {
		store.set_user_settings(&event.content)
	} else {
		store.set_global_settings(&event.content)
	}
	store.host.api().settings_changed(store.host.id(), &event.file, &result)
	store.host.api().refresh_windows(store.host.id())
	return true
}

fn (mut store SettingsStore) record_error(file SettingsFile, result &SettingsParseResult) {
	for index in 0 .. store.file_errors.len {
		if same_file(&store.file_errors[index].file, &file) {
			store.file_errors[index] = FileError{ file: file, result: result.clone() }
			return
		}
	}
	store.file_errors << FileError{ file: file, result: result.clone() }
}

fn (mut store SettingsStore) remove_error(file &SettingsFile) {
	mut errors := []FileError{}
	for entry in store.file_errors { if !same_file(&entry.file, file) { errors << entry.clone() } }
	store.file_errors = errors
}

pub fn (mut store SettingsStore) parse_and_migrate_zed_settings(text &string, file SettingsFile, kind RootKind) ParsedSettings {
	mut migration := MigrationStatus{}
	mut parse_text := if text.len == 0 { '{}'.to_owned() } else { text.clone() }
	if text.len > 0 {
		if result := store.host.api().migrate(store.host.id(), text) {
			if result.changed {
				migration = MigrationStatus{ kind: .succeeded }
				parse_text = result.text.clone()
			}
		} else {
			migration = MigrationStatus{ kind: .failed, error_text: err.msg() }
		}
	}
	parsed := store.host.api().parse(store.host.id(), kind, &parse_text)
	assert parsed.contents.len <= 1 && parsed.users.len <= 1
	result := SettingsParseResult{ parse_status: parsed.status.clone(), migration_status: migration }
	store.record_error(file, &result)
	return ParsedSettings{ parsed: parsed, result: result }
}

pub fn (store &SettingsStore) error_for_file(file &SettingsFile) ?SettingsParseResult {
	for entry in store.file_errors {
		if same_file(&entry.file, file) && entry.result.requires_user_action() {
			return entry.result.clone()
		}
	}
	return none
}

// Defaults resolve channel and OS overrides up front because they are the base
// of every later merge, unlike the separately selected user profile overrides.
// BEGIN settings_store source comments L954-L959
// Fold the selected dev/nightly/preview/stable overrides and macOS/Linux/Windows
// overrides into defaults up front. Defaults are the base of all later merges,
// whereas user overrides are resolved during profile-aware recomputation.
// END settings_store source comments
pub fn parse_default_settings(host &Host, text &string) !Content {
	parsed := host.api().parse(host.id(), .user, text)
	if parsed.status.kind == .failed { return error(parsed.status.error_text.clone()) }
	if parsed.users.len != 1 { return error('default settings did not parse as an object') }
	user := &parsed.users[0]
	mut merged := user.content.clone()
	for content in user.release_channel { merged = host.api().merge(host.id(), &merged, &content) }
	for content in user.platform { merged = host.api().merge(host.id(), &merged, &content) }
	return merged
}

// BEGIN settings_store source comments L930-L930
// Clone shared default content before mutation, then recompute every registered
// settings value; existing retained default content remains unchanged.
// END settings_store source comments
pub fn (mut store SettingsStore) update_default_settings(update Update) {
	mut change := update
	defer { change.drop() }
	mut content := store.default_settings.get().clone()
	change.apply(mut content)
	store.default_settings = new_content_ref(content)
	store.recompute_values(none)
}

// BEGIN settings_store source comments L941-L943
// Replace defaults from a JSON object containing a documented default for every
// setting, and recompute only after parsing succeeds.
// END settings_store source comments
pub fn (mut store SettingsStore) set_default_settings(text &string) ! {
	content := parse_default_settings(&store.host, text)!
	store.default_settings = new_content_ref(content)
	store.recompute_values(none)
}

// BEGIN settings_store source comments L533-L536
// The source also has a test-only update_user_settings helper, omitted by the
// translation scope. Production user settings enter through parsed JSON text.
// END settings_store source comments
// BEGIN settings_store source comments L968-L968
// Set user settings from JSON text, preserving the last valid value on a total
// parse failure and reporting migration and parse results independently.
// END settings_store source comments
pub fn (mut store SettingsStore) set_user_settings(text &string) SettingsParseResult {
	if store.last_user_text.len == 1 && store.last_user_text[0] == *text {
		return SettingsParseResult{ parse_status: ParseStatus{ kind: .unchanged } }
	}
	store.last_user_text = [text.clone()]
	parsed := store.parse_and_migrate_zed_settings(text, SettingsFile{ kind: .user }, .user)
	if parsed.parsed.users.len > 0 {
		store.user_settings = parsed.parsed.users.clone()
		store.recompute_values(none)
	}
	return parsed.result.clone()
}

// BEGIN settings_store source comments L995-L995
// Set global settings from JSON text and suppress repeated identical inputs.
// END settings_store source comments
pub fn (mut store SettingsStore) set_global_settings(text &string) SettingsParseResult {
	if store.last_global_text.len == 1 && store.last_global_text[0] == *text {
		return SettingsParseResult{ parse_status: ParseStatus{ kind: .unchanged } }
	}
	store.last_global_text = [text.clone()]
	parsed := store.parse_and_migrate_zed_settings(text, SettingsFile{ kind: .global }, .settings)
	if parsed.parsed.contents.len > 0 {
		store.global_settings = parsed.parsed.contents.clone()
		store.recompute_values(none)
	}
	return parsed.result.clone()
}

// BEGIN settings_store source comments L1033-L1033
// Wrap the optional parsed server settings as complete settings content before
// recomputing all values.
// END settings_store source comments
pub fn (mut store SettingsStore) set_server_settings(text &string) ! {
	mut contents := []Content{}
	if text.len > 0 {
		parsed := store.host.api().parse(store.host.id(), .optional_settings, text)
		if parsed.status.kind == .failed { return error(parsed.status.error_text.clone()) }
		contents = parsed.contents.clone()
	}
	// Rewrap the server projection as complete SettingsContent before merging.
	store.server_settings = contents
	store.recompute_values(none)
}

// Language rules are independent of global rules and used only by that language's
// SemanticTokenStylizer, including rules registered by third-party extensions.
// BEGIN settings_store source comments L1040-L1045
// Language modules and extensions register semantic_token_rules.json rules per
// language. Keep them separate from global rules; only that language's buffers
// apply them through the SemanticTokenStylizer.
// END settings_store source comments
pub fn (mut store SettingsStore) set_language_semantic_token_rules(language string, rules Json) {
	store.language_rules[language] = rules
}

// BEGIN settings_store source comments L1054-L1054
// Remove the semantic token rules registered for this language.
// END settings_store source comments
pub fn (mut store SettingsStore) remove_language_semantic_token_rules(language &string) {
	store.language_rules.delete(*language)
}

// BEGIN settings_store source comments L1059-L1060
// Return an independent copy of the language-specific rules, or none if absent.
// END settings_store source comments
pub fn (store &SettingsStore) language_semantic_token_rules(language &string) ?Json {
	if rules := store.language_rules[*language] { return rules.clone() }
	return none
}

fn local_compare(root_id u64, path &string, local &LocalContent) int {
	if root_id < local.worktree_id { return -1 }
	if root_id > local.worktree_id { return 1 }
	return compare_text(path, &local.path)
}

fn (store &SettingsStore) local_index(root_id u64, path &string) (int, bool) {
	mut low := 0
	mut high := store.locals.len
	for low < high {
		mid := low + (high - low) / 2
		if local_compare(root_id, path, &store.locals[mid]) > 0 {
			low = mid + 1
		} else {
			high = mid
		}
	}
	return low, low < store.locals.len && local_compare(root_id, path, &store.locals[low]) == 0
}

// BEGIN settings_store source comments L1065-L1065
// Add, replace or remove one directory's local settings from optional JSON text.
// END settings_store source comments
pub fn (mut store SettingsStore) set_local_settings(root_id u64, path &LocalSettingsPath, kind LocalSettingsKind, text ?string) ! {
	mut contents := []string{}
	if value := text {
		trimmed := trim_unicode(&value)
		if trimmed.len > 0 { contents << trimmed }
	}
	if kind == .editorconfig {
		store.host.api().editorconfig_set(store.host.id(), store.editorconfig.id(), root_id, path, &contents)!
		return
	}
	if path.outside_worktree {
		formatted_path := store.host.api().debug_path(store.host.id(), &path.path)
		message := 'OutsideWorktree path ${formatted_path} with kind ${kind.debug_name()} is only supported by editorconfig'
		store.host.api().log_error(store.host.id(), &message)
		return
	}
	if kind in [.tasks, .debug_config] {
		name := store.host.api().task_file_name(store.host.id())
		full_path := join_relative(&path.path, &name)
		return InvalidSettingsError{
			kind:    if kind == .tasks { .tasks } else { .debug_config }
			path:    LocalSettingsPath{ path: full_path }
			message: if kind == .tasks {
				'Attempted to submit tasks into the settings store'
			} else {
				'Attempted to submit debugger config into the settings store'
			}
		}
	}
	mut changed := false
	index, found := store.local_index(root_id, &path.path)
	file := SettingsFile{ kind: .project, worktree_id: root_id, path: path.path.clone() }
	if contents.len == 0 {
		if found {
			store.locals.delete(index)
			changed = true
		}
		store.remove_error(&file)
	} else {
		local_text := contents[0].clone()
		parsed := store.parse_and_migrate_zed_settings(&local_text, file.clone(), .project)
		if parsed.result.parse_status.kind == .failed {
			relative := store.host.api().local_settings_file_relative_path(store.host.id())
			return InvalidSettingsError{ kind: .local_settings, path: LocalSettingsPath{ path: join_relative(&path.path, &relative) }, message: parsed.result.parse_status.error_text.clone() }
		}
		if parsed.parsed.contents.len > 0 {
			content := &parsed.parsed.contents[0]
			if !found || store.locals[index].content != *content {
				local := LocalContent{ worktree_id: root_id, path: path.path.clone(), content: content.clone() }
				if found { store.locals[index] = local } else { store.locals.insert(index, local) }
				changed = true
			}
		}
	}
	if changed {
		store.recompute_values(SettingsLocation{ worktree_id: root_id, path: path.path.clone() })
	}
}

fn join_relative(path &string, name &string) string {
	return if path.len == 0 { name.clone() } else { '${*path}/${*name}' }
}

// The caller's ExtensionsSettingsContent projection contains only all_languages.
pub fn (mut store SettingsStore) set_extension_settings(all_languages Json) {
	content := Content{
		data: json_object({
			'all_languages': all_languages
		})
	}
	store.extension_settings = [content]
	store.recompute_values(none)
}

// BEGIN settings_store source comments L1185-L1185
// Remove local JSON, editorconfig and typed-cache values for a whole worktree.
// END settings_store source comments
pub fn (mut store SettingsStore) clear_local_settings(root_id u64) {
	mut locals := []LocalContent{}
	for local in store.locals { if local.worktree_id != root_id { locals << local.clone() } }
	store.locals = locals
	store.host.api().editorconfig_clear(store.host.id(), store.editorconfig.id(), root_id)
	for index in 0 .. store.setting_values.len {
		store.setting_values[index].clear_local_values(root_id)
	}
	store.recompute_values(SettingsLocation{ worktree_id: root_id })
}

pub fn (store &SettingsStore) has_local_settings(root_id u64) bool {
	for local in store.locals { if local.worktree_id == root_id { return true } }
	for setting in store.setting_values { if setting.has_local_values(root_id) { return true } }
	return store.host.api().editorconfig_has(store.host.id(), store.editorconfig.id(), root_id)
}

pub fn (store &SettingsStore) local_settings(root_id u64) []LocalContent {
	mut values := []LocalContent{}
	for local in store.locals { if local.worktree_id == root_id { values << local.clone() } }
	return values
}

fn (store &SettingsStore) merge_into(mut base Content, incoming &Content) {
	base = store.host.api().merge(store.host.id(), &base, incoming)
}

// BEGIN settings_store source comments L1385-L1385
// Reload global values and the affected local values for every registered type.
// END settings_store source comments
pub fn (mut store SettingsStore) recompute_values(changed_path ?SettingsLocation) {
	// Reload every global value. Local values use the full path stack even when
	// only a subtree's cached values need replacement.
	mut merged := store.default_settings.get().clone()
	if changed_path == none {
		for content in store.extension_settings { store.merge_into(mut merged, &content) }
		for content in store.global_settings { store.merge_into(mut merged, &content) }
		if store.user_settings.len > 0 {
			user := &store.user_settings[0]
			active_name := store.host.api().active_profile_name(store.host.id())
			mut active_index := -1
			for index, profile in user.profiles {
				if profile.name == active_name {
					active_index = index
					break
				}
			}
			if active_index < 0 || user.profiles[active_index].base == .user {
				store.merge_into(mut merged, &user.content)
				for content in user.release_channel { store.merge_into(mut merged, &content) }
				for content in user.platform { store.merge_into(mut merged, &content) }
			}
			if active_index >= 0 {
				store.merge_into(mut merged, &user.profiles[active_index].settings)
			}
		}
		for content in store.server_settings { store.merge_into(mut merged, &content) }
	} else {
		// BEGIN settings_store source comments L1428-L1431
		// Even a local-only change must recompute global disable_ai from fresh base
		// settings and all projects. Preserve the source's incremental base selection.
		// END settings_store source comments
		// Preserve upstream's asymmetric incremental path: reset disable_ai from
		// defaults/global/plain user/server, not extension/profile/channel/OS.
		merged = store.merged.get().clone()
		merged.disable_ai = store.default_settings.get().disable_ai
		for content in store.global_settings {
			merged.disable_ai = merged.disable_ai || content.disable_ai
		}
		for user in store.user_settings {
			merged.disable_ai = merged.disable_ai || user.content.disable_ai
		}
		for content in store.server_settings {
			merged.disable_ai = merged.disable_ai || content.disable_ai
		}
	}
	// BEGIN settings_store source comments L1410-L1413
	// OR disable_ai across all local/project settings. Any true project value makes
	// the global value true so UI without a file context respects project policy.
	// END settings_store source comments
	// SaturatingBool is an OR across every project, including unrelated worktrees,
	// so global UI without a file context can still observe disabled AI.
	for local in store.locals { merged.disable_ai = merged.disable_ai || local.content.disable_ai }
	store.merged = new_content_ref(merged)
	for index in 0 .. store.setting_values.len {
		value := store.setting_values[index].from_settings(store.merged.get())
		store.setting_values[index].set_global_value(value)
	}
	mut stack := []Content{}
	mut paths := []SettingsLocation{}
	for local in store.locals {
		// BEGIN settings_store source comments L1466-L1466
		// Maintain the stack of merged local ancestors while traversing sorted paths.
		// END settings_store source comments
		// Pop to the closest ancestor when leaving a directory or worktree.
		for paths.len > 0 {
			previous := paths[paths.len - 1].clone()
			if local.worktree_id == previous.worktree_id && path_starts_with(&local.path, &previous.path) {
				break
			}
			paths.delete(paths.len - 1)
			stack.delete(stack.len - 1)
		}
		paths << SettingsLocation{ worktree_id: local.worktree_id, path: local.path.clone() }
		mut local_merged := if stack.len > 0 {
			stack[stack.len - 1].clone()
		} else {
			store.merged.get().clone()
		}
		store.merge_into(mut local_merged, &local.content)
		stack << local_merged
		// BEGIN settings_store source comments L1488-L1489
		// After constructing the ancestor stack, skip typed recomputation for paths
		// outside the changed worktree and directory subtree.
		// END settings_store source comments
		if changed := changed_path {
			if local.worktree_id != changed.worktree_id || !path_starts_with(&local.path, &changed.path) {
				continue
			}
		}
		for index in 0 .. store.setting_values.len {
			current := stack[stack.len - 1].clone()
			value := store.setting_values[index].from_settings(&current)
			store.setting_values[index].set_local_value(local.worktree_id, local.path.clone(), value)
		}
	}
}

pub fn (store &SettingsStore) debug_string() string {
	mut names := []string{}
	for setting in store.setting_values { names << setting.setting_type_name() }
	return 'SettingsStore { types: ${names}, default_settings: ${store.default_settings.get()}, user_settings: ${store.user_settings}, local_settings: ${store.locals}, .. }'
}

@[markused]
pub fn (mut store SettingsStore) drop() {
	if store.dropped { return }
	store.dropped = true
	// A custom Drop owns field cleanup too. Release native owners directly, then
	// replace arrays/maps so their previous backing storage is destroyed as well.
	for mut pending in store.updates { pending.drop() }
	store.updates = []PendingUpdate{}
	for mut watcher in store.watchers { watcher.drop() }
	store.watchers = []Resource{}
	for mut setting in store.setting_values {
		for mut value in setting.global_value { value.drop() }
		for mut local in setting.local_values { local.value.drop() }
		setting.global_value = []Value{}
		setting.local_values = []LocalValue{}
	}
	store.setting_values = []SettingValue{}
	store.default_settings.drop()
	store.merged.drop()
	store.user_settings = []UserSettings{}
	store.global_settings = []Content{}
	store.extension_settings = []Content{}
	store.server_settings = []Content{}
	store.language_rules = map[string]Json{}
	store.last_user_text = []string{}
	store.last_global_text = []string{}
	store.locals = []LocalContent{}
	store.file_errors = []FileError{}
	store.editorconfig.drop()
	store.host.drop()
}
