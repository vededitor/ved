// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/extensions_ui/src/extension_version_selector.rs.
module extensionsui

import modules.collaboration.collabextensionsquery as semver
import modules.settings.settingscontent
import modules.settings.settingsjson
import sync.arc
import time

pub struct ExtensionVersionSelector {
pub:
	picker arc.Arc[Entity] @[required]
pub mut:
	delegate ExtensionVersionSelectorDelegate @[required]
}

pub struct ExtensionVersionSelectorDelegate {
	fs arc.Arc[Entity] @[required]
	selector arc.Weak[Entity] @[required]
	versions []ExtensionMetadata
mut:
	matches []StringMatch
	selection int
}

// The workspace provides its modal entity when handling the version_selector effect.
pub fn (effect &Effect) open_version_selector(selector &arc.Arc[Entity]) !ExtensionVersionSelector {
	if effect.kind != .version_selector || effect.entities.len != 1 || effect.entities[0].get().kind != .file_system {
		return error('expected a version selector with a file system')
	}
	return new_version_selector(new_version_delegate(effect.entities[0].clone(),
		selector.downgrade(), &effect.versions))
}

pub fn new_version_selector(delegate ExtensionVersionSelectorDelegate) ExtensionVersionSelector {
	services := &delegate.fs.get().runtime
	picker := own_entity(services, services.get().api.acquire_entity(.picker, 0), .picker)
	return ExtensionVersionSelector{picker: picker, delegate: delegate}
}

pub fn (view &ExtensionVersionSelector) focus_handle() arc.Arc[Entity] {
	entity := view.picker.get()
	return own_entity(&entity.runtime, entity.host().acquire_entity(.focus, entity.id), .focus)
}

pub fn (view &ExtensionVersionSelector) render() UiNode {
	return UiNode{kind: .column, children: [UiNode{kind: .uniform_picker,
		entities: [view.picker.clone()], list_count: view.delegate.match_count()}]}
}

fn compare_releases(a &ExtensionMetadata, b &ExtensionMetadata) int {
	if left := semver.parse_version(a.version.clone()) {
		if right := semver.parse_version(b.version.clone()) {
			return semver.compare_versions(&right, &left)
		}
	}
	if a.published_at == b.published_at { return 0 }
	return if a.published_at > b.published_at { -1 } else { 1 }
}

pub fn new_version_delegate(fs arc.Arc[Entity], selector arc.Weak[Entity], versions &[]ExtensionMetadata) ExtensionVersionSelectorDelegate {
	mut sorted := versions.clone()
	sorted.sort_with_compare(compare_releases)
	mut matches := []StringMatch{cap: sorted.len}
	// Keep initial rows aligned with the empty-query results, even before the first poll.
	for index, version in &sorted {
		matches << StringMatch{candidate_id: index, text: 'v' + version.version}
	}
	return ExtensionVersionSelectorDelegate{fs: fs, selector: selector, versions: sorted, matches: matches}
}

pub fn version_selector_name() string {
	return 'extension version selector'
}

pub fn (_ &ExtensionVersionSelectorDelegate) placeholder_text() arc.Arc[SharedText] {
	return arc.new(SharedText{text: 'Select extension version...'})
}

pub fn (delegate &ExtensionVersionSelectorDelegate) match_count() int {
	return delegate.matches.len
}

pub fn (delegate &ExtensionVersionSelectorDelegate) selected_index() int {
	return delegate.selection
}

pub fn (mut delegate ExtensionVersionSelectorDelegate) set_selected_index(index int) {
	assert index >= 0
	delegate.selection = index
}

pub fn (view &ExtensionVersionSelector) update_matches(query string) PickerTask {
	mut candidates := []StringCandidate{cap: view.delegate.versions.len}
	for index, version in &view.delegate.versions {
		candidates << StringCandidate{id: index, text: 'v' + version.version}
	}
	return PickerTask{runtime: view.picker.get().runtime.clone(), picker: view.picker.downgrade(),
		query: query, candidates: candidates}
}

pub fn (mut task PickerTask) poll_versions(mut delegate ExtensionVersionSelectorDelegate) bool {
	matches := task.poll_matches() or { return task.done }
	delegate.matches = matches
	maximum := if delegate.matches.len > 0 { delegate.matches.len - 1 } else { 0 }
	if delegate.selection > maximum { delegate.selection = maximum }
	return true
}

struct PinVersion {
	id string
}

fn (pin &PinVersion) apply(mut settings settingscontent.SettingsContent, enabled bool) {
	// Extension settings are a flattened sibling payload in SettingsContent.
	mut root := settingsjson.parse_json(&settings.extension.value.raw, false) or { return }
	if root.kind != .object_value { return }
	key := 'auto_update_extensions'
	index := root.key_index(&key)
	mut updates := if index >= 0 && root.children[index].kind == .object_value {
		root.children[index].clone()
	} else {
		settingsjson.json_object()
	}
	updates.put(pin.id.clone(), settingsjson.json_bool(enabled))
	root.put(key, updates)
	settings.extension.value = settingscontent.ExternalValue{
		kind: .extension_settings_content
		default_requested: false
		raw: root.str()
	}
}

pub fn (delegate &ExtensionVersionSelectorDelegate) confirm(_ bool) {
	if delegate.matches.len == 0 {
		delegate.dismissed()
		return
	}
	if delegate.selection >= delegate.matches.len { return }
	id := delegate.matches[delegate.selection].candidate_id
	if id < 0 || id >= delegate.versions.len { return }
	version := &delegate.versions[id]
	services := &delegate.fs.get().runtime
	if !services.get().api.is_version_compatible(version) { return }
	mut store := own_entity(services, services.get().api.acquire_entity(.store, 0), .store)
	defer { store.drop() }
	services.get().api.write_settings(SettingsWrite{selection: .unselected,
		file_system: [delegate.fs.clone()], callbacks: [SettingsMutation(PinVersion{id: version.id.clone()})]})
	services.get().api.effect(Effect{kind: .install_extension, target: store.get().id,
		text: version.id.clone(), detail: version.version.clone()})
}

pub fn (delegate &ExtensionVersionSelectorDelegate) dismissed() {
	mut selector := delegate.selector.upgrade() or { return }
	defer { selector.drop() }
	selector.get().host().effect(Effect{kind: .dismiss_picker, target: selector.get().id})
}

pub fn (delegate &ExtensionVersionSelectorDelegate) render_match(index int, selected bool) ?UiNode {
	if index < 0 || index >= delegate.matches.len { return none }
	matched := &delegate.matches[index]
	if matched.candidate_id < 0 || matched.candidate_id >= delegate.versions.len { return none }
	version := &delegate.versions[matched.candidate_id]
	disabled := !delegate.fs.get().host().is_version_compatible(version)
	color := if disabled { ColorRole.muted } else { ColorRole.text }
	mut labels := []UiNode{}
	if disabled { labels << UiNode{kind: .label, text: 'Incompatible', color: .muted} }
	labels << UiNode{kind: .label, text: time.unix(version.published_at).custom_format('YYYY-MM-DD'), color: color}
	return UiNode{kind: .list_item, id_index: index, selected: selected, disabled: disabled,
		style: UiStyle{flags: [.inset, .sparse]}, children: [
			UiNode{kind: .highlighted_label, text: matched.text.clone(), positions: matched.positions.clone(), color: color},
			UiNode{kind: .row, style: UiStyle{gap: 2}, children: labels},
		]}
}
