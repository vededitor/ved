// SPDX-License-Identifier: GPL-3.0-or-later
module sandboxsettingspage

import sync.arc
import modules.foundation.utilpaths
import modules.network.proxyallowlist

pub const domains_description = 'Each entry is an exact domain (github.com) or a leading-*. subdomain wildcard (*.npmjs.org). IP addresses and local domains are not allowed.'
pub const write_paths_description = 'Each entry must be an absolute path and grants write access to the whole subtree, except protected Git metadata.'

pub struct GrantedWritePath implements IClone {
pub:
	requested string
	resolved  ?string
}

pub struct Permissions implements IClone {
pub mut:
	allow_unsandboxed       ?bool
	allow_all_hosts         ?bool
	allow_fs_write_all      ?bool
	warn_confusable_unicode ?bool
	network_hosts           ?[]string
	write_paths             ?[]GrantedWritePath
}

pub struct CompiledPermissions {
pub:
	allow_unsandboxed       bool
	allow_all_hosts         bool
	allow_fs_write_all      bool
	warn_confusable_unicode bool = true
}

pub struct SettingsStore {
pub mut:
	raw_permissions    ?Permissions
	global_permissions CompiledPermissions
	writes             int
	path_style         utilpaths.PathStyle = .unix
}

pub struct WindowToken {
pub:
	id u64
}

pub struct SettingsWindow {
pub:
	owner arc.Arc[WindowToken]
pub mut:
	sandbox_host_validation_error ?string
	notifications                 int
}

pub fn new_window(id u64) SettingsWindow {
	return SettingsWindow{ owner: arc.new(WindowToken{ id: id }) }
}

pub enum InputKind {
	host
	path
}

pub struct InputRow {
pub:
	id                string
	kind              InputKind
	initial_text      ?string
	placeholder       ?string
	delete_id         ?string
	delete_tooltip    ?string
	add_new           bool
	tab_index         int
	buffer_font       bool = true
	confirm_button    bool
	clear_button      bool
	clear_on_confirm  bool
	color             string = 'Default'
	delete_icon       string = 'Trash'
	delete_icon_size  string = 'Small'
	delete_icon_color string = 'Muted'
mut:
	old_value string
	window    arc.Weak[WindowToken]
}

pub fn (row &InputRow) confirm(value ?string, mut window SettingsWindow, mut store SettingsStore) {
	supplied := value or { return }
	trimmed := supplied.trim_space()
	if trimmed.len == 0 { return }
	if !row.add_new {
		if row.kind == .host && trimmed == row.old_value { return }
		if row.kind == .path && path_equal(&trimmed, &row.old_value, store.path_style) { return }
	}
	if row.kind == .host {
		canonical := canonicalize_host(&trimmed) or {
			if token := row.window.upgrade() {
				if window_id(token) == window.owner.get().id {
					window.sandbox_host_validation_error = err.msg()
					window.notifications++
				}
			}
			return
		}
		if token := row.window.upgrade() {
			if window_id(token) == window.owner.get().id {
				window.sandbox_host_validation_error = none
				if row.add_new {
					add_network_host(canonical, mut store)
				} else {
					update_network_host(row.old_value.clone(), canonical, mut store)
				}
				window.notifications++
			}
		}
	} else {
		if row.add_new {
			add_write_path(trimmed.clone(), mut store)
		} else {
			update_write_path(row.old_value.clone(), trimmed.clone(), mut store)
		}
		if token := row.window.upgrade() {
			if window_id(token) == window.owner.get().id { window.notifications++ }
		}
	}
}

pub fn (row &InputRow) delete(mut window SettingsWindow, mut store SettingsStore) {
	token := row.window.upgrade() or { return }
	if window_id(token) != window.owner.get().id || row.add_new { return }
	if row.kind == .host {
		remove_network_host(row.old_value.clone(), mut store)
	} else {
		remove_write_path(row.old_value.clone(), mut store)
	}
}

fn window_id(token arc.Arc[WindowToken]) u64 { return token.get().id }

pub struct ListSection {
pub:
	title                string
	description          string
	rows                 []InputRow
	add_input            InputRow
	empty_state          ?EmptyState
	gap_rems             f32    = 0.125
	description_size     string = 'Small'
	description_color    string = 'Muted'
	list_margin_top_rems f32    = 0.5
	list_gap_rems        f32    = 0.375
	list_full_width      bool   = true
}

pub struct EmptyState {
pub:
	label           string = 'Nothing configured'
	label_size      string = 'Small'
	label_color     string = 'Disabled'
	padding_rems    f32    = 0.5
	radius          string = 'md'
	border_width_px f32    = 1
	border_dashed   bool   = true
	border_color    string = 'border_variant'
}

pub struct SwitchControl {
pub:
	id          string
	label       string
	description string
	selected    bool
	mutation    Mutation
	tab_index   int
}

pub fn (control &SwitchControl) change(value bool, mut store SettingsStore) {
	update_sandbox_permissions(mut store, PermissionUpdate{ kind: control.mutation, value: value })
}

pub struct Page {
pub:
	switches                []SwitchControl
	section_headers         []string
	warning_severity        string = 'Warning'
	warning_label_size      string = 'Small'
	warning_dismiss_id      string = 'dismiss-sandbox-host-error'
	warning_dismiss_label   string = 'Dismiss'
	warning_dismiss_style   string = 'Tinted(Warning)'
	id                      string
	sandbox_enabled         bool
	allow_all_hosts         bool
	allow_fs_write_all      bool
	warn_confusable_unicode bool
	validation_error        ?string
	sections                []ListSection
	docs_url                string
	docs_id                 string = 'sandbox-docs-link'
	docs_label              string
	docs_tooltip            string
	docs_label_size         string = 'Small'
	docs_color              string = 'Muted'
	docs_icon               string = 'ArrowUpRight'
	docs_icon_size          string = 'XSmall'
	docs_shrink_to_content  bool   = true
	size_full               bool   = true
	padding_top_rems        f32    = 0.625
	padding_horizontal_rems f32    = 2
	padding_bottom_rems     f32    = 4
	gap_rems                f32    = 1.5
	overflow_y_scroll       bool   = true
	track_scroll            bool   = true
	section_gap_rems        f32    = 1
	section_header_padding  bool
	dividers                int
	controls_visible        bool
}

pub interface DocumentationHost {
mut:
	open_url(url &string)
}

pub fn (page &Page) open_docs(mut host DocumentationHost) {
	host.open_url(&page.docs_url)
}

pub fn render_sandbox_settings_page(window &SettingsWindow, store &SettingsStore, docs_url string) Page {
	// Sandbox permissions are a user-level setting; they aren't configurable
	// per-project, so always operate against the global value here.
	permissions := store.global_permissions
	// Read the list values from the raw user settings content rather than the
	// compiled `AgentSettings`. The compiled `write_paths` are lexically
	// normalized (see `compile_sandbox_permissions`), so editing or removing a
	// row by the normalized value would fail to match the literal entry stored
	// in settings.json and silently leave the permission in place.
	hosts, paths := raw_sandbox_lists(store)
	mut host_rows := []InputRow{}
	for i in 0 .. hosts.len { host_rows << render_host_row(i, hosts[i].clone(), window) }
	mut path_rows := []InputRow{}
	for i in 0 .. paths.len { path_rows << render_path_row(i, paths[i].clone(), window) }
	enabled := !permissions.allow_unsandboxed
	mut switches := [SwitchControl{ id: 'sandbox-enabled', label: 'Enable Sandbox', description: "Wrap agent-run terminal commands in an OS-level sandbox. When off, commands run with Zed's own permissions.", selected: enabled, mutation: .sandbox_enabled }]
	if enabled {
		switches << SwitchControl{ id: 'sandbox-allow-all-hosts', label: 'Allow All Domains', description: 'Let sandboxed commands reach any domain over the network without prompting.', selected: permissions.allow_all_hosts, mutation: .allow_hosts }
		switches << SwitchControl{ id: 'sandbox-allow-fs-write-all', label: 'Allow All File System Writes', description: 'Let sandboxed commands write anywhere except protected Git metadata without prompting.', selected: permissions.allow_fs_write_all, mutation: .allow_writes }
		switches << SwitchControl{ id: 'sandbox-warn-confusable-unicode', label: 'Warn About Confusable Unicode', description: 'Warn when an approval prompt requests a domain or write path that contains potentially confusable Unicode characters, such as homoglyphs (i.e. two symbols that look similar, such as a Cyrillic `а`)', selected: permissions.warn_confusable_unicode, mutation: .warn_unicode }
	}

	mut sections := []ListSection{}
	if enabled {
		sections << render_list_section('Allowed Domains', domains_description, host_rows, render_add_host_input(window))
		sections << render_list_section('Writable Paths', write_paths_description, path_rows, render_add_path_input(window))
	}
	// Wrap in a row so the button shrinks to its content width instead
	// of stretching across the settings page.
	tooltip := 'Opens ${docs_url}'
	return Page{
		switches:                switches
		section_headers:         if enabled {
			['Network', 'File System', 'Escalation Prompts']
		} else {
			[]string{}
		}
		id:                      'sandbox-settings-page'
		sandbox_enabled:         enabled
		allow_all_hosts:         permissions.allow_all_hosts
		allow_fs_write_all:      permissions.allow_fs_write_all
		warn_confusable_unicode: permissions.warn_confusable_unicode
		validation_error:        if enabled {
			if window.sandbox_host_validation_error != none {
				?string(window.sandbox_host_validation_error.clone())
			} else {
				none
			}
		} else {
			none
		}
		sections:                sections
		docs_url:                docs_url
		docs_tooltip:            tooltip
		docs_label:              'Learn more about sandboxing'
		dividers:                if enabled { 2 } else { 0 }
		controls_visible:        enabled
	}
}

pub fn render_list_section(title string, description string, rows []InputRow, add_input InputRow) ListSection {
	empty := rows.len == 0
	return ListSection{
		title:       title
		description: description
		rows:        rows
		add_input:   add_input
		empty_state: if empty {
			?EmptyState(render_empty_state())
		} else {
			none
		}
	}
}

pub fn render_empty_state() EmptyState { return EmptyState{} }

pub fn render_host_row(index int, host string, window &SettingsWindow) InputRow {
	return InputRow{ id: 'sandbox-host-${index}', kind: .host, initial_text: host.clone(), delete_id: 'sandbox-host-delete-${index}', delete_tooltip: 'Remove Domain', old_value: host, window: window.owner.downgrade() }
}

pub fn render_add_host_input(window &SettingsWindow) InputRow {
	return InputRow{ id: 'sandbox-host-new', kind: .host, placeholder: 'Add domain (e.g. github.com or *.npmjs.org)…', add_new: true, confirm_button: true, clear_button: true, clear_on_confirm: true, window: window.owner.downgrade() }
}

pub fn render_path_row(index int, path string, window &SettingsWindow) InputRow {
	return InputRow{ id: 'sandbox-path-${index}', kind: .path, initial_text: path.clone(), delete_id: 'sandbox-path-delete-${index}', delete_tooltip: 'Remove Path', old_value: path, window: window.owner.downgrade() }
}

pub fn render_add_path_input(window &SettingsWindow) InputRow {
	return InputRow{ id: 'sandbox-path-new', kind: .path, placeholder: 'Add an absolute path (e.g. /path/to/directory)…', add_new: true, confirm_button: true, clear_button: true, clear_on_confirm: true, window: window.owner.downgrade() }
}

pub fn raw_sandbox_lists(store &SettingsStore) ([]string, []string) {
	mut hosts := []string{}
	mut paths := []string{}
	if store.raw_permissions != none {
		permissions := store.raw_permissions.clone()
		if entries := permissions.network_hosts {
			for entry in entries { hosts << entry.clone() }
		}
		// Display and match on the requested path of each entry (the literal a
		// hand-edit types); Zed-written "allow always" grants also carry a resolved
		// canonical, but the settings row still keys off the requested path.
		if entries := permissions.write_paths {
			for entry in entries { paths << entry.requested.clone() }
		}
	}
	return hosts, paths
}

pub fn canonicalize_host(host &string) !string {
	pattern := proxyallowlist.parse(host) or {
		message := match err.code() {
			int(proxyallowlist.PatternErrorKind.empty) { 'Domain cannot be empty.' }
			int(proxyallowlist.PatternErrorKind.ip_literal) {
				"IP addresses and local domains aren't allowed; enter a domain like github.com."
			}
			int(proxyallowlist.PatternErrorKind.invalid_wildcard) {
				'Wildcards are only allowed as a leading label, e.g. *.github.com.'
			}
			else { 'Not a valid domain. Use a domain like github.com or *.npmjs.org.' }
		}
		return error(message)
	}
	return pattern.str()
}

pub enum Mutation {
	sandbox_enabled
	allow_hosts
	allow_writes
	warn_unicode
	add_host
	update_host
	remove_host
	add_path
	update_path
	remove_path
}

pub struct PermissionUpdate implements Owned {
pub:
	kind      Mutation
	value     bool
	old_value string
	new_value string
}

pub fn update_sandbox_permissions(mut store SettingsStore, update PermissionUpdate) {
	mut current := if existing := store.raw_permissions { existing.clone() } else { Permissions{} }
	match update.kind {
		.sandbox_enabled { current.allow_unsandboxed = !update.value }
		.allow_hosts { current.allow_all_hosts = update.value }
		.allow_writes { current.allow_fs_write_all = update.value }
		.warn_unicode { current.warn_confusable_unicode = update.value }
		.add_host, .update_host {
			mut hosts := if existing := current.network_hosts {
				existing.clone()
			} else {
				[]string{}
			}
			if update.new_value !in hosts {
				if update.kind == .add_host {
					hosts << update.new_value.clone()
				} else {
					for i in 0 .. hosts.len {
						if hosts[i] == update.old_value {
							hosts[i] = update.new_value.clone()
							break
						}
					}
				}
			}
			current.network_hosts = hosts
		}
		.remove_host {
			if existing := current.network_hosts {
				mut retained := []string{}
				for host in existing { if host != update.old_value { retained << host.clone() } }
				current.network_hosts = retained
			}
		}
		.add_path, .update_path {
			if update.kind == .add_path || current.write_paths != none {
				mut paths := if existing := current.write_paths {
					existing.clone()
				} else {
					[]GrantedWritePath{}
				}
				if update.kind == .update_path {
					mut i := paths.len - 1
					for i >= 0 {
						if path_equal(&paths[i].requested, &update.old_value, store.path_style) {
							paths.delete(i)
						}
						i--
					}
				}
				insert_write_path_subtree(mut paths, update.new_value.clone(), store.path_style)
				current.write_paths = paths
			}
		}
		.remove_path {
			if existing := current.write_paths {
				mut retained := []GrantedWritePath{}
				for entry in existing {
					if !path_equal(&entry.requested, &update.old_value, store.path_style) {
						retained << entry.clone()
					}
				}
				current.write_paths = retained
			}
		}
	}
	store.raw_permissions = current
	store.writes++
}

pub fn set_sandbox_enabled(value bool, mut store SettingsStore) {
	// The UI presents an "enabled" switch, but the stored setting is the
	// inverse (`allow_unsandboxed`).
	update_sandbox_permissions(mut store, PermissionUpdate{ kind: .sandbox_enabled, value: value })
}

pub fn set_allow_all_hosts(value bool, mut store SettingsStore) {
	update_sandbox_permissions(mut store, PermissionUpdate{ kind: .allow_hosts, value: value })
}

pub fn set_allow_fs_write_all(value bool, mut store SettingsStore) {
	update_sandbox_permissions(mut store, PermissionUpdate{ kind: .allow_writes, value: value })
}

pub fn set_warn_confusable_unicode(value bool, mut store SettingsStore) {
	update_sandbox_permissions(mut store, PermissionUpdate{ kind: .warn_unicode, value: value })
}

pub fn add_network_host(host string, mut store SettingsStore) {
	update_sandbox_permissions(mut store, PermissionUpdate{ kind: .add_host, new_value: host })
}

pub fn update_network_host(old_host string, new_host string, mut store SettingsStore) {
	update_sandbox_permissions(mut store, PermissionUpdate{ kind: .update_host, old_value: old_host, new_value: new_host })
}

pub fn remove_network_host(host string, mut store SettingsStore) {
	update_sandbox_permissions(mut store, PermissionUpdate{ kind: .remove_host, old_value: host })
}

fn path_equal(a &string, b &string, style utilpaths.PathStyle) bool {
	aa := utilpaths.path(a.clone(), style)
	bb := utilpaths.path(b.clone(), style)
	return utilpaths.path_equal(&aa, &bb)
}

pub fn insert_write_path_subtree(mut paths []GrantedWritePath, path string, style utilpaths.PathStyle) {
	new_path := utilpaths.path(path.clone(), style)
	for entry in paths {
		existing := utilpaths.path(entry.requested.clone(), style)
		if utilpaths.path_starts_with(&new_path, &existing) { return }
	}
	mut i := paths.len - 1
	for i >= 0 {
		existing := utilpaths.path(paths[i].requested.clone(), style)
		if utilpaths.path_starts_with(&existing, &new_path) { paths.delete(i) }
		i--
	}
	paths << GrantedWritePath{ requested: path }
}

pub fn add_write_path(path string, mut store SettingsStore) {
	// Normalize away `.`/`..` so the stored entry matches the form the runtime
	// uses for coverage checks (see `compile_sandbox_permissions`) and the form
	// persisted by the in-thread "Allow always" grant. A hand-authored entry
	// records no resolved canonical, so enforcement resolves it fresh (see
	// `granted_write_path_to_location`).
	original := utilpaths.path(path, store.path_style)
	normalized := utilpaths.normalize_lexically(&original) or { return }
	update_sandbox_permissions(mut store, PermissionUpdate{ kind: .add_path, new_value: normalized.raw.clone() })
}

pub fn update_write_path(old_path string, new_path string, mut store SettingsStore) {
	original := utilpaths.path(new_path, store.path_style)
	normalized := utilpaths.normalize_lexically(&original) or { return }
	update_sandbox_permissions(mut store, PermissionUpdate{ kind: .update_path, old_value: old_path, new_value: normalized.raw.clone() })
}

pub fn remove_write_path(path string, mut store SettingsStore) {
	update_sandbox_permissions(mut store, PermissionUpdate{ kind: .remove_path, old_value: path })
}

pub fn (mut window SettingsWindow) dismiss_validation_error() {
	window.sandbox_host_validation_error = none
	window.notifications++
}
