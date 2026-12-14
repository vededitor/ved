// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/agent_ui/src/agent_configuration/tool_picker.rs.
module agenttoolpicker

import sync.arc

pub struct Resource implements Owned, Drop {
pub:
	token   u64
	release fn (u64) = no_release
}

fn no_release(_ u64) {}

pub fn (mut resource Resource) drop() { resource.release(resource.token) }

pub fn resource(token u64, release fn (u64)) arc.Arc[Resource] {
	return arc.new(Resource{ token: token, release: release })
}

pub enum Mode {
	builtin_tools
	mcp_tools
}

pub enum ItemKind {
	tool
	context_server
}

pub struct PickerItem implements Owned, Drop {
pub mut:
	kind       ItemKind
	server_ids []arc.Arc[string]
	name       arc.Arc[string]
}

pub fn tool(name string, server_ids []string) PickerItem {
	assert server_ids.len <= 1
	mut server := []arc.Arc[string]{}
	for id in server_ids { server << arc.new(id.clone()) }
	return PickerItem{ name: arc.new(name), server_ids: server }
}

fn server_item(id &arc.Arc[string]) PickerItem {
	return PickerItem{ kind: .context_server, server_ids: [id.clone()], name: arc.new(''.clone()) }
}

pub fn (item &PickerItem) clone() PickerItem {
	mut server := []arc.Arc[string]{}
	for index in 0 .. item.server_ids.len { server << item.server_ids[index].clone() }
	return PickerItem{ kind: item.kind, server_ids: server, name: item.name.clone() }
}

pub fn (mut item PickerItem) drop() {
	item.server_ids.clear()
	item.name.drop()
}

pub struct ItemCollection implements Owned, Drop {
pub mut:
	items []PickerItem
}

pub fn (mut collection ItemCollection) drop() { collection.items.clear() }

pub struct ServerPreset {
pub mut:
	tools map[string]bool
}

pub fn (preset &ServerPreset) clone() ServerPreset {
	return ServerPreset{ tools: preset.tools.clone() }
}

// The missing model-selection settings type is an opaque, lossless encoded
// value. This source clones it without inspecting or rewriting its contents.
pub struct ModelSelection implements IClone {
pub:
	encoded string
}

pub struct ProfileSettings {
pub mut:
	name                       string
	tools                      map[string]bool
	context_servers            map[string]ServerPreset
	enable_all_context_servers bool
	default_model              []ModelSelection
}

pub fn (profile &ProfileSettings) clone() ProfileSettings {
	mut servers := map[string]ServerPreset{}
	for key, value in profile.context_servers { servers[key.clone()] = value.clone() }
	mut models := []ModelSelection{}
	for model in profile.default_model { models << model.clone() }
	return ProfileSettings{
		name:                       profile.name.clone()
		tools:                      profile.tools.clone()
		context_servers:            servers
		enable_all_context_servers: profile.enable_all_context_servers
		default_model:              models
	}
}

pub struct ProfileContent {
pub mut:
	name                       string
	tools                      map[string]bool
	enable_all_context_servers ?bool
	context_servers            map[string]ServerPreset
	default_model              []ModelSelection
}

pub struct SettingsContent {
pub mut:
	has_agent    bool
	has_profiles bool
	profiles     map[string]ProfileContent
}

pub struct SettingsWrite implements Owned, Drop {
pub mut:
	fs              arc.Arc[Resource]
	profile_id      string
	default_profile ProfileSettings
	server_ids      []string
	tool_name       string
	enabled         bool
}

pub fn (mut write SettingsWrite) drop() { write.fs.drop() }

pub fn (write &SettingsWrite) apply(mut settings SettingsContent) {
	settings.has_agent = true
	settings.has_profiles = true
	if write.profile_id !in settings.profiles {
		defaults := write.default_profile.clone()
		settings.profiles[write.profile_id.clone()] = ProfileContent{
			name:                       defaults.name.clone()
			tools:                      defaults.tools.clone()
			enable_all_context_servers: defaults.enable_all_context_servers
			context_servers:            clone_servers(&defaults.context_servers)
			default_model:              clone_models(&defaults.default_model)
		}
	}
	if write.server_ids.len > 0 {
		server := write.server_ids[0].clone()
		if server !in settings.profiles[write.profile_id].context_servers {
			settings.profiles[write.profile_id].context_servers[server.clone()] = ServerPreset{}
		}
		settings.profiles[write.profile_id].context_servers[server].tools[write.tool_name.clone()] = write.enabled
	} else {
		settings.profiles[write.profile_id].tools[write.tool_name.clone()] = write.enabled
	}
}

fn clone_servers(values &map[string]ServerPreset) map[string]ServerPreset {
	mut result := map[string]ServerPreset{}
	for key, value in *values { result[key.clone()] = value.clone() }
	return result
}

fn clone_models(values &[]ModelSelection) []ModelSelection {
	mut result := []ModelSelection{}
	for value in *values { result << value.clone() }
	return result
}

pub struct RegistryServer {
pub:
	id    string
	tools []string
}

// Canonical registry input: Rust clones the existing Arc<str> server ID while
// each registry tool-name key is copied into its new shared string owner.
pub struct SharedRegistryServer implements Owned, Drop {
pub:
	id    arc.Arc[string]
	tools []string
}

pub fn (mut server SharedRegistryServer) drop() { server.id.drop() }

pub struct ToolPickerDelegate implements Owned, Drop {
mut:
	tool_picker          arc.Weak[Resource]
	fs                   arc.Arc[Resource]
	items                arc.Arc[ItemCollection]
	profile_id           string
	profile_settings     ProfileSettings
	filtered_items       []PickerItem
	selected_index_value int
	mode                 Mode
}

pub fn new_delegate(items arc.Arc[ItemCollection], mode Mode, fs arc.Arc[Resource], profile_id string,
	profile_settings ProfileSettings, tool_picker &arc.Arc[Resource]) ToolPickerDelegate {
	return ToolPickerDelegate{ items: items, mode: mode, fs: fs, profile_id: profile_id, profile_settings: profile_settings, tool_picker: tool_picker.downgrade() }
}

pub fn builtin_delegate(names []string, fs arc.Arc[Resource], profile_id string, settings ProfileSettings, parent &arc.Arc[Resource]) ToolPickerDelegate {
	mut shared_names := []arc.Arc[string]{}
	for name in names { shared_names << arc.new(name.clone()) }
	return builtin_delegate_shared(shared_names, fs, profile_id, settings, parent)
}

// This is the source constructor: the supplied Vec<Arc<str>> is consumed, and
// its exact name allocations become the item owners without copying the text.
pub fn builtin_delegate_shared(names []arc.Arc[string], fs arc.Arc[Resource], profile_id string, settings ProfileSettings, parent &arc.Arc[Resource]) ToolPickerDelegate {
	defer { drop_owned(names) }
	mut items := []PickerItem{}
	for index in 0 .. names.len {
		items << PickerItem{ name: names[index].clone() }
	}
	return new_delegate(arc.new(ItemCollection{ items: items }), .builtin_tools, fs, profile_id, settings, parent)
}

pub fn mcp_delegate(servers &[]RegistryServer, fs arc.Arc[Resource], profile_id string, settings ProfileSettings, parent &arc.Arc[Resource]) ToolPickerDelegate {
	mut shared := []SharedRegistryServer{}
	defer { drop_owned(shared) }
	for server in *servers {
		shared << SharedRegistryServer{ id: arc.new(server.id.clone()), tools: server.tools.clone() }
	}
	return mcp_delegate_shared(&shared, fs, profile_id, settings, parent)
}

pub fn mcp_delegate_shared(servers &[]SharedRegistryServer, fs arc.Arc[Resource], profile_id string, settings ProfileSettings, parent &arc.Arc[Resource]) ToolPickerDelegate {
	mut items := []PickerItem{}
	for index in 0 .. servers.len {
		server := &(*servers)[index]
		id := server.id.clone()
		items << server_item(&id)
		for name in server.tools {
			items << PickerItem{ server_ids: [id.clone()], name: arc.new(name.clone()) }
		}
		drop_owned(id)
	}
	return new_delegate(arc.new(ItemCollection{ items: items }), .mcp_tools, fs, profile_id, settings, parent)
}

pub fn (mut delegate ToolPickerDelegate) drop() {
	delegate.filtered_items.clear()
	delegate.items.drop()
	delegate.fs.drop()
	delegate.tool_picker.drop()
}

pub struct Host implements Copy {
pub:
	create_picker        fn (ToolPickerDelegate, bool, bool) !Resource = missing_picker
	focus                fn (u64) !Resource   = missing_focus
	update_settings_file fn (SettingsWrite) ! = missing_write
	dismiss              fn (u64)             = no_release
}

fn missing_picker(_ ToolPickerDelegate, _ bool, _ bool) !Resource {
	return error('GPUI Picker entity adapter is unavailable')
}

fn missing_focus(_ u64) !Resource { return error('GPUI focus adapter is unavailable') }

fn missing_write(_ SettingsWrite) ! { return error('Settings file writer adapter is unavailable') }

pub struct ToolPicker implements Owned {
pub:
	picker arc.Arc[Resource]
}

pub fn builtin_tools(delegate ToolPickerDelegate, host &Host) !ToolPicker {
	handle := host.create_picker(delegate, true, true)!
	return ToolPicker{ picker: arc.new(handle) }
}

pub fn mcp_tools(delegate ToolPickerDelegate, host &Host) !ToolPicker {
	handle := host.create_picker(delegate, false, true)!
	return ToolPicker{ picker: arc.new(handle) }
}

pub fn (picker &ToolPicker) focus_handle(host &Host) !Resource {
	return host.focus(picker.picker.get().token)
}

pub struct RenderedPicker implements Owned {
pub:
	vertical bool = true
	picker   arc.Arc[Resource]
}

pub fn (picker &ToolPicker) render() RenderedPicker {
	return RenderedPicker{ picker: picker.picker.clone() }
}

pub fn name() string { return 'tool picker' }

pub fn (delegate &ToolPickerDelegate) match_count() int { return delegate.filtered_items.len }

pub fn (delegate &ToolPickerDelegate) selected_index() int { return delegate.selected_index_value }

pub fn (mut delegate ToolPickerDelegate) set_selected_index(index int) {
	assert index >= 0
	delegate.selected_index_value = index
}

pub fn (delegate &ToolPickerDelegate) can_select(index int) bool {
	return index >= 0 && index < delegate.filtered_items.len && delegate.filtered_items[index].kind == .tool
}

pub fn (delegate &ToolPickerDelegate) placeholder_text() string {
	return if delegate.mode == .builtin_tools {
		'Search built-in tools…'
	} else {
		'Search MCP tools…'
	}
}

// The GPUI executor owns this request while the background phase runs. Its
// result is applied only after upgrading the Picker entity on the UI thread.
pub struct MatchTask implements Owned, Drop {
mut:
	items  arc.Arc[ItemCollection]
	query  string
	target arc.Weak[Resource]
}

pub fn (mut task MatchTask) drop() {
	task.items.drop()
	task.target.drop()
}

pub struct MatchResult implements Owned, Drop {
mut:
	items  []PickerItem
	target arc.Weak[Resource]
}

pub fn (mut result MatchResult) drop() {
	result.items.clear()
	result.target.drop()
}

pub fn (delegate &ToolPickerDelegate) update_matches(query string, picker &arc.Arc[Resource]) MatchTask {
	return MatchTask{ items: delegate.items.clone(), query: query, target: picker.downgrade() }
}

pub fn (task MatchTask) compute() MatchResult {
	defer { drop_owned(task) }
	mut providers := []string{}
	mut seen := map[string]bool{}
	mut result := []PickerItem{}
	for index in 0 .. task.items.get().items.len {
		item := &task.items.get().items[index]
		if item.kind != .tool || !item.name.get().contains(task.query) { continue }
		if item.server_ids.len == 0 {
			result << item.clone()
		} else {
			id := item.server_ids[0].get()
			if *id !in seen {
				seen[id.clone()] = true
				providers << id.clone()
			}
		}
	}
	providers.sort()
	for provider in providers {
		mut heading_added := false
		for index in 0 .. task.items.get().items.len {
			item := &task.items.get().items[index]
			if item.kind != .tool || item.server_ids.len == 0 || *item.server_ids[0].get() != provider || !item.name.get().contains(task.query) {
				continue
			}
			if !heading_added {
				result << server_item(&item.server_ids[0])
				heading_added = true
			}
			result << item.clone()
		}
	}
	return MatchResult{ items: result, target: task.target.clone() }
}

pub fn (mut delegate ToolPickerDelegate) apply_matches(result MatchResult, picker &arc.Arc[Resource]) bool {
	defer { drop_owned(result) }
	target := result.target.upgrade() or { return false }
	defer { drop_owned(target) }
	if target.get().token != picker.get().token { return false }
	mut filtered := []PickerItem{}
	for index in 0 .. result.items.len { filtered << result.items[index].clone() }
	delegate.filtered_items = filtered
	maximum := if delegate.filtered_items.len > 0 { delegate.filtered_items.len - 1 } else { 0 }
	delegate.selected_index_value = int_min(delegate.selected_index_value, maximum)
	return true
}

fn int_min(a int, b int) int { return if a < b { a } else { b } }

pub fn (mut delegate ToolPickerDelegate) confirm(host &Host) ! {
	if delegate.filtered_items.len == 0 {
		delegate.dismissed(host)
		return
	}
	index := delegate.selected_index_value
	if index >= delegate.filtered_items.len || delegate.filtered_items[index].kind != .tool {
		return
	}
	item := delegate.filtered_items[index].clone()
	defer { drop_owned(item) }
	tool_name := item.name.get().clone()
	mut server_ids := []string{}
	mut was_enabled := false
	if item.server_ids.len > 0 {
		server := item.server_ids[0].get().clone()
		if server !in delegate.profile_settings.context_servers {
			delegate.profile_settings.context_servers[server.clone()] = ServerPreset{}
		}
		was_enabled = delegate.profile_settings.context_servers[server].tools[tool_name] or { false }
		delegate.profile_settings.context_servers[server].tools[tool_name.clone()] = !was_enabled
		server_ids << server
	} else {
		was_enabled = delegate.profile_settings.tools[tool_name] or { false }
		delegate.profile_settings.tools[tool_name.clone()] = !was_enabled
	}
	write := SettingsWrite{
		fs:              delegate.fs.clone()
		profile_id:      delegate.profile_id.clone()
		default_profile: delegate.profile_settings.clone()
		server_ids:      server_ids
		tool_name:       tool_name
		enabled:         !was_enabled
	}
	host.update_settings_file(write)!
}

pub fn (delegate &ToolPickerDelegate) dismissed(host &Host) {
	parent := delegate.tool_picker.upgrade() or { return }
	host.dismiss(parent.get().token)
	drop_owned(parent)
}

pub struct RenderedMatch {
pub:
	kind                ItemKind
	index               int
	label               string
	selected            bool
	inset               bool
	sparse              bool
	check_icon          bool
	check_small         bool
	check_success       bool
	xsmall              bool
	muted               bool
	padding_x_rems      f32
	padding_bottom_rems f32
	margin_top_rems     f32
	padding_top_rems    f32
	border_top_px       f32
	border_variant      bool
}

pub fn (delegate &ToolPickerDelegate) render_match(index int, selected bool) ?RenderedMatch {
	if index < 0 || index >= delegate.filtered_items.len { return none }
	item := &delegate.filtered_items[index]
	if item.kind == .context_server {
		return RenderedMatch{
			kind:                .context_server
			index:               index
			label:               item.server_ids[0].get().clone()
			xsmall:              true
			muted:               true
			padding_x_rems:      0.5
			padding_bottom_rems: 0.25
			margin_top_rems:     if index > 1 { f32(0.25) } else { f32(0) }
			padding_top_rems:    if index > 1 { f32(0.5) } else { f32(0) }
			border_top_px:       if index > 1 { f32(1) } else { f32(0) }
			border_variant:      index > 1
		}
	}
	mut enabled := false
	if item.server_ids.len > 0 {
		id := item.server_ids[0].get()
		if preset := delegate.profile_settings.context_servers[*id] {
			enabled = preset.tools[*item.name.get()] or { delegate.profile_settings.enable_all_context_servers }
		} else {
			enabled = delegate.profile_settings.enable_all_context_servers
		}
	} else {
		enabled = delegate.profile_settings.tools[*item.name.get()] or { false }
	}
	return RenderedMatch{
		kind:          .tool
		index:         index
		label:         item.name.get().clone()
		selected:      selected
		inset:         true
		sparse:        true
		check_icon:    enabled
		check_small:   enabled
		check_success: enabled
	}
}
