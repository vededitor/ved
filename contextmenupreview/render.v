// SPDX-License-Identifier: GPL-3.0-or-later
module contextmenupreview

fn trigger_element(value Trigger) Element {
	return Element{
		kind:           .div
		debug_selector: value.label.clone()
		style:          Style{ flex: true, self_start: true }
		children:       [Element{
			kind:     .popover
			id:       value.label.clone()
			children: [Element{
				kind:  .button
				id:    value.label.clone()
				text:  value.label.clone()
				style: Style{ outlined: true }
			}]
		}]
		triggers:       [value]
	}
}

pub fn (preview &MenuPreview) render() Element {
	controls := match preview.example() {
		.content {
			Element{
				kind:     .h_flex
				style:    Style{ wrap: true, gap: 2 }
				children: [
					trigger_element(trigger('Extra dense · 240px', .extra_dense, f32(240), .top_left, preview)),
					trigger_element(trigger('Dense · automatic width', .dense, none, .top_left, preview)),
					trigger_element(trigger('Sparse · 360px', .sparse, f32(360), .top_left, preview)),
				]
			}
		}
		.placement {
			Element{
				kind:     .v_flex
				style:    Style{ width_full: true, gap: 3 }
				children: [
					Element{
						kind:     .h_flex
						style:    Style{ justify_between: true }
						children: [
							trigger_element(trigger('Left edge', .dense, none, .top_left, preview)),
							trigger_element(trigger('Right edge', .dense, none, .top_right, preview)),
						]
					},
					Element{ kind: .right_click_surface, id: 'placement-surface', style: Style{ width_full: true, height_pixels: 160, items_center: true, justify_center: true, border_width: 1, theme_border: true, rounded_medium: true }, children: [label('Right-click menu', .muted, false)], triggers: [Trigger{ label: 'placement-surface', spacing: .dense, preview: preview.clone(), right_click: true }] },
				]
			}
		}
		else { trigger_element(trigger('Open menu', .dense, none, .top_left, preview)) }
	}
	return Element{ kind: .v_flex, id: 'context-menu-example', style: Style{ width_full: true }, children: [controls], focus_owners: [preview.focus()], action_owners: [preview.clone()] }
}

pub fn scope() string { return 'Input' }

pub fn description() string { return '' }

// The native window's keyed-state store is supplied explicitly. Repeated
// previews reuse the same eight entity owners and all callback state survives.
pub struct PreviewCache implements Owned {
mut:
	previews []MenuPreview
}

pub fn (mut cache PreviewCache) preview(host &Host) !Element {
	if cache.previews.len == 0 {
		cache.previews = create_previews(host)!
	}
	mut examples := []Element{}
	for index in 0 .. cache.previews.len {
		preview := &cache.previews[index]
		examples << Element{ kind: .single_example, id: 'context-menu-preview:${preview.example().title()}', text: preview.example().title(), children: [preview.render()] }
	}
	return Element{ kind: .example_group, children: examples }
}

fn create_previews(host &Host) ![]MenuPreview {
	mut created := []MenuPreview{}
	for example in all_examples {
		preview := new_preview(example, host) or {
			drop_owned(created)
			return err
		}
		created << preview
	}
	return created
}

pub fn (cache &PreviewCache) example(index int) !MenuPreview {
	if index < 0 || index >= cache.previews.len { return error('preview index is out of bounds') }
	return cache.previews[index].clone()
}
