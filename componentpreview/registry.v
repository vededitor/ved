// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/component/src/component.rs.
module componentpreview

import sync
import sync.arc

pub enum ComponentScope {
	agent
	collaboration
	data_display
	editor
	images
	input
	layout
	loading
	navigation
	unsorted
	notification
	overlays
	onboarding
	status
	typography
	utilities
	version_control
}

pub fn (scope ComponentScope) label() string {
	return match scope {
		.agent { 'Agent' }
		.collaboration { 'Collaboration' }
		.data_display { 'Data Display' }
		.editor { 'Editor' }
		.images { 'Images & Icons' }
		.input { 'Forms & Input' }
		.layout { 'Layout & Structure' }
		.loading { 'Loading & Progress' }
		.navigation { 'Navigation' }
		.unsorted { 'Unsorted' }
		.notification { 'Notification' }
		.overlays { 'Overlays & Layering' }
		.onboarding { 'Onboarding' }
		.status { 'Status' }
		.typography { 'Typography' }
		.utilities { 'Utilities' }
		.version_control { 'Version Control' }
	}
}

pub fn parse_component_scope(text &string) ?ComponentScope {
	$for item in ComponentScope.values {
		if item.value.label() == *text { return item.value }
	}
	return none
}

pub fn (status ComponentStatus) label() string {
	return match status {
		.work_in_progress { 'Work In Progress' }
		.engineering_ready { 'Ready To Build' }
		.live { 'Live' }
		.deprecated { 'Deprecated' }
	}
}

pub fn parse_component_status(text &string) ?ComponentStatus {
	$for item in ComponentStatus.values {
		if item.value.label() == *text { return item.value }
	}
	return none
}

pub fn (status ComponentStatus) description() string {
	return match status {
		.work_in_progress { "These components are still being designed or refined. They shouldn't be used in the app yet." }
		.engineering_ready { 'These components are design complete or partially implemented, and are ready for an engineer to complete their implementation.' }
		.live { 'These components are ready for use in the app.' }
		.deprecated { 'These components are no longer recommended for use in the app, and may be removed in a future release.' }
	}
}

pub struct Component {
pub:
	name string @[required]
	description string @[required]
	preview fn (mut Host) Node @[required]
	id ?string
	sort_name ?string
	scope ComponentScope = .unsorted
	status ComponentStatus = .live
}

pub fn component_for[T](description string, preview fn (mut Host) Node) Component {
	return Component{name: T.name, description: description, preview: preview}
}

pub fn (component &Component) metadata() ComponentMetadata {
	return ComponentMetadata{
		id: component.id or { component.name.clone() }
		name: component.name.clone()
		scopeless_name: component.name.all_after_last('::').clone()
		sort_name: component.sort_name or { component.name.clone() }
		scope: component.scope.label()
		description: component.description.clone()
		status: component.status
		status_description: component.status.description()
		preview: component.preview
	}
}

struct RegistryState implements Drop {
mut:
	mutex sync.RwMutex
	entries map[string]ComponentMetadata
}

@[markused]
fn (mut state RegistryState) drop() {
	state.mutex.destroy()
	drop_owned(state.entries)
}

// Keep a single shared handle at application scope. Snapshots own their data.
pub struct ComponentData implements Owned, IClone {
	state arc.Arc[RegistryState]
}

pub fn (data &ComponentData) clone() ComponentData {
	return ComponentData{state: data.state.clone()}
}

pub struct ComponentFn {
	build fn () Component @[required]
}

pub fn new_component_fn(build fn () Component) ComponentFn {
	return ComponentFn{build: build}
}

pub fn init_components(inventory []ComponentFn) ComponentData {
	data := ComponentData{state: arc.new(RegistryState{})}
	mut state := unsafe { data.state.get() }
	state.mutex.init()
	for entry in inventory {
		data.register_component(entry.build())
	}
	return data
}

pub fn (data &ComponentData) register_component(component Component) {
	metadata := component.metadata()
	mut state := unsafe { data.state.get() }
	state.mutex.lock()
	defer { state.mutex.unlock() }
	state.entries[metadata.id.clone()] = metadata
}

pub fn (data &ComponentData) snapshot() Registry {
	mut state := unsafe { data.state.get() }
	state.mutex.rlock()
	defer { state.mutex.runlock() }
	mut entries := []ComponentMetadata{cap: state.entries.len}
	for key in state.entries.keys() {
		entries << state.entries[key].clone()
	}
	return Registry{components: entries}
}

// Callers can retain the results independently of the snapshot.
pub fn (registry &Registry) previews() []ComponentMetadata {
	return registry.components.clone()
}

pub fn (registry &Registry) sorted_components() []ComponentMetadata {
	mut entries := registry.previews()
	entries.sort(a.name < b.name)
	return entries
}

pub fn (registry &Registry) component_map() map[string]ComponentMetadata {
	mut entries := map[string]ComponentMetadata{}
	for i in 0 .. registry.components.len {
		entries[registry.components[i].id.clone()] = registry.components[i].clone()
	}
	return entries
}

pub fn (registry &Registry) get(id &string) ?ComponentMetadata {
	for i in 0 .. registry.components.len {
		if registry.components[i].id == *id { return registry.components[i].clone() }
	}
	return none
}

pub fn (registry &Registry) len() int {
	return registry.components.len
}
