// SPDX-License-Identifier: GPL-3.0-or-later
module extensionsui

import modules.settings.settingsjson
import sync.arc

pub struct RebuildDevExtension implements IClone {
pub:
	extension_id ?string
}

pub fn rebuild_dev_extension_from_json(source &string) !RebuildDevExtension {
	value := settingsjson.parse_json(source, false)!
	return rebuild_action_value(&value)
}

fn rebuild_action_value(value &settingsjson.JsonValue) !RebuildDevExtension {
	if value.kind == .array_value {
		if value.children.len > 1 { return error('too many action fields') }
		if value.children.len == 0 || value.children[0].kind == .null_value {
			return RebuildDevExtension{}
		}
		if value.children[0].kind != .string_value {
			return error('extension_id must be a string or null')
		}
		return RebuildDevExtension{ extension_id: value.children[0].text.clone() }
	}
	if value.kind != .object_value { return error('expected rebuild-dev-extension action object') }
	if 'extension_id' in value.duplicate_keys { return error('duplicate field `extension_id`') }
	mut result := RebuildDevExtension{}
	for index, key in &value.keys {
		if *key != 'extension_id' { return error('unknown field `${*key}`') }
		raw := &value.children[index]
		if raw.kind != .null_value {
			if raw.kind != .string_value { return error('extension_id must be a string or null') }
			result = RebuildDevExtension{ extension_id: raw.text.clone() }
		}
	}
	return result
}

pub fn rebuild_dev_extension_json_schema() string {
	return '{"type":"object","properties":{"extension_id":{"type":["string","null"],"default":null}},"additionalProperties":false}'
}

pub enum ErrorSeverity {
	warning
}

pub struct ErrorAction implements IClone {
pub:
	label  string
	action ActionKind
}

pub struct DevExtensionNotInstalledError implements IClone {
pub:
	extension_id ?string
}

pub fn (value &DevExtensionNotInstalledError) primary_message() string {
	if id := value.extension_id { return "Dev extension '${id}' is not installed." }
	return 'No dev extensions are installed.'
}

pub fn (_ &DevExtensionNotInstalledError) primary_action() ErrorAction {
	return ErrorAction{ label: 'Install Dev Extension', action: .install_dev_extension }
}

pub fn (_ &DevExtensionNotInstalledError) severity() ErrorSeverity { return .warning }

pub fn update_rebuild_dev_extension_visibility(store &arc.Arc[Entity]) {
	mut snapshot := store.get().host().store_snapshot(store.get().id)
	defer { snapshot.installed = []ExtensionIndexEntry{} }
	has_dev := snapshot.installed.any(it.dev)
	store.get().host().effect(Effect{ kind: if has_dev { .show_rebuild } else { .hide_rebuild }, action: .rebuild_dev_extension })
}

// The application retains this registration for its own lifetime. Its native
// subscriptions are the Rust detach() observers; the action bodies remain here.
pub struct Registration implements Drop {
mut:
	runtime       arc.Arc[Runtime] @[required]
	subscriptions []arc.Arc[Entity]
}

pub fn init(runtime &arc.Arc[Runtime]) Registration {
	api := &runtime.get().api
	mut store := own_entity(runtime, api.acquire_entity(.store, 0), .store)
	defer { store.drop() }
	update_rebuild_dev_extension_visibility(&store)
	store_subscription := own_entity(runtime, api.subscribe(.global_store, store.get().id, 0), .subscription)
	api.effect(Effect{ kind: .init_suggestions })
	workspace_subscription := own_entity(runtime, api.subscribe(.workspace_created, 0, 0), .subscription)
	return Registration{ runtime: runtime.clone(), subscriptions: [store_subscription,
		workspace_subscription] }
}

pub fn (registration &Registration) on_store_changed() {
	mut store := own_entity(&registration.runtime, registration.runtime.get().api.acquire_entity(.store, 0), .store)
	defer { store.drop() }
	update_rebuild_dev_extension_visibility(&store)
}

pub fn (registration &Registration) on_workspace_created(workspace &arc.Arc[Entity], window_present bool) {
	if !window_present { return }
	for action in [ActionKind.extensions, .install_dev_extension, .rebuild_dev_extension] {
		registration.runtime.get().api.effect(Effect{ kind: .register_action, target: workspace.get().id, action: action })
	}
}

fn action_focus(action &'a Action) ?&'a string { return &action.extension_id? }

pub fn (registration &Registration) dispatch(workspace &arc.Arc[Entity], action &Action) {
	match action.kind {
		.extensions { registration.open_extensions(workspace, action) }
		.install_dev_extension { registration.install_dev_extension(workspace) }
		.rebuild_dev_extension { registration.rebuild_dev_extension(workspace, action) }
	}
}

fn (registration &Registration) open_extensions(workspace &arc.Arc[Entity], action &Action) {
	api := &registration.runtime.get().api
	if existing := api.existing_page(workspace.get().id) {
		if category := action.category_filter {
			api.effect(Effect{ kind: .page_action, target: existing, page_action: PageAction{ kind: .provides, provides: category_provides(category) } })
		}
		if id := action.extension_id {
			api.effect(Effect{ kind: .page_action, target: existing, page_action: PageAction{ kind: .focus, text: id.clone() } })
		}
		api.effect(Effect{ kind: .activate_page, target: workspace.get().id, related: existing, flag: true, secondary: true })
	} else {
		provides := if category := action.category_filter {
			?ExtensionProvides(category_provides(category))
		} else {
			?ExtensionProvides(none)
		}
		page := new_extensions_page(&registration.runtime, workspace, provides, action_focus(action))
		api.add_page(workspace.get().id, page)
	}
}

fn (registration &Registration) install_dev_extension(workspace &arc.Arc[Entity]) {
	api := &registration.runtime.get().api
	mut store := own_entity(&registration.runtime, api.acquire_entity(.store, 0), .store)
	mut project := own_entity(&registration.runtime, api.acquire_entity(.project, workspace.get().id), .project)
	mut fs := own_entity(&registration.runtime, api.acquire_entity(.file_system, workspace.get().id), .file_system)
	operation := start_operation(&registration.runtime, Request{
		kind:        .prompt_directory
		workspace:   workspace.get().id
		project:     project.get().id
		file_system: fs.get().id
		directories: true
		select_path: true
	}) or {
		api.effect(Effect{ kind: .error, target: workspace.get().id, text: owned_error_message(err), detail: 'portal' })
		store.drop()
		project.drop()
		fs.drop()
		return
	}
	store_id := store.get().id
	api.detach(DetachedTask{
		kind:           .install
		runtime:        registration.runtime.clone()
		weak_workspace: [workspace.downgrade()]
		store_id:       store_id
		store:          [store]
		retained:       [project, fs]
		operation:      [operation]
	})
}

fn (registration &Registration) show_missing_dev(workspace u64, error_value &DevExtensionNotInstalledError) {
	action := error_value.primary_action()
	registration.runtime.get().api.effect(Effect{ kind: .error, target: workspace, text: error_value.primary_message(), detail: action.label.clone(), action: action.action, flag: error_value.severity() == .warning })
}

fn (registration &Registration) rebuild_dev_extension(workspace &arc.Arc[Entity], action &Action) {
	api := &registration.runtime.get().api
	mut store := own_entity(&registration.runtime, api.acquire_entity(.store, 0), .store)
	defer { store.drop() }
	mut snapshot := api.store_snapshot(store.get().id)
	defer { snapshot.installed = []ExtensionIndexEntry{} }
	if target := action.extension_id {
		for entry in &snapshot.installed {
			if entry.dev && entry.manifest.get().id == target {
				api.effect(Effect{ kind: .rebuild_dev, target: store.get().id, text: entry.manifest.get().id.clone() })
				return
			}
		}
		missing := DevExtensionNotInstalledError{ extension_id: target.clone() }
		registration.show_missing_dev(workspace.get().id, &missing)
		drop_owned(missing)
		return
	}
	mut manifests := []arc.Arc[ExtensionManifest]{}
	for entry in &snapshot.installed { if entry.dev { manifests << entry.manifest.clone() } }
	match manifests.len {
		0 {
			missing := DevExtensionNotInstalledError{}
			registration.show_missing_dev(workspace.get().id, &missing)
			drop_owned(manifests)
		}
		1 {
			api.effect(Effect{ kind: .rebuild_dev, target: store.get().id, text: manifests[0].get().id.clone() })
			drop_owned(manifests)
		}
		else {
			api.show_dev_picker(workspace.get().id, new_dev_extension_rebuild_picker_delegate(manifests))
		}
	}
}

@[markused]
pub fn (mut registration Registration) drop() {
	registration.subscriptions = []arc.Arc[Entity]{}
	registration.runtime.drop()
}
