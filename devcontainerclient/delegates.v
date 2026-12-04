// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainerclient

pub enum ConfirmKind {
	template_selected
	features_selected
}

pub struct TemplatePickerDelegate implements Owned, IClone {
pub mut:
	selected    int
	placeholder string
	modal       WeakModal
	candidates  []TemplateEntry
	matches     []int
	on_confirm  ConfirmKind
}

pub fn new_template_picker_delegate(placeholder string, modal WeakModal, elements []TemplateEntry, on_confirm ConfirmKind) TemplatePickerDelegate {
	return TemplatePickerDelegate{ placeholder: placeholder, modal: modal, candidates: elements, on_confirm: on_confirm }
}

pub fn (delegate &TemplatePickerDelegate) clone() TemplatePickerDelegate {
	mut entries := []TemplateEntry{}
	for i in 0 .. delegate.candidates.len { entries << delegate.candidates[i].clone() }
	return TemplatePickerDelegate{ selected: delegate.selected, placeholder: delegate.placeholder.clone(), modal: delegate.modal.clone(), candidates: entries, matches: delegate.matches.clone(), on_confirm: delegate.on_confirm }
}

pub fn template_picker_name() string { return 'dev container template picker' }

pub fn (delegate &TemplatePickerDelegate) match_count() int { return delegate.matches.len }

pub fn (delegate &TemplatePickerDelegate) selected_index() int { return delegate.selected }

pub fn (mut delegate TemplatePickerDelegate) set_selected_index(index int) {
	delegate.selected = index
}

pub fn (delegate &TemplatePickerDelegate) placeholder_text() Object {
	return path_object(delegate.placeholder.clone())
}

pub fn (mut delegate TemplatePickerDelegate) update_matches(query string) {
	lower_query := unicode_lowercase(query)
	defer { drop_owned(lower_query) }
	mut matches := []int{}
	for i in 0 .. delegate.candidates.len {
		lower_id := unicode_lowercase(delegate.candidates[i].template.id.clone())
		id_matches := lower_id.contains(lower_query)
		drop_owned(lower_id)
		if id_matches {
			matches << i
			continue
		}
		lower_name := unicode_lowercase(delegate.candidates[i].template.name.clone())
		if lower_name.contains(lower_query) { matches << i }
		drop_owned(lower_name)
	}
	drop_owned(delegate.matches)
	delegate.matches = matches
	delegate.selected = int_min(delegate.selected, int_max(delegate.matches.len - 1, 0))
}

pub fn (delegate &TemplatePickerDelegate) confirm(secondary bool, host &Host) ! {
	if delegate.matches.len == 0 { return }
	modal := delegate.modal.upgrade() or { return }
	defer { drop_owned(modal) }
	if delegate.selected < 0 || delegate.selected >= delegate.matches.len {
		message := 'Selected index not in range of known matches'
		host.log_error(&message)
		return
	}
	index := delegate.matches[delegate.selected]
	if index < 0 || index >= delegate.candidates.len {
		message := 'Selected index not in range of known matches'
		host.log_error(&message)
		return
	}
	run_confirm(delegate.on_confirm, delegate.candidates[index].clone(), &modal)!
}

pub fn (delegate &TemplatePickerDelegate) dismissed() ! {
	modal := delegate.modal.upgrade() or { return }
	defer { drop_owned(modal) }
	modal.dismiss()!
}

fn run_confirm(kind ConfirmKind, entry TemplateEntry, modal &Modal) ! {
	modal.accept_message(Message{ kind: if kind == .template_selected {
		MessageKind.template_selected
	} else {
		MessageKind.features_selected
	}, entries: [entry] })!
}

pub struct FeaturePickerDelegate implements Owned, IClone {
pub mut:
	selected       int
	placeholder    string
	modal          WeakModal
	candidates     []FeatureEntry
	template_entry TemplateEntry
	matches        []int
	on_confirm     ConfirmKind
}

pub fn new_feature_picker_delegate(placeholder string, modal WeakModal, features []FeatureEntry, template_entry TemplateEntry, on_confirm ConfirmKind) FeaturePickerDelegate {
	return FeaturePickerDelegate{ placeholder: placeholder, modal: modal, candidates: features, template_entry: template_entry, on_confirm: on_confirm }
}

pub fn (delegate &FeaturePickerDelegate) clone() FeaturePickerDelegate {
	mut entries := []FeatureEntry{}
	for i in 0 .. delegate.candidates.len { entries << delegate.candidates[i].clone() }
	return FeaturePickerDelegate{ selected: delegate.selected, placeholder: delegate.placeholder.clone(), modal: delegate.modal.clone(), candidates: entries, template_entry: delegate.template_entry.clone(), matches: delegate.matches.clone(), on_confirm: delegate.on_confirm }
}

pub fn feature_picker_name() string { return 'dev container feature picker' }

pub fn (delegate &FeaturePickerDelegate) match_count() int { return delegate.matches.len }

pub fn (delegate &FeaturePickerDelegate) selected_index() int { return delegate.selected }

pub fn (mut delegate FeaturePickerDelegate) set_selected_index(index int) {
	delegate.selected = index
}

pub fn (delegate &FeaturePickerDelegate) placeholder_text() Object {
	return path_object(delegate.placeholder.clone())
}

pub fn (mut delegate FeaturePickerDelegate) update_matches(query string) {
	lower_query := unicode_lowercase(query)
	defer { drop_owned(lower_query) }
	mut matches := []int{}
	for i in 0 .. delegate.candidates.len {
		lower_id := unicode_lowercase(delegate.candidates[i].feature.id.clone())
		id_matches := lower_id.contains(lower_query)
		drop_owned(lower_id)
		if id_matches {
			matches << i
			continue
		}
		lower_name := unicode_lowercase(delegate.candidates[i].feature.name.clone())
		if lower_name.contains(lower_query) { matches << i }
		drop_owned(lower_name)
	}
	drop_owned(delegate.matches)
	delegate.matches = matches
	delegate.selected = int_min(delegate.selected, int_max(delegate.matches.len - 1, 0))
}

fn (mut delegate FeaturePickerDelegate) toggle_selected() bool {
	if delegate.matches.len == 0 { return true }
	if delegate.selected < 0 || delegate.selected >= delegate.matches.len { return false }
	index := delegate.matches[delegate.selected]
	if index < 0 || index >= delegate.candidates.len { return false }
	if delegate.candidates[index].toggle_state == .selected {
		mut retained := []DevContainerFeature{}
		for i in 0 .. delegate.template_entry.features_selected.len {
			if !delegate.template_entry.features_selected[i].equals(&delegate.candidates[index].feature) {
				retained << delegate.template_entry.features_selected[i].clone()
			}
		}
		drop_owned(delegate.template_entry.features_selected)
		delegate.template_entry.features_selected = retained
		delegate.candidates[index].toggle_state = .unselected
	} else {
		mut already_present := false
		for i in 0 .. delegate.template_entry.features_selected.len {
			if delegate.template_entry.features_selected[i].equals(&delegate.candidates[index].feature) {
				already_present = true
				break
			}
		}
		if !already_present {
			delegate.template_entry.features_selected << delegate.candidates[index].feature.clone()
		}
		delegate.candidates[index].toggle_state = .selected
	}
	return true
}

pub fn (mut delegate FeaturePickerDelegate) confirm(secondary bool, host &Host) ! {
	if secondary {
		modal := delegate.modal.upgrade() or { return }
		defer { drop_owned(modal) }
		run_confirm(delegate.on_confirm, delegate.template_entry.clone(), &modal)!
	} else if !delegate.toggle_selected() {
		message := 'Selected index not in range of matches'
		host.log_error(&message)
	}
}

pub fn (delegate &FeaturePickerDelegate) dismissed() ! {
	modal := delegate.modal.upgrade() or { return }
	defer { drop_owned(modal) }
	modal.dismiss()!
}
