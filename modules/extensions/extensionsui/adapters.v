// SPDX-License-Identifier: GPL-3.0-or-later
module extensionsui

import modules.settings.settingscontent
import sync.arc

// Native services own the editor/store/event-loop implementation. Returned
// native IDs transfer one strong lease, which Entity releases exactly once.
pub enum EntityKind {
	workspace
	store
	registry
	editor
	list
	page
	picker
	subscription
	project
	file_system
	focus
}

pub struct Runtime {
pub:
	api Host @[required]
}

pub struct Entity implements Drop {
pub:
	id   u64
	kind EntityKind
mut:
	runtime  arc.Arc[Runtime] @[required]
	released bool
}

pub fn runtime(api Host) arc.Arc[Runtime] { return arc.new(Runtime{ api: api }) }

pub fn own_entity(runtime &arc.Arc[Runtime], id u64, kind EntityKind) arc.Arc[Entity] {
	return arc.new(Entity{ id: id, kind: kind, runtime: runtime.clone() })
}

@[markused]
pub fn (mut value Entity) drop() {
	if value.released { return }
	value.released = true
	value.runtime.get().api.release_entity(value.kind, value.id)
	value.runtime.drop()
}

pub fn (entity &'a Entity) host['a]() &'a Host { return &entity.runtime.get().api }

pub enum ExtensionProvides {
	themes
	icon_themes
	languages
	grammars
	language_servers
	context_servers
	snippets
	debug_adapters
	agent_servers
	indexed_docs_providers
	slash_commands
}

pub enum ExtensionFilter {
	all
	installed
	not_installed
}

pub enum ExtensionFetchState {
	fetching
	succeeded
	failed
}

pub enum FetchDebounce {
	immediate
	when_searching
}

pub enum ToggleState {
	unselected
	selected
	indeterminate
}

pub enum ActionKind {
	extensions
	install_dev_extension
	rebuild_dev_extension
}

pub enum ExtensionCategoryFilter {
	themes
	icon_themes
	languages
	grammars
	language_servers
	context_servers
	snippets
	debug_adapters
}

pub struct Action implements IClone {
pub:
	kind            ActionKind
	category_filter ?ExtensionCategoryFilter
	extension_id    ?string
}

pub fn category_provides(category ExtensionCategoryFilter) ExtensionProvides {
	return match category {
		.themes { .themes }
		.icon_themes { .icon_themes }
		.languages { .languages }
		.grammars { .grammars }
		.language_servers { .language_servers }
		.context_servers { .context_servers }
		.snippets { .snippets }
		.debug_adapters { .debug_adapters }
	}
}

// Typed projections of sibling manifest/cloud-api records. Native adapters
// supply resolved theme names and provides(), rather than guessing from paths.
pub struct ExtensionManifest implements IClone, Drop {
pub mut:
	id         string
	name       string
	version    string
	repository ?string
	provides   []ExtensionProvides
}

@[markused]
pub fn (mut value ExtensionManifest) drop() {
	value.id = ''
	value.name = ''
	value.version = ''
	value.repository = none
	value.provides = []ExtensionProvides{}
}

pub struct ExtensionIndexEntry implements IClone {
pub:
	manifest    arc.Arc[ExtensionManifest] @[required]
	dev         bool
	themes      []string
	icon_themes []string
}

pub fn extension_entry(manifest ExtensionManifest, dev bool) ExtensionIndexEntry {
	return ExtensionIndexEntry{ manifest: arc.new(manifest), dev: dev }
}

pub struct ExtensionMetadata implements IClone {
pub:
	id           string
	name         string
	version      string
	repository   string
	authors      string
	provides     []ExtensionProvides
	published_at i64 // UTC Unix seconds
	schema_version ?int
	wasm_api_version ?string
}

pub struct StoreSnapshot implements IClone {
pub mut:
	installed []ExtensionIndexEntry
}

pub struct StringCandidate implements IClone {
pub:
	id   int
	text string
}

pub struct StringMatch implements IClone {
pub:
	candidate_id int
	score        f64
	positions    []int
	text         string
}

pub enum RequestKind {
	timer
	fuzzy
	extensions
	versions
	prompt_directory
	install_dev
}

pub struct Request implements IClone {
pub:
	kind           RequestKind
	store          u64
	workspace      u64
	project        u64
	file_system    u64
	text           string
	search         ?string
	provides       []ExtensionProvides
	candidates     []StringCandidate
	case_sensitive bool
	smart_case     bool = true
	limit          int
	delay_ms       u64
	files          bool
	directories    bool
	multiple       bool
	select_path    bool
}

pub struct NativePoll implements IClone, Drop {
pub mut:
	pending    bool
	paths      []string
	present    bool = true
	matches    []StringMatch
	extensions []ExtensionMetadata
}

@[markused]
pub fn (mut result NativePoll) drop() {
	result.paths = []string{}
	result.matches = []StringMatch{}
	result.extensions = []ExtensionMetadata{}
}

pub enum SubscriptionKind {
	store_observer
	store_events
	query_edited
	global_store
	workspace_created
}

pub enum EffectKind {
	show_rebuild
	hide_rebuild
	init_suggestions
	register_action
	notify
	scroll_to_top
	set_query
	activate_page
	add_page
	theme_selector
	icon_theme_selector
	error
	rebuild_dev
	show_dev_picker
	version_selector
	copy_clipboard
	open_url
	telemetry
	page_action
	dismiss_picker
	log_error
	detach_subscription
	dispatch_action
	install_extension
}

pub struct Effect implements IClone {
pub mut:
	kind          EffectKind
	target        u64
	related       u64
	text          string
	detail        string
	strings       []string
	action        ActionKind
	page_action   PageAction
	flag          bool
	secondary     bool
	entities      []arc.Arc[Entity]
	weak_entities []arc.Weak[Entity]
	versions      []ExtensionMetadata
	manifests     []arc.Arc[ExtensionManifest]
}

pub struct TextInputDefaults implements IClone {
pub:
	font_family    string
	font_features  []string
	font_fallbacks []string
	font_weight    f32
	local_player   string
}

// The fs owner and callback move into the native settings-file task. Its adapter
// calls apply only while both owners are live, then drops this request.
pub interface SettingsMutation {
	apply(mut settings settingscontent.SettingsContent, enabled bool)
}

pub struct VimMutation {}

pub fn (_ VimMutation) apply(mut settings settingscontent.SettingsContent, enabled bool) {
	settings.vim_mode = enabled
}

pub struct SettingsWrite implements Drop {
pub:
	selection ToggleState
mut:
	file_system []arc.Arc[Entity]
	callbacks   []SettingsMutation
}

pub fn (write &SettingsWrite) file_system_id() u64 { return write.file_system[0].get().id }

pub fn (write &SettingsWrite) apply(mut settings settingscontent.SettingsContent) {
	if write.selection == .indeterminate { return }
	write.callbacks[0].apply(mut settings, write.selection == .selected)
}

@[markused]
pub fn (mut write SettingsWrite) drop() {
	write.file_system = []arc.Arc[Entity]{}
	write.callbacks = []SettingsMutation{}
}

// Event registration routes native events to Registration/ExtensionsPage/Picker
// methods. start/poll are true pending operations. Detached tasks and settings
// writes transfer ownership to the executor; callbacks may not reenter a mutable
// page or task synchronously during poll, wake registration, or notify.
// Entity IDs borrow a live lease for the duration of each call. A started native
// operation retains the underlying services it needs until release_operation.
pub interface Host {
	acquire_entity(kind EntityKind, parent u64) u64
	release_entity(kind EntityKind, id u64)
	subscribe(kind SubscriptionKind, source u64, target u64) u64
	// Check the schema and WASM API against the current release channel.
	is_version_compatible(version &ExtensionMetadata) bool
	store_snapshot(store u64) StoreSnapshot
	extension_themes(store u64, extension_id &string, icons bool) []string
	query_text(editor u64) string
	query_read_only(editor u64) bool
	set_query_text(editor u64, text &string)
	existing_page(workspace u64) ?u64
	add_page(workspace u64, page ExtensionsPage)
	show_dev_picker(workspace u64, picker DevExtensionRebuildPickerDelegate)
	repository_icon(registry u64, url &string) ?string
	text_input_defaults() TextInputDefaults
	vim_enabled() bool
	category_label(provides ExtensionProvides) string
	provides_values() []ExtensionProvides
	platform_os() string
	render_cards(page u64, start int, end int) []ExtensionCard
	start(request Request) !u64
	poll(operation u64) !NativePoll
	release_operation(operation u64, cancel bool)
	register_wake(operation u64)
	effect(effect Effect)
	detach(task DetachedTask)
	write_settings(write SettingsWrite)
}

pub struct Operation implements Drop {
mut:
	runtime  arc.Arc[Runtime] @[required]
	id       u64
	finished bool
	released bool
}

fn start_operation(runtime &arc.Arc[Runtime], request Request) !Operation {
	id := runtime.get().api.start(request)!
	return Operation{ runtime: runtime.clone(), id: id }
}

fn (mut operation Operation) poll() !NativePoll {
	result := operation.runtime.get().api.poll(operation.id) or {
		operation.finished = true
		return error(owned_error_message(err))
	}
	if result.pending {
		operation.runtime.get().api.register_wake(operation.id)
	} else {
		operation.finished = true
	}
	return result
}

@[markused]
pub fn (mut operation Operation) drop() {
	if operation.released { return }
	operation.released = true
	operation.runtime.get().api.release_operation(operation.id, !operation.finished)
	operation.runtime.drop()
}

fn take_extensions(mut result NativePoll) []ExtensionMetadata {
	mut values := []ExtensionMetadata{}
	for result.extensions.len > 0 { values << result.extensions.pop() }
	values.reverse_in_place()
	return values
}

fn owned_error_message(failure IError) string {
	message := failure.msg().clone()
	drop_owned(failure)
	return message
}

fn take_strings(mut source []string) []string {
	mut result := []string{}
	for source.len > 0 { result << source.pop() }
	result.reverse_in_place()
	return result
}

fn take_matches(mut result NativePoll) []StringMatch {
	mut values := []StringMatch{}
	for result.matches.len > 0 { values << result.matches.pop() }
	values.reverse_in_place()
	return values
}
