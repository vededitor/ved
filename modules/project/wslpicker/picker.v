// SPDX-License-Identifier: GPL-3.0-or-later
// Port of crates/recent_projects/src/wsl_picker.rs.
module wslpicker

import modules.search.fuzzymatcher
import modules.search.fuzzynucleo
import modules.project.recentprojects as projects

pub const lxss_key = r'Software\Microsoft\Windows\CurrentVersion\Lxss'

// Registry access is scoped to HKEY_CURRENT_USER. A failed subkey open
// returns an error, while an unreadable DistributionName returns an absent Text.
pub interface Registry {
mut:
	subkeys(path string) ![]string
	distribution_name(key &string) !projects.Text
	log_error(message string)
}

fn fetch_distros(mut registry Registry) ![]string {
	keys := registry.subkeys(lxss_key)!
	mut names := []string{}
	for key in keys {
		value := registry.distribution_name(&key) or {
			registry.log_error('failed to open subkey for distro: ' + err.msg())
			continue
		}
		if value.present { names << value.value.clone() }
	}
	return names
}

pub struct WslPickerDelegate implements Owned {
mut:
	index int
	loaded bool
	candidates []fuzzymatcher.StringCandidate
	matches []fuzzynucleo.StringMatch
}

pub fn new_delegate() WslPickerDelegate {
	return WslPickerDelegate{}
}

pub fn (d &WslPickerDelegate) name() string { return 'WSL-distor-picker' }
pub fn (d &WslPickerDelegate) placeholder_text() string { return 'Enter WSL distro name' }
pub fn (d &WslPickerDelegate) match_count() int { return d.matches.len }
pub fn (d &WslPickerDelegate) selected_index() int { return d.index }

pub fn (d &WslPickerDelegate) selected_distro() ?string {
	if d.index < 0 || d.index >= d.matches.len { return none }
	return d.candidates[d.matches[d.index].candidate_id].text.clone()
}

pub fn (mut d WslPickerDelegate) update_matches(query &string, mut registry Registry) {
	if !d.loaded {
		names := fetch_distros(mut registry) or {
			registry.log_error(err.msg())
			return
		}
		for id, distro in names {
			d.candidates << fuzzymatcher.string_candidate(id, distro.clone())
		}
		d.loaded = true
	}
	text := query.trim_space_left()
	d.matches = fuzzynucleo.match_strings(&d.candidates, &text, .smart, true, 100)
	d.matches.sort(a.candidate_id < b.candidate_id)
	d.index = 0
	for i, hit in d.matches {
		if hit.score > d.matches[d.index].score { d.index = i }
	}
}

pub struct Row implements Owned {
pub:
	index int
	selected bool
	inset bool = true
	sparse bool = true
	icon projects.Icon = .linux
	gap int = 3
	text string
	positions []int
}

pub fn (d &WslPickerDelegate) render_match(ix int, selected bool) ?Row {
	if ix < 0 || ix >= d.matches.len { return none }
	hit := &d.matches[ix]
	return Row{
		index: ix
		selected: selected
		text: d.candidates[hit.candidate_id].text.clone()
		positions: hit.positions.clone()
	}
}

pub struct WslDistroSelected implements Owned {
pub:
	secondary bool
	distro string
}

pub fn (d &WslPickerDelegate) confirm(secondary bool) ?WslDistroSelected {
	return WslDistroSelected{secondary, d.selected_distro()?}
}

// The embedded picker routes confirm and dismissal directly to its owner.
// The host binds these handlers for the lifetime of the modal.
pub interface Host {
mut:
	embedded_uniform_picker() projects.PickerIdentity
	notify(picker u64)
	app_state() projects.Entity
	dismiss()
	detach_open_remote(operation projects.Operation)
}

pub struct WslOpenModal implements Owned {
	paths []projects.Path
	create_new_window bool
	picker projects.PickerIdentity
pub mut:
	delegate WslPickerDelegate
}

pub fn from_request(request &projects.ExternalModal, mut host Host) WslOpenModal {
	return new(request.paths.clone(), request.create_new_window, mut host)
}

pub fn new(paths []projects.Path, create_new_window bool, mut host Host) WslOpenModal {
	return WslOpenModal{
		paths: paths
		create_new_window: create_new_window
		picker: host.embedded_uniform_picker()
		delegate: new_delegate()
	}
}

pub fn (mut m WslOpenModal) set_selected_index(ix int, mut host Host) {
	m.delegate.index = ix
	host.notify(m.picker.picker)
}

pub fn (m &WslOpenModal) confirm(secondary bool, requesting_window ?u64, mut host Host) {
	event := m.delegate.confirm(secondary) or { return }
	operation := projects.Operation{
		kind: .open_remote
		connection: projects.Connection{kind: .wsl, distro_name: event.distro.clone()}
		paths: m.paths.clone()
		window: requesting_window
		captures: [host.app_state()]
		create_new_window: m.create_new_window != event.secondary
	}
	host.dismiss()
	host.detach_open_remote(operation)
}

pub fn (m &WslOpenModal) dismissed(mut host Host) { m.cancel(mut host) }
pub fn (m &WslOpenModal) cancel(mut host Host) { host.dismiss() }
pub fn (m &WslOpenModal) focus_handle() u64 { return m.picker.focus }

pub struct ModalView {
pub:
	picker u64
	width_rems int = 34
	elevation int = 3
	flex int = 1
	overflow_hidden bool = true
	dismiss_on_mouse_down_out bool = true
	cancel_action bool = true
}

pub fn (m &WslOpenModal) render() ModalView {
	return ModalView{picker: m.picker.picker}
}
