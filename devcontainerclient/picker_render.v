// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainerclient

pub fn (delegate &TemplatePickerDelegate) render_match(index int, selected bool) []Element {
	candidate := delegate.matches[index]
	if candidate < 0 || candidate >= delegate.candidates.len { return []Element{} }
	return [Element{ kind: .list_item, id: 'li-template-match'.clone(), style: Style{ inset: true, sparse: true }, selected: toggle(selected), children: [
		icon(.box, .normal),
		label(delegate.candidates[candidate].template.name.clone()),
	] }]
}

pub fn (delegate &FeaturePickerDelegate) render_match(index int, selected bool) []Element {
	feature := &delegate.candidates[delegate.matches[index]]
	return [Element{ kind: .list_item, id: 'li-what'.clone(), style: Style{ inset: true }, selected: toggle(selected), children: [
		Element{ kind: .switch_control, id: feature.feature.id.clone(), selected: feature.toggle_state },
		label(feature.feature.name.clone()),
	] }]
}

fn footer_button(host &Host, id string, text string, secondary bool) !Element {
	mut reply := host.request(NativeRequest{ op: .key_binding, flag: secondary })!
	defer { drop_owned(reply) }
	mut binding := []string{}
	if reply.strings.len > 0 { binding << reply.strings.pop() }
	return Element{ kind: .button, id: id, text: text, key_binding: binding, style: Style{ keybinding_size_px: 12 }, callbacks: [dispatch_callback(host, secondary)] }
}

pub fn (delegate &TemplatePickerDelegate) render_footer(host &Host) !Element {
	button := footer_button(host, 'run-action'.clone(), 'Continue'.clone(), false)!
	return Element{ kind: .horizontal, style: Style{ width_full: true, padding_scale: 1.5, gap_scale: 1, justify_start: true, border_top: 1, border_variant: true }, children: [button] }
}

pub fn (delegate &FeaturePickerDelegate) render_footer(host &Host) !Element {
	select_button := footer_button(host, 'run-action'.clone(), 'Select Feature'.clone(), false)!
	confirm := footer_button(host, 'run-action-secondary'.clone(), 'Confirm Selections'.clone(), true)!
	return Element{ kind: .horizontal, style: Style{ width_full: true, padding_scale: 1.5, gap_scale: 1, justify_start: true, border_top: 1, border_variant: true }, children: [
		select_button,
		confirm,
	] }
}

pub fn (picker &Picker) render_match(index int, selected bool) []Element {
	guard := picker.borrow_mut()
	result := if picker.kind() == .templates {
		guard.data.templates[0].render_match(index, selected)
	} else {
		guard.data.features[0].render_match(index, selected)
	}
	drop_owned(guard)
	return result
}

pub fn (picker &Picker) render_footer() !Element {
	if picker.kind() == .templates {
		delegate := picker.template_snapshot()!
		defer { drop_owned(delegate) }
		return delegate.render_footer(&picker.owner.get().host)
	}
	delegate := picker.feature_snapshot()!
	defer { drop_owned(delegate) }
	return delegate.render_footer(&picker.owner.get().host)
}
